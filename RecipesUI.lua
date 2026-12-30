local _, ns = ...

-- The recipe finder page: filters on the left, recipes on the right with
-- where they come from and who knows them; below, the chosen recipe with
-- every source, who could learn it, a map pin, "to a list" and – with
-- Sideline – a farm guide. Opened from the category bar.
local UI = ns.UI
local RU = {}
ns.RecipesUI = RU

local COLS = {
    { 30, 230, "LEFT" },    -- recipe
    { 264, 92, "LEFT" },    -- profession
    { 360, 220, "LEFT" },   -- where from
    { 584, 74, "LEFT" },    -- known by
}
local ROWS = 13
local FARM_MAX = 25

RU.filter = { missing = true }

local KIND_COLOR = { vendor = { 0.49, 0.88, 0.54 }, drop = { 1, 0.6, 0.25 }, dungeon = { 1, 0.6, 0.25 },
    object = { 1, 0.82, 0.3 }, quest = { 1, 0.82, 0.3 }, world = { 0.6, 0.62, 0.66 } }

local function cycle(list, current)
    if current == nil then return list[1] end
    for i, v in ipairs(list) do
        if v == current then return list[i + 1] end
    end
    return nil
end

local function kindText(k)
    local L = ns.L
    if not k then return UI.Colored(L.RCP_KIND_none, { 0.6, 0.62, 0.66 }) end
    return UI.Colored(L["RCP_KIND_" .. k], KIND_COLOR[k] or { 1, 1, 1 })
end

-- the farmable ones of a list: { { id, count = 1 } }
local function farmItems(list)
    local out = {}
    for _, e in ipairs(list) do
        if e.src.kind and e.src.kind ~= "quest" then out[#out + 1] = { id = e.r.id, count = 1 } end
        if #out >= FARM_MAX then break end
    end
    return out
end

local page

local function build(p)
    page = p
    local T, C, L = ns.Theme, ns.Theme.C, ns.L
    local f = RU.filter

    local title = T.Text(p, L.TAB_RECIPES, 18)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetWidth(200)

    local y = -44
    local function button(fn)
        local b = T.FlatButton(p, "", 200, 22)
        b:SetPoint("TOPLEFT", 10, y)
        b:SetScript("OnClick", function() fn(); p.sel = nil; UI.Render() end)
        y = y - 26
        return b
    end
    p.prof = button(function() f.prof = cycle(ns.Recipes.PROFS, f.prof) end)
    p.kind = button(function() f.kind = cycle(ns.Recipes.KINDS, f.kind) end)
    p.missing = button(function() f.missing = not f.missing or nil end)
    p.missing.tip = L.RCP_F_MISSING_TIP
    p.mine = button(function() f.mine = not f.mine or nil end)
    p.mine.tip = L.RCP_F_MINE_TIP
    y = y - 10
    p.farmAll = T.FlatButton(p, L.RCP_FARM_ALL, 200, 26)
    p.farmAll:SetPoint("TOPLEFT", 10, y)
    p.farmAll:SetScript("OnClick", function()
        local items = farmItems(ns.Recipes.List(f))
        if #items > 0 then ns.Recipes.FarmGuide(items, L.RCP_FARM_TITLE) end
    end)
    p.hint = T.Text(p, "", 11, C.muted)
    p.hint:SetPoint("TOPLEFT", 14, y - 36)
    p.hint:SetWidth(196)
    if p.hint.SetJustifyV then p.hint:SetJustifyV("TOP") end

    local divider = p:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 218, -10)
    divider:SetPoint("BOTTOMLEFT", 218, 10)
    divider:SetWidth(1)
    divider:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)

    local X = 228
    p.head = T.Text(p, "", 18)
    p.head:SetPoint("TOPLEFT", X, -10)
    p.head:SetWidth(640)
    p.sub = T.Text(p, "", 11, C.muted)
    p.sub:SetPoint("TOPLEFT", X, -32)
    p.sub:SetWidth(640)
    for _, fs in ipairs({ p.head, p.sub }) do if fs.SetWordWrap then fs:SetWordWrap(false) end end

    local head = UI.Header(p, COLS, { L.RCP_COL_RECIPE, L.RCP_COL_PROF, L.RCP_COL_SOURCE, L.RCP_COL_KNOWN })
    head:SetPoint("TOPLEFT", X - 4, -54)
    head:SetWidth(660)
    p.rows = UI.List(p, COLS, ROWS, true)
    p.rows:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    p.rows:SetSize(660, ROWS * UI.ROW_H)

    -- the chosen recipe
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", X - 4, -364)
    box:SetSize(660, 104)
    T.Fill(box, "card")
    T.Border(box, "line")
    p.lines = {}
    for i = 1, 3 do
        local fs = T.Text(box, "", 11)
        fs:SetPoint("TOPLEFT", 10, -8 - (i - 1) * 14)
        fs:SetWidth(640)
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        p.lines[i] = fs
    end
    local function btn(label, w, fn)
        local b = T.FlatButton(box, label, w, 22)
        b:SetScript("OnClick", function() if p.sel then fn(p.sel) end end)
        return b
    end
    p.waypoint = btn(L.WRIT_WAYPOINT, 110, function(e)
        if not ns.Recipes.Waypoint(e.src, e.r.name) then ns.Print(L.WRIT_NO_PLACE) end
    end)
    p.waypoint:SetPoint("BOTTOMLEFT", 10, 10)
    p.toList = btn(L.WRIT_TO_LIST, 150, function(e)
        ns.ListsUI.PickList(p.toList, function(listId) ns.ListsUI.AddItem(e.r.id, 1, listId) end)
    end)
    p.toList:SetPoint("LEFT", p.waypoint, "RIGHT", 6, 0)
    p.farm = btn(L.RCP_FARM_ONE, 150, function(e)
        ns.Recipes.FarmGuide({ { id = e.r.id, count = 1 } }, e.r.name)
    end)
    p.farm:SetPoint("LEFT", p.toList, "RIGHT", 6, 0)
