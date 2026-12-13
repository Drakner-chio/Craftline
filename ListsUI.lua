local _, ns = ...

-- The collection lists page: lists on the left, the chosen list on the right
-- with what each line needs, who has how many, auction price, mat cost when
-- someone in the group can craft it, and what the rest still costs.
-- Items get on a list by the add box (name, link or ID), by shift-clicking an
-- item anywhere while this page is open, or from the shop's product window.
local UI = ns.UI
local LU = {}
ns.ListsUI = LU

local COLS = {
    { 30, 150, "LEFT" },    -- item
    { 184, 50, "RIGHT" },   -- have / need
    { 242, 100, "LEFT" },   -- reason
    { 346, 88, "RIGHT" },   -- auction price each
    { 442, 120, "LEFT" },   -- craft: mat cost, crafters
    { 566, 90, "RIGHT" },   -- the rest costs
}
local LIST_COLS = { { 8, 128, "LEFT" }, { 138, 56, "RIGHT" } }
local ROWS = 11

local page   -- the page frame
local function L() return ns.L end

local function money(c) return c and ns.FormatMoney(c) or "|cff8a8f98–|r" end

-- short form for the table: gold and silver, or silver and copper
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
local function short(c)
    if not c then return "|cff8a8f98–|r" end
    c = math.floor(c + 0.5)
    local g, s, k = math.floor(c / 10000), math.floor(c % 10000 / 100), c % 100
    if g >= 100 then return g .. GOLD end
    if g > 0 then return g .. GOLD .. (s > 0 and (" " .. s .. SILVER) or "") end
    if s > 0 then return s .. SILVER .. (k > 0 and (" " .. k .. COPPER) or "") end
    return k .. COPPER
end
LU.Short = short

-- the chosen list (falls back to the first one)
function LU.Current()
    local id = ns.db and ns.db.listSel
    local l = id and ns.Lists.Get(id)
    if l then return l end
    l = ns.Lists.All()[1]
    if l and ns.db then ns.db.listSel = l.id end
    return l
end

local function chooseList(id)
    ns.db.listSel = id
    if page then page.sel = nil end
    UI.Render()
end

