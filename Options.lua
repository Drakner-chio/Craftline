local _, ns = ...

-- Minimap button, the minimap's addon menu (compartment) and a page in the
-- game's settings (Esc → Options → AddOns → Craftline).
local O = {}
ns.Options = O

-- left: shop · right: sales (orders for you as crafter)
function ns.HandleClick(which)
    if which == "RightButton" then
        if ns.UI.IsShown() and ns.UI.tab == "sales" then ns.UI.Hide() else ns.UI.Show("sales") end
    else
        if ns.UI.IsShown() and ns.UI.tab == "shop" then ns.UI.Hide() else ns.UI.Show("shop") end
    end
end

local function ButtonTooltip(owner)
    local L, T = ns.L, ns.Theme
    local lines = { "Craftline", L.MINIMAP_TIP }
    local n = ns.Orders.Waiting()
    if n > 0 then lines[#lines + 1] = string.format(L.WAITING_TIP, n) end
    T.ShowTip(owner, lines)
end

-- the minimap's addon menu (TOC: AddonCompartmentFunc)
function Craftline_OnCompartmentClick(_, which) ns.HandleClick(which) end
function Craftline_OnCompartmentEnter(_, owner) ButtonTooltip(owner) end
function Craftline_OnCompartmentLeave() ns.Theme.HideTip() end

---------------------------------------------------------------------------
-- Minimap button: drag it round the minimap
---------------------------------------------------------------------------
local button

local function Position()
    local minimap = _G.Minimap
    local angle = math.rad(ns.db.minimapAngle or 160)
    local radius = (minimap:GetWidth() / 2) + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function BuildButton()
    local minimap = _G.Minimap
    if button or not minimap then return end
    -- a global name like Syncline's, so minimap button collectors (EllesmereUI,
    -- MinimapButtonBag, SexyMap, ...) can find and gather it
    local b = CreateFrame("Button", "CraftlineMinimapButton", minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetTexture(ns.Theme.LOGO)
    icon:SetPoint("TOPLEFT", 6, -5)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    b:SetScript("OnClick", function(_, which) ns.HandleClick(which) end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = minimap:GetEffectiveScale()
            ns.db.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
            Position()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", ButtonTooltip)
    b:SetScript("OnLeave", function() ns.Theme.HideTip() end)
    button = b
    Position()
end

function ns.UpdateMinimapButton()
    if not ns.db then return end
    if ns.db.minimapButton and not button then BuildButton() end
    if button then button:SetShown(ns.db.minimapButton and true or false) end
end
function O.MinimapButton() return button end

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------
-- a switch: name, help line, on/off button in the look
local function Switch(parent, y, label, help, key, after)
    local T, C = ns.Theme, ns.Theme.C
    local L = ns.L
    local name = T.Text(parent, label, 13)
    name:SetPoint("TOPLEFT", 16, y)
    local note = T.Text(parent, help, 11, C.muted)
    note:SetPoint("TOPLEFT", 16, y - 17)
    note:SetWidth(470)
    local b = T.FlatButton(parent, "", 64, 22)
    b:SetPoint("TOPLEFT", 500, y + 2)
    local function refresh()
        local on = ns.db[key] and true or false
        b:SetText(on and L.ON or L.OFF)
        b:SetPrimary(on)
    end
    b:SetScript("OnClick", function()
        ns.db[key] = not ns.db[key]
        refresh()
        if after then after() end
    end)
    b.Refresh = refresh
    refresh()
    return b
end

function O.Build(panel)
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    T.Apply()
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetSize(40, 40)
    logo:SetPoint("TOPLEFT", 16, -12)
    logo:SetTexture(T.LOGO)
    local title = T.Text(panel, "|cff" .. T.ACCENT_HEX .. "Craftline|r  |cff9aa0aa" .. ns.version .. "|r", 20)
    title:SetPoint("LEFT", logo, "RIGHT", 10, 0)
    local note = T.Text(panel, L.SETTINGS_NOTE, 13, C.muted)
    note:SetPoint("TOPLEFT", 16, -64)
    note:SetWidth(560)
    note:SetWordWrap(true)

    local open = T.FlatButton(panel, L.OPEN_WINDOW, 150, 24)
    open:SetPrimary(true)
    open:SetPoint("TOPLEFT", 16, -100)
    open:SetScript("OnClick", function()
        if _G.SettingsPanel and _G.HideUIPanel then _G.HideUIPanel(_G.SettingsPanel) end
        ns.UI.Show()
    end)

    local switches = {}
    local y = -144
    local function add(label, help, key, after)
        switches[#switches + 1] = Switch(panel, y, label, help, key, after)
        y = y - 46
    end
    add(L.OPT_MINIMAP, L.OPT_MINIMAP_HELP, "minimapButton", ns.UpdateMinimapButton)
    add(L.OPT_NOTIFY, L.OPT_NOTIFY_HELP, "notify")
    add(L.OPT_CDNOTIFY, L.OPT_CDNOTIFY_HELP, "cdNotify")
    add(L.OPT_OWNLOOK, L.OPT_OWNLOOK_HELP, "ownLook", function()
        ns.db.look = ns.db.ownLook and "own" or "auto"
        ns.UI.Restyle()
    end)
    O.switches = switches

    -- price source: click to go through Automatic and the loaded addons
    local pname = T.Text(panel, L.OPT_PRICES, 13)
    pname:SetPoint("TOPLEFT", 16, y)
    local pnote = T.Text(panel, "", 11, C.muted)
    pnote:SetPoint("TOPLEFT", 16, y - 17)
    pnote:SetWidth(470)
    pnote:SetWordWrap(true)
    local pb = T.FlatButton(panel, "", 140, 22)
    pb:SetPoint("TOPLEFT", 424, y + 2)
    local function choices()
        local list = { { key = nil, name = L.PRICE_AUTO } }
        for _, s in ipairs(ns.Price.SOURCES) do
            if s.ok() then list[#list + 1] = s end
        end
        return list
    end
    local function refresh()
        local list, names, current = choices(), {}, nil
        for i, s in ipairs(list) do
            if i > 1 then names[#names + 1] = s.name end
            if s.key == ns.db.priceSource then current = s end
        end
        pb:SetText((current or list[1]).name)
        pnote:SetText(string.format(L.OPT_PRICES_HELP, #names > 0 and table.concat(names, ", ") or L.NO_PRICE_ADDON))
    end
    pb:SetScript("OnClick", function()
        local list, at = choices(), 1
        for i, s in ipairs(list) do if s.key == ns.db.priceSource then at = i end end
        ns.db.priceSource = list[at % #list + 1].key
        refresh()
        ns.UI.RenderSoon()
    end)
    pb.Refresh = refresh
    refresh()
    switches[#switches + 1] = pb
end

function O.Register()
    local settings = _G.Settings
    if not (settings and settings.RegisterCanvasLayoutCategory and settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    local built = false
    panel:SetScript("OnShow", function(self)
        if not built then built = true; O.Build(self) end
        for _, s in ipairs(O.switches or {}) do s.Refresh() end
    end)
    local ok, category = pcall(settings.RegisterCanvasLayoutCategory, panel, "Craftline")
    if ok and category then
        pcall(settings.RegisterAddOnCategory, category)
        O.category = category
    end
end

function O.Open()
    local settings = _G.Settings
    if O.category and settings and settings.OpenToCategory then
        local id = O.category.GetID and O.category:GetID() or O.category.ID
        ns.Call(settings.OpenToCategory, id)
    end
end
