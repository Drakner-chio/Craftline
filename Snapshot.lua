local _, ns = ...

-- Price and name snapshot for foreverline.de. A small uploader reads
-- Craftline.lua from SavedVariables; this file keeps, for every mat of every
-- known recipe and every crafted item:
--
--   CraftlineDB.items[itemID] = { n = name, i = iconFileID, ah = copper|nil, v = copper|nil, t = unix time,
--                                 q = quality 0-7, lvl = item level, req = required level,
--                                 cls = item class id, sub = subclass id, slot = "INVTYPE_…" }
--                                 tt = tooltip lines { { left, "rrggbb", right, "rrggbb" } }
--   (prices in whole copper, rounded, at least 1; q … slot, tt optional, missing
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

-- ---------------------------------------------------------------------------
-- The item's tooltip as the game shows it (for the web shop):
--   tt = { { left, "rrggbb" }, { left, "rrggbb", right, "rrggbb" }, ... }
-- Read once per item and language; nil while the game does not know the item.
-- ---------------------------------------------------------------------------
local MAX_LINES, MAX_TEXT = 40, 160

local function hex(r, g, b)
    if type(r) == "table" then
        if r.GetRGB then r, g, b = r:GetRGB() else r, g, b = r.r, r.g, r.b end
    end
    r, g, b = tonumber(r) or 1, tonumber(g) or 1, tonumber(b) or 1
    local function c(x) return math.max(0, math.min(255, math.floor(x * 255 + 0.5))) end
    return string.format("%02x%02x%02x", c(r), c(g), c(b))
end

local function text(s)
    s = ns.Str(s)
    if not s then return nil end
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" then return nil end
    return s:sub(1, MAX_TEXT)
end

local scanTip
local function scanLines(id)
    -- the modern client hands the lines out directly
    local ti = _G.C_TooltipInfo
    if ti and ti.GetItemByID then
        local data = ns.Call(ti.GetItemByID, id)
        if type(data) == "table" and type(data.lines) == "table" then
            local out = {}
            for _, l in ipairs(data.lines) do
                out[#out + 1] = { text(l.leftText), l.leftColor and hex(l.leftColor) or "ffffff",
                    text(l.rightText), l.rightColor and hex(l.rightColor) or "ffffff" }
            end
            return out
        end
    end
    -- else a hidden tooltip of our own
    if not scanTip then
        if not (_G.CreateFrame and _G.WorldFrame) then return nil end
        local ok, f = pcall(_G.CreateFrame, "GameTooltip", "CraftlineScanTip", nil, "GameTooltipTemplate")
        if not ok or not f then return nil end
        scanTip = f
    end
    scanTip:SetOwner(_G.WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    pcall(scanTip.SetHyperlink, scanTip, "item:" .. id)
    local out = {}
    local n = tonumber(scanTip.NumLines and scanTip:NumLines()) or 0
    for i = 1, n do
        local left, right = _G["CraftlineScanTipTextLeft" .. i], _G["CraftlineScanTipTextRight" .. i]
        local row = { nil, "ffffff", nil, "ffffff" }
        if left and left:IsShown() ~= false then row[1], row[2] = text(left:GetText()), hex(left:GetTextColor()) end
        if right and right:IsShown() ~= false then row[3], row[4] = text(right:GetText()), hex(right:GetTextColor()) end
        out[#out + 1] = row
    end
    scanTip:Hide()
    return out
end

function Snap.Tooltip(id)
    if not ns.ItemInfo(id) then return nil end        -- not cached yet: later
    local lines = scanLines(id)
    if not lines then return nil end
    local tt = {}
    for _, l in ipairs(lines) do
        if #tt >= MAX_LINES then break end
        if l[1] or l[3] then
            local row = { l[1] or "", l[2] or "ffffff" }
            if l[3] then row[3], row[4] = l[3], l[4] or "ffffff" end
            tt[#tt + 1] = row
        end
    end
    -- the first line is the name; a lone "retrieving" line means: not there yet
    if #tt == 0 then return nil end
    return tt
end

-- updates one item; returns the entry
function Snap.UpdateItem(id, now)
    local items = ns.db.items
    local e = items[id] or {}
    items[id] = e
    details(e, id)
    if not e.tt then e.tt = Snap.Tooltip(id) end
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
    -- enchants: where they go, the same for every language ("INVTYPE_WRIST", "WEAPON" …)
    for key, def in pairs(ns.db.recipes or {}) do
        if type(def) == "table" and not def.item then
            local name = def.spell and ns.SpellInfo(def.spell)
            def.slot = ns.Catalog.EnchantSlot(def, name)
        end
    end
    return true
end

-- name and details the game delivered later (GET_ITEM_INFO_RECEIVED)
function Snap.FillName(id)
    local e = ns.db and ns.db.items and ns.db.items[id]
    if not e or (e.n and e.q and e.tt) then return end
    details(e, id)
    if not e.tt then e.tt = Snap.Tooltip(id) end
end

function Snap._Reset() last = nil end
