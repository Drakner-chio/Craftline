local ADDON, ns = ...

-- Craftline's look, the same as Syncline, Sideline, Paceline and Gatherline: near-black
-- panels with hairline edges, white text, one light blue accent, small
-- uppercase captions. With a skin it takes the skin's look, like Syncline's
-- strip: EllesmereUI (with EUI-RestedXP's card settings), ElvUI, RestedXP's
-- active theme – in that order – else our own. /crl look switches.
local T = {}
ns.Theme = T

T.NAME = "Craftline"
T.LOGO = "Interface\\AddOns\\" .. tostring(ADDON) .. "\\media\\Logo"
T.FONT = "Fonts\\ARIALN.TTF"   -- in every client, every language's letters
T.ACCENT_HEX = "4fc3f7"

local C = {
    win       = { 0.051, 0.056, 0.067, 0.96 },
    head      = { 0.035, 0.039, 0.047, 1 },
    card      = { 0.078, 0.084, 0.098, 1 },
    cardHi    = { 0.098, 0.106, 0.122, 1 },
    line      = { 0.14, 0.15, 0.17, 1 },
    edge      = { 0.19, 0.20, 0.23, 1 },
    btn       = { 0.12, 0.13, 0.15, 1 },
    btnHi     = { 0.17, 0.18, 0.21, 1 },
    btnEdge   = { 0.24, 0.25, 0.29, 1 },
    accent    = { 0.31, 0.765, 0.969, 1 },
    accentHi  = { 0.50, 0.85, 1.0, 1 },
    accentDim = { 0.12, 0.30, 0.40, 1 },
    good      = { 0.36, 0.85, 0.48 },
    bad       = { 0.86, 0.36, 0.36 },
    warn      = { 0.95, 0.72, 0.30 },
    text      = { 0.93, 0.94, 0.96 },
    muted     = { 0.58, 0.61, 0.67 },
    faint     = { 0.42, 0.45, 0.50 },
    dark      = { 0.04, 0.05, 0.05 },
}
T.C = C

-- every widget registers here so a new look reaches all of them
local fonts, fills, borders, buttons = {}, {}, {}, {}

local function Upper(s)
    return (s:upper():gsub("ä", "Ä"):gsub("ö", "Ö"):gsub("ü", "Ü"))
end
T.Upper = Upper

local function rgba(c) return c[1], c[2], c[3], c[4] or 1 end

-- role: a key of C, so the colour follows the look
local function Fill(frame, role, layer, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -8)
    t:SetAllPoints()
    t:SetColorTexture(rgba(C[role]))
    fills[#fills + 1] = { tex = t, role = role }
    return t
end

-- Hairline edges (1 pixel each side)
local function Border(frame, role)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetColorTexture(rgba(C[role]))
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(1)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(1)
        end
        edges[#edges + 1] = t
    end
    function frame:SetEdgeColor(c) for _, e in ipairs(edges) do e:SetColorTexture(rgba(c)) end end
    borders[#borders + 1] = { frame = frame, role = role }
    return edges
end

---------------------------------------------------------------------------
-- The look
---------------------------------------------------------------------------
local function RGBA(c, a)
    if type(c) ~= "table" then return nil end
    local r, g, b = c.r or c[1], c.g or c[2], c.b or c[3]
    if type(r) ~= "number" then return nil end
    return { r, g, b, a or c.a or c[4] or 1 }
end

local OWN = {
    kind = "own", font = T.FONT, flags = "",
    win = { 0.051, 0.056, 0.067, 0.96 }, edge = { 0.19, 0.20, 0.23, 1 },
    accent = { 0.31, 0.765, 0.969, 1 },
}

local function EUIStyle(E)
    local font
    if type(E.GetFontPath) == "function" then
        local ok, p = pcall(E.GetFontPath, nil)
        if ok and type(p) == "string" then font = p end
    end
    font = font or "Interface\\AddOns\\EUI-RestedXP\\Fonts\\Expressway.ttf"
    local db = type(_G.EUIRestedxPCache) == "table" and _G.EUIRestedxPCache or {}
    return {
        kind = "eui", font = font, flags = "OUTLINE", shadow = true,
        win = { 0, 0, 0, math.max(0.82, (db.rxpFlCardA or 65) / 100) },
        edge = { db.rxpFlBorderR or 1, db.rxpFlBorderG or 1, db.rxpFlBorderB or 1, math.max(0.16, db.rxpFlBorderA or 0.07) },
        accent = RGBA(E.ELLESMERE_GREEN) or { 0.05, 0.82, 0.62, 1 },
        label = { db.rxpFlStepColR or 0.91, db.rxpFlStepColG or 0.64, db.rxpFlStepColB or 0.24, 1 },
    }
end

local function ElvStyle()
    local ok, E = pcall(function() return unpack(_G.ElvUI) end)
    local m = ok and type(E) == "table" and E.media
    if type(m) ~= "table" then return nil end
    return {
        kind = "elvui", font = type(m.normFont) == "string" and m.normFont or T.FONT, flags = "",
        win = RGBA(m.backdropfadecolor) or RGBA(m.backdropcolor, 0.9) or OWN.win,
        edge = RGBA(m.bordercolor) or OWN.edge,
        accent = RGBA(m.rgbvaluecolor) or OWN.accent,
    }
end

local function RXPStyle()
    local rxp = _G.RXP
    local th = type(rxp) == "table" and (rxp.activeTheme or rxp.colors)
    if type(th) ~= "table" or type(th.background) ~= "table" then return nil end
    local accent = RGBA(th.mapPins, 1) or RGBA(th.bottomFrameHighlight, 1)
    return {
        kind = "rxp", font = (type(th.font) == "string" and th.font) or (type(rxp.font) == "string" and rxp.font) or T.FONT,
        flags = "",
        win = RGBA(th.background, 0.94) or OWN.win,
        edge = accent and { accent[1], accent[2], accent[3], 0.35 } or OWN.edge,
        accent = accent or OWN.accent,
    }
end

-- The look to use now: setting "auto" (default) or "own".
function T.Style()
    local mode = ns.db and ns.db.look or "auto"
    if mode ~= "own" then
        if type(_G.EllesmereUI) == "table" then
            local ok, st = pcall(EUIStyle, _G.EllesmereUI)
            if ok and st then return st end
        end
        if type(_G.ElvUI) == "table" then
            local st = ElvStyle()
            if st then return st end
        end
        local st = RXPStyle()
        if st then return st end
    end
    return OWN
end

local function lighter(c, by)
    return { math.min(1, c[1] + by), math.min(1, c[2] + by), math.min(1, c[3] + by), 1 }
end

local function SetFont(fs, size, style)
    if not (fs and fs.SetFont) then return end
    local ok = pcall(fs.SetFont, fs, style.font, size, style.flags)
    if not ok then pcall(fs.SetFont, fs, T.FONT, size, "") end
    if fs.SetShadowOffset then
        if style.shadow then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.8)
        else fs:SetShadowOffset(0, 0) end
    end
end

-- Puts the current look on every widget made so far.
function T.Apply()
    local st = T.Style()
    T.style = st
    -- the skin's colour, but always opaque: a shop full of text stays readable
    -- in front of the game world and of the shop page behind the product window
    C.win = { st.win[1], st.win[2], st.win[3], 1 }
    C.edge = st.edge
    C.accent = st.accent
    C.accentHi = lighter(st.accent, 0.18)
    C.accentDim = { st.accent[1] * 0.4, st.accent[2] * 0.4, st.accent[3] * 0.4, 1 }
    T.ACCENT_HEX = string.format("%02x%02x%02x", st.accent[1] * 255, st.accent[2] * 255, st.accent[3] * 255)
    if st.kind == "own" then
        C.card, C.head, C.line = { 0.078, 0.084, 0.098, 1 }, { 0.035, 0.039, 0.047, 1 }, { 0.14, 0.15, 0.17, 1 }
    else
        -- on a skin: lighter cards on the skin's background, hairlines in its edge colour
        C.card = { 1, 1, 1, 0.035 }
        C.head = { 0, 0, 0, 0.35 }
        C.line = { st.edge[1], st.edge[2], st.edge[3], math.min(1, (st.edge[4] or 1) * 0.8) }
    end
    for _, f in ipairs(fills) do f.tex:SetColorTexture(rgba(C[f.role])) end
    for _, b in ipairs(borders) do if b.frame.SetEdgeColor then b.frame:SetEdgeColor(C[b.role]) end end
    for _, f in ipairs(fonts) do SetFont(f.fs, f.size, st) end
    for _, b in ipairs(buttons) do b:Restyle() end
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------
-- Text in the look's font (text as given, already translated).
local function Text(parent, text, size, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    size = size or 13
    SetFont(fs, size, T.style or OWN)
    fonts[#fonts + 1] = { fs = fs, size = size }
    local c = color or C.text
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
end

-- Flat button: dark with a hairline edge, lighter on hover; b:SetPrimary(true)
-- paints it in the accent colour.
local function FlatButton(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 100, height or 22)
    b.bg = Fill(b, "btn")
    Border(b, "btnEdge")
    local fs = Text(b, "", 12)
    fs.size = 12
    fs:SetPoint("CENTER")
    fs:SetJustifyH("CENTER")
    b:SetFontString(fs)
    b.label = fs
    b:SetText(text or "")
    function b:Restyle()
        local hi = self.hover and self.enabled ~= false
        if self.primary then
            local ac = hi and C.accentHi or C.accent
            self.bg:SetColorTexture(ac[1], ac[2], ac[3], 1)
            self:SetEdgeColor(ac)
            local lum = 0.299 * ac[1] + 0.587 * ac[2] + 0.114 * ac[3]
            local st = T.style or OWN
            if lum > 0.55 then
                -- dark text on a light accent: an outline would smear it
                SetFont(fs, fs.size or 12, { font = st.font, flags = "" })
                fs:SetTextColor(C.dark[1], C.dark[2], C.dark[3])
            else
                SetFont(fs, fs.size or 12, st)
                fs:SetTextColor(1, 1, 1)
            end
        else
            SetFont(fs, fs.size or 12, T.style or OWN)
            self.bg:SetColorTexture(rgba(hi and C.btnHi or C.btn))
            self:SetEdgeColor(hi and C.accentDim or C.btnEdge)
            local tc = self.enabled == false and C.faint or C.text
            fs:SetTextColor(tc[1], tc[2], tc[3])
        end
    end
    function b:SetPrimary(on) self.primary = on and true or false; self:Restyle() end
    function b:SetHover(on) self.hover = on; self:Restyle() end
    function b:SetUsable(on)
        self.enabled = on and true or false
        if on then self:Enable() else self:Disable() end
        self:Restyle()
    end
    b:SetScript("OnEnter", function(self)
        self:SetHover(true)
        if self.tip then T.ShowTip(self, { self.label:GetText() or "", self.tip }) end
    end)
    b:SetScript("OnLeave", function(self) self:SetHover(false); T.HideTip() end)
    buttons[#buttons + 1] = b
    b:Restyle()
    return b
end

T.Fill, T.Border, T.Text, T.FlatButton = Fill, Border, Text, FlatButton

-- Tooltip: first line in the accent colour, the rest white and wrapped.
function T.ShowTip(owner, lines)
    local tip = _G.GameTooltip
    if not (tip and lines) then return end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    for i, line in ipairs(lines) do
        if i == 1 then tip:AddLine(tostring(line), C.accent[1], C.accent[2], C.accent[3])
        else tip:AddLine(tostring(line), 1, 1, 1, true) end
    end
    tip:Show()
end
function T.HideTip() if _G.GameTooltip then _G.GameTooltip:Hide() end end

-- A small spaced-out uppercase label
function T.Caption(parent, text)
    local fs = Text(parent, Upper(text or ""), 10, C.muted)
    return fs
end

-- A window: panel, header with logo, name and subtitle, a close cross; dragged
-- by the header, its place kept in CraftlineDB[posKey]. No global name.
function T.Window(width, height, posKey, strata, globalName)
    local f = CreateFrame("Frame", globalName, UIParent)
    f:SetSize(width, height)
    f:SetFrameStrata(strata or "HIGH")
    -- a click brings the window to the front of its layer
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    Fill(f, "win")
    Border(f, "edge")

    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(28)
    Fill(head, "head")
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() f:StartMoving() end)
    head:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, rel, x, y = f:GetPoint()
        if posKey and ns.db then ns.db[posKey] = { point, rel, x, y } end
    end)
    local line = head:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
    line:SetColorTexture(rgba(C.line))
    fills[#fills + 1] = { tex = line, role = "line" }

    local logo = head:CreateTexture(nil, "ARTWORK")
    logo:SetSize(16, 16)
    logo:SetPoint("LEFT", 9, 0)
    logo:SetTexture(T.LOGO)
    local t = Text(head, "", 13)
    t:SetPoint("LEFT", logo, "RIGHT", 7, 0)
    function f:SetSubtitle(sub)
        t:SetText("|cff" .. T.ACCENT_HEX .. T.NAME .. "|r" .. (sub and ("  |cff9aa0aa" .. sub .. "|r") or ""))
    end
    f:SetSubtitle(nil)

    local close = CreateFrame("Button", nil, head)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", 0, 0)
    local x = Text(close, "×", 15, C.muted)
    x:SetPoint("CENTER")
    close:SetScript("OnEnter", function() x:SetTextColor(C.text[1], C.text[2], C.text[3]) end)
    close:SetScript("OnLeave", function() x:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
    close:SetScript("OnClick", function() f:Hide() end)
    f.head, f.close = head, close

    function f:RestorePosition(defaultPoint, dx, dy)
        self:ClearAllPoints()
        local p = posKey and ns.db and ns.db[posKey]
        if type(p) == "table" and p[1] then
            self:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
        else
            self:SetPoint(defaultPoint or "CENTER", UIParent, defaultPoint or "CENTER", dx or 0, dy or 0)
        end
    end
    f:Hide()
    return f
end

-- A card: panel with a hairline edge and a short accent mark on the left
function T.Card(parent)
    local f = CreateFrame("Frame", nil, parent)
    Fill(f, "card")
    Border(f, "line")
    local mark = f:CreateTexture(nil, "ARTWORK")
    mark:SetWidth(2)
    mark:SetPoint("TOPLEFT", 0, 0)
    mark:SetPoint("BOTTOMLEFT", 0, 0)
    mark:SetColorTexture(rgba(C.accent))
    fills[#fills + 1] = { tex = mark, role = "accent" }
    f.mark = mark
    return f
end

-- A text box in the look
function T.Input(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, height or 24)
    box:SetAutoFocus(false)
    Fill(box, "card")
    Border(box, "btnEdge")
    if box.SetFont then pcall(box.SetFont, box, (T.style or OWN).font, 13, "") end
    if box.SetTextInsets then box:SetTextInsets(8, 8, 0, 0) end
    if box.SetTextColor then box:SetTextColor(C.text[1], C.text[2], C.text[3]) end
    box:SetScript("OnEditFocusGained", function(self) self:SetEdgeColor(C.accent) end)
    box:SetScript("OnEditFocusLost", function(self) self:SetEdgeColor(C.btnEdge) end)
    return box
end

function T.Hex(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
