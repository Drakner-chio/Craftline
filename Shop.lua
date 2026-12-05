local _, ns = ...

-- The shop page: categories and professions on the left, search, Prime
-- filter and sorting on top, products as cards. A click on a card opens
-- the product window with crafters, mats, prices and the order button.
local Shop = {}
ns.Shop = Shop

local UI = ns.UI
local COLS, ROWS = 3, 5
local CARD_W, CARD_H, GAP = 196, 72, 6

local filter = { category = "all", prof = nil, search = "", prime = false, mine = false, sort = "name" }
Shop.filter = filter
local pageNo = 1

---------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------
local function Card(parent)
    local T, C = ns.Theme, ns.Theme.C
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(CARD_W, CARD_H)
    b.bg = T.Fill(b, "card")
    T.Border(b, "line")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(40, 40)
    b.icon:SetPoint("TOPLEFT", 8, -8)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.name = T.Text(b, "", 12)
    b.name:SetPoint("TOPLEFT", 56, -7)
    b.name:SetWidth(CARD_W - 64)
    b.name:SetHeight(28)
    b.name:SetJustifyV("TOP")
    if b.name.SetWordWrap then b.name:SetWordWrap(true) end
    b.by = T.Text(b, "", 11, C.muted)
    b.by:SetPoint("TOPLEFT", 56, -36)
    b.by:SetWidth(CARD_W - 64)
    if b.by.SetWordWrap then b.by:SetWordWrap(false) end
    b.price = T.Text(b, "", 11, C.muted)
    b.price:SetPoint("BOTTOMLEFT", 56, 7)
    b.badge = T.Text(b, "", 10)
    b.badge:SetPoint("BOTTOMRIGHT", -7, 7)
    b.badge:SetJustifyH("RIGHT")
    b:SetScript("OnEnter", function(self)
        self:SetEdgeColor(C.accent)
        if self.product then
            local p = self.product
            local lines = { " " }
            for _, cr in ipairs(p.crafters) do
                lines[#lines + 1] = ns.L.CRAFTED_BY .. " " .. UI.CrafterName(cr.account, cr.char) .. (cr.online and ("  " .. UI.Prime()) or "")
            end
            UI.RecipeTip(self, p.def, lines)
        end
    end)
    b:SetScript("OnLeave", function(self) self:SetEdgeColor(C.line); T.HideTip() end)
    b:SetScript("OnClick", function(self) if self.product then Shop.Open(self.product.key) end end)
    return b
end

local function fillCard(card, p)
    local L, C = ns.L, ns.Theme.C
    card.product = p
    card.icon:SetTexture(p.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    card.name:SetText("|c" .. ns.Catalog.QualityHex(p.quality) .. p.name .. "|r")
    local first = p.crafters[1]
    -- online crafters first on the card
    for _, cr in ipairs(p.crafters) do if cr.online then first = cr; break end end
    local by = first and (L.CRAFTED_BY .. " " .. UI.CrafterName(first.account, first.char)) or ""
    if #p.crafters > 1 then by = by .. string.format(" |cff9aa0aa+%d|r", #p.crafters - 1) end
    card.by:SetText(by)
    local cost, complete = ns.Price.Mats(p.def, 1)
    if cost > 0 then
        card.price:SetText(L.MATS_ABOUT .. " " .. ns.FormatMoney(cost) .. (complete and "" or "+"))
    else
        card.price:SetText(UI.Colored(L.NO_PRICE, C.faint))
    end
    local badge = {}
    if p.popular > 0 and filter.sort == "popular" then badge[#badge + 1] = UI.Colored("#" .. p.rank, C.warn) end
    if p.prime then badge[#badge + 1] = UI.Prime() end
    card.badge:SetText(table.concat(badge, " "))
    card:Show()
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------
local function sideButton(parent, y, onClick)
    local T = ns.Theme
    local b = T.FlatButton(parent, "", 160, 20)
    b:SetPoint("TOPLEFT", 12, y)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetJustifyH("LEFT")
    b:SetScript("OnClick", onClick)
    return b
end

local SORTS = { "name", "popular", "price" }

local function build(page)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    -- sidebar
    local cap = T.Caption(page, L.CATEGORIES)
    cap:SetPoint("TOPLEFT", 14, -10)
    page.cats = {}
    local y = -28
    for _, cat in ipairs(ns.Catalog.CATEGORIES) do
        page.cats[cat] = sideButton(page, y, function()
            filter.category = cat; pageNo = 1; Shop.Render()
        end)
        y = y - 22
    end
    local cap2 = T.Caption(page, L.PROFESSIONS)
    cap2:SetPoint("TOPLEFT", 14, y - 8)
    y = y - 26
    page.profs = {}
    page.profY = y
    for i, prof in ipairs(ns.Data.PROFS) do
        page.profs[prof] = sideButton(page, y - (i - 1) * 22, function()
            filter.prof = filter.prof ~= prof and prof or nil; pageNo = 1; Shop.Render()
        end)
    end

    -- top bar
    page.search = UI.Input(page, 214, L.SEARCH_HINT)
    page.search:SetPoint("TOPLEFT", 186, -8)
    page.search:HookScript("OnTextChanged", function(self)
        filter.search = self:GetText() or ""
        pageNo = 1
        Shop.Render()
    end)
    page.mine = T.FlatButton(page, L.MINE_ONLY, 100, 24)
    page.mine:SetPoint("LEFT", page.search, "RIGHT", 6, 0)
    page.mine.tip = L.MINE_TIP
    page.mine:SetScript("OnClick", function() filter.mine = not filter.mine; pageNo = 1; Shop.Render() end)
    page.prime = T.FlatButton(page, L.PRIME_ONLY, 100, 24)
    page.prime:SetPoint("LEFT", page.mine, "RIGHT", 6, 0)
    page.prime.tip = L.PRIME_TIP
    page.prime:SetScript("OnClick", function() filter.prime = not filter.prime; pageNo = 1; Shop.Render() end)
    page.sort = T.FlatButton(page, "", 166, 24)
    page.sort:SetPoint("LEFT", page.prime, "RIGHT", 6, 0)
    page.sort:SetScript("OnClick", function()
        local i = 1
        for k, s in ipairs(SORTS) do if s == filter.sort then i = k end end
        filter.sort = SORTS[i % #SORTS + 1]
        pageNo = 1
        Shop.Render()
    end)

    -- grid
    page.cards = {}
    for r = 1, ROWS do
        for c = 1, COLS do
            local card = Card(page)
            card:SetPoint("TOPLEFT", 186 + (c - 1) * (CARD_W + GAP), -40 - (r - 1) * (CARD_H + GAP))
            page.cards[#page.cards + 1] = card
        end
    end
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
        pageNo = pageNo - delta
        Shop.Render()
    end)

    page.empty = T.Text(page, "", 13, C.muted)
    page.empty:SetPoint("TOPLEFT", 190, -60)
    page.empty:SetWidth(580)
    page.empty:SetWordWrap(true)

    page.count = T.Text(page, "", 11, C.muted)
    page.count:SetPoint("BOTTOMLEFT", 188, 14)
    page.next = T.FlatButton(page, "›", 28, 22)
    page.next:SetPoint("BOTTOMRIGHT", -12, 10)
    page.next:SetScript("OnClick", function() pageNo = pageNo + 1; Shop.Render() end)
    page.pageText = T.Text(page, "", 11, C.muted)
    page.pageText:SetPoint("RIGHT", page.next, "LEFT", -8, 0)
    page.pageText:SetJustifyH("RIGHT")
    page.prev = T.FlatButton(page, "‹", 28, 22)
    page.prev:SetPoint("RIGHT", page.pageText, "LEFT", -8, 0)
    page.prev:SetScript("OnClick", function() pageNo = pageNo - 1; Shop.Render() end)
    Shop.page = page
end

local function render(page)
    local L = ns.L
    local counts, profCounts = ns.Catalog.Counts()
    for _, cat in ipairs(ns.Catalog.CATEGORIES) do
        local b = page.cats[cat]
        b:SetText(L["CAT_" .. cat] .. (counts[cat] and ("  |cff9aa0aa" .. counts[cat] .. "|r") or ""))
        b:SetPrimary(filter.category == cat)
        b:SetShown(cat == "all" or (counts[cat] or 0) > 0)
    end
    -- only professions somebody has, packed together
    local i = 0
    for _, prof in ipairs(ns.Data.PROFS) do
        local b = page.profs[prof]
        local n = profCounts[prof] or 0
        if n > 0 then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 12, page.profY - i * 22)
            b:SetText(ns.Data.ProfName(prof) .. "  |cff9aa0aa" .. n .. "|r")
            b:SetPrimary(filter.prof == prof)
            b:Show()
            i = i + 1
        else
            b:Hide()
        end
    end

    page.prime:SetPrimary(filter.prime)
    page.mine:SetPrimary(filter.mine)
    page.sort:SetText(L.SORT .. ": " .. L["SORT_" .. filter.sort])

    local list = ns.Catalog.List(filter)
    for rank, p in ipairs(list) do p.rank = rank end
    local per = COLS * ROWS
    local pagesTotal = math.max(1, math.ceil(#list / per))
    pageNo = math.max(1, math.min(pagesTotal, pageNo))
    for k, card in ipairs(page.cards) do
        local p = list[(pageNo - 1) * per + k]
        if p then fillCard(card, p) else card.product = nil; card:Hide() end
    end
    if counts.all == 0 then
        page.empty:SetText(L.SHOP_EMPTY)
    elseif #list == 0 then
        page.empty:SetText(L.SHOP_NOTHING)
    else
        page.empty:SetText("")
    end
    page.count:SetText(string.format(L.ITEMS, #list))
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

local function crafterButton(parent, i)
    local T = ns.Theme
    local b = T.FlatButton(parent, "", 436, 20)
    b:SetPoint("TOPLEFT", 12, -124 - (i - 1) * 22)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetJustifyH("LEFT")
    return b
end

local function buildProduct()
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    T.Apply()
    prod = T.Window(460, 590, "productPos", "HIGH")
    prod.icon = prod:CreateTexture(nil, "ARTWORK")
    prod.icon:SetSize(48, 48)
    prod.icon:SetPoint("TOPLEFT", 14, -40)
    prod.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local hover = CreateFrame("Frame", nil, prod)
    hover:SetAllPoints(prod.icon)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self) UI.RecipeTip(self, ns.Data.Def(state.key)) end)
    hover:SetScript("OnLeave", function() T.HideTip() end)
    prod.name = T.Text(prod, "", 16)
    prod.name:SetPoint("TOPLEFT", 72, -40)
    prod.name:SetWidth(374)
    prod.sub = T.Text(prod, "", 11, C.muted)
    prod.sub:SetPoint("TOPLEFT", 72, -62)
    prod.sub:SetWidth(374)
    prod.market = T.Text(prod, "", 11, C.muted)
    prod.market:SetPoint("TOPLEFT", 72, -78)
    prod.market:SetWidth(374)

    local cap = T.Caption(prod, L.CRAFTER)
    cap:SetPoint("TOPLEFT", 14, -106)
    prod.crafterButtons = {}
    for i = 1, 6 do
        local b = crafterButton(prod, i)
        b:SetScript("OnClick", function(self)
            state.seller, state.crafter = self.seller, self.crafter
            Shop.RenderProduct()
        end)
        prod.crafterButtons[i] = b
    end

    prod.matsCap = T.Caption(prod, L.MATS)
    prod.matsCap:SetPoint("TOPLEFT", 14, -262)
    local cols = { { 30, 230, "LEFT" }, { 262, 70, "RIGHT" }, { 336, 100, "RIGHT" } }
    prod.mats = UI.List(prod, cols, 7, true)
    prod.mats:SetPoint("TOPLEFT", 12, -278)
    prod.mats:SetPoint("TOPRIGHT", -12, -278)
    prod.mats:SetHeight(7 * UI.ROW_H)

    local y = -440
    prod.own = T.FlatButton(prod, L.MODE_OWN, 215, 24)
    prod.own:SetPoint("TOPLEFT", 12, y)
    prod.own.tip = L.MODE_OWN_TIP
    prod.own:SetScript("OnClick", function() state.mode = "own"; Shop.RenderProduct() end)
    prod.buy = T.FlatButton(prod, L.MODE_BUY, 215, 24)
    prod.buy:SetPoint("TOPRIGHT", -12, y)
    prod.buy.tip = L.MODE_BUY_TIP
    prod.buy:SetScript("OnClick", function() state.mode = "buy"; Shop.RenderProduct() end)

    y = y - 32
    local qcap = T.Caption(prod, L.QTY)
    qcap:SetPoint("TOPLEFT", 14, y - 6)
    prod.minus = T.FlatButton(prod, "−", 24, 24)
    prod.minus:SetPoint("TOPLEFT", 60, y)
    prod.minus:SetScript("OnClick", function() state.qty = math.max(1, state.qty - 1); Shop.RenderProduct() end)
    prod.qty = T.Text(prod, "1", 14)
    prod.qty:SetPoint("LEFT", prod.minus, "RIGHT", 0, 0)
    prod.qty:SetWidth(34)
    prod.qty:SetJustifyH("CENTER")
    prod.plus = T.FlatButton(prod, "+", 24, 24)
    prod.plus:SetPoint("LEFT", prod.qty, "RIGHT", 0, 0)
    prod.plus:SetScript("OnClick", function() state.qty = math.min(200, state.qty + 1); Shop.RenderProduct() end)
    local tcap = T.Caption(prod, L.TIP)
    tcap:SetPoint("LEFT", prod.plus, "RIGHT", 14, 0)
    prod.tip = UI.Input(prod, 110, L.TIP_HINT)
    prod.tip:SetPoint("LEFT", tcap, "RIGHT", 8, 0)
    prod.tip:HookScript("OnTextChanged", function() Shop.RenderProduct(true) end)
    prod.note = UI.Input(prod, 436, L.NOTE_HINT)
    prod.note:SetPoint("TOPLEFT", 12, y - 30)

    prod.sum = T.Text(prod, "", 13)
    prod.sum:SetPoint("BOTTOMLEFT", 14, 40)
    prod.sum:SetWidth(432)
    prod.delivery = T.Text(prod, "", 11, C.muted)
    prod.delivery:SetPoint("BOTTOMLEFT", 14, 16)
    prod.delivery:SetWidth(290)

    prod.order = T.FlatButton(prod, L.ORDER_NOW, 140, 26)
    prod.order:SetPrimary(true)
    prod.order:SetPoint("BOTTOMRIGHT", -12, 10)
    prod.order:SetScript("OnClick", function() Shop.PlaceOrder() end)
end

-- tip in copper from the box (nil = unreadable)
local function tipValue()
    return ns.ParseMoney(prod and prod.tip:GetText() or "")
end

function Shop.Open(key)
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
    end
    prod:RestorePosition("CENTER", 300, 20)
    prod:Show()
    Shop.RenderProduct()
end

function Shop.RenderProduct(light)
    if not (prod and prod:IsShown() and state.key) then return end
    local L, C = ns.L, ns.Theme.C
    local def = ns.Data.Def(state.key)
    if not def then prod:Hide(); return end
    local name, icon, quality = ns.Catalog.Info(state.key, def)
    if not light then
        prod.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        prod.name:SetText("|c" .. ns.Catalog.QualityHex(quality) .. name .. "|r")
        local sub = L["CAT_" .. ns.Catalog.Category(state.key, def)] .. "  ·  " .. ns.Data.ProfName(def.prof)
        if (def.made or 1) > 1 then sub = sub .. "  ·  " .. string.format(L.MAKES, def.made) end
        prod.sub:SetText(sub)
        local market = ns.Price.Market(def)
        local info = {}
        if market then info[#info + 1] = L.MARKET .. " " .. ns.FormatMoney(market) end
        local own = ns.Data.CanCraft(ns.db.account, state.key)
        if own then info[#info + 1] = UI.Colored(string.format(L.YOU_CAN, ns.Bare(own)), C.good) end
        prod.market:SetText(table.concat(info, "  ·  "))

        -- crafters: anyone first, then everyone who can
        local options = { { seller = "", crafter = "" } }
        for _, cr in ipairs(ns.Data.Crafters(state.key)) do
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
                    local avg, n = ns.Orders.Rating(o.seller)
                    if avg then text = text .. "   " .. UI.Stars(avg, n) end
                    if o.online then text = text .. "   " .. UI.Prime() end
                end
                b:SetText(text)
                b:SetPrimary(state.seller == o.seller and state.crafter == o.crafter)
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
        local haveText = state.mode == "own" and UI.Colored(have .. "/" .. r.count, have >= r.count and C.good or C.bad) or ""
        items[#items + 1] = {
            icon = ricon,
            cells = { r.count .. "× |c" .. ns.Catalog.QualityHex(rq) .. rname .. "|r", haveText,
                r.total and ns.FormatMoney(r.total) or UI.Colored(L.NO_PRICE, C.faint) },
            onEnter = function(self) UI.ItemTip(self, r.id) end,
        }
    end
    prod.mats:SetData(items)

    prod.own:SetPrimary(state.mode == "own")
    prod.buy:SetPrimary(state.mode == "buy")
    prod.qty:SetText(tostring(state.qty))

    local tip = tipValue()
    local parts
    if state.mode == "buy" then
        parts = L.SUM_MATS .. " " .. ns.FormatMoney(cost) .. (complete and "" or "+") .. "  +  " .. L.TIP .. " " .. ns.FormatMoney(tip or 0)
    else
        parts = L.TIP .. " " .. ns.FormatMoney(tip or 0) .. "  " .. UI.Colored(L.SUM_OWN_MATS, C.muted)
    end
    local total = (state.mode == "buy" and cost or 0) + (tip or 0)
    prod.sum:SetText(L.YOU_PAY .. " " .. ns.FormatMoney(total) .. "   |cff9aa0aa(" .. parts .. ")|r")
    if not tip then prod.sum:SetText(UI.Colored(L.TIP_BAD, C.bad)) end
    prod.delivery:SetText(deliveryLine(state.key))
    prod.order:SetUsable(tip ~= nil)
end

function Shop.PlaceOrder()
    local L = ns.L
    local tip = tipValue()
    if not tip then return end
    local o = ns.Orders.New({
        key = state.key, qty = state.qty, seller = state.seller, crafter = state.crafter,
        mode = state.mode, tip = tip, note = prod.note:GetText(),
    })
    if not o then return end
    ns.Sync.SendOrder(o)
    local name = ns.Catalog.Info(o.key)
    ns.Print(string.format(L.ORDERED, o.qty, name, o.seller == "" and L.ANYONE or ns.Data.AccountName(o.seller)))
    prod:Hide()
    state.key = nil
    UI.Show("orders")
end

function Shop.Render()
    if UI.IsShown() then UI.Render() end
    Shop.RenderProduct()
end

function Shop.ProductShown() return prod and prod:IsShown() and true or false end
