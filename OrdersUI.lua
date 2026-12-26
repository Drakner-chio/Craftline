local _, ns = ...

-- Pages "Cart", "My orders" (buyer), "Sales" (crafter) and "Crafters" (who has what).
local UI = ns.UI

local function statusText(o)
    local L, C = ns.L, ns.Theme.C
    local colors = { open = C.warn, accepted = C.accent, crafted = C.good, done = C.muted, declined = C.bad, cancelled = C.faint }
    local text = L["STATUS_" .. o.status] or o.status
    if o.status == "accepted" and o.mode == "own" then
        text = text .. " · " .. (o.matsIn and L.MATS_IN or L.MATS_WAITING)
    end
    return UI.Colored(text, colors[o.status] or C.text)
end

local function itemCell(o)
    local name, icon, quality = ns.Catalog.Info(o.key)
    return (o.qty or 1) .. "× |c" .. ns.Catalog.QualityHex(quality) .. name .. "|r", icon
end

local function priceCell(o)
    local L = ns.L
    local total = ns.Orders.Total(o)
    return ns.FormatMoney(total) .. " |cff9aa0aa" .. (o.mode == "buy" and L.WITH_MATS or L.TIP_ONLY) .. "|r"
end

local function orderTip(owner, o, extra)
    local L = ns.L
    local def = ns.Data.Def(o.key)
    local lines = { " " }
    lines[#lines + 1] = L.ORDERED_BY .. " " .. ns.Bare(o.buyerChar or ns.Data.AccountName(o.buyer))
    lines[#lines + 1] = L.CRAFTER .. ": " .. (o.seller == "" and L.ANYONE or UI.CrafterName(o.seller, o.crafter))
    lines[#lines + 1] = (o.mode == "buy" and L.MODE_BUY or L.MODE_OWN)
    if o.mode == "buy" then lines[#lines + 1] = L.SUM_MATS .. " " .. ns.FormatMoney(o.mats or 0) end
    lines[#lines + 1] = L.TIP .. " " .. ns.FormatMoney(o.tip or 0)
    if o.note and o.note ~= "" then lines[#lines + 1] = "\"" .. o.note .. "\"" end
    if (o.rating or 0) > 0 then
        lines[#lines + 1] = string.rep(UI.STAR, o.rating) .. (o.review ~= "" and ("  " .. o.review) or "")
    end
    for _, l in ipairs(extra or {}) do lines[#lines + 1] = l end
    UI.RecipeTip(owner, def, lines)
end

local function when(t)
    if not t or t == 0 then return "" end
    return date("%d.%m. %H:%M", t)
end

local function act(id, action, arg)
    local o = ns.Orders.Do(id, action, arg)
    if o then ns.Sync.SendOrder(o) end
    UI.Render()
    return o
end

local function bottomButton(page, label, x, width)
    local b = ns.Theme.FlatButton(page, label, width or 120, 24)
    b:SetPoint("BOTTOMLEFT", x, 10)
    return b
end

---------------------------------------------------------------------------
-- Cart
---------------------------------------------------------------------------
local CART_COLS = { { 30, 250, "LEFT" }, { 284, 150, "LEFT" }, { 438, 110, "LEFT" }, { 552, 90, "RIGHT" } }

local function buildCart(page)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    page.title = T.Text(page, L.CART_TITLE, 18)
    page.title:SetPoint("TOPLEFT", 14, -12)
    local head = UI.Header(page, CART_COLS, { L.COL_ITEM, L.CRAFTER, L.COL_MATS, L.COL_PRICE })
    head:SetPoint("TOPLEFT", 12, -44)
    head:SetWidth(646)
    page.list = UI.List(page, CART_COLS, 16, true)
    page.list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    page.list:SetWidth(646)
    page.list:SetHeight(16 * UI.ROW_H)
    page.empty = T.Text(page, L.CART_EMPTY, 13, C.muted)
    page.empty:SetPoint("TOPLEFT", 16, -70)

    page.minus = bottomButton(page, "-", 12, 30)
    page.minus:SetScript("OnClick", function()
        local it = page.selected and ns.Cart.Items()[page.selected]
        if it then ns.Cart.SetQty(page.selected, it.qty - 1) end
        UI.Render()
    end)
    page.plus = bottomButton(page, "+", 46, 30)
    page.plus:SetScript("OnClick", function()
        local it = page.selected and ns.Cart.Items()[page.selected]
        if it then ns.Cart.SetQty(page.selected, it.qty + 1) end
        UI.Render()
    end)
    page.remove = bottomButton(page, L.REMOVE, 82, 110)
    page.remove:SetScript("OnClick", function()
        if page.selected then ns.Cart.Remove(page.selected); page.selected = nil end
        UI.Render()
    end)

    -- checkout box
    local box = CreateFrame("Frame", nil, page)
    box:SetPoint("TOPRIGHT", -12, -44)
    box:SetSize(216, 170)
    T.Fill(box, "card")
    T.Border(box, "line")
    page.sub = T.Text(box, "", 12)
    page.sub:SetPoint("TOPLEFT", 12, -12)
    page.sub:SetWidth(192)
    page.total = T.Text(box, "", 20, UI.S.gold)
    page.total:SetPoint("TOPLEFT", 12, -32)
    page.totalNote = T.Text(box, "", 10, C.muted)
    page.totalNote:SetPoint("TOPLEFT", 12, -58)
    page.totalNote:SetWidth(192)
    page.totalNote:SetWordWrap(true)
    page.checkout = UI.ShopButton(box, L.CHECKOUT, 192, 30, UI.S.gold, UI.S.goldHi)
    page.checkout:SetPoint("TOPLEFT", 12, -92)
    page.checkout:SetScript("OnClick", function()
        local orders = ns.Cart.Checkout()
        if #orders > 0 then ns.Print(string.format(L.CHECKED_OUT, #orders)) end
        page.selected = nil
        UI.Show("orders")
    end)
    page.pay = T.Text(box, L.PAY_NOTE, 10, C.muted)
    page.pay:SetPoint("TOPLEFT", 12, -130)
    page.pay:SetWidth(192)
    page.pay:SetWordWrap(true)
    page.more = T.FlatButton(page, L.CONTINUE_SHOPPING, 216, 24)
    page.more:SetPoint("TOPRIGHT", -12, -222)
    page.more:SetScript("OnClick", function() UI.Show("shop") end)
end

local function renderCart(page)
    local L = ns.L
    local items = {}
    for i, it in ipairs(ns.Cart.Items()) do
        local name, icon, quality = ns.Catalog.Info(it.key)
        local price, complete = ns.Cart.Price(it)
        items[#items + 1] = {
            icon = icon,
            cells = { it.qty .. "× |c" .. ns.Catalog.QualityHex(quality) .. name .. "|r",
                it.seller == "" and L.ANYONE or UI.CrafterName(it.seller, it.crafter),
                it.mode == "buy" and L.MATS_CRAFTER or L.MATS_MINE,
                ns.FormatMoney(price) .. (complete and "" or "+") },
            selected = page.selected == i,
            onClick = function() page.selected = i; UI.Render() end,
            onEnter = function(self) UI.RecipeTip(self, ns.Data.Def(it.key), it.note ~= "" and { "\"" .. it.note .. "\"" } or nil) end,
        }
    end
    page.list:SetData(items, true)
    page.empty:SetShown(#items == 0)
    local n = ns.Cart.Count()
    local total, complete = ns.Cart.Total()
    page.sub:SetText(string.format(L.SUBTOTAL, n))
    page.total:SetText(ns.FormatMoney(total) .. (complete and "" or "+"))
    page.totalNote:SetText(L.SUBTOTAL_NOTE)
    page.checkout:SetUsable(#items > 0)
    local sel = page.selected and ns.Cart.Items()[page.selected]
    page.minus:SetUsable(sel ~= nil and sel.qty > 1)
    page.plus:SetUsable(sel ~= nil)
    page.remove:SetUsable(sel ~= nil)
end

UI.pages.cart = { label = "TAB_CART", build = buildCart, render = renderCart }

---------------------------------------------------------------------------
-- My orders
---------------------------------------------------------------------------
-- delivery progress: ordered → accepted → crafted → received
local STEPS = { "open", "accepted", "crafted", "done" }

local function progressBar(page)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("BOTTOMLEFT", 12, 44)
    f:SetPoint("BOTTOMRIGHT", -12, 44)
    f:SetHeight(34)
    f.track = f:CreateTexture(nil, "BACKGROUND")
    f.track:SetPoint("TOPLEFT", 0, -6)
    f.track:SetPoint("TOPRIGHT", 0, -6)
    f.track:SetHeight(6)
    f.track:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 0, -6)
    f.fill:SetHeight(6)
    f.labels = {}
    for i, st in ipairs(STEPS) do
        local fs = T.Text(f, L["STEP_" .. st], 11, C.muted)
        fs:SetPoint("TOPLEFT", (i - 1) * 290, -16)
        f.labels[i] = fs
    end
    function f:Set(o)
        local w = self:GetWidth()
        local total = (tonumber(w) or 0) > 0 and w or 876
        local step = 0
        for i, st in ipairs(STEPS) do if o and o.status == st then step = i end end
        local broken = o and (o.status == "declined" or o.status == "cancelled")
        local c = broken and C.bad or UI.S.green
        self.fill:SetColorTexture(c[1], c[2], c[3], 1)
        self.fill:SetWidth(math.max(1, total * (broken and 1 or math.max(step - 1, 0.04) / (#STEPS - 1))))
        for i, fs in ipairs(self.labels) do
            local on = not broken and i <= step
            local col = on and UI.S.green or C.muted
            fs:SetTextColor(col[1], col[2], col[3])
            fs:ClearAllPoints()
            local x = (total - 80) * (i - 1) / (#STEPS - 1)
            fs:SetPoint("TOPLEFT", x, -16)
        end
        if broken then self.labels[1]:SetText(L["STATUS_" .. o.status]) else self.labels[1]:SetText(L.STEP_open) end
        self:SetShown(o ~= nil)
    end
    return f
end
local BUY_COLS = { { 30, 250, "LEFT" }, { 284, 150, "LEFT" }, { 438, 150, "LEFT" }, { 592, 110, "RIGHT" }, { 706, 70, "RIGHT" } }

local function buildOrders(page)
    local L = ns.L
    local head = UI.Header(page, BUY_COLS, { L.COL_ITEM, L.CRAFTER, L.COL_STATUS, L.COL_PRICE, L.COL_DATE })
    head:SetPoint("TOPLEFT", 12, -10)
    head:SetPoint("TOPRIGHT", -12, -10)
    page.list = UI.List(page, BUY_COLS, 16, true)
    page.list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    page.list:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
    page.list:SetHeight(16 * UI.ROW_H)
    page.progress = progressBar(page)
    page.empty = ns.Theme.Text(page, L.ORDERS_EMPTY, 13, ns.Theme.C.muted)
    page.empty:SetPoint("TOPLEFT", 16, -40)

    page.cancel = bottomButton(page, L.CANCEL, 12, 110)
    page.cancel:SetScript("OnClick", function() if page.selected then act(page.selected, "cancel") end end)
    page.done = bottomButton(page, L.RECEIVED, 128, 110)
    page.done:SetScript("OnClick", function() if page.selected then act(page.selected, "done") end end)
    page.stars = {}
    for i = 1, 5 do
        local b = bottomButton(page, UI.STAR, 252 + (i - 1) * 28, 26)
        b.tip = string.format(L.RATE_TIP, i)
        b:SetScript("OnClick", function()
            if page.selected and act(page.selected, "rate", i) then
                local id = page.selected
                UI.TextDialog(L.REVIEW, L.REVIEW_HINT, "", function(text)
                    local o = ns.Orders.Review(id, text)
                    if o then ns.Sync.SendOrder(o) end
                    UI.Render()
                end)
            end
        end)
        page.stars[i] = b
    end
    page.whisper = bottomButton(page, L.WHISPER, 400, 110)
    page.whisper:SetScript("OnClick", function()
        local o = page.selected and ns.db.orders[page.selected]
        if o and o.seller ~= "" then UI.Whisper(ns.Data.AccountName(o.seller)) end
    end)
    page.shop = ns.Theme.FlatButton(page, L.TO_SHOP, 130, 24)
    page.shop:SetPoint("BOTTOMRIGHT", -12, 10)
    page.shop:SetScript("OnClick", function() UI.Show("shop") end)
end

local function renderOrders(page)
    local items = {}
    for _, o in ipairs(ns.Orders.ForBuyer()) do
        local cell, icon = itemCell(o)
        local id = o.id
        local who = o.seller == "" and ns.L.ANYONE or UI.CrafterName(o.seller, o.crafter)
        if o.seller ~= "" and ns.Sync.IsOnline(o.seller) then who = who .. " " .. UI.Prime() end
        items[#items + 1] = {
            icon = icon,
            cells = { cell, who, statusText(o), priceCell(o), when(o.created) },
            selected = page.selected == id,
            onClick = function() page.selected = id; UI.Render() end,
            onEnter = function(self) orderTip(self, o) end,
        }
    end
    page.list:SetData(items, true)
    page.empty:SetShown(#items == 0)
    local o = page.selected and ns.db.orders[page.selected]
    page.cancel:SetUsable(ns.Orders.Can(o, "cancel"))
    page.done:SetUsable(ns.Orders.Can(o, "done"))
    local canRate = ns.Orders.Can(o, "rate")
    for i, b in ipairs(page.stars) do
        b:SetUsable(canRate)
        b:SetPrimary(o and (o.rating or 0) >= i or false)
    end
    page.whisper:SetUsable(o and o.seller ~= "" or false)
    page.progress:Set(o)
end

UI.pages.orders = { label = "TAB_ORDERS", build = buildOrders, render = renderOrders }

---------------------------------------------------------------------------
-- Sales: orders for me as crafter
---------------------------------------------------------------------------
local SELL_COLS = { { 30, 230, "LEFT" }, { 264, 110, "LEFT" }, { 378, 150, "LEFT" }, { 532, 140, "LEFT" }, { 676, 100, "RIGHT" } }

local function buildSales(page)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    local head = UI.Header(page, SELL_COLS, { L.COL_ITEM, L.COL_BUYER, L.COL_STATUS, L.COL_MATS, L.COL_EARN })
    head:SetPoint("TOPLEFT", 12, -10)
    head:SetPoint("TOPRIGHT", -12, -10)
    page.list = UI.List(page, SELL_COLS, 15, true)
    page.list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    page.list:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
    page.list:SetHeight(15 * UI.ROW_H)
    page.empty = T.Text(page, L.SALES_EMPTY, 13, C.muted)
    page.empty:SetPoint("TOPLEFT", 16, -40)
    page.empty:SetWidth(760)
    page.empty:SetWordWrap(true)

    page.shopping = T.Text(page, "", 11, C.muted)
    page.shopping:SetPoint("BOTTOMLEFT", 14, 44)
    page.shopping:SetWidth(770)
    page.shopping:SetWordWrap(true)
    page.rating = T.Text(page, "", 11, C.muted)
    page.rating:SetPoint("BOTTOMRIGHT", -14, 16)
    page.rating:SetJustifyH("RIGHT")

    local x = 12
    local function add(key, label, width)
        local b = bottomButton(page, label, x, width)
        b:SetScript("OnClick", function() if page.selected then act(page.selected, key) end end)
        x = x + width + 6
        page[key] = b
    end
    add("accept", L.ACCEPT, 100)
    add("decline", L.DECLINE, 100)
    add("matsIn", L.MATS_RECEIVED, 120)
    add("crafted", L.CRAFTED, 110)
    add("done", L.HANDED_OVER, 110)
    page.whisper = bottomButton(page, L.WHISPER, x, 100)
    page.whisper:SetScript("OnClick", function()
        local o = page.selected and ns.db.orders[page.selected]
        if o then UI.Whisper(ns.Bare(o.buyerChar)) end
    end)
end

local function missingFor(o)
    if o.status ~= "accepted" and o.status ~= "open" then return nil end
    if o.mode == "own" and not o.matsIn then return nil end
    local def = ns.Data.Def(o.key)
    local parts = {}
    for _, r in ipairs(def and def.reagents or {}) do
        local need = r[2] * (o.qty or 1)
        local have = ns.ItemCount(r[1])
        if have < need then parts[#parts + 1] = (need - have) .. "× " .. (UI.ItemName(r[1])) end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

local function renderSales(page)
    local L, C = ns.L, ns.Theme.C
    local items = {}
    for _, o in ipairs(ns.Orders.ForSeller()) do
        local cell, icon = itemCell(o)
        local id = o.id
        local buyer = ns.Bare(o.buyerChar or ns.Data.AccountName(o.buyer))
        if ns.Sync.IsOnline(o.buyer) then buyer = buyer .. " " .. UI.Prime() end
        local status = statusText(o)
        if o.seller == "" then status = UI.Colored(L.WISH, C.warn) end
        local missing = missingFor(o)
        local mats = o.mode == "buy" and L.MATS_YOU_BUY or L.MATS_FROM_BUYER
        if missing then mats = UI.Colored(L.MISSING_SHORT, C.bad) end
        items[#items + 1] = {
            icon = icon,
            cells = { cell, buyer, status, mats, priceCell(o) },
            selected = page.selected == id,
            onClick = function() page.selected = id; UI.Render() end,
            onEnter = function(self) orderTip(self, o, missing and { UI.Colored(L.MISSING .. " " .. missing, C.bad) } or nil) end,
        }
    end
    page.list:SetData(items, true)
    page.empty:SetShown(#items == 0)

    local o = page.selected and ns.db.orders[page.selected]
    for _, key in ipairs({ "accept", "decline", "matsIn", "crafted", "done" }) do
        page[key]:SetUsable(ns.Orders.Can(o, key))
    end
    page.whisper:SetUsable(o ~= nil)

    local shop = {}
    for id, n in pairs(ns.Orders.ShoppingList()) do shop[#shop + 1] = n .. "× " .. (UI.ItemName(id)) end
    table.sort(shop)
    page.shopping:SetText(#shop > 0 and (UI.Colored(ns.Theme.Upper(L.SHOPPING_LIST), C.warn) .. "  " .. table.concat(shop, ", ")) or "")
    local avg, n = ns.Orders.Rating(ns.db.account)
    page.rating:SetText(avg and (L.YOUR_RATING .. " " .. UI.Stars(avg, n)) or "")
end

UI.pages.sales = { label = "TAB_SALES", build = buildSales, render = renderSales }

---------------------------------------------------------------------------
-- Crafters: every player with their characters and professions
---------------------------------------------------------------------------
local CR_COLS = { { 12, 190, "LEFT" }, { 206, 200, "LEFT" }, { 410, 300, "LEFT" }, { 716, 54, "RIGHT" } }

local function buildCrafters(page)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    page.note = T.Text(page, L.CRAFTERS_NOTE, 12, C.muted)
    page.note:SetPoint("TOPLEFT", 14, -10)
    page.note:SetWidth(770)
    page.note:SetWordWrap(true)
    local head = UI.Header(page, CR_COLS, { L.COL_PLAYER, L.PROFESSIONS, L.COL_COOLDOWNS, L.COL_RECIPES })
    head:SetPoint("TOPLEFT", 12, -46)
    head:SetPoint("TOPRIGHT", -12, -46)
    page.list = UI.List(page, CR_COLS, 16)
    page.list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    page.list:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
    page.list:SetHeight(16 * UI.ROW_H)
    page.sync = T.FlatButton(page, L.SYNC_NOW, 150, 24)
    page.sync:SetPoint("BOTTOMLEFT", 12, 10)
    page.sync.tip = L.SYNC_TIP
    page.sync:SetScript("OnClick", function()
        if ns.Comm.Channel() then ns.Sync.Hello(true) else ns.Print(L.STATUS_SOLO) end
        UI.Render()
    end)
    page.forget = T.FlatButton(page, L.FORGET_PROF, 170, 24)
    page.forget:SetPoint("LEFT", page.sync, "RIGHT", 6, 0)
    page.forget.tip = L.FORGET_TIP
    page.forget:SetScript("OnClick", function(self)
        local sel = page.selected
        if not sel then return end
        if self.armed == sel.char .. sel.prof then
            self.armed = nil
            if ns.Data.ForgetProf(sel.char, sel.prof) then ns.Sync.SendChar(sel.char) end
            page.selected = nil
        else
            self.armed = sel.char .. sel.prof
        end
        UI.Render()
    end)
end

local function renderCrafters(page)
    local L, C = ns.L, ns.Theme.C
    local items = {}
    for _, acc in ipairs(ns.Data.Accounts()) do
        local name = ns.Data.AccountName(acc)
        local tag = acc == ns.db.account and UI.Colored(L.YOU, C.accent) or (ns.Sync.IsOnline(acc) and UI.Prime() or "")
        local avg, n = ns.Orders.Rating(acc)
        items[#items + 1] = { cells = { "|cffffffff" .. name .. "|r  " .. tag, avg and UI.Stars(avg, n) or "", "", "" } }
        for _, full in ipairs(ns.Data.CharsOf(acc)) do
            local c = ns.db.chars[full]
            local profs = {}
            for prof, p in pairs(c.profs or {}) do
                profs[#profs + 1] = { prof = prof, text = ns.Data.ProfName(prof) .. ((p.rank and p.rank > 0) and (" " .. p.rank .. "/" .. (p.max or "?")) or "") }
            end
            table.sort(profs, function(a, b) return a.text < b.text end)
            local charName = UI.ClassColored(ns.Bare(full), c.class)
            if ns.Bare(full) ~= name then charName = charName .. " |cff9aa0aa" .. L.TWINK .. "|r" end
            -- one line per profession, its cooldowns next to it; nothing cut off
            local known = {}
            for _, p in ipairs(profs) do known[p.prof] = true end
            local own = acc == ns.db.account
            local rest = ns.Cooldowns.Line(full, false, known)
            for i, p in ipairs(profs) do
                local cd = ns.Cooldowns.Line(full, p.prof)
                if i == 1 and rest ~= "" then cd = cd ~= "" and (cd .. ", " .. rest) or rest end
                local item = {
                    cells = { i == 1 and ("    " .. charName) or "", p.text, cd, i == 1 and tostring(ns.Data.RecipeCount(full)) or "" },
                }
                -- own characters: click a profession to forget it
                if own then
                    local sel = { char = full, prof = p.prof }
                    item.selected = page.selected and page.selected.char == full and page.selected.prof == p.prof
                    item.onClick = function() page.selected = sel; page.forget.armed = nil; UI.Render() end
                end
                items[#items + 1] = item
            end
            if #profs == 0 then
                items[#items + 1] = { cells = { "    " .. charName, "", rest, tostring(ns.Data.RecipeCount(full)) } }
            end
        end
    end
    page.list:SetData(items, true)
    local sel = page.selected
    page.forget:SetUsable(sel ~= nil)
    page.forget:SetText(sel and page.forget.armed == sel.char .. sel.prof and L.CLICK_AGAIN or L.FORGET_PROF)
end

UI.pages.crafters = { label = "TAB_CRAFTERS", build = buildCrafters, render = renderCrafters }
