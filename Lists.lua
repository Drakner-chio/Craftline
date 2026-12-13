local _, ns = ...

-- Collection lists ("Sammellisten"): what the group wants to gather, e.g. the
-- mats for a quest line. Shared with the group like orders.
--
--   CraftlineDB.lists[id] = { id, name, note, by, created, u, del,
--       per = "player"|nil, members = { [account] = { on, u, by } },
--       entries = { [itemID] = { qty, note, by, u, del } } }
--   per = "player": qty is per player; the list needs qty x the players
--   ticked in members (e.g. everyone doing a quest line). Each tick has its
--   own time, so two players ticking at once both count.
--   CraftlineDB.haves[account] = { u = time, n = { [itemID] = count } }
--       how many of the listed items each player owns (bags + bank, all
--       their characters), so everyone sees who has what
--   CraftlineDB.bags[character] = { [itemID] = count }   own characters only
--
-- Every list header and every entry has its own time u: the newest wins, so
-- two players can edit different lines at the same time. Removing keeps a
-- tombstone (del) so the removal reaches everyone; they go after 60 days.
local Li = {}
ns.Lists = Li

local KEEP = 60 * 24 * 3600
local MAX_QTY = 9999

local function db()
    ns.db.lists = type(ns.db.lists) == "table" and ns.db.lists or {}
    ns.db.haves = type(ns.db.haves) == "table" and ns.db.haves or {}
    ns.db.bags = type(ns.db.bags) == "table" and ns.db.bags or {}
    return ns.db
end

local function touch(t)
    t.u = math.max(ns.Now(), (t.u or 0) + 1)
    t.by = ns.db.account
end

local function clean(text, max) return (tostring(text or ""):gsub("[\r\n]", " ")):sub(1, max) end

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------
function Li.Get(id)
    local l = db().lists[id]
    return (l and not l.del) and l or nil
end

