local _, ns = ...

-- The main window, laid out like an online shop: a top bar with the logo,
-- a big search field and links (lists, orders, sales, crafters, cart), a category
-- bar below, the pages underneath. Own colours (Craftline blue and WoW
-- gold); no real shop's name, logo or colour scheme.
-- Pages live in Shop.lua, OrdersUI.lua and ListsUI.lua; this file has the window and the
-- shared bits (lists with icons, tooltips, shop buttons, stars, a text dialog).
local UI = {}
ns.UI = UI
UI.tab = "shop"

UI.WIDTH, UI.HEIGHT = 900, 610
UI.TOP = 102          -- title bar + top bar + category bar
-- shop colours, the same in every look
UI.S = {
    bar      = { 0.10, 0.13, 0.19, 1 },     -- top bar
    nav      = { 0.15, 0.19, 0.26, 1 },     -- category bar
    navHi    = { 0.22, 0.27, 0.36, 1 },
    tile     = { 0.95, 0.95, 0.93, 1 },     -- light picture tile behind icons
    gold     = { 0.96, 0.77, 0.30, 1 },     -- WoW gold: cart button, stars, prices
    goldHi   = { 1.00, 0.85, 0.45, 1 },
    blue     = { 0.31, 0.765, 0.969, 1 },   -- Craftline blue: order button, links
    blueHi   = { 0.50, 0.85, 1.0, 1 },
    green    = { 0.40, 0.85, 0.50, 1 },     -- delivery lines
    ribbon   = { 0.85, 0.42, 0.20, 1 },     -- "Bestseller"
}
UI.ROW_H = 22
local win, pages = nil, {}
UI.pages = {}   -- id -> { label, build, render }, filled by the page files
UI.order = { "shop", "cart", "orders", "sales", "crafters", "lists", "writs", "recipes" }

function UI.Colored(text, c) return "|cff" .. ns.Theme.Hex(c) .. tostring(text) .. "|r" end

function UI.ClassColored(name, class)
    local colors = _G.RAID_CLASS_COLORS
    local c = colors and class and colors[class]
    if type(c) == "table" and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
    return name
end

-- "Drakner" or "Drakner (Drakbank)" when the crafting character is a twink
function UI.CrafterName(acc, char)
    local name = ns.Data.AccountName(acc)
    if char and char ~= "" and ns.Bare(char) ~= name then
        return name .. " |cff9aa0aa(" .. ns.Bare(char) .. ")|r"
    end
    return name
end

local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0|t"
local STAR_OFF = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0:64:64:0:64:0:64:70:70:70|t"
UI.STAR = STAR

-- "★★★★☆ 4.2 (7)"; no rating: "noch keine Bewertung"
function UI.Stars(avg, count, short)
    if not avg then return short and "" or ("|cff9aa0aa" .. ns.L.NO_RATING .. "|r") end
    local full = math.floor(avg + 0.5)
    local out = string.rep(STAR, full) .. string.rep(STAR_OFF, 5 - full)
    if short then return out .. string.format(" |cff9aa0aa%d|r", count or 0) end
    return out .. string.format(" %.1f |cff9aa0aa(%d)|r", avg, count or 0)
end

function UI.StarRow(n)
    return string.rep(STAR, n) .. string.rep(STAR_OFF, 5 - n)
end

local BOLT = "|TInterface\\Icons\\Spell_Nature_Lightning:12:12:0:0:64:64:5:59:5:59|t"
-- "Express" = the crafter is in your group right now
function UI.Express()
    return BOLT .. " " .. UI.Colored(ns.L.EXPRESS, UI.S.blue)
end
UI.Prime = UI.Express

-- best rating among the crafters of a product (for cards)
function UI.BestRating(crafters)
    local best, bestN
    for _, cr in ipairs(crafters or {}) do
        local avg, n = ns.Orders.Rating(cr.account)
        if avg and (not best or avg > best) then best, bestN = avg, n end
    end
    return best, bestN
end

