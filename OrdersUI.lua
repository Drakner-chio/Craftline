local _, ns = ...

-- Pages "My orders" (buyer), "Sales" (crafter) and "Crafters" (who has what).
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
-- My orders
---------------------------------------------------------------------------
local BUY_COLS = { { 30, 250, "LEFT" }, { 284, 150, "LEFT" }, { 438, 150, "LEFT" }, { 592, 110, "RIGHT" }, { 706, 70, "RIGHT" } }

local function buildOrders(page)
    local L = ns.L
    local head = UI.Header(page, BUY_COLS, { L.COL_ITEM, L.CRAFTER, L.COL_STATUS, L.COL_PRICE, L.COL_DATE })
    head:SetPoint("TOPLEFT", 12, -10)
    head:SetPoint("TOPRIGHT", -12, -10)
    page.list = UI.List(page, BUY_COLS, 18, true)
    page.list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    page.list:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
    page.list:SetHeight(18 * UI.ROW_H)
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
        local have = ns.Num(ns.Call(_G.GetItemCount, r[1], true)) or 0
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
local CR_COLS = { { 12, 220, "LEFT" }, { 236, 420, "LEFT" }, { 660, 110, "RIGHT" } }

local function buildCrafters(page)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    page.note = T.Text(page, L.CRAFTERS_NOTE, 12, C.muted)
    page.note:SetPoint("TOPLEFT", 14, -10)
    page.note:SetWidth(770)
    page.note:SetWordWrap(true)
    local head = UI.Header(page, CR_COLS, { L.COL_PLAYER, L.PROFESSIONS, L.COL_RECIPES })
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
        items[#items + 1] = { cells = { "|cffffffff" .. name .. "|r  " .. tag, avg and UI.Stars(avg, n) or "", "" } }
        for _, full in ipairs(ns.Data.CharsOf(acc)) do
            local c = ns.db.chars[full]
            local profs = {}
            for prof, p in pairs(c.profs or {}) do
                profs[#profs + 1] = { prof = prof, text = ns.Data.ProfName(prof) .. ((p.rank and p.rank > 0) and (" " .. p.rank .. "/" .. (p.max or "?")) or "") }
            end
            table.sort(profs, function(a, b) return a.text < b.text end)
            local texts = {}
            for _, p in ipairs(profs) do texts[#texts + 1] = p.text end
            local charName = UI.ClassColored(ns.Bare(full), c.class)
            if ns.Bare(full) ~= name then charName = charName .. " |cff9aa0aa" .. L.TWINK .. "|r" end
            items[#items + 1] = {
                cells = { "    " .. charName, table.concat(texts, ", "), tostring(ns.Data.RecipeCount(full)) },
            }
            -- own characters: one row per profession so one can be forgotten
            if acc == ns.db.account then
                for _, p in ipairs(profs) do
                    local sel = { char = full, prof = p.prof }
                    local isSel = page.selected and page.selected.char == full and page.selected.prof == p.prof
                    items[#items + 1] = {
                        cells = { "", UI.Colored("› " .. p.text, C.muted), "" },
                        selected = isSel,
                        onClick = function() page.selected = sel; page.forget.armed = nil; UI.Render() end,
                    }
                end
            end
        end
    end
    page.list:SetData(items, true)
    local sel = page.selected
    page.forget:SetUsable(sel ~= nil)
    page.forget:SetText(sel and page.forget.armed == sel.char .. sel.prof and L.CLICK_AGAIN or L.FORGET_PROF)
end

UI.pages.crafters = { label = "TAB_CRAFTERS", build = buildCrafters, render = renderCrafters }
