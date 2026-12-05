local _, ns = ...

-- Prices from Auctionator (its public API, v1). An item's price is the
-- cheaper of its last auction price and a vendor's price (for thread, vials,
-- flux …). nil when Auctionator has never seen it.
local P = {}
ns.Price = P

local CALLER = "Craftline"

local function api()
    local a = _G.Auctionator
    return type(a) == "table" and type(a.API) == "table" and type(a.API.v1) == "table" and a.API.v1 or nil
end

function P.Available() return api() ~= nil end

function P.Auction(id)
    local a = api()
    if not (a and id) then return nil end
    local v = ns.Num(ns.Call(a.GetAuctionPriceByItemID, CALLER, id))
    return v and v > 0 and v or nil
end

function P.Vendor(id)
    local a = api()
    if not (a and id and a.GetVendorPriceByItemID) then return nil end
    local v = ns.Num(ns.Call(a.GetVendorPriceByItemID, CALLER, id))
    return v and v > 0 and v or nil
end

function P.Item(id)
    local ah, vendor = P.Auction(id), P.Vendor(id)
    if ah and vendor then return math.min(ah, vendor) end
    return ah or vendor
end

-- Mat cost for qty crafts: cost, complete (false if a mat has no price),
-- rows { { id, count, each, total } }. Crafts that make several items
-- (made > 1) still count per craft: qty is the number of crafts.
function P.Mats(def, qty)
    qty = qty or 1
    local cost, complete, rows = 0, true, {}
    for _, r in ipairs(def and def.reagents or {}) do
        local id, count = r[1], r[2] * qty
        local each = P.Item(id)
        if each then cost = cost + each * count else complete = false end
        rows[#rows + 1] = { id = id, count = count, each = each, total = each and each * count or nil }
    end
    return cost, complete, rows
end

-- what the finished item sells for at the auction house (nil for enchants)
function P.Market(def)
    return def and def.item and P.Auction(def.item) or nil
end