-- Delivery line for a product or order: who and when
function UI.Delivery(crafters)
    local L = ns.L
    local online, mine
    for _, cr in ipairs(crafters or {}) do
        if cr.account == ns.db.account then mine = cr
        elseif ns.Sync.IsOnline(cr.account) then online = online or cr end
    end
    if online then return UI.Colored(L.DELIVERY_EXPRESS, UI.S.green) end
    if mine and #crafters == 1 then
        if mine.char == (ns.Me()) then return UI.Colored(L.DELIVERY_SELF_NOW, UI.S.green) end
        return UI.Colored(string.format(L.DELIVERY_SELF, ns.Bare(mine.char)), UI.S.green)
    end
    local first = crafters and crafters[1]
    for _, cr in ipairs(crafters or {}) do if cr.account ~= ns.db.account then first = cr; break end end
    if first then return "|cff9aa0aa" .. string.format(L.DELIVERY_LATER, ns.Data.AccountName(first.account)) .. "|r" end
    return ""
end

-- A shop button in a fixed colour (gold or blue) with dark text.
function UI.ShopButton(parent, text, width, height, color, colorHi)
    local T = ns.Theme
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height or 26)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    -- dark text without outline or shadow: an outline smears on a light button
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local font = (T.style and T.style.font) or T.FONT
    if not pcall(fs.SetFont, fs, font, 13, "") then pcall(fs.SetFont, fs, T.FONT, 13, "") end
    if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
    fs:SetTextColor(0.08, 0.08, 0.09)
    fs:SetText(text or "")
    fs:SetPoint("CENTER")
    fs:SetJustifyH("CENTER")
    b:SetFontString(fs)
    b.label = fs
    local function paint(self)
        local c = (self.hover and self.enabled ~= false) and colorHi or color
        local a = self.enabled == false and 0.35 or 1
        self.bg:SetColorTexture(c[1], c[2], c[3], a)
    end
    function b:SetUsable(on)
        self.enabled = on and true or false
        if on then self:Enable() else self:Disable() end
        paint(self)
    end
    b:SetScript("OnEnter", function(self)
        self.hover = true; paint(self)
        if self.tip then T.ShowTip(self, { self.label:GetText() or "", self.tip }) end
    end)
    b:SetScript("OnLeave", function(self) self.hover = false; paint(self); T.HideTip() end)
    paint(b)
    return b
end

-- The "product photo": the item's icon at its own size on the card, a soft
-- glow behind it and a thin frame, both in the item's rarity colour.
UI.GLOW = "Interface\\AddOns\\Craftline\\media\\Glow"
function UI.Tile(parent, w, h, iconSize)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.glow = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    f.glow:SetTexture(UI.GLOW)
    f.glow:SetSize(iconSize * 1.9, iconSize * 1.9)
    f.glow:SetPoint("CENTER")
    f.edge = f:CreateTexture(nil, "BORDER")
    f.edge:SetSize(iconSize + 2, iconSize + 2)
    f.edge:SetPoint("CENTER")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(iconSize, iconSize)
    f.icon:SetPoint("CENTER")
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    -- ribbon in the corner ("Bestseller")
    f.ribbon = CreateFrame("Frame", nil, f)
    f.ribbon:SetPoint("TOPLEFT", 0, 0)
    f.ribbon:SetSize(70, 16)
    local rb = f.ribbon:CreateTexture(nil, "ARTWORK")
    rb:SetAllPoints()
    local r = UI.S.ribbon
    rb:SetColorTexture(r[1], r[2], r[3], 1)
    f.ribbon.text = ns.Theme.Text(f.ribbon, ns.L.BESTSELLER, 10, { 1, 1, 1 })
    f.ribbon.text:SetPoint("CENTER")
    f.ribbon:Hide()
    -- uncommon and better: glow and frame in the rarity colour; poor and common: quiet grey
    function f:SetQuality(q)
        q = q or 1
        if q >= 2 then
            local c = ns.Catalog.QualityRGB(q)
            self.glow:SetVertexColor(c[1], c[2], c[3], 0.55)
            self.edge:SetColorTexture(c[1], c[2], c[3], 1)
        else
            self.glow:SetVertexColor(0.62, 0.68, 0.80, 0.22)
            self.edge:SetColorTexture(0.30, 0.32, 0.37, 1)
        end
    end
    f:SetQuality(1)
    function f:SetIcon(tex) self.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark") end
    return f
