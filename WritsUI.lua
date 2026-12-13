local _, ns = ...

-- The writs page ("Handwerksverfügungen"): filters and the zones on the left,
-- all writs grouped by where their customer is on the right, with what the
-- writ and the item cost at the auction house (or the mats, if someone in the
-- group can craft it) and whether it pays off. Opened from the category bar.
local UI = ns.UI
local WU = {}
ns.WritsUI = WU

local COLS = {
    { 30, 158, "LEFT" },    -- requested item
    { 192, 40, "LEFT" },    -- rank
    { 234, 90, "LEFT" },    -- profession, skill
    { 328, 70, "RIGHT" },   -- writ price
    { 402, 84, "RIGHT" },   -- item price (buy or craft)
    { 490, 70, "RIGHT" },   -- together
    { 566, 92, "RIGHT" },   -- completed / owned
}
local ROWS = 13

WU.filter = { sort = "zone" }
local page

local function L() return ns.L end
local function short(c) return ns.ListsUI.Short(c) end

local RANK_COLOR = { J = { 0.12, 1, 0 }, E = { 0, 0.44, 0.87 }, A = { 0.64, 0.21, 0.93 } }

local function rankText(r) return UI.Colored(L()["WRIT_RANK_" .. r], RANK_COLOR[r] or { 1, 1, 1 }) end
local function profText(p, skill)
    local name = L()["PROF_" .. p] or p
    return name .. (skill and ("  |cff9aa0aa" .. skill .. "|r") or "")
end

local function cycle(list, current)
    for i, v in ipairs(list) do
        if v == current then return list[i + 1] end
    end
    return list[1]
end

