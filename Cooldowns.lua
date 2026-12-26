local _, ns = ...

-- Long profession cooldowns (transmutes, Mooncloth, Salt Shaker …): when they
-- are ready again, for every character of the account, and what the group's
-- crafters have ready. Kept in CraftlineDB:
--   cds[Name-Realm] = { acc, u, e = { [key] = { r, d, prof, n, rk, told } } }
--     key  "s<spellID>" a recipe, "i<itemID>" an item with a use cooldown
--     r    when it is ready (server time; 0 = ready, never seen cooling down)
--     d    the full cooldown in seconds, n its name (client language),
--     rk   the shop key of what it makes ("i<itemID>"), told = the r we told about
-- Only cooldowns of an hour or more count; the game is asked, nothing is hard-coded
-- except items whose cooldown sits on the item rather than a recipe.
local CD = {}
ns.Cooldowns = CD

CD.MIN = 3600
-- items with a use cooldown that make a profession item
CD.ITEMS = { [15846] = { prof = "leatherworking", rk = "i15409" } }   -- Salt Shaker → Refined Deeprock Salt

local function now() return ns.Now() end
local function gameTime() return ns.Num(ns.Call(_G.GetTime)) or 0 end

-- After a computer restart the game reports the start of long cooldowns
-- 2^32 ms (49.7 days) off. A cooldown can never have more left than its length.
local WRAP = 2 ^ 32 / 1000
local function fixLeft(left, dur)
    if left and dur and left > dur + 60 then left = left - WRAP end
    if not left or left <= 0 or (dur and left > dur + 60) then return nil end
    return left
end
CD._fixLeft = fixLeft

-- seconds left on a spell's cooldown (nil if none of an hour or more) and its length
local function spellLeft(id)
    local start, dur
    local S = _G.C_Spell
    if type(S) == "table" and type(S.GetSpellCooldown) == "function" then
        local info = ns.Call(S.GetSpellCooldown, id)
        if type(info) == "table" then start, dur = ns.Num(info.startTime), ns.Num(info.duration) end
    else
        local s, d = ns.Call(_G.GetSpellCooldown, id)
        start, dur = ns.Num(s), ns.Num(d)
    end
    if not (start and dur) or start <= 0 or dur < CD.MIN then return nil end
    local left = fixLeft(start + dur - gameTime(), dur)
    if not left then return nil end
    return left, dur
end
CD._spellLeft = spellLeft

local function itemLeft(id)
    local start, dur
    local C = _G.C_Container
    if type(C) == "table" and type(C.GetItemCooldown) == "function" then
        start, dur = ns.Call(C.GetItemCooldown, id)
    else
        start, dur = ns.Call(_G.GetItemCooldown, id)
    end
    start, dur = ns.Num(start), ns.Num(dur)
    if not (start and dur) or start <= 0 or dur < CD.MIN then return nil end
    local left = fixLeft(start + dur - gameTime(), dur)
    if not left then return nil end
    return left, dur
end

