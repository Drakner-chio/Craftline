local _, ns = ...

-- Price and name snapshot for foreverline.de. A small uploader reads
-- Craftline.lua from SavedVariables; this file keeps, for every mat of every
-- known recipe and every crafted item:
--
--   CraftlineDB.items[itemID] = { n = name, i = iconFileID, ah = copper|nil, v = copper|nil, t = unix time,
--                                 q = quality 0-7, lvl = item level, req = required level,
--                                 cls = item class id, sub = subclass id, slot = "INVTYPE_…" }
--   (prices in whole copper, rounded, at least 1; q … slot optional, missing
--   when the game does not know them yet; slot only for equipment)
--   CraftlineDB.locale = GetLocale()   -- names are in the client's language
--
-- t = when a price was last read (from the auction addon – Auctionator, TSM,
-- Auctioneer … – or a vendor price). If no source has a price right now, the
-- old value stays. Local only: never sent to the group.
-- The short keys (n i ah v t) are what the uploader expects – keep them.
local Snap = {}
ns.Snapshot = Snap

local EVERY = 600   -- at most every 10 minutes when the shop opens
local last = nil

-- every item id worth a snapshot: mats of all recipes a known character can
-- craft, and the items they make
function Snap.ItemIds()
    local ids = {}
    for key in pairs(ns.Data.AllKeys()) do
        local def = ns.db.recipes[key] or {}
        if def.item then ids[def.item] = true end
        for _, r in ipairs(def.reagents or {}) do
            if r[1] then ids[r[1]] = true end
        end
    end
    -- and what is on the collection lists
    for id in pairs(ns.Lists and ns.Lists.ItemIds() or {}) do ids[id] = true end
    -- and the writs with the items they ask for
    for id in pairs(ns.Writs and ns.Writs.ItemIds() or {}) do ids[id] = true end
    return ids
end

-- name, icon, quality, levels, class and slot – whatever the game knows now
local function details(e, id)
    local name, quality, ilvl, req = ns.ItemInfo(id)
    if name then e.n = name end
    if quality and quality >= 0 and quality <= 7 then e.q = quality end
    if ilvl and ilvl > 0 then e.lvl = ilvl end
    if req and req >= 0 then e.req = req end
    local icon, cls, sub, slot = ns.ItemInstant(id)
    if type(icon) == "number" then e.i = icon end
    if cls then e.cls = cls end
    if sub then e.sub = sub end
    if slot and slot:find("^INVTYPE_") and slot ~= "INVTYPE_NON_EQUIP_IGNORE" and slot ~= "INVTYPE_NON_EQUIP" then
        e.slot = slot
    end
end

-- updates one item; returns the entry
function Snap.UpdateItem(id, now)
    local items = ns.db.items
    local e = items[id] or {}
    items[id] = e
    details(e, id)
    -- whole copper (vendor prices can come as a share of a stack, e.g. 4.6)
    local function copper(x) return x and math.max(1, math.floor(x + 0.5)) or nil end
    local ah, v = copper(ns.Price.Auction(id)), copper(ns.Price.Vendor(id))
    if ah then e.ah = ah end
    if v then e.v = v end
    if ah or v then e.t = now end
    return e
end

-- Refreshes all items. Without force only if the last run is 10 minutes ago.
-- Returns true if it ran.
function Snap.Update(force)
    if not ns.db then return false end
    local now = ns.Now()
    if not force and last and now - last < EVERY then return false end
    last = now
    ns.db.locale = ns.Str(ns.Call(_G.GetLocale)) or ns.db.locale
    ns.db.items = type(ns.db.items) == "table" and ns.db.items or {}
    for id in pairs(Snap.ItemIds()) do Snap.UpdateItem(id, now) end
    return true
end

-- name and details the game delivered later (GET_ITEM_INFO_RECEIVED)
function Snap.FillName(id)
    local e = ns.db and ns.db.items and ns.db.items[id]
    if not e or (e.n and e.q) then return end
    details(e, id)
end

function Snap._Reset() last = nil end
