local _, ns = ...

-- The main window: Shop, My orders, Sales (crafter's side), Crafters.
-- Pages live in Shop.lua and OrdersUI.lua; this file has the window,
-- the tabs and the shared bits (lists with icons, tooltips, a text dialog).
local UI = {}
ns.UI = UI
UI.tab = "shop"

UI.WIDTH, UI.HEIGHT = 800, 560
UI.ROW_H = 22
local win, tabs, pages = nil, {}, {}
UI.pages = {}   -- id -> { label, build, render }, filled by the page files
UI.order = { "shop", "orders", "sales", "crafters" }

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
UI.STAR = STAR

function UI.Stars(avg, count)
    if not avg then return "" end
    return string.format("%s%.1f |cff9aa0aa(%d)|r", STAR, avg, count or 0)
end

function UI.Prime()
    return UI.Colored(ns.L.PRIME, ns.Theme.C.accent)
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
        ok = pcall(tip.SetHyperlink, tip, "enchant:" .. def.spell)
        if not ok and tip.SetSpellByID then ok = pcall(tip.SetSpellByID, tip, def.spell) end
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
    local name, _, q = ns.Call(_G.GetItemInfo, id)
    name = ns.Str(name)
    local icon = ns.Plain(select(5, ns.Call(_G.GetItemInfoInstant or function() end, id)))
    return name or ("#" .. tostring(id)), ns.Num(q) or 1, icon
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
        dialog = T.Window(420, 120, "dialogPos", "DIALOG")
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
-- Window
---------------------------------------------------------------------------
local function tabLabel(id)
    local L = ns.L
    local p = UI.pages[id]
    local label = L[p.label]
    if id == "sales" then
        local n = ns.Orders.Waiting()
        if n > 0 then label = label .. " (" .. n .. ")" end
    end
    return label
end

local function build()
    local T = ns.Theme
    T.Apply()
    win = T.Window(UI.WIDTH, UI.HEIGHT, "windowPos")
    win:SetSubtitle(ns.version ~= "dev" and ns.version or nil)
    local x = 12
    for _, id in ipairs(UI.order) do
        local p = UI.pages[id]
        local b = T.FlatButton(win, "", 130, 22)
        b:SetPoint("TOPLEFT", x, -36)
        b:SetScript("OnClick", function() UI.Show(id) end)
        tabs[id] = b
        x = x + 134
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", 0, -62)
        page:SetPoint("BOTTOMRIGHT", 0, 0)
        p.build(page)
        page:Hide()
        pages[id] = page
    end
    win.status = T.Text(win, "", 11, T.C.muted)
    win.status:SetPoint("TOPRIGHT", -40, -41)
    win.status:SetJustifyH("RIGHT")
end

local function statusLine()
    local L, C = ns.L, ns.Theme.C
    local parts = {}
    if not ns.Price.Available() then parts[#parts + 1] = UI.Colored(L.NO_AUCTIONATOR, C.warn) end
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

function UI.Render()
    if not (win and win:IsShown()) then return end
    for _, id in ipairs(UI.order) do
        local on = id == UI.tab
        pages[id]:SetShown(on)
        tabs[id]:SetText(tabLabel(id))
        tabs[id]:SetPrimary(on)
        if on then UI.pages[id].render(pages[id]) end
    end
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
