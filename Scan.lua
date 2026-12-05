local _, ns = ...

-- Reads the recipes from an open profession window. The game only tells an
-- addon about recipes while that window is open, so every character has to
-- open each profession once (and after learning new recipes).
-- Two windows: trade skills (most professions) and crafts (enchanting, poisons).
local S = {}
ns.Scan = S

local function itemId(link) return link and tonumber(tostring(link):match("item:(%d+)")) end
local function spellId(link)
    link = tostring(link or "")
    return tonumber(link:match("enchant:(%d+)")) or tonumber(link:match("spell:(%d+)"))
end

-- Reads one window through its functions (api = the trade skill or the craft set).
-- Returns prof, rank, max, recipes or nil.
local function read(api)
    local name, rank, max = ns.Call(api.line)
    name = ns.Str(name)
    local prof = ns.Data.ProfKey(name)
    if not prof then return nil end
    local recipes = {}
    local n = ns.Num(ns.Call(api.count)) or 0
    for i = 1, n do
        local kind = ns.Str(select(api.kindPos, ns.Call(api.info, i)))
        local recipeName = ns.Str((ns.Call(api.info, i)))
        if kind and kind ~= "header" and kind ~= "subheader" then
            local link = ns.Str(ns.Call(api.link, i))
            local item, spell = itemId(link), nil
            if not item then spell = spellId(link) or spellId(ns.Str(ns.Call(api.recipeLink or function() end, i))) end
            if item or spell then
                local reagents = {}
                local ok = true
                for r = 1, ns.Num(ns.Call(api.numReagents, i)) or 0 do
                    local rid = itemId(ns.Str(ns.Call(api.reagentLink, i, r)))
                    local count = ns.Num(select(3, ns.Call(api.reagentInfo, i, r)))
                    if rid and count then reagents[#reagents + 1] = { rid, count }
                    else ok = false end
                end
                -- reagents not loaded yet: skip, the next update brings them
                if ok then
                    local made = api.made and ns.Num((ns.Call(api.made, i))) or 1
                    recipes[(item and "i" .. item) or ("e" .. spell)] = {
                        item = item, spell = spell, made = made, icon = ns.Plain(ns.Call(api.icon, i)),
                        prof = prof, name = recipeName, reagents = reagents,
                    }
                end
            end
        end
    end
    return prof, ns.Num(rank), ns.Num(max), recipes
end

S.TRADE = {
    line = function() return _G.GetTradeSkillLine() end,
    count = function() return _G.GetNumTradeSkills() end,
    info = function(i) return _G.GetTradeSkillInfo(i) end, kindPos = 2,
    link = function(i) return _G.GetTradeSkillItemLink(i) end,
    recipeLink = function(i) return _G.GetTradeSkillRecipeLink and _G.GetTradeSkillRecipeLink(i) end,
    numReagents = function(i) return _G.GetTradeSkillNumReagents(i) end,
    reagentLink = function(i, r) return _G.GetTradeSkillReagentItemLink(i, r) end,
    reagentInfo = function(i, r) return _G.GetTradeSkillReagentInfo(i, r) end,
    made = function(i) return _G.GetTradeSkillNumMade(i) end,
    icon = function(i) return _G.GetTradeSkillIcon(i) end,
}

S.CRAFT = {
    line = function()
        if _G.GetCraftDisplaySkillLine then return _G.GetCraftDisplaySkillLine() end
        return _G.GetCraftSkillLine(1)
    end,
    count = function() return _G.GetNumCrafts() end,
    info = function(i) return _G.GetCraftInfo(i) end, kindPos = 3,
    link = function(i) return _G.GetCraftItemLink(i) end,
    recipeLink = function(i) return _G.GetCraftRecipeLink and _G.GetCraftRecipeLink(i) end,
    numReagents = function(i) return _G.GetCraftNumReagents(i) end,
    reagentLink = function(i, r) return _G.GetCraftReagentItemLink(i, r) end,
    reagentInfo = function(i, r) return _G.GetCraftReagentInfo(i, r) end,
    made = nil,
    icon = function(i) return _G.GetCraftIcon(i) end,
}

-- Scans the open window of that kind ("trade" or "craft"). True if something changed.
function S.Run(kind)
    local prof, rank, max, recipes = read(kind == "craft" and S.CRAFT or S.TRADE)
    if not prof then return false end
    return ns.Data.SaveOwn(prof, rank, max, recipes)
end

S._read = read
