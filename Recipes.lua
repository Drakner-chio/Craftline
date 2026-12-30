local _, ns = ...

-- Recipe finder: every recipe item QuestieDB knows (patterns, plans, formulas
-- …), whether someone in the group already knows it, who could learn it, and
-- where it comes from – vendor, mob, dungeon boss, chest, quest, world drop.
-- Needs QuestieDB (optional dependency); without it the page says so.
local R = {}
ns.Recipes = R

R.CONTRACT = 4          -- LibQuestieDB contract version
R.WORLD = 12            -- dropped by more NPCs than this: a world drop
local DUNGEON_TYPE = 4  -- Enum.UIMapType.Dungeon

-- item class 9 (recipe): subclass -> profession
local SUBCLASS = { [1] = "leatherworking", [2] = "tailoring", [3] = "engineering", [4] = "blacksmithing",
    [5] = "cooking", [6] = "alchemy", [7] = "firstaid", [8] = "enchanting", [10] = "jewelcrafting" }
R.PROFS = { "alchemy", "blacksmithing", "enchanting", "engineering", "leatherworking", "tailoring",
    "cooking", "firstaid", "jewelcrafting" }
R.KINDS = { "vendor", "drop", "dungeon", "object", "quest", "world" }

local lib, areaToMap, all
local cache = {}     -- sources per item (the data doesn't change in a session)

local function decode(str)
    if type(str) ~= "string" then return nil end
    local chunk = loadstring(str)
    local t = chunk and ns.Call(chunk)
    return type(t) == "table" and t or nil
end

-- QuestieDB ready? (and the table of its zone ids -> map ids)
function R.Ready()
    if lib then return true end
    local L = _G.LibQuestieDB
    if type(L) ~= "table" or type(L.Item) ~= "table" or type(L.Npc) ~= "table" then return false end
    if type(L.RequireContract) == "function" and not ns.Call(L.RequireContract, R.CONTRACT) then return false end
    local support = type(L.Support) == "table" and L.Support
    local zones = support and ns.Call(support.Get, "ZoneDB")
    local private = type(zones) == "table" and zones.private
    areaToMap = private and decode(private.areaIdToUiMapId) or {}
    for area, ui in pairs(private and decode(private.areaIdToUiMapIdOverride) or {}) do areaToMap[area] = ui end
    lib = L
    return true
end

function R._Reset() lib, areaToMap, all, cache = nil, nil, nil, {} end

-- "Rezept: Erheblicher Heiltrank" -> "erheblicher heiltrank"
local function plain(name)
    local s = tostring(name or "")
    s = s:gsub("^[^:]+:%s*", "")
    return s:lower()
end
R.Plain = plain

-- all recipe items: { { id, prof, name, key } }, built once
function R.All()
    if all then return all end
    if not R.Ready() then return {} end
    all = {}
    for _, id in ipairs(ns.Call(lib.Item.GetAllIds) or {}) do
        if ns.Call(lib.Item.class, id) == 9 then
            local prof = SUBCLASS[ns.Call(lib.Item.subClass, id) or -1]
            local name = ns.Call(lib.Item.name, id)
            if prof and type(name) == "string" then
                all[#all + 1] = { id = id, prof = prof, name = name, key = plain(name) }
            end
        end
    end
    table.sort(all, function(a, b) if a.prof ~= b.prof then return a.prof < b.prof end return a.key < b.key end)
    return all
end

---------------------------------------------------------------------------
-- who knows it, who could learn it
---------------------------------------------------------------------------
-- recipes the group knows, by profession and plain name: { [prof] = { [name] = { chars } } }
function R.KnownIndex()
    local idx = {}
    local names = {}
    for key, rec in pairs(ns.db.recipes or {}) do
        if rec.prof then
            local n = plain(rec.name)
            names[key] = n
            idx[rec.prof] = idx[rec.prof] or {}
            idx[rec.prof][n] = idx[rec.prof][n] or {}
            -- the item it makes, too (a pattern is often named after it)
            local made = rec.item and ns.ItemInfo(rec.item)
            if made then
                local m = plain(made)
                idx[rec.prof][m] = idx[rec.prof][m] or idx[rec.prof][n]
            end
        end
    end
    for full, c in pairs(ns.db.chars or {}) do
        for prof, p in pairs(c.profs or {}) do
            for key in pairs(p.recipes or {}) do
                local n = names[key]
                local who = n and idx[prof] and idx[prof][n]
                if who then who[#who + 1] = ns.Bare(full) end
            end
        end
    end
    return idx
end

-- who knows recipe r: list of names (empty: nobody)
function R.KnownBy(r, idx)
    idx = idx or R.KnownIndex()
    return (idx[r.prof] and idx[r.prof][r.key]) or {}
end

-- everyone with that profession: { { char, rank, max, mine } }, highest first
function R.Learners(prof)
    local out = {}
    for full, c in pairs(ns.db.chars or {}) do
        local p = c.profs and c.profs[prof]
        if p then out[#out + 1] = { char = ns.Bare(full), rank = p.rank or 0, max = p.max or 0, mine = c.account == ns.db.account } end
    end
    table.sort(out, function(a, b) if a.rank ~= b.rank then return a.rank > b.rank end return a.char < b.char end)
    return out
end

---------------------------------------------------------------------------
-- where it comes from
---------------------------------------------------------------------------
local function mapInfo(map)
    local info = map and _G.C_Map and ns.Call(_G.C_Map.GetMapInfo, map)
    if type(info) ~= "table" then return nil, false end
    return ns.Str(info.name), ns.Num(info.mapType) == DUNGEON_TYPE
end

local function spot(spawns)
    if type(spawns) ~= "table" then return nil end
    local best
    for area, list in pairs(spawns) do
        local map = areaToMap and areaToMap[area]
        local s = type(list) == "table" and list[1]
        if map and type(s) == "table" and type(s[1]) == "number" and s[1] >= 0 then
            if not best or map < best.map then best = { map = map, x = s[1], y = s[2] } end
        end
    end
    return best
end

local function npc(id)
    local name = ns.Call(lib.Npc.name, id)
    if type(name) ~= "string" then return nil end
    local pt = spot(ns.Call(lib.Npc.spawns, id))
    local zone, dungeon = mapInfo(pt and pt.map)
    return { id = id, name = name, point = pt, zone = zone, dungeon = dungeon,
             faction = tostring(ns.Call(lib.Npc.friendlyToFaction, id) or "") }
end

local function myFaction()
    return ns.Str(ns.Call(_G.UnitFactionGroup, "player")) == "Alliance" and "A" or "H"
end

--[[ { kind = best kind, vendors = { npc… }, drops = { npc… }, world = n,
       objects = { names }, quests = { names } } ]]
function R.Sources(item)
    if cache[item] then return cache[item] end
    local out = { vendors = {}, drops = {}, objects = {}, quests = {} }
    if not R.Ready() then return out end
    cache[item] = out
    local mine = myFaction()
    for _, id in ipairs(ns.Call(lib.Item.vendors, item) or {}) do
        local v = npc(id)
        if v and (v.faction == "" or v.faction:find(mine, 1, true)) then out.vendors[#out.vendors + 1] = v end
    end
    local drops = ns.Call(lib.Item.npcDrops, item) or {}
    if #drops > R.WORLD then out.world = #drops
    else
        for _, id in ipairs(drops) do
            local d = npc(id)
            if d then out.drops[#out.drops + 1] = d end
        end
    end
    local objects = lib.Object or lib.GameObject
    for _, id in ipairs(ns.Call(lib.Item.objectDrops, item) or {}) do
        local n = objects and ns.Call(objects.name, id)
        if type(n) == "string" then out.objects[#out.objects + 1] = n end
    end
    for _, q in ipairs(ns.Call(lib.Item.questRewards, item) or {}) do
        local n = lib.Quest and ns.Call(lib.Quest.name, q)
        out.quests[#out.quests + 1] = type(n) == "string" and n or ("#" .. q)
    end
    local open, boss = false, false
    for _, d in ipairs(out.drops) do if d.dungeon then boss = true else open = true end end
    out.kind = out.vendors[1] and "vendor" or open and "drop" or boss and "dungeon" or out.objects[1] and "object"
        or out.quests[1] and "quest" or out.world and "world" or nil
    return out
end

-- one line: "Händler: X (Zone)"
function R.SourceText(s)
    local L = ns.L
    local function where(e) return e.zone and (e.name .. " (" .. e.zone .. ")") or e.name end
    if s.kind == "vendor" then
        local v = where(s.vendors[1])
        return string.format(L.RCP_SRC_VENDOR, v) .. (#s.vendors > 1 and string.format(L.RCP_MORE, #s.vendors - 1) or "")
    elseif s.kind == "drop" or s.kind == "dungeon" then
        local first
        for _, d in ipairs(s.drops) do
            if (s.kind == "dungeon") == (d.dungeon == true) then first = d; break end
        end
        return string.format(L.RCP_SRC_DROP, where(first or s.drops[1])) .. (#s.drops > 1 and string.format(L.RCP_MORE, #s.drops - 1) or "")
    elseif s.kind == "object" then return string.format(L.RCP_SRC_OBJECT, s.objects[1])
    elseif s.kind == "quest" then return string.format(L.RCP_SRC_QUEST, s.quests[1])
    elseif s.kind == "world" then return string.format(L.RCP_SRC_WORLD, s.world) end
    return L.RCP_SRC_UNKNOWN
end

---------------------------------------------------------------------------
-- the list for the page
---------------------------------------------------------------------------
-- my professions (any character of my account)
function R.MyProfs()
    local out = {}
    for _, c in pairs(ns.db.chars or {}) do
        if c.account == ns.db.account then
            for prof in pairs(c.profs or {}) do out[prof] = true end
        end
    end
    return out
end

--[[ filter = { prof, kind, missing = true (nobody knows it), mine = true (my
  professions), search } -> { { r, known = {names}, src } } ]]
function R.List(filter)
    filter = filter or {}
    local idx = R.KnownIndex()
    local mineProfs = filter.mine and R.MyProfs() or nil
    local q = filter.search and filter.search ~= "" and filter.search:lower() or nil
    local out = {}
    for _, r in ipairs(R.All()) do
        if (not filter.prof or r.prof == filter.prof) and (not mineProfs or mineProfs[r.prof])
            and (not q or r.name:lower():find(q, 1, true)) then
            local known = R.KnownBy(r, idx)
            if not filter.missing or #known == 0 then
                local src = R.Sources(r.id)
                if not filter.kind or src.kind == filter.kind then
                    out[#out + 1] = { r = r, known = known, src = src }
                end
            end
        end
    end
    return out
end

-- map pin at the first place we know
function R.Waypoint(src, label)
    local e = src.vendors[1] or src.drops[1]
    local p = e and e.point
    if not p then return false end
    local tt = _G.TomTom
    if type(tt) == "table" and tt.AddWaypoint then
        ns.Call(tt.AddWaypoint, tt, p.map, p.x / 100, p.y / 100, { title = label or e.name, persistent = false })
        return true
    end
    local point = _G.UiMapPoint and _G.UiMapPoint.CreateFromCoordinates and
        ns.Call(_G.UiMapPoint.CreateFromCoordinates, p.map, p.x / 100, p.y / 100)
    if point and _G.C_Map and _G.C_Map.SetUserWaypoint then
        ns.Call(_G.C_Map.SetUserWaypoint, point)
        if _G.C_SuperTrack and _G.C_SuperTrack.SetSuperTrackedUserWaypoint then
            ns.Call(_G.C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
        return true
    end
    return false
end

-- Sideline builds the farm route (vendors, mobs, bosses) if it's installed
function R.Sideline()
    local a = _G.SidelineAPI
    if type(a) == "table" and type(a.version) == "number" and a.version >= 1 and ns.Call(a.Ready) == true then return a end
    return nil
end

function R.FarmGuide(items, title)
    local a = R.Sideline()
    if not a then ns.Print(ns.L.RCP_NO_SIDELINE); return false end
    return ns.Call(a.FarmGuide, items, title)
end

return R