-- ---------------------------------------------------------------------------
local function build(p)
    page = p
    local T, C, Lx = ns.Theme, ns.Theme.C, ns.L
    local f = WU.filter

    local title = T.Text(p, Lx.TAB_WRITS, 18)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetWidth(200)
    if title.SetWordWrap then title:SetWordWrap(false) end

    local y = -44
    local function button(fn)
        local b = T.FlatButton(p, "", 200, 22)
        b:SetPoint("TOPLEFT", 10, y)
        b:SetScript("OnClick", function() fn(); UI.Render() end)
        y = y - 26
        return b
    end
    p.rank = button(function() f.rank = cycle({ "J", "E", "A" }, f.rank) end)
    p.prof = button(function() f.prof = cycle(ns.Writs.PROFS, f.prof) end)
    p.craftable = button(function() f.craftable = not f.craftable or nil end)
    p.craftable.tip = Lx.WRIT_F_CRAFTABLE_TIP
    p.mine = button(function() f.mine = not f.mine or nil end)
    p.mine.tip = Lx.WRIT_F_MINE_TIP
    p.done = button(function() f.hideDone = not f.hideDone or nil end)
    p.owned = button(function() f.hideOwned = not f.hideOwned or nil end)
    p.owned.tip = Lx.WRIT_F_HIDE_OWNED_TIP
    p.sort = button(function() f.sort = f.sort == "zone" and "total" or "zone" end)

    local cap = T.Caption(p, Lx.WRIT_ZONES)
    if not cap then cap = T.Text(p, Lx.WRIT_ZONES, 11, C.muted) end
    cap:SetPoint("TOPLEFT", 14, y - 6)
    p.zones = UI.List(p, { { 8, 150, "LEFT" }, { 160, 34, "RIGHT" } }, 10)
    p.zones:SetPoint("TOPLEFT", 10, y - 22)
    p.zones:SetSize(200, 10 * UI.ROW_H)

    local divider = p:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 218, -10)
    divider:SetPoint("BOTTOMLEFT", 218, 10)
    divider:SetWidth(1)
    divider:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)

    local X = 228
    p.head = T.Text(p, "", 18)
    p.head:SetPoint("TOPLEFT", X, -10)
    p.head:SetWidth(640)
    if p.head.SetWordWrap then p.head:SetWordWrap(false) end
    p.sub = T.Text(p, "", 11, C.muted)
    p.sub:SetPoint("TOPLEFT", X, -32)
    p.sub:SetWidth(640)
    if p.sub.SetWordWrap then p.sub:SetWordWrap(false) end

    local head = UI.Header(p, COLS, { Lx.WRIT_COL_ITEM, Lx.WRIT_COL_RANK, Lx.WRIT_COL_PROF, Lx.WRIT_COL_WRIT,
        Lx.WRIT_COL_FILL, Lx.WRIT_COL_TOTAL, "" })
    head:SetPoint("TOPLEFT", X - 4, -54)
    head:SetWidth(660)
    p.rows = UI.List(p, COLS, ROWS, true)
    p.rows:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    p.rows:SetSize(660, ROWS * UI.ROW_H)

    -- the chosen writ
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", X - 4, -364)
    box:SetSize(660, 104)
    T.Fill(box, "card")
    T.Border(box, "line")
    p.box = box
    p.line1 = T.Text(box, "", 11)
    p.line1:SetPoint("TOPLEFT", 10, -8)
    p.line1:SetWidth(640)
    p.line2 = T.Text(box, "", 11)
    p.line2:SetPoint("TOPLEFT", 10, -22)
    p.line2:SetWidth(640)
    p.line3 = T.Text(box, "", 11)
    p.line3:SetPoint("TOPLEFT", 10, -36)
    p.line3:SetWidth(640)
    for _, fs in ipairs({ p.line1, p.line2, p.line3 }) do if fs.SetWordWrap then fs:SetWordWrap(false) end end
    local function btn(label, w, fn)
        local b = T.FlatButton(box, label, w, 22)
        b:SetScript("OnClick", function() if p.sel then fn(p.sel) end end)
        return b
    end
    p.waypoint = btn(Lx.WRIT_WAYPOINT, 110, function(w)
        if not ns.Writs.Waypoint(w) then ns.Print(Lx.WRIT_NO_PLACE) end
    end)
    p.waypoint:SetPoint("BOTTOMLEFT", 10, 10)
    p.toList = btn(Lx.WRIT_TO_LIST, 150, function(w)
        local info = ns.Writs.Info(w)
        ns.ListsUI.PickList(p.toList, function(listId)
            ns.ListsUI.AddItem(info.item, info.count, listId)
        end)
    end)
    p.toList:SetPoint("LEFT", p.waypoint, "RIGHT", 6, 0)
    p.toShop = btn(Lx.LIST_IN_SHOP, 110, function(w)
        local name = ns.ItemInfo(ns.Writs.Info(w).item)
        if name and UI.search then UI.search:SetText(name); UI.Show("shop") end
    end)
    p.toShop:SetPoint("LEFT", p.toList, "RIGHT", 6, 0)
    p.order = UI.ShopButton(box, Lx.LIST_ORDER, 150, 24, UI.S.blue, UI.S.blueHi)
    p.order:SetPoint("BOTTOMRIGHT", -10, 9)
    p.order:SetScript("OnClick", function()
        local info = p.sel and ns.Writs.Info(p.sel)
        local key = info and ns.Lists.CraftKey(info.item)
        if key then ns.Shop.Open(key, info.count) end
    end)

    p.sum = T.Text(p, "", 12)
    p.sum:SetPoint("BOTTOMRIGHT", -14, 12)
    p.sum:SetJustifyH("RIGHT")
end

