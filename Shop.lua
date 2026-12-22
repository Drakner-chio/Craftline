local _, ns = ...

-- The shop page, laid out like an online shop: filters on the left
-- (professions, rating, availability), a results line with sorting, product
-- cards with a light picture tile, stars, price and delivery line.
-- A click on a card opens the product window with a buy box.
local Shop = {}
ns.Shop = Shop

local UI = ns.UI
local COLS, ROWS = 4, 2
local CARD_W, CARD_H, GAP = 170, 216, 8
local LEFT = 186

local filter = { category = "all", prof = nil, search = "", prime = false, mine = false, minRating = nil, sort = "popular" }
Shop.filter = filter
local pageNo = 1

function Shop.SetSearch(text) filter.search = text or ""; pageNo = 1; Shop.Render() end
function Shop.SetCategory(cat) filter.category = cat; pageNo = 1; Shop.Render() end
-- all filters off; keepPlace: leave category and search as they are
function Shop.Reset(keepPlace)
    filter.prof, filter.prime, filter.mine, filter.minRating = nil, false, false, nil
    filter.qualities, filter.levelMin, filter.levelMax, filter.myLevel = nil, nil, nil, false
    filter.subclass, filter.maxCost, filter.haveMats = nil, nil, false
    filter.slot, filter.wearable, filter.crafter = nil, false, nil
    pageNo = 1
    local page = Shop.page
    if page then
        page.lvlFrom:SetText(""); page.lvlTo:SetText(""); page.maxCost:SetText("")
    end
    if not keepPlace then
        filter.category = "all"
        if UI.search then UI.search:SetText("") end
    end
    Shop.Render()
end

-- Bestseller rank of each product in its category (1 = most ordered)
local function bestsellerRanks(list)
    local byCat = {}
    for _, p in ipairs(list) do
        if p.popular > 0 then
            byCat[p.category] = byCat[p.category] or {}
            table.insert(byCat[p.category], p)
        end
    end
    local rank = {}
    for _, l in pairs(byCat) do
        table.sort(l, function(a, b) return a.popular > b.popular end)
        for i, p in ipairs(l) do rank[p.key] = i end
    end
    return rank
end