end

-- the recipe's item or enchant in the game tooltip, extra lines below
function UI.RecipeTip(owner, def, extra)
    local tip = _G.GameTooltip
    if not (tip and def) then return end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    local ok = false
    if def.item then
        ok = pcall(tip.SetHyperlink, tip, "item:" .. def.item)
    elseif def.spell then
        if tip.SetSpellByID then ok = pcall(tip.SetSpellByID, tip, def.spell) end
        if not ok then ok = pcall(tip.SetHyperlink, tip, "enchant:" .. def.spell) end
    end
    if not ok then tip:AddLine((ns.Catalog.Info(nil, def))) end
    for _, line in ipairs(extra or {}) do tip:AddLine(line, 1, 1, 1, true) end
    tip:Show()
end

function UI.ItemTip(owner, id, extra)
    local tip = _G.GameTooltip
    if not (tip and id) then return end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    pcall(tip.SetHyperlink, tip, "item:" .. id)
    for _, line in ipairs(extra or {}) do tip:AddLine(line, 1, 1, 1, true) end
    tip:Show()
end

function UI.ItemName(id)
    local name, q = ns.ItemInfo(id)
    local icon = ns.ItemInstant(id)
    return name or ("#" .. tostring(id)), q or 1, icon
end

function UI.Whisper(name)
    if not name or name == "" then return end
    if _G.ChatFrame_SendTell then ns.Call(_G.ChatFrame_SendTell, name) end
end

