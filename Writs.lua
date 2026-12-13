local _, ns = ...

-- Craftsman's Writs ("Handwerksverfügungen"): every writ with what it asks
-- for, where its customer is, and whether it pays to buy the writ and the
-- item (or the mats) at the auction house. Data in WritsData.lua; customers
-- that are not known yet are learned in the game:
--   * quest accepted -> the map marker of the quest (C_QuestLog.GetNextWaypoint)
--   * quest handed in -> where the player stood and whom they talked to
-- Learned places: CraftlineDB.writZones[writ] = { m, x, y, npc, t }
local W = {}
ns.Writs = W

W.QUEST_OFFSET = 169800          -- quest ID = writ item ID - 169800
W.RANKS = { "J", "E", "A" }
W.PROFS = { "alchemy", "blacksmithing", "engineering", "leatherworking", "tailoring" }

local function data(w) return ns.WritData[w] end

function W.QuestOf(w) return w - W.QUEST_OFFSET end
function W.WritOfQuest(q)
    local w = tonumber(q) and q + W.QUEST_OFFSET
    return (w and ns.WritData[w]) and w or nil
end

-- every writ item ID, sorted
function W.Ids()
    local out = {}
    for w in pairs(ns.WritData) do out[#out + 1] = w end
    table.sort(out)
    return out
end

-- what a writ asks for: item ID, count, rank, profession, skill
function W.Info(w)
    local d = data(w)
    if not d then return nil end
    return { writ = w, item = d[1], count = d[2] or 1, rank = d[3], prof = d[4], skill = d[5], quest = W.QuestOf(w) }
end

-- localized zone name of a uiMapID (English fallback)
local function mapName(m, fallback)
    local info = m and _G.C_Map and _G.C_Map.GetMapInfo and ns.Call(_G.C_Map.GetMapInfo, m)
    if type(info) == "table" and info.name and info.name ~= "" then return info.name end
    return fallback
end
W.MapName = mapName

-- where to hand it in: { map, zone, npc, x, y, sure, learned } or nil
function W.Place(w)
    local d = data(w)
    if not d then return nil end
    local l = ns.db and ns.db.writZones and ns.db.writZones[w]
    if l and l.m then
        return { map = l.m, zone = mapName(l.m, d[7] or ("#" .. l.m)), npc = l.npc or d[8], x = l.x, y = l.y,
            sure = true, learned = true }
    end
    if not d[6] and not d[7] then return nil end
    return { map = d[6], zone = mapName(d[6], d[7]), npc = d[8], x = d[9], y = d[10], sure = not d[11] }
end

-- key to group by: the map, or the English name for zones without a map ID
function W.ZoneKey(w)
    local p = W.Place(w)
    if not p then return nil end
    return p.map and ("m" .. p.map) or ("z" .. (p.zone or "?"))
end

-- prices: writ at the auction house, the item (buy it, or craft it from
-- bought mats if someone in the group can), and both together
function W.Cost(w)
    local info = W.Info(w)
    if not info then return nil end
    local writ = ns.Price.Auction(w)
    local buy = ns.Price.Item(info.item)
    local key = ns.Lists.CraftKey(info.item)
    local craft
    if key then
        local def = ns.db.recipes[key]
        local cost, complete = ns.Price.Mats(def, 1)
        if complete and cost > 0 then craft = cost / math.max(1, def.made or 1) end
    end
    local each, how = buy, buy and "ah" or nil
    if craft and (not buy or craft < buy) then each, how = craft, "craft" end
    local item = each and each * info.count or nil
    return {
        writ = writ, buy = buy and buy * info.count or nil, craft = craft and craft * info.count or nil,
        item = item, how = how, key = key,
        total = (writ and item) and (writ + item) or nil,
    }
end

-- handed in today (writs are daily quests)
function W.DoneToday(w)
    local q = _G.C_QuestLog and _G.C_QuestLog.IsQuestFlaggedCompleted
    return q and ns.Call(q, W.QuestOf(w)) == true or false
end

-- writ in the bags / quest accepted / requested items in the bags
function W.Have(w)
    local info = W.Info(w)
    local onQuest = _G.C_QuestLog and _G.C_QuestLog.IsOnQuest and ns.Call(_G.C_QuestLog.IsOnQuest, W.QuestOf(w)) == true
    return ns.ItemCount(w), onQuest or false, info and ns.ItemCount(info.item) or 0
end

-- ---------------------------------------------------------------------------
-- Filtered list. filter: rank, prof, zone (key), craftable (someone in the
-- group can craft the item), mine (writ in bags or quest accepted),
-- hideDone, sort ("zone" | "total")
-- ---------------------------------------------------------------------------
function W.List(filter)
    filter = filter or {}
    local out = {}
    for _, w in ipairs(W.Ids()) do
        local info = W.Info(w)
        local ok = true
        if filter.rank and info.rank ~= filter.rank then ok = false end
        if ok and filter.prof and info.prof ~= filter.prof then ok = false end
        if ok and filter.zone and W.ZoneKey(w) ~= filter.zone then ok = false end
        if ok and filter.craftable and not ns.Lists.CraftKey(info.item) then ok = false end
        if ok and filter.mine then
            local writs, onQuest = W.Have(w)
            if writs == 0 and not onQuest then ok = false end
        end
        if ok and filter.hideDone and W.DoneToday(w) then ok = false end
        if ok then out[#out + 1] = w end
    end
    local zone, cost, names = {}, {}, {}
    for _, w in ipairs(out) do
        local p = W.Place(w)
        zone[w] = p and p.zone or "\255"          -- unknown places last
        local c = W.Cost(w)
        cost[w] = c and c.total or math.huge
        names[w] = (ns.ItemInfo(W.Info(w).item) or ""):lower()
    end
    if filter.sort == "total" then
        table.sort(out, function(a, b)
            if cost[a] ~= cost[b] then return cost[a] < cost[b] end
            return a < b
        end)
    else
        table.sort(out, function(a, b)
            if zone[a] ~= zone[b] then return zone[a] < zone[b] end
            if names[a] ~= names[b] then return names[a] < names[b] end
            return a < b
        end)
    end
    return out
end

-- zones with counts: { { key, zone, count, known } }, most writs first
function W.Zones(filter)
    local f = {}
    for k, v in pairs(filter or {}) do f[k] = v end
    f.zone = nil
    local by, out = {}, {}
    local unknown = 0
    for _, w in ipairs(W.List(f)) do
        local key = W.ZoneKey(w)
        if key then
            local z = by[key]
            if not z then
                z = { key = key, zone = W.Place(w).zone, count = 0 }
                by[key] = z
                out[#out + 1] = z
            end
            z.count = z.count + 1
        else
            unknown = unknown + 1
        end
    end
    table.sort(out, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.zone < b.zone
    end)
    return out, unknown
end

-- ---------------------------------------------------------------------------
-- Learning where customers are
-- ---------------------------------------------------------------------------
local function remember(w, m, x, y, npc)
    if not (w and m) then return false end
    ns.db.writZones = type(ns.db.writZones) == "table" and ns.db.writZones or {}
    local old = ns.db.writZones[w]
    local e = { m = m, x = x and math.floor(x * 1000 + 0.5) / 10 or (old and old.x),
        y = y and math.floor(y * 1000 + 0.5) / 10 or (old and old.y), npc = npc or (old and old.npc), t = ns.Now() }
    ns.db.writZones[w] = e
    return true
end

-- quest accepted: the quest marks the customer on the map
function W.OnAccepted(questID)
    local w = W.WritOfQuest(questID)
    local nw = _G.C_QuestLog and _G.C_QuestLog.GetNextWaypoint
    if not (w and nw) then return false end
    local m, x, y = ns.Call(nw, questID)
    if not m then return false end
    local old = ns.db.writZones and ns.db.writZones[w]
    if old and old.npc then return false end   -- a hand-in already told us more
    return remember(w, m, x, y, nil)
end

-- quest handed in: where we stand and whom we talked to
function W.OnTurnedIn(questID)
    local w = W.WritOfQuest(questID)
    if not w then return false end
    local m = _G.C_Map and _G.C_Map.GetBestMapForUnit and ns.Call(_G.C_Map.GetBestMapForUnit, "player")
    if not m then return false end
    local x, y
    local pos = _G.C_Map.GetPlayerMapPosition and ns.Call(_G.C_Map.GetPlayerMapPosition, m, "player")
    if type(pos) == "table" and pos.GetXY then x, y = pos:GetXY() end
    local npc = _G.UnitName and ns.Call(_G.UnitName, "npc")
    return remember(w, m, x, y, type(npc) == "string" and npc or nil)
end

-- ---------------------------------------------------------------------------
-- Map pin for the customer (TomTom if installed, else the game's own pin)
-- ---------------------------------------------------------------------------
function W.Waypoint(w)
    local p = W.Place(w)
    if not (p and p.map and p.x and p.y) then return false end
    local title = (p.npc or "") .. " (" .. (ns.ItemInfo(w) or ns.L.TAB_WRITS) .. ")"
    local tt = _G.TomTom
    if type(tt) == "table" and tt.AddWaypoint then
        ns.Call(tt.AddWaypoint, tt, p.map, p.x / 100, p.y / 100, { title = title, persistent = false })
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

-- item IDs worth a price in the snapshot: the writs and what they ask for
function W.ItemIds()
    local ids = {}
    for w, d in pairs(ns.WritData) do
        ids[w] = true
        ids[d[1]] = true
    end
    return ids
end