end

local function rowTip(owner, e)
    local L, C = ns.L, ns.Theme.C
    local lines = { UI.Colored(L.RCP_COL_SOURCE .. ": ", C.muted) .. ns.Recipes.SourceText(e.src) }
    if #e.known > 0 then lines[#lines + 1] = UI.Colored(L.RCP_KNOWN_BY .. ": ", C.muted) .. table.concat(e.known, ", ") end
    UI.ItemTip(owner, e.r.id, lines)
end

local function render(p)
    local L, C = ns.L, ns.Theme.C
    local f = RU.filter
    local ready = ns.Recipes.Ready()
    local sideline = ns.Recipes.Sideline() ~= nil

    p.prof:SetText(L.WRIT_F_PROF .. ": " .. (f.prof and (L["PROF_" .. f.prof] or f.prof) or L.WRIT_ALL))
    p.prof:SetPrimary(f.prof ~= nil)
    p.kind:SetText(L.RCP_F_KIND .. ": " .. (f.kind and L["RCP_KIND_" .. f.kind] or L.WRIT_ALL))
    p.kind:SetPrimary(f.kind ~= nil)
    p.missing:SetText(L.RCP_F_MISSING)
    p.missing:SetPrimary(f.missing == true)
    p.mine:SetText(L.RCP_F_MINE)
    p.mine:SetPrimary(f.mine == true)

    if not ready then
        p.head:SetText(L.TAB_RECIPES)
        p.sub:SetText(L.RCP_NO_QUESTIEDB)
        p.rows:SetData({}, true)
        p.hint:SetText("")
        p.farmAll:SetUsable(false)
        for i = 1, 3 do p.lines[i]:SetText("") end
        for _, b in ipairs({ p.waypoint, p.toList, p.farm }) do b:SetUsable(false) end
        return
    end

    local list = ns.Recipes.List(f)
    local rows = {}
    for _, e in ipairs(list) do
        local name, q, icon = UI.ItemName(e.r.id)
        if name:sub(1, 1) == "#" then name = e.r.name end
        rows[#rows + 1] = {
            icon = icon,
            cells = {
                "|c" .. ns.Catalog.QualityHex(q) .. name .. "|r",
                L["PROF_" .. e.r.prof] or e.r.prof,
                kindText(e.src.kind) .. "  " .. UI.Colored(ns.Recipes.SourceText(e.src), C.muted),
                #e.known > 0 and UI.Colored(e.known[1] .. (#e.known > 1 and (" +" .. (#e.known - 1)) or ""), { 0.49, 0.88, 0.54 })
                    or UI.Colored(L.RCP_NOBODY, C.muted),
            },
            selected = p.sel ~= nil and p.sel.r.id == e.r.id,
            onClick = function() p.sel = e; UI.Render() end,
            onEnter = function(self) rowTip(self, e) end,
        }
    end
    p.rows:SetData(rows, true)
    p.head:SetText(L.TAB_RECIPES .. (f.prof and ("  ·  " .. (L["PROF_" .. f.prof] or f.prof)) or ""))
    p.sub:SetText(string.format(L.RCP_SUB, #list))
    local farm = farmItems(list)
    p.farmAll:SetUsable(sideline and #farm > 0)
    p.farmAll.tip = sideline and string.format(L.RCP_FARM_ALL_TIP, #farm, FARM_MAX) or L.RCP_NO_SIDELINE
    p.hint:SetText(sideline and L.RCP_HINT or (L.RCP_HINT .. "\n\n" .. L.RCP_NO_SIDELINE))

    -- the chosen recipe
    local e = p.sel
    for _, b in ipairs({ p.waypoint, p.toList, p.farm }) do b:SetUsable(e ~= nil) end
    if not e then
        p.lines[1]:SetText(UI.Colored(L.RCP_PICK, C.muted))
        p.lines[2]:SetText("")
        p.lines[3]:SetText("")
        return
    end
    local s = e.src
    local function where(x) return x.zone and (x.name .. " (" .. x.zone .. ")") or x.name end
    local parts = {}
    for i, v in ipairs(s.vendors) do if i <= 2 then parts[#parts + 1] = string.format(L.RCP_SRC_VENDOR, where(v)) end end
    for i, d in ipairs(s.drops) do if i <= 3 then parts[#parts + 1] = string.format(L.RCP_SRC_DROP, where(d)) end end
    if s.objects[1] then parts[#parts + 1] = string.format(L.RCP_SRC_OBJECT, s.objects[1]) end
    if s.quests[1] then parts[#parts + 1] = string.format(L.RCP_SRC_QUEST, s.quests[1]) end
    if s.world then parts[#parts + 1] = string.format(L.RCP_SRC_WORLD, s.world) end
    p.lines[1]:SetText(UI.Colored(L.RCP_COL_SOURCE .. ": ", C.muted) .. (#parts > 0 and table.concat(parts, "  ·  ") or L.RCP_SRC_UNKNOWN))
    p.lines[2]:SetText(UI.Colored(L.RCP_KNOWN_BY .. ": ", C.muted) ..
        (#e.known > 0 and UI.Colored(table.concat(e.known, ", "), { 0.49, 0.88, 0.54 }) or L.RCP_NOBODY))
    local learn = {}
    for i, l in ipairs(ns.Recipes.Learners(e.r.prof)) do
        if i > 6 then break end
        learn[#learn + 1] = l.char .. " " .. l.rank .. "/" .. l.max
    end
    p.lines[3]:SetText(UI.Colored(string.format(L.RCP_LEARNERS, L["PROF_" .. e.r.prof] or e.r.prof) .. ": ", C.muted) ..
        (#learn > 0 and table.concat(learn, ", ") or L.RCP_NOBODY))
    p.waypoint:SetUsable((s.vendors[1] and s.vendors[1].point or s.drops[1] and s.drops[1].point) ~= nil)
    p.farm:SetUsable(sideline and s.kind ~= nil and s.kind ~= "quest")
    p.farm.tip = sideline and L.RCP_FARM_ONE_TIP or L.RCP_NO_SIDELINE
end

UI.pages.recipes = { label = "TAB_RECIPES", build = build, render = render }