---------------------------------------------------------------------------
-- A scrolling list with an icon in front and fixed columns.
-- cols: { { x, width, justify }, ... }; rows: { { cells, icon, onClick, selected, onEnter }, ... }
---------------------------------------------------------------------------
function UI.List(parent, cols, visible, withIcon)
    local T = ns.Theme
    local ROW_H = UI.ROW_H
    local list = CreateFrame("Frame", nil, parent)
    list.rows, list.data, list.offset, list.visible = {}, {}, 0, visible
    for i = 1, visible do
        local r = CreateFrame("Button", nil, list)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
        r.bg = T.Fill(r, "card")
        r.bg:SetAlpha(0)
        if withIcon then
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(ROW_H - 4, ROW_H - 4)
            r.icon:SetPoint("LEFT", 6, 0)
            r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
        r.cells = {}
        for c, col in ipairs(cols) do
            local fs = T.Text(r, "", 12)
            fs:SetPoint("LEFT", col[1], 0)
            fs:SetWidth(col[2])
            fs:SetJustifyH(col[3] or "LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
            r.cells[c] = fs
        end
        r:SetScript("OnClick", function(self) if self.item and self.item.onClick then self.item.onClick(self.item) end end)
        r:SetScript("OnEnter", function(self)
            if self.item and (self.item.onClick or self.item.onEnter) then self.bg:SetAlpha(1) end
            if self.item and self.item.onEnter then self.item.onEnter(self) end
        end)
        r:SetScript("OnLeave", function(self)
            self.bg:SetAlpha(self.item and self.item.selected and 1 or 0)
            T.HideTip()
        end)
        list.rows[i] = r
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, #self.data - self.visible)
        self.offset = math.min(max, math.max(0, self.offset - delta * 3))
        self:Draw()
    end)
    function list:SetData(data, keepOffset)
        self.data = data or {}
        if not keepOffset then self.offset = 0 end
        self.offset = math.min(self.offset, math.max(0, #self.data - self.visible))
        self:Draw()
    end
    function list:Draw()
        for i, r in ipairs(self.rows) do
            local item = self.data[i + self.offset]
            r.item = item
            if item then
                for c, fs in ipairs(r.cells) do fs:SetText(item.cells[c] or "") end
                if r.icon then
                    r.icon:SetTexture(item.icon)
                    r.icon:SetShown(item.icon ~= nil)
                end
                r.bg:SetAlpha(item.selected and 1 or 0)
                r:Show()
            else
                r:Hide()
            end
        end
    end
    return list
end

function UI.Header(parent, cols, labels)
    local T = ns.Theme
    local h = CreateFrame("Frame", nil, parent)
    h:SetHeight(16)
    for i, col in ipairs(cols) do
        local fs = T.Caption(h, labels[i] or "")
        fs:SetPoint("LEFT", col[1], 0)
        fs:SetWidth(col[2])
        fs:SetJustifyH(col[3] or "LEFT")
    end
    return h
end

-- An input with a grey hint while empty
function UI.Input(parent, width, hint)
    local T, C = ns.Theme, ns.Theme.C
    local box = T.Input(parent, width, 24)
    local fs = T.Text(box, hint or "", 12, C.faint)
    fs:SetPoint("LEFT", 9, 0)
    local function refresh() fs:SetShown((box:GetText() or "") == "" and not box.focused) end
    box:HookScript("OnEditFocusGained", function() box.focused = true; refresh() end)
    box:HookScript("OnEditFocusLost", function() box.focused = false; refresh() end)
    box:HookScript("OnTextChanged", refresh)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box.Refresh = refresh
    return box
end

-- A small window with one line of text input (reviews).
local dialog
function UI.TextDialog(title, hint, text, onOk)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    if not dialog then
        dialog = T.Window(420, 120, "dialogPos", "FULLSCREEN_DIALOG")
        dialog.hint = T.Text(dialog, "", 11, C.muted)
        dialog.hint:SetPoint("TOPLEFT", 12, -38)
        dialog.hint:SetWidth(396)
        dialog.box = T.Input(dialog, 396, 24)
        dialog.box:SetPoint("TOPLEFT", 12, -58)
        dialog.box:SetScript("OnEscapePressed", function() dialog:Hide() end)
        dialog.ok = T.FlatButton(dialog, L.OK, 90, 22)
        dialog.ok:SetPrimary(true)
        dialog.ok:SetPoint("BOTTOMRIGHT", -12, 8)
        dialog.ok:SetScript("OnClick", function()
            if dialog.onOk then dialog.onOk(dialog.box:GetText() or "") end
            dialog:Hide()
        end)
        dialog.box:SetScript("OnEnterPressed", function() dialog.ok:Click() end)
    end
    dialog:SetSubtitle(title)
    dialog.hint:SetText(hint or "")
    dialog.box:SetText(text or "")
    dialog.onOk = onOk
    dialog:RestorePosition("CENTER", 0, 80)
    dialog:Show()
    dialog.box:SetFocus()
end

---------------------------------------------------------------------------
-- ESC: closes the product window first, then the shop.
-- The game closes every frame named in UISpecialFrames on ESC; only the
-- topmost Craftline window is in that list at any time. The list is changed
-- a frame later, never while the game is going through it.
---------------------------------------------------------------------------
local escFrames = {}   -- in order: shop window, product window

local function updateEsc()
    local list = _G.UISpecialFrames
    if type(list) ~= "table" then return end
    for i = #list, 1, -1 do
        for _, f in ipairs(escFrames) do
            if list[i] == f.escName then table.remove(list, i); break end
        end
    end
    for i = #escFrames, 1, -1 do
        local f = escFrames[i]
        if f:IsShown() then
            list[#list + 1] = f.escName
            return
        end
    end
end

local function updateEscSoon()
    local after = _G.C_Timer and _G.C_Timer.After
    if after then after(0, updateEsc) else updateEsc() end
end

function UI.EscClose(frame)
    local name = frame.GetName and frame:GetName()
    if type(name) ~= "string" then return end
    frame.escName = name
    escFrames[#escFrames + 1] = frame
    frame:HookScript("OnShow", updateEscSoon)
    frame:HookScript("OnHide", updateEscSoon)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function fillTex(frame, c, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return t
end

-- Hover background behind the text. (The game's HIGHLIGHT layer is drawn
-- on top of everything and would cover the text.)
local function hoverFill(frame, c)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    t:SetAllPoints()
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    t:Hide()
    frame:HookScript("OnEnter", function() t:Show() end)
    frame:HookScript("OnLeave", function() t:Hide() end)
    return t
end

-- a link in the top bar: small grey line over a bold line
local function headerLink(parent, onClick)
    local T = ns.Theme
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(104, 36)
    b.hl = hoverFill(b, { 1, 1, 1, 0.08 })
    b.small = T.Text(b, "", 10, { 0.75, 0.78, 0.84 })
    b.small:SetPoint("TOPLEFT", 6, -3)
    b.big = T.Text(b, "", 12, { 1, 1, 1 })
    b.big:SetPoint("TOPLEFT", 6, -17)
    b:SetScript("OnClick", onClick)
    function b:Set(small, big, on)
        self.small:SetText(small or "")
        self.big:SetText(big or "")
        local c = on and UI.S.gold or { 1, 1, 1 }
        self.big:SetTextColor(c[1], c[2], c[3])
    end
    return b
end

local function build()
    local T, L = ns.Theme, ns.L
    T.Apply()
    win = T.Window(UI.WIDTH, UI.HEIGHT, "windowPos", "HIGH", "CraftlineWindow")
    UI.EscClose(win)
    win:SetSubtitle(ns.version ~= "dev" and ns.version or nil)

    -- top bar: logo, search, links, cart
    local bar = CreateFrame("Frame", nil, win)
    bar:SetPoint("TOPLEFT", 1, -29)
    bar:SetPoint("TOPRIGHT", -1, -29)
    bar:SetHeight(46)
    fillTex(bar, UI.S.bar)
    local home = CreateFrame("Button", nil, bar)
    home:SetSize(184, 46)
    home:SetPoint("LEFT", 6, 0)
    local logo = home:CreateTexture(nil, "ARTWORK")
    logo:SetSize(30, 30)
    logo:SetPoint("LEFT", 4, 0)
    logo:SetTexture(T.LOGO)
    local word = T.Text(home, "Craftline", 20, { 1, 1, 1 })
    word:SetPoint("LEFT", logo, "RIGHT", 7, 1)
    local tag = T.Text(home, L.SHOP_TAGLINE, 9, UI.S.gold)
    tag:SetPoint("TOPLEFT", word, "BOTTOMLEFT", 1, 0)
    -- stays inside the logo area, never runs into the search field
    tag:SetWidth(146)
    if tag.SetWordWrap then tag:SetWordWrap(false) end
    home:SetScript("OnClick", function()
        if ns.Shop then ns.Shop.Reset() end
        UI.Show("shop")
    end)

    UI.search = UI.Input(bar, 150, L.SEARCH_HINT)
    UI.search:SetHeight(30)
    UI.search:SetPoint("LEFT", home, "RIGHT", 12, 0)
    UI.search:HookScript("OnTextChanged", function(self)
        if ns.Shop then ns.Shop.SetSearch(self:GetText() or "") end
    end)
    UI.search:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        UI.Show("shop")
    end)
    local go = UI.ShopButton(bar, "", 34, 30, UI.S.gold, UI.S.goldHi)
    go:SetPoint("LEFT", UI.search, "RIGHT", 0, 0)
    local lens = go:CreateTexture(nil, "ARTWORK")
    lens:SetSize(16, 16)
    lens:SetPoint("CENTER")
    lens:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    lens:SetVertexColor(0.1, 0.1, 0.1)
    go:SetScript("OnClick", function() UI.search:ClearFocus(); UI.Show("shop") end)

    UI.links = {}
    local x = -8
    local widths = { cart = 96, crafters = 82, sales = 94, orders = 124, lists = 96 }
    for _, id in ipairs({ "cart", "crafters", "sales", "orders", "lists" }) do
        local b = headerLink(bar, function() UI.Show(id) end)
        b:SetWidth(widths[id])
        if id == "cart" then
            b.cartIcon = b:CreateTexture(nil, "ARTWORK")
            b.cartIcon:SetSize(26, 26)
            b.cartIcon:SetPoint("LEFT", 4, 0)
            b.cartIcon:SetTexture(T.LOGO)
            b.count = T.Text(b, "0", 13, UI.S.gold)
            b.count:SetPoint("TOP", b.cartIcon, "TOP", 4, 6)
            b.small:ClearAllPoints(); b.small:SetPoint("TOPLEFT", 34, -3)
            b.big:ClearAllPoints(); b.big:SetPoint("TOPLEFT", 34, -17)
        end
        b:SetPoint("RIGHT", x, 0)
        x = x - widths[id] - 2
        UI.links[id] = b
    end

    -- category bar
    local nav = CreateFrame("Frame", nil, win)
    nav:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
    nav:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    nav:SetHeight(26)
    fillTex(nav, UI.S.nav)
    UI.nav = {}
    local nx = 8
    for _, cat in ipairs(ns.Catalog.CATEGORIES) do
        local b = CreateFrame("Button", nil, nav)
        b:SetHeight(26)
        hoverFill(b, UI.S.navHi)
        b.text = T.Text(b, L["CAT_" .. cat], 12, { 1, 1, 1 })
        b.text:SetPoint("CENTER")
        local w = math.max(50, (tonumber((b.text:GetStringWidth())) or 60) + 18)
        b:SetWidth(w)
        b:SetPoint("LEFT", nx, 0)
        nx = nx + w
        b:SetScript("OnClick", function()
            if ns.Shop then ns.Shop.SetCategory(cat) end
            UI.Show("shop")
        end)
        UI.nav[cat] = b
    end
    -- writs, after a thin line
    local sep = nav:CreateTexture(nil, "ARTWORK")
    sep:SetSize(1, 14)
    sep:SetPoint("LEFT", nx + 4, 0)
    sep:SetColorTexture(1, 1, 1, 0.35)
    local wb = CreateFrame("Button", nil, nav)
    wb:SetHeight(26)
    hoverFill(wb, UI.S.navHi)
    wb.text = T.Text(wb, L.NAV_WRITS, 12, UI.S.gold)
    wb.text:SetPoint("CENTER")
    local ww = math.max(60, (tonumber((wb.text:GetStringWidth())) or 70) + 18)
    wb:SetWidth(ww)
    wb:SetPoint("LEFT", nx + 9, 0)
    wb:SetScript("OnClick", function() UI.Show("writs") end)
    UI.navWrits = wb
    -- the recipe finder (RecipesUI.lua), right after the writs
    local rb = CreateFrame("Button", nil, nav)
    rb:SetHeight(26)
    hoverFill(rb, UI.S.navHi)
    rb.text = T.Text(rb, L.NAV_RECIPES, 12, UI.S.gold)
    rb.text:SetPoint("CENTER")
    rb:SetWidth(math.max(60, (tonumber((rb.text:GetStringWidth())) or 70) + 18))
    rb:SetPoint("LEFT", wb, "RIGHT", 0, 0)
    rb:SetScript("OnClick", function() UI.Show("recipes") end)
    UI.navRecipes = rb
    win.status = T.Text(nav, "", 11, { 0.75, 0.78, 0.84 })
    win.status:SetPoint("RIGHT", -10, 0)
    win.status:SetPoint("LEFT", rb, "RIGHT", 8, 0)
    win.status:SetJustifyH("RIGHT")
    if win.status.SetWordWrap then win.status:SetWordWrap(false) end

    for _, id in ipairs(UI.order) do
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", 0, -UI.TOP)
        page:SetPoint("BOTTOMRIGHT", 0, 0)
        UI.pages[id].build(page)
        page:Hide()
        pages[id] = page
    end
end

local function statusLine()
    local L, C = ns.L, ns.Theme.C
    local parts = {}
    if not ns.Price.Available() then parts[#parts + 1] = UI.Colored(L.NO_PRICE_ADDON_STATUS, C.warn) end
    if not ns.Comm.Channel() then
        parts[#parts + 1] = L.STATUS_SOLO
    else
        local n = 0
        for _ in pairs(ns.Sync.Peers()) do n = n + 1 end
        parts[#parts + 1] = string.format(L.STATUS_GROUP, n)
    end
    if ns.Comm.Pending() > 0 then parts[#parts + 1] = string.format(L.STATUS_SENDING, ns.Comm.Pending()) end
    return table.concat(parts, "  ·  ")
end

local function renderBar()
    local L = ns.L
    local me = ns.Bare((ns.Me()))
    local open = 0
    for _, o in ipairs(ns.Orders.ForBuyer()) do if ns.Orders.IsOpen(o) then open = open + 1 end end
    UI.links.orders:Set(string.format(L.HELLO, me), L.TAB_ORDERS .. (open > 0 and (" (" .. open .. ")") or ""), UI.tab == "orders")
    local waiting = ns.Orders.Waiting()
    UI.links.sales:Set(L.FOR_CRAFTERS, L.TAB_SALES .. (waiting > 0 and (" (" .. waiting .. ")") or ""), UI.tab == "sales")
    UI.links.crafters:Set(L.WHO_CAN, L.TAB_CRAFTERS, UI.tab == "crafters")
    UI.links.lists:Set(L.LISTS_SMALL, L.TAB_LISTS, UI.tab == "lists")
    local n = ns.Cart and ns.Cart.Count() or 0
    UI.links.cart:Set("", L.TAB_CART, UI.tab == "cart")
    UI.links.cart.count:SetText(tostring(n))
    local cat = ns.Shop and ns.Shop.filter.category
    for c, b in pairs(UI.nav) do
        local on = UI.tab == "shop" and c == cat
        local col = on and UI.S.gold or { 1, 1, 1 }
        b.text:SetTextColor(col[1], col[2], col[3])
    end
    if UI.navWrits then
        local c = UI.tab == "writs" and { 1, 1, 1 } or UI.S.gold
        UI.navWrits.text:SetTextColor(c[1], c[2], c[3])
    end
    if UI.navRecipes then
        local c = UI.tab == "recipes" and { 1, 1, 1 } or UI.S.gold
        UI.navRecipes.text:SetTextColor(c[1], c[2], c[3])
    end
end

function UI.Render()
    if not (win and win:IsShown()) then return end
    for _, id in ipairs(UI.order) do
        local on = id == UI.tab
        pages[id]:SetShown(on)
        if on then UI.pages[id].render(pages[id]) end
    end
    renderBar()
    win.status:SetText(statusLine())
end

-- re-renders at most every half second (lots of item info arrives at once)
local pending = false
function UI.RenderSoon()
    if pending or not UI.IsShown() then return end
    pending = true
    local after = _G.C_Timer and _G.C_Timer.After
    if after then
        after(0.5, function() pending = false; UI.Render() end)
    else
        pending = false
        UI.Render()
    end
end

function UI.Show(tab)
    if not win then build() end
    if tab then UI.tab = tab end
    if not win:IsShown() then
        win:RestorePosition("CENTER", 0, 40)
        win:Show()
        -- price snapshot for foreverline.de (at most every 10 minutes)
        if ns.Snapshot then ns.Snapshot.Update(false) end
    end
    UI.Render()
end

function UI.Hide() if win then win:Hide() end end
function UI.IsShown() return win and win:IsShown() and true or false end
function UI.Toggle() if UI.IsShown() then UI.Hide() else UI.Show() end end

function UI.Restyle()
    ns.Theme.Apply()
    UI.Render()
    if ns.Shop then ns.Shop.Render() end
end
