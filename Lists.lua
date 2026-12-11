local _, ns = ...

-- Collection lists ("Sammellisten"): what the group wants to gather, e.g. the
-- mats for a quest line. Shared with the group like orders.
--
--   CraftlineDB.lists[id] = { id, name, note, by, created, u, del,
--       entries = { [itemID] = { qty, note, by, u, del } } }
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

-- newest change anywhere in the list
function Li.Version(l)
    local v = l.u or 0
    for _, e in pairs(l.entries or {}) do
        if (e.u or 0) > v then v = e.u end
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

-- who owns an item: { { account, name, n, chars = { { name, n } } } }, total
function Li.Have(item)
    db()
    local out, total = {}, 0
    for acc, h in pairs(ns.db.haves) do
        local n = h.n and h.n[item] or 0
        if n > 0 then
            local row = { account = acc, name = ns.Data.AccountName(acc), n = n }
            if acc == ns.db.account then
                row.chars = {}
                for char, bag in pairs(ns.db.bags) do
                    if (bag[item] or 0) > 0 then row.chars[#row.chars + 1] = { name = ns.Bare(char), n = bag[item] } end
                end
                table.sort(row.chars, function(a, b) return a.n > b.n end)
            end
            out[#out + 1] = row
            total = total + n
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
        local _, n = Li.Have(e.id)
        have = have + math.min(n, e.qty)
        want = want + e.qty
        if n < e.qty then missing = missing + 1 end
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
        for _, f in ipairs({ "name", "note", "by", "created", "u", "del" }) do mine[f] = incoming[f] end
        changed = true
    elseif newer(incoming, mine) then
        for _, f in ipairs({ "name", "note", "by", "created", "u", "del" }) do
            if mine[f] ~= incoming[f] then mine[f] = incoming[f]; changed = true end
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
--   list:   id~u~del~by~created~name~note~entries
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
    return table.concat({ E(l.id), l.u or 0, l.del and 1 or 0, E(l.by), l.created or 0, E(l.name), E(l.note),
        table.concat(entries, ".") }, "~")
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