-- players to tick on a per-player list: everyone Craftline knows (you
-- first), and anyone already ticked
function LU.Players(l)
    local seen, out = {}, {}
    local function add(acc)
        if type(acc) == "string" and acc ~= "" and not seen[acc] then seen[acc] = true; out[#out + 1] = acc end
    end
    for _, acc in ipairs(ns.Data.Accounts()) do add(acc) end
    for acc in pairs(ns.db.accounts or {}) do add(acc) end
    for acc in pairs(l and l.members or {}) do add(acc) end
    add(ns.db.account)
    table.sort(out, function(a, b)
        if a == ns.db.account then return true end
        if b == ns.db.account then return false end
        return ns.Data.AccountName(a):lower() < ns.Data.AccountName(b):lower()
    end)
    return out
end

-- players whose stock can count on a list: everyone with counts, everyone
-- ticked, you
function LU.StockPlayers(l)
    local seen, out = {}, {}
    local function add(acc)
        if type(acc) == "string" and acc ~= "" and not seen[acc] then seen[acc] = true; out[#out + 1] = acc end
    end
    add(ns.db.account)
    for acc in pairs(ns.db.haves or {}) do add(acc) end
    for acc in pairs(l and l.members or {}) do add(acc) end
    table.sort(out, function(a, b)
        if a == ns.db.account then return true end
        if b == ns.db.account then return false end
        return ns.Data.AccountName(a):lower() < ns.Data.AccountName(b):lower()
    end)
    return out
end

-- menu: count everyone / nobody / one player on or off (stays open)
function LU.PickCounted(owner)
    local l = LU.Current()
    if not l then return end
    local Lx = L()
    local players = LU.StockPlayers(l)
    local entries = {
        { text = Lx.LIST_COUNT_ALL, onClick = function() ns.Lists.SetCountsAll(l.id, true, players); UI.Render() end },
        { text = Lx.LIST_COUNT_OFF, onClick = function() ns.Lists.SetCountsAll(l.id, false, players); UI.Render() end },
    }
    for _, acc in ipairs(players) do
        local on = ns.Lists.Counts(l, acc)
        entries[#entries + 1] = {
            text = (on and "+ " or "– ") .. ns.Data.AccountName(acc), primary = on,
            onClick = function()
                ns.Lists.SetCounts(l.id, acc, not on)
                UI.Render()
                LU.PickCounted(owner)   -- open again: tick several in a row
            end,
        }
    end
    LU.Menu(owner, entries)
end

-- cheapest way to one piece: buy it, or have it crafted from bought mats
-- returns price, how ("ah" or "craft"), mat cost per piece, recipe key
local function bestPrice(item)
    local buy = ns.Price.Item(item)
    local key = ns.Lists.CraftKey(item)
    local craft
    if key then
        local def = ns.db.recipes[key]
        local cost, complete = ns.Price.Mats(def, 1)
        if complete and cost > 0 then craft = cost / math.max(1, def.made or 1) end
    end
    if craft and (not buy or craft < buy) then return craft, "craft", craft, key end
    return buy, buy and "ah" or nil, craft, key
end
LU.BestPrice = bestPrice

local function crafterNames(key)
    local names = {}
    for _, cr in ipairs(ns.Data.Crafters(key)) do
        local n = ns.Bare(cr.char)
        if cr.account == ns.db.account then n = UI.Colored(n, ns.Theme.C.accent) end
        names[#names + 1] = n
    end
    return names
end

local function haveText(item, l)
    local rows = ns.Lists.Have(item, l)
    local parts = {}
    for _, r in ipairs(rows) do
        local before = #parts
        if r.chars and #r.chars > 0 then
            for _, c in ipairs(r.chars) do parts[#parts + 1] = c.name .. " " .. c.n end
        else
            parts[#parts + 1] = r.name .. " " .. r.n
        end
        if r.off then
            for i = before + 1, #parts do parts[i] = "|cff8a8f98" .. parts[i] .. " (" .. ns.L.LIST_NOT_COUNTED .. ")|r" end
        end
    end
    return parts
end

-- ---------------------------------------------------------------------------
-- Adding items
-- ---------------------------------------------------------------------------
-- adds to the chosen list (makes one if there is none); returns the list
function LU.AddItem(item, qty, listId)
    local l = listId and ns.Lists.Get(listId) or LU.Current()
    if not l then l = ns.Lists.New(L().LIST_DEFAULT) end
    ns.db.listSel = l.id
    local changed = ns.Lists.Add(l.id, item, qty or 1)
    if changed then
        ns.Lists.Commit(changed)
        if page then page.sel = tonumber(item) end
        local name = (ns.ItemInfo(item)) or ("#" .. tostring(item))
        ns.Print(string.format(L().LIST_ADDED, qty or 1, name, l.name))
    end
    return changed
end

-- item id from an item link or a recipe link
local function linkItem(link)
    local id = tonumber(link:match("|Hitem:(%d+)"))
    if id then return id end
    local spell = tonumber(link:match("|Henchant:(%d+)") or link:match("|Hspell:(%d+)"))
    if spell then
        for _, def in pairs(ns.db.recipes) do
            if def.spell == spell and def.item then return def.item end
        end
    end
    return nil
end

-- Shift-click while the lists page is open: the item goes on the chosen list.
function LU.AddLink(link)
    if type(link) ~= "string" or not UI.IsShown() or UI.tab ~= "lists" then return false end
    local id = linkItem(link)
    -- not an item (a quest, a spell …): stay on this page all the same
    if id then LU.AddItem(id, 1) else ns.Print(L().LIST_NOT_FOUND) end
    return true
end

-- ---------------------------------------------------------------------------
-- A small pick-a-list menu (shop product window, "new list")
-- ---------------------------------------------------------------------------
local menu
function LU.Menu(owner, entries)
    local T = ns.Theme
    if not menu then
        menu = CreateFrame("Frame", "CraftlineListMenu", _G.UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        if menu.SetToplevel then menu:SetToplevel(true) end
        T.Fill(menu, "win")
        T.Border(menu, "accentDim")
        menu:EnableMouse(true)
        menu.buttons = {}
        -- goes away with the window it was opened from
        menu:SetScript("OnUpdate", function(self)
            if self.owner and self.owner.IsVisible and not self.owner:IsVisible() then self:Hide() end
        end)
        UI.EscClose(menu)
    end
    if menu:IsShown() and menu.owner == owner then menu:Hide(); return end
    menu.owner = owner
    for i, e in ipairs(entries) do
        local b = menu.buttons[i]
        if not b then
            b = T.FlatButton(menu, "", 200, 22)
            b.label:ClearAllPoints()
            b.label:SetPoint("LEFT", 8, 0)
            b.label:SetJustifyH("LEFT")
            b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 24)
            menu.buttons[i] = b
        end
        b:SetText(e.text)
        b:SetPrimary(e.primary)
        b:SetScript("OnClick", function() menu:Hide(); e.onClick() end)
        b:Show()
    end
    for i = #entries + 1, #menu.buttons do menu.buttons[i]:Hide() end
    menu:SetSize(208, #entries * 24 + 6)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    menu:Show()
end

-- menu: every list, then "new list"; onPick(listId)
function LU.PickList(owner, onPick)
    local entries = {}
    for _, l in ipairs(ns.Lists.All()) do
        entries[#entries + 1] = { text = l.name, onClick = function() onPick(l.id) end }
    end
    entries[#entries + 1] = { text = "+ " .. L().LIST_NEW, primary = true, onClick = function()
        UI.TextDialog(L().LIST_NEW, L().LIST_NAME_HINT, "", function(text)
            local l = ns.Lists.New(text)
            ns.Lists.Commit(l)
            onPick(l.id)
        end)
    end }
    LU.Menu(owner, entries)
end

-- ---------------------------------------------------------------------------
-- Import / share as text
-- ---------------------------------------------------------------------------
local textWin
function LU.TextWindow(text)
    local T, C, Lx = ns.Theme, ns.Theme.C, ns.L
    if not textWin then
        textWin = T.Window(480, 360, "listTextPos", "FULLSCREEN_DIALOG", "CraftlineListText")
        textWin:SetSubtitle(Lx.LIST_TEXT_TITLE)
        UI.EscClose(textWin)
        local hint = T.Text(textWin, Lx.LIST_TEXT_HINT, 11, C.muted)
        hint:SetPoint("TOPLEFT", 12, -36)
        hint:SetWidth(456)
        hint:SetWordWrap(true)
        local back = CreateFrame("Frame", nil, textWin)
        back:SetPoint("TOPLEFT", 12, -76)
        back:SetPoint("BOTTOMRIGHT", -12, 44)
        T.Fill(back, "card")
        T.Border(back, "line")
        local scroll = CreateFrame("ScrollFrame", nil, back, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", -26, 6)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject("ChatFontNormal")
        box:SetWidth(420)
        box:SetMaxLetters(0)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scroll:SetScrollChild(box)
        back:EnableMouse(true)
        back:SetScript("OnMouseDown", function() box:SetFocus() end)
        textWin.box = box
        local import = T.FlatButton(textWin, Lx.LIST_IMPORT, 140, 24)
        import:SetPrimary(true)
        import:SetPoint("BOTTOMRIGHT", -12, 12)
        import:SetScript("OnClick", function()
            local l, n = ns.Lists.Import(box:GetText() or "")
            if l then
                ns.Lists.Commit(l)
                ns.db.listSel = l.id
                ns.Print(string.format(Lx.LIST_IMPORTED, n, l.name))
                textWin:Hide()
                UI.Show("lists")
            else
                ns.Print(Lx.LIST_IMPORT_EMPTY)
            end
        end)
        local clear = T.FlatButton(textWin, Lx.LIST_CLEAR, 90, 24)
        clear:SetPoint("RIGHT", import, "LEFT", -6, 0)
        clear:SetScript("OnClick", function() box:SetText(""); box:SetFocus() end)
    end
    textWin.box:SetText(text or "")
    textWin:RestorePosition("CENTER", 0, 0)
    textWin:Show()
    if text and text ~= "" then textWin.box:HighlightText() end
    textWin.box:SetFocus()
end

-- ---------------------------------------------------------------------------
-- Page
-- ---------------------------------------------------------------------------
local function rowTip(owner, e)
    local Lx, C = L(), ns.Theme.C
    local lines = {}
    if e.note ~= "" then lines[#lines + 1] = UI.Colored(Lx.LIST_REASON .. ": ", C.muted) .. e.note end
    local who = haveText(e.id, LU.Current())
    lines[#lines + 1] = UI.Colored(Lx.LIST_WHO_HAS .. ": ", C.muted) .. (#who > 0 and table.concat(who, ", ") or Lx.LIST_NOBODY)
    local _, _, craft, key = bestPrice(e.id)
    if key then
        lines[#lines + 1] = UI.Colored(Lx.LIST_CRAFTED_BY .. ": ", C.muted) .. table.concat(crafterNames(key), ", ")
        if craft then lines[#lines + 1] = UI.Colored(Lx.LIST_MAT_COST .. ": ", C.muted) .. money(craft) end
    end
    UI.ItemTip(owner, e.id, lines)
end

-- suggestions under the add box
local function buildSuggest(p)
    local T = ns.Theme
    local s = CreateFrame("Frame", nil, p)
    s:SetFrameStrata("DIALOG")
    if s.SetToplevel then s:SetToplevel(true) end
    T.Fill(s, "win")
    T.Border(s, "accentDim")
    s:SetPoint("TOPLEFT", p.add, "BOTTOMLEFT", 0, -2)
    s:SetWidth(p.add:GetWidth() or 290)
    s.rows = {}
    for i = 1, 8 do
        local b = CreateFrame("Button", nil, s)
        b:SetHeight(20)
        b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
        b:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 20)
        b.bg = T.Fill(b, "card"); b.bg:SetAlpha(0)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 4, 0)
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.text = T.Text(b, "", 12)
        b.text:SetPoint("LEFT", 24, 0)
        b:SetScript("OnEnter", function(self) self.bg:SetAlpha(1); UI.ItemTip(self, self.id) end)
        b:SetScript("OnLeave", function(self) self.bg:SetAlpha(0); T.HideTip() end)
        b:SetScript("OnClick", function(self) LU.PickSuggestion(self.id) end)
        s.rows[i] = b
    end
    s:Hide()
    function s:Fill(found)
        for i, b in ipairs(self.rows) do
            local f = found[i]
            b.id = f and f.id
            if f then
                local _, q, icon = UI.ItemName(f.id)
                b.icon:SetTexture(icon)
                b.text:SetText("|c" .. ns.Catalog.QualityHex(q) .. f.name .. "|r")
                b:Show()
            else
                b:Hide()
            end
        end
        self:SetHeight(#found * 20 + 4)
        self:SetShown(#found > 0)
    end
    return s
end

function LU.PickSuggestion(id)
    if not (page and id) then return end
    local qty = math.max(1, math.floor(tonumber(page.qty:GetText() or "") or 1))
    page.add:SetText("")
    page.add:ClearFocus()
    page.qty:SetText("")
    page.suggest:Hide()
    LU.AddItem(id, qty)
end

local function selected()
    local l = LU.Current()
    local e = l and page.sel and l.entries[page.sel]
    if e and not e.del then return l, page.sel, e end
    return l
end

local function build(p)
    page = p
    local T, C, Lx = ns.Theme, ns.Theme.C, ns.L

    -- left: the lists
    local title = T.Text(p, Lx.TAB_LISTS, 18)
    title:SetPoint("TOPLEFT", 14, -12)
    p.lists = UI.List(p, LIST_COLS, 14)
    p.lists:SetPoint("TOPLEFT", 10, -44)
    p.lists:SetSize(200, 14 * UI.ROW_H)
    p.newList = T.FlatButton(p, "+ " .. Lx.LIST_NEW, 200, 24)
    p.newList:SetPrimary(true)
    p.newList:SetPoint("TOPLEFT", 10, -360)
    p.newList:SetScript("OnClick", function()
        UI.TextDialog(Lx.LIST_NEW, Lx.LIST_NAME_HINT, "", function(text)
            local l = ns.Lists.New(text)
            ns.Lists.Commit(l)
            chooseList(l.id)
        end)
    end)
    p.textBtn = T.FlatButton(p, Lx.LIST_TEXT_BTN, 200, 22)
    p.textBtn:SetPoint("TOPLEFT", 10, -388)
    p.textBtn.tip = Lx.LIST_TEXT_TIP
    p.textBtn:SetScript("OnClick", function()
        local l = LU.Current()
        LU.TextWindow(l and ns.Lists.Export(l) or "")
    end)
    p.help = T.Text(p, Lx.LIST_HELP, 10, C.muted)
    p.help:SetPoint("TOPLEFT", 12, -416)
    p.help:SetWidth(196)
    p.help:SetWordWrap(true)

    local divider = p:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 218, -10)
    divider:SetPoint("BOTTOMLEFT", 218, 10)
    divider:SetWidth(1)
    divider:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)

    -- right: the chosen list
    local X = 228
    p.name = T.Text(p, "", 18)
    p.name:SetPoint("TOPLEFT", X, -10)
    p.name:SetWidth(380)
    if p.name.SetWordWrap then p.name:SetWordWrap(false) end
    p.note = T.Text(p, "", 11, C.muted)
    p.note:SetPoint("TOPLEFT", X, -32)
    p.note:SetWidth(380)
    if p.note.SetWordWrap then p.note:SetWordWrap(false) end

    p.delete = T.FlatButton(p, Lx.LIST_DELETE, 84, 22)
    p.delete:SetPoint("TOPRIGHT", -12, -10)
    p.delete:SetScript("OnClick", function(self)
        local l = LU.Current()
        if not l then return end
        if self.armed == l.id then
            self.armed = nil
            ns.Lists.Commit(ns.Lists.Delete(l.id))
            ns.db.listSel = nil
            p.sel = nil
        else
            self.armed = l.id
        end
        UI.Render()
    end)
    p.reason = T.FlatButton(p, Lx.LIST_REASON_BTN, 76, 22)
    p.reason:SetPoint("RIGHT", p.delete, "LEFT", -4, 0)
    p.reason:SetScript("OnClick", function()
        local l = LU.Current()
        if not l then return end
        UI.TextDialog(Lx.LIST_REASON_BTN, Lx.LIST_REASON_HINT, l.note or "", function(text)
            ns.Lists.Commit(ns.Lists.SetNote(l.id, text))
        end)
    end)
    p.rename = T.FlatButton(p, Lx.LIST_RENAME, 96, 22)
    p.rename:SetPoint("RIGHT", p.reason, "LEFT", -4, 0)
    p.rename:SetScript("OnClick", function()
        local l = LU.Current()
        if not l then return end
        UI.TextDialog(Lx.LIST_RENAME, Lx.LIST_NAME_HINT, l.name or "", function(text)
            ns.Lists.Commit(ns.Lists.Rename(l.id, text))
        end)
    end)

    -- per player: who needs it
    p.per = T.FlatButton(p, "", 132, 22)
    p.per:SetPoint("TOPLEFT", X - 2, -52)
    p.per.tip = Lx.LIST_PER_TIP
    p.per:SetScript("OnClick", function()
        local l = LU.Current()
        if l then ns.Lists.Commit(ns.Lists.SetPerPlayer(l.id, l.per ~= "player")) end
    end)
    p.memberButtons = {}
    for i = 1, 6 do
        local b = T.FlatButton(p, "", 84, 22)
        b:SetPoint("TOPLEFT", X + 136 + (i - 1) * 88, -52)
        b:SetScript("OnClick", function(self)
            local l = LU.Current()
            if l and self.acc then ns.Lists.Commit(ns.Lists.SetMember(l.id, self.acc, not self.on)) end
        end)
        p.memberButtons[i] = b
    end

    -- add box: name, link or item ID, with suggestions
    p.add = UI.Input(p, 300, Lx.LIST_ADD_HINT)
    p.add:SetPoint("TOPLEFT", X - 2, -80)
    p.qty = UI.Input(p, 54, Lx.LIST_QTY_HINT)
    p.qty:SetPoint("LEFT", p.add, "RIGHT", 6, 0)
    if p.qty.SetNumeric then p.qty:SetNumeric(true) end
    p.addBtn = UI.ShopButton(p, Lx.LIST_ADD, 120, 24, UI.S.gold, UI.S.goldHi)
    p.addBtn:SetPoint("LEFT", p.qty, "RIGHT", 6, 0)
    -- whose stock counts as "have" on this list
    p.count = T.FlatButton(p, "", 150, 24)
    p.count:SetPoint("LEFT", p.addBtn, "RIGHT", 8, 0)
    p.count.tip = Lx.LIST_COUNT_TIP
    p.count:SetScript("OnClick", function(self) LU.PickCounted(self) end)
    p.suggest = buildSuggest(p)
    p.add:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        p.found = text ~= "" and ns.Lists.Find(text, 8) or {}
        p.suggest:Fill(self.focused and p.found or {})
    end)
    p.add:HookScript("OnEditFocusLost", function()
        -- a click on a suggestion comes after the focus is lost
        if _G.C_Timer and _G.C_Timer.After then
            _G.C_Timer.After(0.3, function() p.suggest:Hide() end)
        end
    end)
    local function addFirst()
        local f = p.found and p.found[1]
        if f then LU.PickSuggestion(f.id) else ns.Print(Lx.LIST_NOT_FOUND) end
    end
    p.add:SetScript("OnEnterPressed", addFirst)
    p.qty:SetScript("OnEnterPressed", addFirst)
    p.addBtn:SetScript("OnClick", addFirst)

    local head = UI.Header(p, COLS, { Lx.COL_ITEM, Lx.LIST_COL_HAVE, Lx.LIST_REASON, Lx.LIST_COL_AH,
        Lx.LIST_COL_CRAFT, Lx.LIST_COL_REST })
    head:SetPoint("TOPLEFT", X - 4, -112)
    head:SetWidth(660)
    p.rows = UI.List(p, COLS, ROWS, true)
    p.rows:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    p.rows:SetSize(660, ROWS * UI.ROW_H)
    p.empty = T.Text(p, "", 13, C.muted)
    p.empty:SetPoint("TOPLEFT", X, -140)
    p.empty:SetWidth(640)
    p.empty:SetWordWrap(true)

    -- the chosen line
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", X - 4, -376)
    box:SetSize(660, 92)
    T.Fill(box, "card")
    T.Border(box, "line")
    p.box = box
    p.who = T.Text(box, "", 11)
    p.who:SetPoint("TOPLEFT", 10, -8)
    p.who:SetWidth(640)
    if p.who.SetWordWrap then p.who:SetWordWrap(false) end
    p.craft = T.Text(box, "", 11)
    p.craft:SetPoint("TOPLEFT", 10, -26)
    p.craft:SetWidth(640)
    if p.craft.SetWordWrap then p.craft:SetWordWrap(false) end
    local function btn(label, w, x, fn)
        local b = T.FlatButton(box, label, w, 22)
        b:SetPoint("BOTTOMLEFT", x, 10)
        b:SetScript("OnClick", fn)
        return b
    end
    p.minus = btn("-", 26, 10, function()
        local l, item, e = selected()
        if e then ns.Lists.Commit(ns.Lists.SetQty(l.id, item, e.qty - 1)) end
    end)
    p.plus = btn("+", 26, 40, function()
        local l, item, e = selected()
        if e then ns.Lists.Commit(ns.Lists.SetQty(l.id, item, e.qty + 1)) end
    end)
    p.setQty = btn(Lx.LIST_SET_QTY, 84, 70, function()
        local l, item, e = selected()
        if not e then return end
        UI.TextDialog(Lx.LIST_SET_QTY, Lx.LIST_SET_QTY_HINT, tostring(e.qty), function(text)
            local n = tonumber(text)
            if n then ns.Lists.Commit(ns.Lists.SetQty(l.id, item, n)) end
        end)
    end)
    p.lineReason = btn(Lx.LIST_REASON_BTN, 76, 158, function()
        local l, item, e = selected()
        if not e then return end
        UI.TextDialog(Lx.LIST_REASON_BTN, Lx.LIST_LINE_REASON_HINT, e.note or "", function(text)
            ns.Lists.Commit(ns.Lists.SetEntryNote(l.id, item, text))
        end)
    end)
    p.remove = btn(Lx.REMOVE, 90, 238, function()
        local l, item = selected()
        if item then ns.Lists.Commit(ns.Lists.Remove(l.id, item)); p.sel = nil end
    end)
    p.order = UI.ShopButton(box, Lx.LIST_ORDER, 140, 24, UI.S.blue, UI.S.blueHi)
    p.order:SetPoint("BOTTOMRIGHT", -10, 9)
    p.order:SetScript("OnClick", function()
        local _, item, e = selected()
        local key = item and ns.Lists.CraftKey(item)
        if not key then return end
        local _, total = ns.Lists.Have(item, LU.Current())
        local need = ns.Lists.Need(LU.Current(), e)
        ns.Shop.Open(key, math.max(1, math.min(200, need - total)))
    end)
    p.toShop = T.FlatButton(box, Lx.LIST_IN_SHOP, 110, 22)
    p.toShop:SetPoint("RIGHT", p.order, "LEFT", -6, 0)
    p.toShop:SetScript("OnClick", function()
        local _, item = selected()
        local name = item and ns.ItemInfo(item)
        if name and UI.search then UI.search:SetText(name); UI.Show("shop") end
    end)

    p.sum = T.Text(p, "", 12)
    p.sum:SetPoint("BOTTOMRIGHT", -14, 12)
    p.sum:SetJustifyH("RIGHT")
end

local function render(p)
    local Lx, C = ns.L, ns.Theme.C
    local current = LU.Current()

    -- left column
    local rows = {}
    for _, l in ipairs(ns.Lists.All()) do
        local have, want = ns.Lists.Progress(l)
        local done = want > 0 and have >= want
        rows[#rows + 1] = {
            cells = { (done and UI.Colored(l.name, UI.S.green) or l.name),
                want > 0 and UI.Colored(have .. "/" .. want, done and UI.S.green or C.muted) or "" },
            selected = current and current.id == l.id,
            onClick = function() chooseList(l.id) end,
            onEnter = function(self)
                local lines = { l.name }
                if (l.note or "") ~= "" then lines[#lines + 1] = l.note end
                lines[#lines + 1] = string.format(Lx.LIST_BY, ns.Data.AccountName(l.by))
                ns.Theme.ShowTip(self, lines)
            end,
        }
    end
    p.lists:SetData(rows, true)

    local has = current ~= nil
    for _, w in ipairs({ p.rename, p.reason, p.delete, p.add, p.qty, p.addBtn, p.per, p.count }) do w:SetShown(has) end
    if has then
        local players, on = LU.StockPlayers(current), 0
        for _, acc in ipairs(players) do if ns.Lists.Counts(current, acc) then on = on + 1 end end
        p.count:SetText(on == #players and Lx.LIST_COUNT_ALL or (on == 0 and Lx.LIST_COUNT_OFF or
            string.format(Lx.LIST_COUNT_SOME, on, #players)))
        p.count:SetPrimary(on < #players)
    end
    for _, b in ipairs(p.memberButtons) do b:Hide() end
    p.delete:SetText(has and p.delete.armed == current.id and Lx.CLICK_AGAIN or Lx.LIST_DELETE)
    if not has then
        p.name:SetText(Lx.TAB_LISTS)
        p.note:SetText("")
        p.rows:SetData({})
        p.empty:SetText(Lx.LIST_NONE)
        p.empty:Show()
        p.box:Hide()
        p.sum:SetText("")
        return
    end
    -- who needs it (per-player lists)
    local perPlayer = current.per == "player"
    p.per:SetText(perPlayer and Lx.LIST_PER_ON or Lx.LIST_PER_OFF)
    p.per:SetPrimary(perPlayer)
    if perPlayer then
        for i, acc in ipairs(LU.Players(current)) do
            local b = p.memberButtons[i]
            if not b then break end
            local m = current.members and current.members[acc]
            b.acc, b.on = acc, (m and m.on) and true or false
            b:SetText(ns.Data.AccountName(acc))
            b:SetPrimary(b.on)
            b:Show()
        end
    end
    p.name:SetText(current.name)
    p.note:SetText((current.note or "") ~= "" and (Lx.LIST_REASON .. ": " .. current.note) or
        string.format(Lx.LIST_BY, ns.Data.AccountName(current.by)))

    -- lines
    local items, restTotal, missingLines, unknown = {}, 0, 0, 0
    local entries = ns.Lists.Entries(current)
    for _, e in ipairs(entries) do
        local name, q, icon = UI.ItemName(e.id)
        local _, have = ns.Lists.Have(e.id, current)
        local need = ns.Lists.Need(current, e)
        local rest = math.max(0, need - have)
        local done = rest == 0
        local each, how, craft, key = bestPrice(e.id)
        local restCost = rest > 0 and each and each * rest or nil
        if rest > 0 then
            missingLines = missingLines + 1
            if restCost then restTotal = restTotal + restCost else unknown = unknown + 1 end
        end
        local craftCell = ""
        if key then
            local n = #ns.Data.Crafters(key)
            craftCell = (craft and short(craft) or "?") .. "  |cff9aa0aa(" .. n .. ")|r"
        end
        local ah = ns.Price.Auction(e.id)
        local haveCell = (done and UI.Colored(have .. "/" .. need, UI.S.green)) or
            (have > 0 and (UI.Colored(tostring(have), UI.S.gold) .. "/" .. need)) or ("0/" .. need)
        if perPlayer and need == 0 then haveCell = UI.Colored(have .. "/–", C.muted) end
        items[#items + 1] = {
            icon = icon,
            cells = {
                "|c" .. ns.Catalog.QualityHex(q) .. name .. "|r",
                haveCell,
                UI.Colored(e.note, C.muted),
                short(ah),
                craftCell,
                (perPlayer and need == 0) and "|cff8a8f98–|r" or
                    done and UI.Colored(Lx.LIST_DONE, UI.S.green) or
                    (restCost and ((how == "craft" and "|cff9aa0aa*|r " or "") .. short(restCost)) or short(nil)),
            },
            selected = p.sel == e.id,
            onClick = function() p.sel = e.id; UI.Render() end,
            onEnter = function(self) rowTip(self, e) end,
        }
    end
    p.rows:SetData(items, true)
    p.empty:SetText(Lx.LIST_EMPTY)
    p.empty:SetShown(#entries == 0)

    -- the chosen line
    local _, item, e = selected()
    p.box:Show()
    for _, w in ipairs({ p.minus, p.plus, p.setQty, p.lineReason, p.remove, p.toShop }) do w:SetUsable(e ~= nil) end
    if e then
        local name = UI.ItemName(item)
        local who = haveText(item, current)
        if perPlayer then
            name = name .. "  ·  " .. string.format(Lx.LIST_PER_LINE, e.qty, #ns.Lists.Members(current), ns.Lists.Need(current, e))
        end
        p.who:SetText(UI.Colored(name .. "  ·  " .. Lx.LIST_WHO_HAS .. ": ", C.muted) ..
            (#who > 0 and table.concat(who, ", ") or Lx.LIST_NOBODY))
        local _, _, craft, key = bestPrice(item)
        if key then
            p.craft:SetText(UI.Colored(Lx.LIST_CRAFTED_BY .. ": ", C.muted) .. table.concat(crafterNames(key), ", ") ..
                (craft and ("  ·  " .. UI.Colored(Lx.LIST_MAT_COST .. ": ", C.muted) .. money(craft)) or ""))
        else
            p.craft:SetText(UI.Colored(Lx.LIST_NO_CRAFTER, C.muted))
        end
        p.order:SetShown(key ~= nil)
    else
        p.who:SetText(UI.Colored(#entries > 0 and Lx.LIST_PICK_LINE or "", C.muted))
        p.craft:SetText("")
        p.order:Hide()
    end

    -- what the rest costs
    if #entries == 0 then
        p.sum:SetText("")
    elseif perPlayer and #ns.Lists.Members(current) == 0 then
        p.sum:SetText(UI.Colored(Lx.LIST_TICK_PLAYERS, UI.S.gold))
    elseif missingLines == 0 then
        p.sum:SetText(UI.Colored(Lx.LIST_ALL_DONE, UI.S.green))
    else
        local text = string.format(Lx.LIST_SUM, missingLines) .. "  " .. UI.Colored(ns.FormatMoney(restTotal), UI.S.gold)
        if unknown > 0 then text = text .. "  |cff9aa0aa" .. string.format(Lx.LIST_SUM_UNKNOWN, unknown) .. "|r" end
        p.sum:SetText(text)
    end
end

UI.pages.lists = { label = "TAB_LISTS", build = build, render = render }