-- the full cooldown a spell has, in seconds (nil if the client doesn't say)
local function baseCooldown(id)
    local ms = ns.Num(ns.Call(_G.GetSpellBaseCooldown, id))
    if ms and ms > 0 then return ms / 1000 end
    return nil
end

local function char(full)
    local c = ns.db.cds[full]
    if type(c) ~= "table" then
        c = { acc = ns.db.account, u = 0, e = {} }
        ns.db.cds[full] = c
    end
    c.e = type(c.e) == "table" and c.e or {}
    return c
end

-- Stores what we learned about one cooldown of our own character.
-- sure = the game told us exactly (open professions window, a cast just now);
-- otherwise the time only moves later, so a cooldown the game forgot about
-- after a login doesn't count as ready. True if something changed.
local changed = false
function CD.Set(full, key, info, sure)
    local c = char(full)
    c.acc = ns.db.account
    local e = c.e[key]
    if not e then
        e = { r = 0 }
        c.e[key] = e
        changed = true
    end
    for _, f in ipairs({ "d", "prof", "n", "rk" }) do
        if info[f] ~= nil and e[f] ~= info[f] then e[f] = info[f]; changed = true end
    end
    local r = info.r and math.floor(info.r + 0.5)
    local t, d = now(), e.d
    -- more left than the cooldown is long: the 49.7-day error, never true
    if r and d and r > t + d + 60 then
        r = r - WRAP
        if r > t + d + 60 then r = nil end
        if r then r = math.floor(r + 0.5) end
    end
    if d and (e.r or 0) > t + d + 60 then
        -- an old wrong time (saved before this was fixed): repair it
        local fixed = math.floor(e.r - WRAP + 0.5)
        e.r = (fixed <= t + d + 60) and fixed or 0
        changed = true
    end
    if r then
        -- a few seconds either way are the same cooldown
        if sure then
            if math.abs((e.r or 0) - r) > 60 then e.r = r; changed = true end
        elseif r > (e.r or 0) + 60 then
            e.r = r; changed = true
        end
    end
    return e
end

-- The professions window lists a recipe (modern client: recipeID = its spell).
function CD.FromRecipe(recipeID, prof, name, item)
    local t = _G.C_TradeSkillUI
    local left = t and ns.Num((ns.Call(t.GetRecipeCooldown, recipeID)))
    local base = baseCooldown(recipeID)
    local key = "s" .. recipeID
    local full = ns.Me()
    local known = ns.db.cds[full] and ns.db.cds[full].e and ns.db.cds[full].e[key]
    if not ((base and base >= CD.MIN) or (left and left >= CD.MIN) or known) then return end
    local e = CD.Set(full, key, { d = base or (known and known.d) or (left and left >= CD.MIN and left or nil),
        prof = prof, n = name, rk = item and ("i" .. item) or nil }, true)
    -- the window knows: ready (0) or the time left
    if left and left > 0 then
        CD.Set(full, key, { r = now() + left }, true)
    elseif (e.r or 0) > now() then
        e.r = now(); changed = true
    end
end

-- Asks the game about every cooldown of the character playing (login, after a cast).
function CD.Refresh()
    local full = ns.Me()
    local c = ns.db.cds[full]
    for key, e in pairs(c and c.e or {}) do
        local id = tonumber(key:match("^s(%d+)$"))
        if id then
            local left, dur = spellLeft(id)
            if left then CD.Set(full, key, { r = now() + left, d = e.d or dur }) end
        end
    end
    for id, def in pairs(CD.ITEMS) do
        local key = "i" .. id
        local have = ns.ItemCount(id) > 0
        if have or (c and c.e[key]) then
            local left, dur = itemLeft(id)
            local info = { prof = def.prof, rk = def.rk, n = ns.ItemInfo(id) }
            if left then info.r, info.d = now() + left, dur end
            if have or left then CD.Set(full, key, info) end
        end
    end
    return CD.Commit()
end

-- Our character cast a spell: if it is one of our cooldowns, it starts now.
function CD.OnCast(spellID)
    local full = ns.Me()
    local c = ns.db.cds[full]
    local e = c and c.e and c.e["s" .. tostring(spellID)]
    if not e then return false end
    local left = spellLeft(spellID) or e.d
    if left then CD.Set(full, "s" .. spellID, { r = now() + left }, true) end
    -- transmutes share one cooldown: the others show it now as well
    return CD.Refresh() or CD.Commit()
end

-- After changes: new time stamp, tell the group. True if there was something.
function CD.Commit()
    if not changed then return false end
    changed = false
    -- always later than the last version, even within the same second
    local u = now()
    for _, c in pairs(ns.db.cds) do
        if type(c) == "table" and c.acc == ns.db.account and (c.u or 0) >= u then u = c.u + 1 end
    end
    for _, c in pairs(ns.db.cds) do
        if type(c) == "table" and c.acc == ns.db.account then c.u = u end
    end
    local me = ns.db.cds[(ns.Me())]
    if me then me.u = u; me.acc = ns.db.account end
    if ns.Sync and ns.Sync.SendCooldowns then ns.Sync.SendCooldowns() end
    return true
end

function CD.Ready(e, t) return (e.r or 0) <= (t or now()) end

-- name of a cooldown in the client's language
function CD.Name(key, e)
    local id = tonumber(key:match("^%a(%d+)$"))
    local name
    if key:sub(1, 1) == "s" then name = ns.SpellInfo(id) else name = ns.ItemInfo(id) end
    return name or (e and e.n) or key
end

-- One character's cooldowns, those that run together (transmutes) as one:
-- { { keys, name, more, r, d, prof, rk = { [shopKey] = true } }, … }, soonest first.
function CD.Groups(full)
    local c = ns.db.cds[full]
    local list = {}
    for key, e in pairs(c and c.e or {}) do list[#list + 1] = { key = key, e = e } end
    table.sort(list, function(a, b) return a.key < b.key end)
    local t = now()
    local groups = {}
    for _, x in ipairs(list) do
        local e = x.e
        local ready = CD.Ready(e, t)
        local g
        for _, other in ipairs(groups) do
            if other.prof == e.prof and other.d == e.d and x.key:sub(1, 1) == "s" and other.kind == "s"
                and ((ready and other.ready) or math.abs((other.r or 0) - (e.r or 0)) <= 120) then
                g = other; break
            end
        end
        if g then
            g.keys[#g.keys + 1] = x.key
            g.more = g.more + 1
            if e.rk then g.rk[e.rk] = true end
            if (e.r or 0) > (g.r or 0) then g.r = e.r end
        else
            g = { keys = { x.key }, name = CD.Name(x.key, e), more = 0, r = e.r or 0, d = e.d, prof = e.prof,
                ready = ready, kind = x.key:sub(1, 1), rk = {} }
            if e.rk then g.rk[e.rk] = true end
            groups[#groups + 1] = g
        end
    end
    -- transmutes: "Transmutieren" instead of the first recipe's name
    for _, g in ipairs(groups) do
        if g.more > 0 then
            local common = g.name:match("^(.-):")
            if common and common ~= "" then g.name, g.common = common, true end
        end
    end
    table.sort(groups, function(a, b)
        if (a.r or 0) ~= (b.r or 0) then return (a.r or 0) < (b.r or 0) end
        return a.name < b.name
    end)
    return groups
end

-- the cooldown a character has on what a shop key makes, nil if none
function CD.ForRecipe(full, shopKey)
    for _, g in ipairs(CD.Groups(full)) do
        if g.rk[shopKey] then return g end
    end
    return nil
end

-- "2T 4h", "3h 20m", "12m"
function CD.Left(seconds)
    local L = ns.L
    seconds = math.max(0, math.floor(seconds or 0))
    local d, h, m = math.floor(seconds / 86400), math.floor((seconds % 86400) / 3600), math.floor((seconds % 3600) / 60)
    if d > 0 then return string.format(L.CD_DH, d, h) end
    if h > 0 then return string.format(L.CD_HM, h, m) end
    return string.format(L.CD_M, math.max(1, m))
end

-- "Mondstoff: bereit" / "Transmutieren (12): 1T 3h"
function CD.Label(g, short)
    local L = ns.L
    local name = g.name .. ((g.more > 0 and not g.common) and (" +" .. g.more) or "")
    local t = now()
    local state
    if (g.r or 0) <= t then
        state = "|cff5fd35f" .. L.CD_READY .. "|r"
    else
        state = "|cff9aa0aa" .. CD.Left(g.r - t) .. "|r"
    end
    if short then return state end
    return name .. ": " .. state
end

-- one line for a character in the crafters list
-- prof: only that profession's cooldowns; false: those of no known profession
function CD.Line(full, prof, known)
    local parts = {}
    for _, g in ipairs(CD.Groups(full)) do
        local keep = prof == nil or g.prof == prof or (prof == false and not (known and known[g.prof or ""]))
        if keep then parts[#parts + 1] = CD.Label(g) end
    end
    return table.concat(parts, ", ")
end

-- ---------------------------------------------------------------------------
-- Telling the crafter: a cooldown of one of our characters is ready again
-- ---------------------------------------------------------------------------
function CD.Check()
    if not ns.db then return 0 end
    local t = now()
    local me = ns.Me()
    local lines = {}
    local chars = {}
    for full, c in pairs(ns.db.cds) do
        if type(c) == "table" and c.acc == ns.db.account then chars[#chars + 1] = full end
    end
    table.sort(chars, function(a, b) return (a == me) ~= (b == me) and a == me or a < b end)
    for _, full in ipairs(chars) do
        local c = ns.db.cds[full]
        do
            for _, g in ipairs(CD.Groups(full)) do
                local fresh = false
                for _, key in ipairs(g.keys) do
                    local e = c.e[key]
                    if (e.r or 0) > 0 and e.r <= t and e.told ~= e.r then
                        e.told = e.r
                        fresh = true
                    end
                end
                if fresh then lines[#lines + 1] = { full = full, g = g } end
            end
        end
    end
    if #lines == 0 then return 0 end
    if ns.Opt("cdNotify") then
        local L = ns.L
        for _, x in ipairs(lines) do
            local name = x.g.name .. ((x.g.more > 0 and not x.g.common) and (" +" .. x.g.more) or "")
            if x.full == me then
                ns.Print(string.format(L.CD_NOTIFY_ME, name))
            else
                ns.Print(string.format(L.CD_NOTIFY_TWINK, name, ns.Bare(x.full)))
            end
        end
        if _G.PlaySound then ns.Call(_G.PlaySound, (_G.SOUNDKIT and _G.SOUNDKIT.READY_CHECK) or 8960) end
        local first = lines[1]
        local frame = _G.RaidNotice_AddMessage and _G.RaidWarningFrame
        if frame and _G.ChatTypeInfo and _G.ChatTypeInfo.RAID_WARNING then
            local name = first.g.name .. (#lines > 1 and (" +" .. (#lines - 1)) or "")
            ns.Call(_G.RaidNotice_AddMessage, frame, "Craftline: " .. string.format(L.CD_NOTIFY_SHORT, name), _G.ChatTypeInfo.RAID_WARNING)
        end
    end
    return #lines
end

-- ---------------------------------------------------------------------------
-- The group: everyone's cooldowns, so buyers see who has one ready.
--   Y^1^acc^u^entries   entries "char~key~r~d~prof~rk;…"
-- ---------------------------------------------------------------------------
function CD.Encode()
    local parts = {}
    local u = 0
    local chars = {}
    for full, c in pairs(ns.db.cds) do
        if type(c) == "table" and c.acc == ns.db.account then chars[#chars + 1] = full end
    end
    table.sort(chars)
    for _, full in ipairs(chars) do
        local c = ns.db.cds[full]
        u = math.max(u, c.u or 0)
        local keys = {}
        for key in pairs(c.e or {}) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local e = c.e[key]
            parts[#parts + 1] = table.concat({ ns.Esc(full), key, tostring(e.r or 0), tostring(e.d or 0),
                tostring(e.prof or ""), tostring(e.rk or "") }, "~")
        end
    end
    if #parts == 0 then return nil end
    return u, table.concat(parts, ";")
end

-- Someone's cooldowns from the group; kept if newer. True if something changed.
function CD.Merge(acc, u, text)
    if not acc or acc == "" or acc == ns.db.account or not u then return false end
    local newest = 0
    for _, c in pairs(ns.db.cds) do
        if type(c) == "table" and c.acc == acc then newest = math.max(newest, c.u or 0) end
    end
    if newest >= u then return false end
    for full, c in pairs(ns.db.cds) do
        if type(c) == "table" and c.acc == acc then ns.db.cds[full] = nil end
    end
    for entry in tostring(text or ""):gmatch("[^;]+") do
        local f = {}
        for part in (entry .. "~"):gmatch("(.-)~") do f[#f + 1] = part end
        local full, key, r, d = ns.Unesc(f[1] or ""), f[2], tonumber(f[3]), tonumber(f[4])
        if full ~= "" and key and key:match("^[si]%d+$") and r then
            local c = ns.db.cds[full] or { acc = acc, u = u, e = {} }
            ns.db.cds[full] = c
            -- someone on an older version may still send the 49.7-day error
            if d and d > 0 and r > now() + d + 60 then
                r = math.floor(r - WRAP + 0.5)
                if r > now() + d + 60 then r = 0 end
            end
            c.e[key] = { r = r, d = d ~= 0 and d or nil, prof = f[5] ~= "" and f[5] or nil, rk = f[6] ~= "" and f[6] or nil }
        end
    end
    return true
end

-- other accounts' cooldowns nobody has heard of in 60 days go;
-- our own impossible times (more left than the cooldown is long) are repaired
function CD.Prune()
    local t = now()
    for full, c in pairs(ns.db.cds) do
        if type(c) == "table" and c.acc == ns.db.account then
            for key, e in pairs(c.e or {}) do
                if e.d and (e.r or 0) > t + e.d + 60 then CD.Set(full, key, {}) end
            end
        end
    end
    CD.Commit()
    for full, c in pairs(ns.db.cds) do
        if type(c) ~= "table" or (c.acc ~= ns.db.account and t - (c.u or 0) > 60 * 86400) then ns.db.cds[full] = nil end
    end
end

-- tests
function CD._Reset() changed = false end