---------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------
local function Card(parent)
    local T, C = ns.Theme, ns.Theme.C
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(CARD_W, CARD_H)
    b.bg = T.Fill(b, "card")
    T.Border(b, "line")
    b.tile = UI.Tile(b, CARD_W - 16, 100, 64)
    b.tile:SetPoint("TOP", 0, -8)
    b.tile:EnableMouse(false)
    b.name = T.Text(b, "", 12)
    b.name:SetPoint("TOPLEFT", 9, -114)
    b.name:SetWidth(CARD_W - 18)
    b.name:SetHeight(30)
    b.name:SetJustifyV("TOP")
    if b.name.SetWordWrap then b.name:SetWordWrap(true) end
    b.stars = T.Text(b, "", 11)
    b.stars:SetPoint("TOPLEFT", 9, -146)
    b.price = T.Text(b, "", 15, UI.S.gold)
    b.price:SetPoint("TOPLEFT", 9, -162)
    b.delivery = T.Text(b, "", 10, C.muted)
    b.delivery:SetPoint("TOPLEFT", 9, -182)
    b.delivery:SetWidth(CARD_W - 18)
    if b.delivery.SetWordWrap then b.delivery:SetWordWrap(false) end
    b.by = T.Text(b, "", 10, C.muted)
    b.by:SetPoint("TOPLEFT", 9, -197)
    b.by:SetWidth(CARD_W - 18)
    if b.by.SetWordWrap then b.by:SetWordWrap(false) end
    b:SetScript("OnEnter", function(self)
        self:SetEdgeColor(UI.S.gold)
        if self.product then
            local p = self.product
            local lines = { " " }
            for _, cr in ipairs(p.crafters) do
                lines[#lines + 1] = ns.L.CRAFTED_BY .. " " .. UI.CrafterName(cr.account, cr.char)
                    .. (cr.online and cr.account ~= ns.db.account and ("  " .. UI.Express()) or "")
            end
            UI.RecipeTip(self, p.def, lines)
        end
    end)
    b:SetScript("OnLeave", function(self) self:SetEdgeColor(C.line); T.HideTip() end)
    b:SetScript("OnClick", function(self) if self.product then Shop.Open(self.product.key) end end)
    return b
end

local function fillCard(card, p, rank)
    local L = ns.L
    card.product = p
    card.tile:SetIcon(p.icon)
    card.tile:SetQuality(p.quality)
    card.tile.ribbon:SetShown(rank == 1)
    card.name:SetText("|c" .. ns.Catalog.QualityHex(p.quality) .. p.name .. "|r")
    local avg, n = UI.BestRating(p.crafters)
    card.stars:SetText(avg and UI.Stars(avg, n, true) or ("|cff6b7280" .. L.NO_RATING .. "|r"))
    local cost, complete = ns.Price.Mats(p.def, 1)
    if cost > 0 then
        card.price:SetText(ns.FormatMoney(cost) .. (complete and "" or "+") .. "  |cff9aa0aa" .. L.MATS .. "|r")
    else
        card.price:SetText("|cff6b7280" .. L.NO_PRICE .. "|r")
    end
    card.delivery:SetText(UI.Delivery(p.crafters))
    local first
    for _, cr in ipairs(p.crafters) do if cr.online then first = cr; break end end
    first = first or p.crafters[1]
    local by = first and (L.CRAFTED_BY .. " " .. UI.CrafterName(first.account, first.char)) or ""
    if #p.crafters > 1 then by = by .. string.format(" +%d", #p.crafters - 1) end
    card.by:SetText(by)
    card:Show()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
local function sideButton(parent, onClick)
    local T = ns.Theme
    local b = T.FlatButton(parent, "", 160, 20)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetJustifyH("LEFT")
    b:SetScript("OnClick", onClick)
    return b
end

local SORTS = { "popular", "rating", "price", "name" }

local function build(page)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    -- sidebar: scrolls with the mouse wheel, everything is placed in render()
    local side = CreateFrame("Frame", nil, page)
    side:SetPoint("TOPLEFT", 0, -4)
    side:SetPoint("BOTTOMLEFT", 0, 4)
    side:SetWidth(180)
    if side.SetClipsChildren then side:SetClipsChildren(true) end
    local sc = CreateFrame("Frame", nil, side)
    sc:SetSize(180, 1200)
    sc:SetPoint("TOPLEFT", 0, 0)
    page.side, page.sc, page.sideOffset = side, sc, 0
    side:EnableMouseWheel(true)
    side:SetScript("OnMouseWheel", function(_, delta)
        local max = math.max(0, (page.sideHeight or 0) - ((side.GetHeight and side:GetHeight()) or 500) + 10)
        page.sideOffset = math.min(max, math.max(0, page.sideOffset - delta * 40))
        sc:ClearAllPoints()
        sc:SetPoint("TOPLEFT", 0, page.sideOffset)
    end)
    local function set(key, value) filter[key] = value; pageNo = 1; Shop.Render() end

    page.caps = {}
    for _, k in ipairs({ "PROFESSIONS", "CRAFTER", "RARITY", "LEVEL", "ITEM_TYPE", "SLOT", "CUSTOMER_RATING", "MAX_COST", "AVAILABILITY" }) do
        page.caps[k] = T.Caption(sc, L[k])
    end
    page.allProfs = sideButton(sc, function() set("prof", nil) end)
    page.profs = {}
    for _, prof in ipairs(ns.Data.PROFS) do
        page.profs[prof] = sideButton(sc, function() set("prof", filter.prof ~= prof and prof or nil) end)
    end
    page.crafterBtns = {}
    for i = 1, 10 do
        page.crafterBtns[i] = sideButton(sc, function(self) set("crafter", filter.crafter ~= self.acc and self.acc or nil) end)
    end
    page.slots = {}
    for i = 1, 20 do
        page.slots[i] = sideButton(sc, function(self) set("slot", filter.slot ~= self.slot and self.slot or nil) end)
    end
    page.wearable = sideButton(sc, function() set("wearable", not filter.wearable) end)
    page.wearable.tip = L.WEARABLE_TIP
    page.quality = {}
    for q = 0, 5 do
        page.quality[q] = sideButton(sc, function()
            filter.qualities = filter.qualities or {}
            filter.qualities[q] = not filter.qualities[q] or nil
            pageNo = 1
            Shop.Render()
        end)
    end
    page.lvlFrom = UI.Input(sc, 74, L.FROM)
    page.lvlTo = UI.Input(sc, 74, L.TO)
    local function levelChanged()
        filter.levelMin = tonumber(page.lvlFrom:GetText() or "")
        filter.levelMax = tonumber(page.lvlTo:GetText() or "")
        filter.myLevel = false
        pageNo = 1
        Shop.Render()
    end
    page.lvlFrom:HookScript("OnTextChanged", function(_, user) if user ~= false then levelChanged() end end)
    page.lvlTo:HookScript("OnTextChanged", function(_, user) if user ~= false then levelChanged() end end)
    page.myLevel = sideButton(sc, function()
        local on = not filter.myLevel
        local lvl = ns.Num(ns.Call(_G.UnitLevel, "player"))
        page.lvlFrom:SetText("")
        page.lvlTo:SetText(on and lvl and tostring(lvl) or "")
        filter.levelMin, filter.levelMax, filter.myLevel = nil, on and lvl or nil, on
        pageNo = 1
        Shop.Render()
    end)
    page.types = {}
    for i = 1, 14 do
        page.types[i] = sideButton(sc, function(self) set("subclass", filter.subclass ~= self.sub and self.sub or nil) end)
    end
    page.rating = sideButton(sc, function() set("minRating", not filter.minRating and 4 or nil) end)
    page.maxCost = UI.Input(sc, 160, L.MAX_COST_HINT)
    page.maxCost:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        filter.maxCost = text ~= "" and ns.ParseMoney(text) or nil
        pageNo = 1
        Shop.Render()
    end)
    page.prime = sideButton(sc, function() set("prime", not filter.prime) end)
    page.prime.tip = L.PRIME_TIP
    page.mine = sideButton(sc, function() set("mine", not filter.mine) end)
    page.mine.tip = L.MINE_TIP
    page.haveMats = sideButton(sc, function() set("haveMats", not filter.haveMats) end)
    page.haveMats.tip = L.HAVE_MATS_TIP
    page.reset = T.FlatButton(sc, L.RESET_FILTERS, 160, 22)
    page.reset:SetScript("OnClick", function() Shop.Reset(true) end)

    page.results = T.Text(page, "", 12)
    page.results:SetPoint("TOPLEFT", LEFT + 2, -12)
    page.results:SetWidth(470)
    page.sort = T.FlatButton(page, "", 210, 22)
    page.sort:SetPoint("TOPRIGHT", -10, -8)
    page.sort:SetScript("OnClick", function()
        local i = 1
        for k, s in ipairs(SORTS) do if s == filter.sort then i = k end end
        filter.sort = SORTS[i % #SORTS + 1]
        pageNo = 1
        Shop.Render()
    end)

    page.cards = {}
    for r = 1, ROWS do
        for c = 1, COLS do
            local card = Card(page)
            card:SetPoint("TOPLEFT", LEFT + (c - 1) * (CARD_W + GAP), -36 - (r - 1) * (CARD_H + GAP))
            page.cards[#page.cards + 1] = card
        end
    end
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
        pageNo = pageNo - delta
        Shop.Render()
    end)

    page.empty = T.Text(page, "", 13, C.muted)
    page.empty:SetPoint("TOPLEFT", LEFT + 4, -60)
    page.empty:SetWidth(680)
    page.empty:SetWordWrap(true)

    page.next = T.FlatButton(page, L.NEXT .. " ›", 90, 22)
    page.next:SetPoint("BOTTOMRIGHT", -10, 8)
    page.next:SetScript("OnClick", function() pageNo = pageNo + 1; Shop.Render() end)
    page.pageText = T.Text(page, "", 11, C.muted)
    page.pageText:SetPoint("RIGHT", page.next, "LEFT", -10, 0)
    page.pageText:SetJustifyH("RIGHT")
    page.prev = T.FlatButton(page, "‹ " .. L.PREV, 90, 22)
    page.prev:SetPoint("RIGHT", page.pageText, "LEFT", -10, 0)
    page.prev:SetScript("OnClick", function() pageNo = pageNo - 1; Shop.Render() end)
    Shop.page = page
end

-- tick box from game textures (WoW's font has no box characters)
local function check(on)
    return on and "|TInterface\\RAIDFRAME\\ReadyCheck-Ready:14:14:0:0|t " or "|TInterface\\Buttons\\UI-CheckBox-Up:16:16:0:0|t "
end

local function render(page)
    local L = ns.L
    local _, profCounts = ns.Catalog.Counts()
    local sc = page.sc
    local y = -6
    local function put(w, height, x)
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", sc, "TOPLEFT", x or 12, y)
        w:Show()
        y = y - height
    end
    local function cap(key) put(page.caps[key], 18, 14) end

    cap("PROFESSIONS")
    page.allProfs:SetText(L.ALL_PROFS)
    page.allProfs:SetPrimary(filter.prof == nil)
    put(page.allProfs, 22)
    for _, prof in ipairs(ns.Data.PROFS) do
        local b = page.profs[prof]
        local n = profCounts[prof] or 0
        if n > 0 then
            b:SetText(ns.Data.ProfName(prof) .. "  |cff9aa0aa" .. n .. "|r")
            b:SetPrimary(filter.prof == prof)
            put(b, 22)
        else
            b:Hide()
        end
    end

    -- the view without one filter: what the lists of choices are built from
    local function without(key)
        local v = {}
        for k, val in pairs(filter) do v[k] = val end
        v[key] = nil
        return ns.Catalog.List(v)
    end

    -- crafters (players), most recipes first
    local crafters = ns.Catalog.CrafterCounts(without("crafter"))
    if #crafters > 1 or filter.crafter then
        y = y - 8
        cap("CRAFTER")
    else
        page.caps.CRAFTER:Hide()
    end
    for i, b in ipairs(page.crafterBtns) do
        local cr = (#crafters > 1 or filter.crafter) and crafters[i]
        if cr then
            b.acc = cr.account
            local name = cr.account == ns.db.account and (ns.Data.AccountName(cr.account) .. " |cff9aa0aa(" .. L.YOU .. ")|r")
                or ns.Data.AccountName(cr.account)
            if cr.account ~= ns.db.account and ns.Sync.IsOnline(cr.account) then name = name .. " |cff4fc3f7•|r" end
            b:SetText(name .. "  |cff9aa0aa" .. cr.n .. "|r")
            b:SetPrimary(filter.crafter == cr.account)
            put(b, 22)
        else
            b:Hide()
        end
    end

    -- rarity: the qualities that exist among all products
    y = y - 8
    cap("RARITY")
    local present = {}
    for _, p in ipairs(ns.Catalog.List({})) do present[p.quality] = true end
    for q = 0, 5 do
        local b = page.quality[q]
        if present[q] then
            local qname = ns.Str(_G["ITEM_QUALITY" .. q .. "_DESC"]) or L["QUALITY_" .. q]
            b:SetText(check(filter.qualities and filter.qualities[q]) .. "|c" .. ns.Catalog.QualityHex(q) .. qname .. "|r")
            put(b, 22)
        else
            b:Hide()
        end
    end

    y = y - 8
    cap("LEVEL")
    put(page.lvlFrom, 0)
    page.lvlTo:ClearAllPoints()
    page.lvlTo:SetPoint("TOPLEFT", sc, "TOPLEFT", 98, y)
    page.lvlTo:Show()
    y = y - 28
    page.myLevel:SetText(check(filter.myLevel) .. L.UP_TO_MY_LEVEL)
    put(page.myLevel, 22)

    -- item types, when the products in view have more than one
    local types = ns.Catalog.Subclasses(without("subclass"))
    if filter.subclass then
        local found = false
        for _, t in ipairs(types) do if t.sub == filter.subclass then found = true end end
        if not found then filter.subclass = nil end
    end
    if #types > 1 then
        y = y - 8
        cap("ITEM_TYPE")
    else
        page.caps.ITEM_TYPE:Hide()
    end
    for i, b in ipairs(page.types) do
        local t = #types > 1 and types[i]
        if t then
            b.sub = t.sub
            b:SetText(t.name .. "  |cff9aa0aa" .. t.n .. "|r")
            b:SetPrimary(filter.subclass == t.sub)
            put(b, 22)
        else
            b:Hide()
        end
    end

    -- equip slots in the view
    local slots = ns.Catalog.Slots(without("slot"))
    if filter.slot then
        local found = false
        for _, sl in ipairs(slots) do if sl.slot == filter.slot then found = true end end
        if not found then filter.slot = nil end
    end
    if #slots > 1 then
        y = y - 8
        cap("SLOT")
    else
        page.caps.SLOT:Hide()
    end
    for i, b in ipairs(page.slots) do
        local sl = #slots > 1 and slots[i]
        if sl then
            b.slot = sl.slot
            b:SetText(sl.name .. "  |cff9aa0aa" .. sl.n .. "|r")
            b:SetPrimary(filter.slot == sl.slot)
            put(b, 22)
        else
            b:Hide()
        end
    end

    y = y - 8
    cap("CUSTOMER_RATING")
    page.rating:SetText(check(filter.minRating) .. UI.StarRow(4) .. " " .. L.AND_UP)
    put(page.rating, 22)

    y = y - 8
    cap("MAX_COST")
    put(page.maxCost, 30)

    y = y - 4
    cap("AVAILABILITY")
    page.prime:SetText(check(filter.prime) .. L.PRIME_ONLY)
    put(page.prime, 22)
    page.mine:SetText(check(filter.mine) .. L.MINE_ONLY)
    put(page.mine, 22)
    page.haveMats:SetText(check(filter.haveMats) .. L.HAVE_MATS)
    put(page.haveMats, 22)
    page.wearable:SetText(check(filter.wearable) .. L.WEARABLE)
    put(page.wearable, 22)

    y = y - 10
    put(page.reset, 28)
    page.sideHeight = -y

    page.sort:SetText(L.SORT .. ": " .. L["SORT_" .. filter.sort])

    local list = ns.Catalog.List(filter)
    if filter.minRating then
        local keep = {}
        for _, p in ipairs(list) do
            local avg = UI.BestRating(p.crafters)
            if avg and avg >= filter.minRating then keep[#keep + 1] = p end
        end
        list = keep
    end
    if filter.sort == "rating" then
        for _, p in ipairs(list) do p.rating = UI.BestRating(p.crafters) or 0 end
        table.sort(list, function(a, b)
            if a.rating ~= b.rating then return a.rating > b.rating end
            return a.name < b.name
        end)
    end
    local ranks = bestsellerRanks(list)
    local per = COLS * ROWS
    local pagesTotal = math.max(1, math.ceil(#list / per))
    pageNo = math.max(1, math.min(pagesTotal, pageNo))
    for k, card in ipairs(page.cards) do
        local p = list[(pageNo - 1) * per + k]
        if p then fillCard(card, p, ranks[p.key]) else card.product = nil; card:Hide() end
    end
    local total = 0
    for _ in pairs(ns.Data.AllKeys()) do total = total + 1 end
    if total == 0 then
        page.empty:SetText(L.SHOP_EMPTY)
    elseif #list == 0 then
        page.empty:SetText(L.SHOP_NOTHING)
    else
        page.empty:SetText("")
    end
    local from = #list == 0 and 0 or (pageNo - 1) * per + 1
    local to = math.min(#list, pageNo * per)
    local text = string.format(L.RESULTS, from, to, #list)
    if filter.search ~= "" then text = text .. " " .. string.format(L.RESULTS_FOR, filter.search) end
    if filter.category ~= "all" then text = text .. "  |cff9aa0aa·  " .. L["CAT_" .. filter.category] .. "|r" end
    page.results:SetText(text)
    page.pageText:SetText(string.format("%d / %d", pageNo, pagesTotal))
    page.prev:SetUsable(pageNo > 1)
    page.next:SetUsable(pageNo < pagesTotal)
end

UI.pages.shop = { label = "TAB_SHOP", build = build, render = render }

---------------------------------------------------------------------------
-- Product window
---------------------------------------------------------------------------
local prod
local state = { key = nil, seller = "", crafter = "", mode = "own", qty = 1 }

-- a fixed fun line per recipe and day
local function deliveryLine(key)
    local lines = ns.L.DELIVERY
    local h = 0
    local s = tostring(key) .. date("%Y-%m-%d")
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 100003 end
    return lines[h % #lines + 1]
end

-- recipes the buyers of this one ordered too, most often first
function Shop.AlsoBought(key, max)
    local buyers = {}
    for _, o in pairs(ns.db.orders) do
        if o.key == key then buyers[o.buyer] = true end
    end
    local count = {}
    for _, o in pairs(ns.db.orders) do
        if buyers[o.buyer] and o.key ~= key and ns.Data.Def(o.key) then
            count[o.key] = (count[o.key] or 0) + 1
        end
    end
    local out = {}
    for k, n in pairs(count) do out[#out + 1] = { key = k, n = n } end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.key < b.key end)
    local keys = {}
    for i = 1, math.min(max or 6, #out) do keys[i] = out[i].key end
    return keys
end

local MID, BOX = 248, 530

local function buildProduct()
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    T.Apply()
    prod = T.Window(760, 560, "productPos", "DIALOG", "CraftlineProductWindow")

    UI.EscClose(prod)

    -- picture
    prod.tile = UI.Tile(prod, 220, 220, 96)
    prod.tile:SetPoint("TOPLEFT", 14, -42)
    prod.tile:EnableMouse(true)
    prod.tile:SetScript("OnEnter", function(self) UI.RecipeTip(self, ns.Data.Def(state.key)) end)
    prod.tile:SetScript("OnLeave", function() T.HideTip() end)
    prod.cat = T.Text(prod, "", 11, C.muted)
    prod.cat:SetPoint("TOPLEFT", 16, -270)
    prod.cat:SetWidth(218)
    prod.fun = T.Text(prod, "", 11, C.muted)
    prod.fun:SetPoint("TOPLEFT", 16, -290)
    prod.fun:SetWidth(218)
    prod.fun:SetWordWrap(true)

    -- middle: title, crafter, stars, price, crafters, mats
    prod.name = T.Text(prod, "", 17)
    prod.name:SetPoint("TOPLEFT", MID, -40)
    prod.name:SetWidth(266)
    prod.name:SetWordWrap(true)
    prod.by = T.Text(prod, "", 12, UI.S.blue)
    prod.by:SetPoint("TOPLEFT", MID, -84)
    prod.by:SetWidth(266)
    prod.stars = T.Text(prod, "", 12)
    prod.stars:SetPoint("TOPLEFT", MID, -102)
    prod.badge = T.Text(prod, "", 11, UI.S.ribbon)
    prod.badge:SetPoint("TOPLEFT", MID, -120)
    local div = prod:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", MID, -138)
    div:SetSize(266, 1)
    div:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
    prod.price = T.Text(prod, "", 18, UI.S.gold)
    prod.price:SetPoint("TOPLEFT", MID, -148)
    prod.market = T.Text(prod, "", 11, C.muted)
    prod.market:SetPoint("TOPLEFT", MID, -172)
    prod.market:SetWidth(266)

    local cap = T.Caption(prod, L.CRAFTER)
    cap:SetPoint("TOPLEFT", MID, -200)
    prod.crafterButtons = {}
    for i = 1, 5 do
        local b = T.FlatButton(prod, "", 266, 20)
        b:SetPoint("TOPLEFT", MID, -216 - (i - 1) * 22)
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", 8, 0)
        b.label:SetJustifyH("LEFT")
        b:SetScript("OnClick", function(self)
            state.seller, state.crafter = self.seller, self.crafter
            Shop.RenderProduct()
        end)
        prod.crafterButtons[i] = b
    end
    prod.matsCap = T.Caption(prod, L.MATS)
    prod.matsCap:SetPoint("TOPLEFT", MID, -334)
    local cols = { { 26, 156, "LEFT" }, { 184, 82, "RIGHT" } }
    prod.mats = UI.List(prod, cols, 5, true)
    prod.mats:SetPoint("TOPLEFT", MID - 4, -350)
    prod.mats:SetWidth(270)
    prod.mats:SetHeight(5 * UI.ROW_H)

    -- buy box
    local box = CreateFrame("Frame", nil, prod)
    box:SetPoint("TOPLEFT", BOX, -40)
    box:SetSize(216, 440)
    T.Fill(box, "card")
    T.Border(box, "line")
    prod.box = box
    prod.total = T.Text(box, "", 20, UI.S.gold)
    prod.total:SetPoint("TOPLEFT", 12, -12)
    prod.totalNote = T.Text(box, "", 10, C.muted)
    prod.totalNote:SetPoint("TOPLEFT", 12, -38)
    prod.totalNote:SetWidth(192)
    prod.totalNote:SetWordWrap(true)
    prod.delivery = T.Text(box, "", 11)
    prod.delivery:SetPoint("TOPLEFT", 12, -66)
    prod.delivery:SetWidth(192)
    prod.delivery:SetWordWrap(true)
    prod.stock = T.Text(box, "", 13, UI.S.green)
    prod.stock:SetPoint("TOPLEFT", 12, -100)

    local qcap = T.Caption(box, L.QTY)
    qcap:SetPoint("TOPLEFT", 12, -128)
    prod.minus = T.FlatButton(box, "-", 24, 22)
    prod.minus:SetPoint("TOPLEFT", 70, -122)
    prod.minus:SetScript("OnClick", function() state.qty = math.max(1, state.qty - 1); Shop.RenderProduct() end)
    prod.qty = T.Text(box, "1", 14)
    prod.qty:SetPoint("LEFT", prod.minus, "RIGHT", 0, 0)
    prod.qty:SetWidth(34)
    prod.qty:SetJustifyH("CENTER")
    prod.plus = T.FlatButton(box, "+", 24, 22)
    prod.plus:SetPoint("LEFT", prod.qty, "RIGHT", 0, 0)
    prod.plus:SetScript("OnClick", function() state.qty = math.min(200, state.qty + 1); Shop.RenderProduct() end)

    prod.own = T.FlatButton(box, L.MODE_OWN, 192, 22)
    prod.own:SetPoint("TOPLEFT", 12, -154)
    prod.own.tip = L.MODE_OWN_TIP
    prod.own:SetScript("OnClick", function() state.mode = "own"; Shop.RenderProduct() end)
    prod.buy = T.FlatButton(box, L.MODE_BUY, 192, 22)
    prod.buy:SetPoint("TOPLEFT", 12, -178)
    prod.buy.tip = L.MODE_BUY_TIP
    prod.buy:SetScript("OnClick", function() state.mode = "buy"; Shop.RenderProduct() end)

    local tcap = T.Caption(box, L.TIP)
    tcap:SetPoint("TOPLEFT", 12, -214)
    prod.tip = UI.Input(box, 110, L.TIP_HINT)
    prod.tip:SetPoint("TOPLEFT", 94, -208)
    prod.tip:HookScript("OnTextChanged", function() Shop.RenderProduct(true) end)
    prod.note = UI.Input(box, 192, L.NOTE_HINT)
    prod.note:SetPoint("TOPLEFT", 12, -238)

    prod.addCart = UI.ShopButton(box, L.ADD_TO_CART, 192, 28, UI.S.gold, UI.S.goldHi)
    prod.addCart:SetPoint("TOPLEFT", 12, -276)
    prod.addCart:SetScript("OnClick", function() Shop.AddToCart() end)
    prod.order = UI.ShopButton(box, L.ORDER_NOW, 192, 28, UI.S.blue, UI.S.blueHi)
    prod.order:SetPoint("TOPLEFT", 12, -310)
    prod.order:SetScript("OnClick", function() Shop.PlaceOrder() end)
    prod.payNote = T.Text(box, L.PAY_NOTE, 10, C.muted)
    prod.payNote:SetPoint("TOPLEFT", 12, -348)
    prod.payNote:SetWidth(192)
    prod.payNote:SetWordWrap(true)
    prod.toList = T.FlatButton(box, L.LIST_TO_LIST, 192, 22)
    prod.toList:SetPoint("TOPLEFT", 12, -380)
    prod.toList:SetScript("OnClick", function(self)
        local def = ns.Data.Def(state.key)
        if not (def and def.item) then return end
        ns.ListsUI.PickList(self, function(listId)
            if ns.ListsUI.AddItem(def.item, state.qty, listId) then
                local l = ns.Lists.Get(listId)
                prod.cartMsg:SetText(string.format(L.LIST_ADDED_SHORT, l and l.name or ""))
            end
        end)
    end)
    prod.cartMsg = T.Text(box, "", 11, UI.S.green)
    prod.cartMsg:SetPoint("TOPLEFT", 12, -410)
    prod.cartMsg:SetWidth(192)

    -- customers also ordered
    prod.alsoCap = T.Caption(prod, L.ALSO_BOUGHT)
    prod.alsoCap:SetPoint("BOTTOMLEFT", 16, 62)
    prod.also = {}
    for i = 1, 8 do
        local b = CreateFrame("Button", nil, prod)
        b:SetSize(40, 40)
        b:SetPoint("BOTTOMLEFT", 16 + (i - 1) * 46, 14)
        b.tile = UI.Tile(b, 40, 40, 34)
        b.tile:SetAllPoints()
        b.tile:EnableMouse(false)
        b:SetScript("OnEnter", function(self) UI.RecipeTip(self, ns.Data.Def(self.key)) end)
        b:SetScript("OnLeave", function() T.HideTip() end)
        b:SetScript("OnClick", function(self) Shop.Open(self.key) end)
        prod.also[i] = b
    end
end

-- tip in copper from the box (nil = unreadable)
local function tipValue()
    return ns.ParseMoney(prod and prod.tip:GetText() or "")
end

function Shop.Open(key, qty)
    if not prod then buildProduct() end
    if state.key ~= key then
        state.key, state.seller, state.crafter, state.mode, state.qty = key, "", "", "own", 1
        -- default: a crafter who is online, else anyone
        for _, cr in ipairs(ns.Data.Crafters(key)) do
            if cr.account ~= ns.db.account and ns.Sync.IsOnline(cr.account) then
                state.seller, state.crafter = cr.account, cr.char
                break
            end
        end
        prod.tip:SetText("")
        prod.note:SetText("")
        prod.cartMsg:SetText("")
    end
    if qty then state.qty = math.max(1, math.min(200, math.floor(qty))) end
    prod:RestorePosition("CENTER", 60, 0)
    prod:Show()
    Shop.RenderProduct()
end

function Shop.RenderProduct(light)
    if not (prod and prod:IsShown() and state.key) then return end
    local L, C = ns.L, ns.Theme.C
    local def = ns.Data.Def(state.key)
    if not def then prod:Hide(); return end
    local crafters = ns.Data.Crafters(state.key)
    prod.toList:SetUsable(def.item ~= nil)
    if not light then
        local name, icon, quality = ns.Catalog.Info(state.key, def)
        local category = ns.Catalog.Category(state.key, def)
        prod.tile:SetIcon(icon)
        prod.tile:SetQuality(quality)
        prod.name:SetText("|c" .. ns.Catalog.QualityHex(quality) .. name .. "|r")
        prod.cat:SetText(L["CAT_" .. category] .. "  ›  " .. ns.Data.ProfName(def.prof)
            .. ((def.made or 1) > 1 and ("  ·  " .. string.format(L.MAKES, def.made)) or ""))
        prod.fun:SetText(deliveryLine(state.key))
        local names = {}
        for _, cr in ipairs(crafters) do names[#names + 1] = ns.Data.AccountName(cr.account) end
        prod.by:SetText(L.CRAFTED_BY .. " " .. table.concat(names, ", "))
        local avg, n = UI.BestRating(crafters)
        prod.stars:SetText(UI.Stars(avg, n))
        -- bestseller rank in its category
        local rank
        local pop = ns.Catalog.Popularity()
        if (pop[state.key] or 0) > 0 then
            rank = 1
            for k, cnt in pairs(pop) do
                if k ~= state.key and cnt > pop[state.key] and ns.Catalog.Category(k) == category then rank = rank + 1 end
            end
        end
        prod.tile.ribbon:SetShown(rank == 1)
        prod.badge:SetText(rank and string.format(L.BESTSELLER_RANK, rank, L["CAT_" .. category]) or "")

        local info = {}
        local market = ns.Price.Market(def)
        if market then info[#info + 1] = L.MARKET .. " " .. ns.FormatMoney(market) end
        local own = ns.Data.CanCraft(ns.db.account, state.key)
        if own then
            info[#info + 1] = UI.Colored(string.format(L.YOU_CAN, ns.Bare(own)), UI.S.green)
            local cd = ns.Cooldowns.ForRecipe(own, state.key)
            if cd then info[#info + 1] = L.CD_YOURS .. " " .. ns.Cooldowns.Label(cd, true) end
        end
        prod.market:SetText(table.concat(info, "\n"))

        -- crafters: anyone first, then everyone who can
        local options = { { seller = "", crafter = "" } }
        for _, cr in ipairs(crafters) do
            if cr.account ~= ns.db.account then
                options[#options + 1] = { seller = cr.account, crafter = cr.char, online = ns.Sync.IsOnline(cr.account) }
            end
        end
        for i, b in ipairs(prod.crafterButtons) do
            local o = options[i]
            if o then
                b.seller, b.crafter = o.seller, o.crafter
                local text
                if o.seller == "" then
                    text = L.ANYONE_OPTION
                else
                    text = UI.CrafterName(o.seller, o.crafter)
                    local ravg, rn = ns.Orders.Rating(o.seller)
                    if ravg then text = text .. "  " .. UI.Stars(ravg, rn, true) end
                    if o.online then text = text .. "  " .. UI.Express() end
                    -- a long cooldown on this recipe: ready or how long still
                    local cd = ns.Cooldowns.ForRecipe(o.crafter, state.key)
                    if cd then text = text .. "  " .. L.CD_SHORT .. " " .. ns.Cooldowns.Label(cd, true) end
                end
                b:SetText(text)
                b:SetPrimary(state.seller == o.seller and state.crafter == o.crafter)
                b:Show()
            else
                b:Hide()
            end
        end

        local also = Shop.AlsoBought(state.key, #prod.also)
        prod.alsoCap:SetShown(#also > 0)
        for i, b in ipairs(prod.also) do
            local k = also[i]
            b.key = k
            if k then
                local _, ic, q = ns.Catalog.Info(k)
                b.tile:SetIcon(ic)
                b.tile:SetQuality(q)
                b:Show()
            else
                b:Hide()
            end
        end
    end

    -- mats for the quantity, with what's in the player's bags and bank
    prod.matsCap:SetText(ns.Theme.Upper(string.format(L.MATS_FOR, state.qty)))
    local cost, complete, rows = ns.Price.Mats(def, state.qty)
    local items = {}
    for _, r in ipairs(rows) do
        local rname, rq, ricon = UI.ItemName(r.id)
        local have = ns.ItemCount(r.id)
        local haveText = state.mode == "own" and ("  " .. UI.Colored(have .. "/" .. r.count, have >= r.count and C.good or C.bad)) or ""
        items[#items + 1] = {
            icon = ricon,
            cells = { r.count .. "× |c" .. ns.Catalog.QualityHex(rq) .. rname .. "|r" .. haveText,
                r.total and ns.FormatMoney(r.total) or UI.Colored(L.NO_PRICE, C.faint) },
            onEnter = function(self) UI.ItemTip(self, r.id) end,
        }
    end
    prod.mats:SetData(items)
    prod.price:SetText(cost > 0 and (ns.FormatMoney(cost) .. (complete and "" or "+") .. "  |cff9aa0aa" .. L.MATS_TOTAL .. "|r")
        or ("|cff6b7280" .. L.NO_PRICE .. "|r"))

    -- buy box
    prod.own:SetPrimary(state.mode == "own")
    prod.buy:SetPrimary(state.mode == "buy")
    prod.qty:SetText(tostring(state.qty))
    local tip = tipValue()
    local total = (state.mode == "buy" and cost or 0) + (tip or 0)
    prod.total:SetText(ns.FormatMoney(total))
    if not tip then
        prod.totalNote:SetText(UI.Colored(L.TIP_BAD, C.bad))
    elseif state.mode == "buy" then
        prod.totalNote:SetText(L.SUM_MATS .. " " .. ns.FormatMoney(cost) .. (complete and "" or "+") .. " + " .. L.TIP .. " " .. ns.FormatMoney(tip))
    else
        prod.totalNote:SetText(L.TIP .. " " .. ns.FormatMoney(tip) .. " " .. L.SUM_OWN_MATS)
    end
    local sel
    for _, cr in ipairs(crafters) do
        if cr.account == state.seller then sel = cr end
    end
    prod.delivery:SetText(UI.Delivery(sel and { sel } or crafters))
    if state.seller == "" then
        prod.stock:SetText(UI.Colored(L.STOCK_WISH, UI.S.gold))
    elseif ns.Sync.IsOnline(state.seller) then
        prod.stock:SetText(UI.Express())
    else
        prod.stock:SetText(UI.Colored(L.STOCK_LATER, C.muted))
    end
    prod.order:SetUsable(tip ~= nil)
    prod.addCart:SetUsable(tip ~= nil)
end

local function current()
    local tip = tipValue()
    if not tip then return nil end
    return { key = state.key, qty = state.qty, seller = state.seller, crafter = state.crafter,
        mode = state.mode, tip = tip, note = prod.note:GetText() or "" }
end

function Shop.AddToCart()
    local item = current()
    if not item then return end
    ns.Cart.Add(item)
    prod.cartMsg:SetText(string.format(ns.L.ADDED_TO_CART, ns.Cart.Count()))
    UI.Render()
end

function Shop.PlaceOrder()
    local L = ns.L
    local item = current()
    if not item then return end
    local o = ns.Orders.New(item)
    if not o then return end
    ns.Sync.SendOrder(o)
    local name = ns.Catalog.Info(o.key)
    ns.Print(string.format(L.ORDERED, o.qty, name, o.seller == "" and L.ANYONE or ns.Data.AccountName(o.seller)))
    prod:Hide()
    state.key = nil
    UI.Show("orders")
end

-- Shift-click on an item or recipe anywhere (professions window, bags …)
-- while the shop is open: its name goes into the shop search.
-- Called after the game's ChatEdit_InsertLink (a hook, nothing is changed there).
function Shop.SearchLink(link)
    if type(link) ~= "string" or not UI.IsShown() or not UI.search then return false end
    local name = link:match("|h%[(.-)%]|h")
    if not name or name == "" then return false end
    -- recipe links read "Schmiedekunst: Amboss"
    local prefix, rest = name:match("^(.-):%s*(.+)$")
    if prefix and rest and ns.Data.ProfKey(prefix) then name = rest end
    if prod and prod:IsShown() then prod:Hide() end
    filter.category, filter.prof = "all", nil
    UI.search:SetText(name)
    UI.Show("shop")
    return true
end

function Shop.Render()
    if UI.IsShown() then UI.Render() end
    Shop.RenderProduct()
end

function Shop.ProductShown() return prod and prod:IsShown() and true or false end