-- all live lists, sorted by name
function Li.All()
    local out = {}
    for _, l in pairs(db().lists) do
        if not l.del then out[#out + 1] = l end
    end
    table.sort(out, function(a, b)
        local x, y = (a.name or ""):lower(), (b.name or ""):lower()
        if x ~= y then return x < y end
        return a.id < b.id
    end)
    return out
end

-- live entries of a list: { { id = itemID, qty, note, by } }, sorted by name
function Li.Entries(l)
    local out = {}
    for item, e in pairs(l and l.entries or {}) do
        if not e.del then out[#out + 1] = { id = item, qty = e.qty, note = e.note or "", by = e.by } end
    end
    local names = {}
    for _, e in ipairs(out) do names[e.id] = (ns.ItemInfo(e.id) or (ns.db.items[e.id] or {}).n or ""):lower() end
    table.sort(out, function(a, b)
        if names[a.id] ~= names[b.id] then return names[a.id] < names[b.id] end
        return a.id < b.id
    end)
    return out
end

-- players ticked on a per-player list
function Li.Members(l)
    local out = {}
    for acc, m in pairs(l and l.members or {}) do
        if m.on then out[#out + 1] = acc end
    end
    table.sort(out)
    return out
end

-- how many of an entry the list needs in all
function Li.Need(l, e)
    if l and l.per == "player" then return (e.qty or 0) * #Li.Members(l) end
    return e.qty or 0
end

-- newest change anywhere in the list
function Li.Version(l)
    local v = l.u or 0
    for _, e in pairs(l.entries or {}) do
        if (e.u or 0) > v then v = e.u end
    end
    for _, m in pairs(l.members or {}) do
        if (m.u or 0) > v then v = m.u end
    end
    return v
end

-- a short fingerprint of every line's time, for the group's digest: two
-- copies with edits on different lines differ even at the same newest time
function Li.Digest(l)
    local sum = (l.u or 0) % 1000003
    for item, e in pairs(l.entries or {}) do
        sum = (sum + ((e.u or 0) % 1000003) * (item % 9973 + 1)) % 2147483647
    end
    for acc, m in pairs(l.members or {}) do
        sum = (sum + ((m.u or 0) % 1000003) * (#acc + 7)) % 2147483647
    end
    return Li.Version(l) .. "-" .. sum
end

-- every item on any live list
function Li.ItemIds()
    local ids = {}
    for _, l in pairs(db().lists) do
        if not l.del then
            for item, e in pairs(l.entries or {}) do
                if not e.del then ids[item] = true end
            end
        end
    end
    return ids
end

-- ---------------------------------------------------------------------------
-- Changing (all return the list that changed, to send it)
-- ---------------------------------------------------------------------------
function Li.New(name, note)
    db()
    ns.db.listSeq = (tonumber(ns.db.listSeq) or 0) + 1
    local l = {
        id = ns.db.account .. "-L" .. ns.db.listSeq,
        name = clean(name, 60), note = clean(note, 120),
        created = ns.Now(), entries = {},
    }
    if l.name == "" then l.name = ns.L.LIST_DEFAULT end
    touch(l)
    ns.db.lists[l.id] = l
    return l
end

function Li.Rename(id, name)
    local l = Li.Get(id)
    name = clean(name, 60)
    if not l or name == "" or name == l.name then return nil end
    l.name = name
    touch(l)
    return l
end

function Li.SetNote(id, note)
    local l = Li.Get(id)
    note = clean(note, 120)
    if not l or note == (l.note or "") then return nil end
    l.note = note
    touch(l)
    return l
end

-- quantities per player (true) or for the whole list (false)
function Li.SetPerPlayer(id, on)
    local l = Li.Get(id)
    local per = on and "player" or nil
    if not l or l.per == per then return nil end
    l.per = per
    touch(l)
    return l
end

-- tick a player on a per-player list
function Li.SetMember(id, acc, on)
    local l = Li.Get(id)
    if not (l and type(acc) == "string" and acc ~= "") then return nil end
    l.members = l.members or {}
    local m = l.members[acc]
    on = on and true or false
    if m and (m.on or false) == on then return nil end
    m = { on = on, u = math.max(ns.Now(), m and (m.u or 0) + 1 or 0), by = ns.db.account }
    l.members[acc] = m
    return l
end

function Li.Delete(id)
    local l = Li.Get(id)
    if not l then return nil end
    l.del = true
    touch(l)
    return l
end

-- adds qty of an item; an item already on the list gets more
function Li.Add(id, item, qty, note)
    local l = Li.Get(id)
    item = tonumber(item)
    if not (l and item and item > 0) then return nil end
    qty = math.max(1, math.floor(tonumber(qty) or 1))
    l.entries = l.entries or {}
    local e = l.entries[item]
    if e and not e.del then
        e.qty = math.min(MAX_QTY, (e.qty or 0) + qty)
        if note and note ~= "" then e.note = clean(note, 80) end
    else
        e = { qty = math.min(MAX_QTY, qty), note = clean(note, 80) }
        l.entries[item] = e
    end
    touch(e)
    return l
end

function Li.SetQty(id, item, qty)
    local l = Li.Get(id)
    local e = l and l.entries and l.entries[item]
    qty = math.floor(tonumber(qty) or 0)
    if not e or e.del then return nil end
    if qty <= 0 then return Li.Remove(id, item) end
    qty = math.min(MAX_QTY, qty)
    if qty == e.qty then return nil end
    e.qty = qty
    touch(e)
    return l
end

function Li.SetEntryNote(id, item, note)
    local l = Li.Get(id)
    local e = l and l.entries and l.entries[item]
    note = clean(note, 80)
    if not e or e.del or note == (e.note or "") then return nil end
    e.note = note
    touch(e)
    return l
end

function Li.Remove(id, item)
    local l = Li.Get(id)
    local e = l and l.entries and l.entries[item]
    if not e or e.del then return nil end
    e.del = true
    touch(e)
    return l
end

-- ---------------------------------------------------------------------------
-- Who has what
-- ---------------------------------------------------------------------------
-- Counts the listed items in this character's bags and bank. Returns true if
-- the account's totals changed (then they should be sent to the group).
function Li.CountOwn()
    db()
    local me = ns.Me()
    if not me then return false end
    local ids = Li.ItemIds()
    local mine = {}
    for item in pairs(ids) do
        local n = ns.ItemCount(item)
        if n > 0 then mine[item] = n end
    end
    ns.db.bags[me] = mine
    -- the account's total over all its characters
    local total = {}
    for _, bag in pairs(ns.db.bags) do
        for item, n in pairs(bag) do
            if ids[item] then total[item] = (total[item] or 0) + n end
        end
    end
    local h = ns.db.haves[ns.db.account]
    local same = h ~= nil
    if h then
        for item, n in pairs(total) do if h.n[item] ~= n then same = false end end
        for item in pairs(h.n) do if not total[item] then same = false end end
    end
    if same then return false end
    ns.db.haves[ns.db.account] = { u = math.max(ns.Now(), h and (h.u or 0) + 1 or 0), n = total }
    return true
end

-- Whose stock counts as "have" on a list – a choice of each viewer, not
-- shared: CraftlineDB.listCount[listId] = { [account] = false } for players
-- whose mats should not be counted. Default: everyone counts.
function Li.Counts(l, acc)
    local c = l and ns.db.listCount and ns.db.listCount[l.id]
    return not (c and c[acc] == false)
end

function Li.SetCounts(id, acc, on)
    ns.db.listCount = type(ns.db.listCount) == "table" and ns.db.listCount or {}
    local c = ns.db.listCount[id] or {}
    ns.db.listCount[id] = c
    if on then c[acc] = nil else c[acc] = false end
    if next(c) == nil then ns.db.listCount[id] = nil end
end

-- everyone counts (on) or nobody (off: "have" switched off for this list)
function Li.SetCountsAll(id, on, accounts)
    for _, acc in ipairs(accounts or {}) do Li.SetCounts(id, acc, on) end
end

-- who owns an item: { { account, name, n, off, chars = { { name, n } } } }, total
-- With a list, players whose stock does not count there are marked off and
-- left out of the total.
function Li.Have(item, l)
    db()
    local out, total = {}, 0
    for acc, h in pairs(ns.db.haves) do
        local n = h.n and h.n[item] or 0
        if n > 0 then
            local row = { account = acc, name = ns.Data.AccountName(acc), n = n, off = not Li.Counts(l, acc) }
            if acc == ns.db.account then
                row.chars = {}
                for char, bag in pairs(ns.db.bags) do
                    if (bag[item] or 0) > 0 then row.chars[#row.chars + 1] = { name = ns.Bare(char), n = bag[item] } end
                end
                table.sort(row.chars, function(a, b) return a.n > b.n end)
            end
            out[#out + 1] = row
            if not row.off then total = total + n end
        end
    end
    table.sort(out, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.name < b.name
    end)
    return out, total
end

-- progress of a list: items still missing, pieces had (capped per line), pieces wanted
function Li.Progress(l)
    local have, want, missing = 0, 0, 0
    for _, e in ipairs(Li.Entries(l)) do
        local _, n = Li.Have(e.id, l)
        local need = Li.Need(l, e)
        have = have + math.min(n, need)
        want = want + need
        if n < need then missing = missing + 1 end
    end
    return have, want, missing
end

-- ---------------------------------------------------------------------------
-- Merging what the group sends
-- ---------------------------------------------------------------------------
local function newer(a, b)
    if not b then return true end
    if (a.u or 0) ~= (b.u or 0) then return (a.u or 0) > (b.u or 0) end
    return tostring(a.by or "") > tostring(b.by or "")
end

-- returns true if anything changed
function Li.Merge(incoming)
    if type(incoming) ~= "table" or not incoming.id then return false end
    db()
    local mine = ns.db.lists[incoming.id]
    local changed = false
    if not mine then
        mine = { id = incoming.id, entries = {} }
        ns.db.lists[incoming.id] = mine
        for _, f in ipairs({ "name", "note", "by", "created", "u", "del", "per" }) do mine[f] = incoming[f] end
        changed = true
    elseif newer(incoming, mine) then
        for _, f in ipairs({ "name", "note", "by", "created", "u", "del", "per" }) do
            if mine[f] ~= incoming[f] then mine[f] = incoming[f]; changed = true end
        end
    end
    mine.members = mine.members or {}
    for acc, m in pairs(incoming.members or {}) do
        local old = mine.members[acc]
        if newer(m, old) and (not old or old.u ~= m.u or old.on ~= m.on) then
            mine.members[acc] = { on = m.on and true or false, u = m.u, by = m.by }
            changed = true
        end
    end
    mine.entries = mine.entries or {}
    for item, e in pairs(incoming.entries or {}) do
        local old = mine.entries[item]
        if newer(e, old) and (not old or old.u ~= e.u or old.by ~= e.by or old.qty ~= e.qty
            or old.note ~= e.note or (old.del or false) ~= (e.del or false)) then
            mine.entries[item] = { qty = e.qty, note = e.note, by = e.by, u = e.u, del = e.del or nil }
            changed = true
        end
    end
    return changed
end

function Li.MergeHave(acc, u, counts)
    db()
    if type(acc) ~= "string" or acc == "" or acc == ns.db.account then return false end
    local h = ns.db.haves[acc]
    if h and (h.u or 0) >= (u or 0) then return false end
    ns.db.haves[acc] = { u = u, n = counts or {} }
    return true
end

-- forgets removed lists and lines after 60 days
function Li.Prune()
    db()
    local limit = ns.Now() - KEEP
    for id, l in pairs(ns.db.lists) do
        if l.del and (l.u or 0) < limit then
            ns.db.lists[id] = nil
        else
            for item, e in pairs(l.entries or {}) do
                if e.del and (e.u or 0) < limit then l.entries[item] = nil end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Text form for the group
--   list:   id~u~del~by~created~name~note~entries~per~members
--   member: account*on*u*by, "." between members
--   entry:  item*qty*u*del*by*note, "." between entries
--   counts: item*n, "." between them
-- ---------------------------------------------------------------------------
local E = function(v) return ns.Esc(v == nil and "" or tostring(v)) end

function Li.Encode(l)
    local entries = {}
    for item, e in pairs(l.entries or {}) do
        entries[#entries + 1] = table.concat({ item, e.qty or 0, e.u or 0, e.del and 1 or 0, E(e.by), E(e.note) }, "*")
    end
    table.sort(entries)
    local members = {}
    for acc, m in pairs(l.members or {}) do
        members[#members + 1] = table.concat({ E(acc), m.on and 1 or 0, m.u or 0, E(m.by) }, "*")
    end
    table.sort(members)
    return table.concat({ E(l.id), l.u or 0, l.del and 1 or 0, E(l.by), l.created or 0, E(l.name), E(l.note),
        table.concat(entries, "."), E(l.per), table.concat(members, ".") }, "~")
end

local function split(s, sep) return ns.Sync._split(s, sep) end

function Li.Decode(text)
    local f = split(text or "", "~")
    if #f < 8 then return nil end
    local l = {
        id = ns.Unesc(f[1]), u = tonumber(f[2]) or 0, del = f[3] == "1" or nil, by = ns.Unesc(f[4]),
        created = tonumber(f[5]) or 0, name = ns.Unesc(f[6]), note = ns.Unesc(f[7]), entries = {},
    }
    if l.id == "" then return nil end
    for _, text2 in ipairs(split(f[8], ".")) do
        local g = split(text2, "*")
        local item = tonumber(g[1])
        if item and #g >= 6 then
            l.entries[item] = { qty = tonumber(g[2]) or 0, u = tonumber(g[3]) or 0, del = g[4] == "1" or nil,
                by = ns.Unesc(g[5]), note = ns.Unesc(g[6]) }
        end
    end
    l.per = (f[9] and ns.Unesc(f[9]) == "player") and "player" or nil
    l.members = {}
    for _, text2 in ipairs(split(f[10] or "", ".")) do
        local g = split(text2, "*")
        if #g >= 4 and g[1] ~= "" then
            l.members[ns.Unesc(g[1])] = { on = g[2] == "1", u = tonumber(g[3]) or 0, by = ns.Unesc(g[4]) }
        end
    end
    return l
end

function Li.EncodeCounts(n)
    local out = {}
    for item, c in pairs(n or {}) do out[#out + 1] = item .. "*" .. c end
    table.sort(out)
    return table.concat(out, ".")
end

function Li.DecodeCounts(text)
    local n = {}
    for _, part in ipairs(split(text or "", ".")) do
        local item, c = part:match("^(%d+)%*(%d+)$")
        if item then n[tonumber(item)] = tonumber(c) end
    end
    return n
end

-- ---------------------------------------------------------------------------
-- Lists as plain text: to paste into Craftline, to share in Discord, and the
-- form foreverline.de hands over (ForeverlineData.craftline.lists).
--
--   Craftline list
--   key: t05                 optional: the same key always means the same list
--   name: Tier 0.5
--   note: quest line, part 2-4
--   per: player              optional: quantities are per player
--   # comment
--   16006 1 Part 2: Delicate Arcanite Converter
--   13423 10 Part 2
--
-- One item per line: item ID, quantity, then the reason. Lines may also be
-- separated by ";" (one-line form for chat). No "|" – the game reads it as a code.
-- ---------------------------------------------------------------------------
local HEAD = { name = "name", key = "key", note = "note", grund = "note", reason = "note", per = "per", pro = "per" }

function Li.ParseText(text)
    local out = { items = {} }
    text = tostring(text or ""):gsub("\r", "")
    for line in (text .. "\n"):gmatch("([^\n;]*)[\n;]") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        local word, value = line:match("^(%a+):%s*(.*)$")
        local field = word and HEAD[word:lower()]
        if line == "" or line:sub(1, 1) == "#" or line:lower() == "craftline list" then
            -- nothing
        elseif field then
            out[field] = value
        else
            local id, qty, note = line:match("^(%d+)%s+[xX]?(%d+)%s*(.*)$")
            if id then
                note = note:gsub("^[%-:]+%s*", "")
                out.items[#out.items + 1] = { id = tonumber(id), qty = tonumber(qty), note = note }
            end
        end
    end
    if out.per then
        local p = out.per:lower()
        out.per = (p == "player" or p == "spieler" or p == "yes" or p == "ja" or p == "1") and "player" or nil
    end
    if out.key then out.key = out.key:gsub("[^%w_%-]", ""):sub(1, 40) end
    return out
end

function Li.Export(l)
    local lines = { "Craftline list" }
    local key = l.key or (l.id or ""):match("^I%-(.+)$")
    if key then lines[#lines + 1] = "key: " .. key end
    lines[#lines + 1] = "name: " .. (l.name or "")
    if (l.note or "") ~= "" then lines[#lines + 1] = "note: " .. l.note end
    if l.per == "player" then lines[#lines + 1] = "per: player" end
    for _, e in ipairs(Li.Entries(l)) do
        local note = (e.note or ""):gsub("[;|]", ",")
        lines[#lines + 1] = e.id .. " " .. e.qty .. (note ~= "" and (" " .. note) or "")
    end
    return table.concat(lines, "\n")
end

-- Reads a list in text form. The same key (or, without one, the same name)
-- updates that list: quantities and reasons are set, lines not in the text
-- stay. Returns the list and how many lines were read, or nil and an error.
function Li.Import(text)
    db()
    local t = Li.ParseText(text)
    if #t.items == 0 then return nil, "empty" end
    local l
    if t.key and t.key ~= "" then
        local id = "I-" .. t.key
        l = ns.db.lists[id]
        if not l then
            l = { id = id, key = t.key, created = ns.Now(), entries = {} }
            ns.db.lists[id] = l
        end
        l.del = nil
    else
        local name = (t.name or ""):lower()
        for _, x in ipairs(Li.All()) do
            if name ~= "" and (x.name or ""):lower() == name then l = x; break end
        end
        l = l or Li.New(t.name or ns.L.LIST_DEFAULT)
    end
    l.name = clean(t.name and t.name ~= "" and t.name or l.name or ns.L.LIST_DEFAULT, 60)
    if t.note then l.note = clean(t.note, 120) end
    -- a keyed text says it all; otherwise "per" only changes when given
    if t.per or t.key then l.per = t.per end
    touch(l)
    l.entries = l.entries or {}
    for _, it in ipairs(t.items) do
        local qty = math.max(1, math.min(MAX_QTY, math.floor(it.qty or 1)))
        local e = l.entries[it.id]
        if not e or e.del or e.qty ~= qty or (e.note or "") ~= clean(it.note, 80) then
            e = { qty = qty, note = clean(it.note, 80) }
            l.entries[it.id] = e
            touch(e)
        end
    end
    return l, #t.items
end

-- Lists foreverline.de put into ForeverlineData (from the Discord bot or the
-- web page): each one is read once per version.
--   ForeverlineData.craftline.lists = { { key = "t05", v = 3, text = "…" }, … }
function Li.ImportForeverline()
    db()
    local fd = _G.ForeverlineData
    local lists = type(fd) == "table" and type(fd.craftline) == "table" and fd.craftline.lists
    if type(lists) ~= "table" then return {} end
    ns.db.flImported = type(ns.db.flImported) == "table" and ns.db.flImported or {}
    local done = {}
    for _, x in ipairs(lists) do
        if type(x) == "table" and type(x.text) == "string" then
            local key = tostring(x.key or "")
            local v = tostring(x.v or "")
            if ns.db.flImported[key] ~= v then
                local text = x.text
                if key ~= "" and not text:find("key:") then text = "key: " .. key .. "\n" .. text end
                local l = Li.Import(text)
                if l then done[#done + 1] = l end
                ns.db.flImported[key] = v
            end
        end
    end
    return done
end

-- ---------------------------------------------------------------------------
-- Finding items by name (for the add box)
-- ---------------------------------------------------------------------------
-- "12345", an item link or a name. Returns up to max { id, name } matches:
-- exact name first, then names that start with the text, then the rest.
function Li.Find(text, max)
    max = max or 8
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return {} end
    local id = tonumber(text) or tonumber(text:match("item:(%d+)"))
    if id then return { { id = id, name = (ns.ItemInfo(id)) or ("#" .. id) } } end
    local needle = text:lower()
    local seen, exact, starts, inside = {}, {}, {}, {}
    local function consider(item, name)
        if not (item and name) or seen[item] then return end
        local low = name:lower()
        local at = low:find(needle, 1, true)
        if not at then return end
        seen[item] = true
        local row = { id = item, name = name }
        if low == needle then exact[#exact + 1] = row
        elseif at == 1 then starts[#starts + 1] = row
        else inside[#inside + 1] = row end
    end
    -- the game knows a cached item by its name
    local _, link = ns.Call(_G.C_Item and _G.C_Item.GetItemInfo or _G.GetItemInfo, text)
    local direct = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if direct then consider(direct, (ns.ItemInfo(direct)) or text) end
    for item, it in pairs(ns.db.items or {}) do consider(item, it.n) end
    for _, def in pairs(ns.db.recipes or {}) do
        if def.item then consider(def.item, def.name or (ns.ItemInfo(def.item))) end
        for _, r in ipairs(def.reagents or {}) do
            if r[1] and not seen[r[1]] then consider(r[1], (ns.ItemInfo(r[1]))) end
        end
    end
    for item in pairs(Li.ItemIds()) do consider(item, (ns.ItemInfo(item))) end
    local out = {}
    for _, group in ipairs({ exact, starts, inside }) do
        table.sort(group, function(a, b) return a.name < b.name end)
        for _, row in ipairs(group) do
            if #out < max then out[#out + 1] = row end
        end
    end
    return out
end

-- After a change by the player: tell the group, recount the bags (a new
-- line may already be there) and redraw.
function Li.Commit(l)
    if not l then return nil end
    ns.Sync.SendList(l)
    if Li.CountOwn() then ns.Sync.SendHave() end
    ns.UI.RenderSoon()
    return l
end

-- Bags changed: recount a moment later and send new totals.
local countPending = false
function Li.CountSoon()
    if countPending then return end
    countPending = true
    local function run()
        countPending = false
        if Li.CountOwn() then
            ns.Sync.SendHave()
            ns.UI.RenderSoon()
        end
    end
    if _G.C_Timer and _G.C_Timer.After then _G.C_Timer.After(2, run) else run() end
end

-- recipe key if someone in the group can craft the item
function Li.CraftKey(item)
    local key = "i" .. tostring(item)
    if ns.Data.AllKeys()[key] and ns.db.recipes[key] then return key end
    return nil
end
