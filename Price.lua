local _, ns = ...

-- Prices from whatever auction addon is installed. Each source is read
-- through that addon's own public API; none of them is required.
--
--   auction price:  Auctionator, TradeSkillMaster, Auctioneer, AHAtlas, Hammerprice
--   vendor price:   Auctionator, TradeSkillMaster (VendorBuy), and what
--                   Craftline itself saw at a merchant
--
-- "auto" asks the sources in the order above and takes the first price; a
-- chosen source (settings) is asked first, the others still fill the gaps.
-- An item's price is the cheaper of its auction and vendor price (thread,
-- vials, flux …). Everything in copper; nil when no source knows the item.
local P = {}
ns.Price = P

local CALLER = "Craftline"

local function positive(v)
    v = ns.Num(v)
    return v and v > 0 and v or nil
end

local function itemLink(id)
    local _, link = ns.Call(_G.C_Item and _G.C_Item.GetItemInfo or _G.GetItemInfo, id)
    return type(link) == "string" and link or ("item:" .. id)
end

local function auctionator()
    local a = _G.Auctionator
    return type(a) == "table" and type(a.API) == "table" and type(a.API.v1) == "table" and a.API.v1 or nil
end

local function tsm()
    local t = _G.TSM_API
    return type(t) == "table" and type(t.GetCustomPriceValue) == "function" and t or nil
end

local function tsmPrice(source, id)
    local t = tsm()
    return t and positive(ns.Call(t.GetCustomPriceValue, source, "i:" .. id)) or nil
end

-- key, name shown in settings, is it loaded, auction price
P.SOURCES = {
    { key = "auctionator", name = "Auctionator",
      ok = function() return auctionator() ~= nil end,
      get = function(id)
          local a = auctionator()
          return a and positive(ns.Call(a.GetAuctionPriceByItemID, CALLER, id))
      end },
    { key = "tsm", name = "TradeSkillMaster",
      ok = function() return tsm() ~= nil end,
      get = function(id) return tsmPrice("DBMinBuyout", id) or tsmPrice("DBMarket", id) end },
    { key = "auctioneer", name = "Auctioneer",
      ok = function()
          local a = _G.AucAdvanced
          return type(a) == "table" and type(a.API) == "table" and type(a.API.GetMarketValue) == "function"
      end,
      get = function(id)
          local a = _G.AucAdvanced
          return a and a.API and positive(ns.Call(a.API.GetMarketValue, itemLink(id)))
      end },
    { key = "ahatlas", name = "AHAtlas",
      ok = function() return type(_G.AHAtlas_GetPrice or _G.AHSnipe_GetPrice) == "function" end,
      get = function(id) return positive(ns.Call(_G.AHAtlas_GetPrice or _G.AHSnipe_GetPrice, id)) end },
    { key = "hammerprice", name = "Hammerprice",
      ok = function() local h = _G.Hammerprice; return type(h) == "table" and type(h.GetPrice) == "function" end,
      get = function(id)
          local h = _G.Hammerprice
          return h and positive(ns.Call(h.GetPrice, id))
      end },
}

local byKey = {}
for _, s in ipairs(P.SOURCES) do byKey[s.key] = s end

-- loaded sources, in the order they are asked (chosen one first)
function P.Loaded()
    local list, chosen = {}, ns.db and byKey[ns.db.priceSource or ""]
    if chosen and chosen.ok() then list[1] = chosen end
    for _, s in ipairs(P.SOURCES) do
        if s ~= chosen and s.ok() then list[#list + 1] = s end
    end
    return list
end

function P.Available() return #P.Loaded() > 0 end

-- auction price and the name of the source that had it
function P.Auction(id)
    if not id then return nil end
    for _, s in ipairs(P.Loaded()) do
        local v = s.get(id)
        if v then return v, s.name end
    end
    return nil
end

function P.Vendor(id)
    if not id then return nil end
    local a = auctionator()
    local v = a and a.GetVendorPriceByItemID and positive(ns.Call(a.GetVendorPriceByItemID, CALLER, id))
    v = v or tsmPrice("VendorBuy", id)
    v = v or positive(ns.db and ns.db.vendorBuy and ns.db.vendorBuy[id])
    return v
end

function P.Item(id)
    local ah, vendor = P.Auction(id), P.Vendor(id)
    if ah and vendor then return math.min(ah, vendor) end
    return ah or vendor
end

-- Merchant window open: remember the price per item of every mat a known
-- recipe needs (only plain gold prices, no tokens). Works without any addon.
function P.RecordMerchant()
    if not ns.db then return 0 end
    local count = ns.Num(ns.Call(_G.GetMerchantNumItems)) or 0
    if count == 0 then return 0 end
    local wanted = ns.Snapshot.ItemIds()
    local cache = type(ns.db.vendorBuy) == "table" and ns.db.vendorBuy or {}
    ns.db.vendorBuy = cache
    local mf, n = _G.C_MerchantFrame, 0
    for i = 1, count do
        local id = ns.Num(ns.Call(_G.GetMerchantItemID, i))
        if id and wanted[id] then
            local price, stack, extended
            local info = mf and mf.GetItemInfo and ns.Call(mf.GetItemInfo, i)
            if type(info) == "table" then
                price, stack, extended = info.price, info.stackCount, info.hasExtendedCost
            else
                local _, _, p, q, _, _, _, ext = ns.Call(_G.GetMerchantItemInfo, i)
                price, stack, extended = p, q, ext
            end
            price, stack = ns.Num(price), ns.Num(stack) or 1
            if price and price > 0 and not extended and stack > 0 then
                cache[id] = math.max(1, math.floor(price / stack + 0.5))
                n = n + 1
            end
        end
    end
    return n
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
    return def and def.item and (P.Auction(def.item)) or nil
end