local function rowTip(owner, w)
    local Lx, C = L(), ns.Theme.C
    local info, place, cost = ns.Writs.Info(w), ns.Writs.Place(w), ns.Writs.Cost(w)
    local lines = {}
    lines[#lines + 1] = UI.Colored(Lx.WRIT_CUSTOMER .. ": ", C.muted) ..
        (place and ((place.npc or "?") .. ", " .. place.zone ..
            ((place.x and place.y) and string.format(" (%.1f, %.1f)", place.x, place.y) or "") ..
            (place.sure and "" or (" – " .. Lx.WRIT_UNSURE))) or Lx.WRIT_UNKNOWN_PLACE)
    lines[#lines + 1] = UI.Colored(Lx.WRIT_COL_WRIT .. ": ", C.muted) .. ns.FormatMoney(cost.writ or 0)
    if cost.buy then lines[#lines + 1] = UI.Colored(Lx.WRIT_BUY_ITEM .. ": ", C.muted) .. ns.FormatMoney(cost.buy) end
    if cost.craft then lines[#lines + 1] = UI.Colored(Lx.WRIT_CRAFT_ITEM .. ": ", C.muted) .. ns.FormatMoney(cost.craft) end
    if info.count > 1 then lines[#lines + 1] = string.format(Lx.WRIT_COUNT, info.count) end
    UI.ItemTip(owner, w, lines)
end

local function render(p)
    local Lx, C = L(), ns.Theme.C
    local f = WU.filter

    -- filter buttons
    p.rank:SetText(Lx.WRIT_F_RANK .. ": " .. (f.rank and Lx["WRIT_RANK_" .. f.rank] or Lx.WRIT_ALL))
    p.rank:SetPrimary(f.rank ~= nil)
    p.prof:SetText(Lx.WRIT_F_PROF .. ": " .. (f.prof and (Lx["PROF_" .. f.prof] or f.prof) or Lx.WRIT_ALL))
    p.prof:SetPrimary(f.prof ~= nil)
    p.craftable:SetText(Lx.WRIT_F_CRAFTABLE)
    p.craftable:SetPrimary(f.craftable == true)
    p.mine:SetText(Lx.WRIT_F_MINE)
    p.mine:SetPrimary(f.mine == true)
    p.done:SetText(Lx.WRIT_F_HIDE_DONE)
    p.done:SetPrimary(f.hideDone == true)
    p.owned:SetText(Lx.WRIT_F_HIDE_OWNED)
    p.owned:SetPrimary(f.hideOwned == true)
    p.sort:SetText(f.sort == "total" and Lx.WRIT_SORT_TOTAL or Lx.WRIT_SORT_ZONE)

    -- zones
    local zones, unknown = ns.Writs.Zones(f)
    local zrows = { {
        cells = { Lx.WRIT_ALL_ZONES, "" }, selected = f.zone == nil,
        onClick = function() f.zone = nil; p.sel = nil; UI.Render() end,
    } }
    for _, z in ipairs(zones) do
        zrows[#zrows + 1] = {
            cells = { z.zone, UI.Colored(tostring(z.count), C.muted) }, selected = f.zone == z.key,
            onClick = function() f.zone = (f.zone ~= z.key) and z.key or nil; p.sel = nil; UI.Render() end,
        }
    end
    p.zones:SetData(zrows, true)

    -- the writs, a header line per zone when grouped
    local list = ns.Writs.List(f)
    local rows, lastZone, sum, priced, done = {}, nil, 0, 0, 0
    local zoneRow
    for _, w in ipairs(list) do
        local info, place, cost = ns.Writs.Info(w), ns.Writs.Place(w), ns.Writs.Cost(w)
        if f.sort ~= "total" then
            local zname = place and place.zone or Lx.WRIT_UNKNOWN_PLACE
            if zname ~= lastZone then
                lastZone = zname
                zoneRow = { cells = { UI.Colored(zname, UI.S.gold), "", "", "", "", "", "" }, n = 0, total = 0 }
                rows[#rows + 1] = zoneRow
            end
            zoneRow.n = zoneRow.n + 1
            zoneRow.total = zoneRow.total + (cost.total or 0)
            zoneRow.rep = (zoneRow.rep or 0) + (ns.Writs.Done(w) and 0 or (ns.Writs.REP[info.rank] or 0))
            zoneRow.cells[3] = UI.Colored(string.format(Lx.WRIT_N, zoneRow.n), C.muted)
            zoneRow.cells[7] = UI.Colored(string.format(Lx.WRIT_REP, zoneRow.rep), C.muted)
            zoneRow.cells[6] = UI.Colored(short(zoneRow.total), C.muted)
        end
        local name, q, icon = UI.ItemName(info.item)
        local st = ns.Writs.Status(w)
        local today = st.doneMe
        local parts = {}
        if today then
            parts[#parts + 1] = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t" .. UI.Colored(Lx.WRIT_DONE_ME, UI.S.green)
        elseif #st.done > 0 then
            parts[#parts + 1] = UI.Colored(string.format(Lx.WRIT_DONE_ALTS, #st.done), C.muted)
        end
        local owned = 0
        for _, o in ipairs(st.own) do owned = owned + o.n end
        if owned > 0 then parts[#parts + 1] = UI.Colored(string.format(Lx.WRIT_OWNED, owned), UI.S.gold) end
        local status = table.concat(parts, " ")
        if today then done = done + 1 end
        rows[#rows + 1] = {
            icon = icon,
            cells = {
                "|c" .. ns.Catalog.QualityHex(q) .. (info.count > 1 and (info.count .. "x ") or "") .. name .. "|r",
                rankText(info.rank),
                profText(info.prof, info.skill),
                short(cost.writ),
                cost.item and ((cost.how == "craft" and "|cff9aa0aa*|r " or "") .. short(cost.item)) or short(nil),
                cost.total and UI.Colored(short(cost.total), { 1, 1, 1 }) or short(nil),
                status,
            },
            selected = p.sel == w,
            onClick = function() p.sel = w; UI.Render() end,
            onEnter = function(self) rowTip(self, w) end,
        }
        if cost.total then sum = sum + cost.total; priced = priced + 1 end
    end
    p.rows:SetData(rows, true)

    -- heading
    local zname = Lx.WRIT_ALL_ZONES
    for _, z in ipairs(zones) do if z.key == f.zone then zname = z.zone end end
    p.head:SetText(Lx.TAB_WRITS .. "  ·  " .. zname)
    p.sub:SetText(string.format(Lx.WRIT_SUB, #list, done) ..
        (unknown > 0 and ("  ·  " .. string.format(Lx.WRIT_UNKNOWN_N, unknown)) or ""))

    -- the chosen writ
    local w = p.sel
    if w and not ns.WritData[w] then w = nil; p.sel = nil end
    for _, b in ipairs({ p.waypoint, p.toList, p.toShop }) do b:SetUsable(w ~= nil) end
    if w then
        local info, place = ns.Writs.Info(w), ns.Writs.Place(w)
        local writs, onQuest, items = ns.Writs.Have(w)
        local st = ns.Writs.Status(w)
        p.line1:SetText(UI.Colored(Lx.WRIT_CUSTOMER .. ": ", C.muted) ..
            (place and ((place.npc or "?") .. ", " .. place.zone ..
                ((place.x and place.y) and string.format(" (%.1f, %.1f)", place.x, place.y) or "") ..
                (place.sure and "" or ("  |cff9aa0aa" .. Lx.WRIT_UNSURE .. "|r")) ..
                (place.learned and ("  |cff9aa0aa" .. Lx.WRIT_LEARNED .. "|r") or ""))
            or UI.Colored(Lx.WRIT_UNKNOWN_PLACE_LONG, C.muted)))
        local key = ns.Lists.CraftKey(info.item)
        local crafters = {}
        if key then
            for _, cr in ipairs(ns.Data.Crafters(key)) do crafters[#crafters + 1] = ns.Bare(cr.char) end
        end
        local own = {}
        for _, o in ipairs(st.own) do own[#own + 1] = o.name .. " " .. o.n end
        p.line2:SetText(UI.Colored(Lx.WRIT_DONE_BY .. ": ", C.muted) ..
            (#st.done > 0 and UI.Colored(table.concat(st.done, ", "), UI.S.green) or Lx.WRIT_NOBODY_YET) ..
            "  ·  " .. UI.Colored(Lx.WRIT_OPEN_FOR .. ": ", C.muted) ..
            (#st.open > 0 and table.concat(st.open, ", ") or UI.Colored(Lx.WRIT_NOBODY, C.warn or { 1, 0.4, 0.4 })) ..
            "  ·  " .. UI.Colored(Lx.WRIT_OWNED_BY .. ": ", C.muted) ..
            (#own > 0 and table.concat(own, ", ") or "–") .. (onQuest and ("  ·  " .. Lx.WRIT_ON_QUEST) or ""))
        p.line3:SetText(UI.Colored(Lx.WRIT_REWARD .. ": ", C.muted) ..
            string.format(Lx.WRIT_REP, ns.Writs.REP[info.rank] or 0) .. "  ·  " ..
            UI.Colored(Lx.WRIT_ITEM_BAGS .. ": ", C.muted) .. items .. "/" .. info.count ..
            "  ·  " .. UI.Colored(Lx.LIST_CRAFTED_BY .. ": ", C.muted) ..
            (#crafters > 0 and table.concat(crafters, ", ") or Lx.WRIT_NOBODY))
        p.waypoint:SetUsable(place ~= nil and place.x ~= nil)
        p.order:SetShown(key ~= nil)
    else
        p.line1:SetText(UI.Colored(Lx.WRIT_PICK, C.muted))
        p.line2:SetText("")
        p.line3:SetText("")
        p.order:Hide()
    end

    p.sum:SetText(priced > 0 and (string.format(Lx.WRIT_SUM, priced) .. "  " .. UI.Colored(ns.FormatMoney(sum), UI.S.gold)) or "")
end

UI.pages.writs = { label = "TAB_WRITS", build = build, render = render }
