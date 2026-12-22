local _, ns = ...

-- Reads the recipes from an open profession window. The game only tells an
-- addon about recipes while that window is open, so every character has to
-- open each profession once (and after learning new recipes).
-- Modern client (WoW Forever): C_TradeSkillUI. Classic clients: two windows,
-- trade skills (most professions) and crafts (enchanting, poisons).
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

-- ---------------------------------------------------------------------------
-- Modern client (WoW Forever): one professions window, C_TradeSkillUI.
-- Only reads; never selects a recipe or touches Blizzard's window.
-- ---------------------------------------------------------------------------
local BASIC = 1   -- Enum.CraftingReagentType.Basic

local function modernApi()
    local t = _G.C_TradeSkillUI
    if type(t) == "table" and type(t.GetAllRecipeIDs) == "function" and type(t.GetRecipeSchematic) == "function" then return t end
    return nil
end
S.Modern = modernApi

-- The window shows someone else's recipes (a link), the guild's or an NPC's: not ours.
local function notOurs(t)
    for _, fn in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting", "IsRuneforging" }) do
        if ns.IsTrue(ns.Call(t[fn])) then return true end
    end
    return false
end

local function readModern(t)
    if t.IsTradeSkillReady and ns.Call(t.IsTradeSkillReady) == false then return nil end
    if notOurs(t) then return nil end
    local base = ns.Call(t.GetBaseProfessionInfo)
    if type(base) ~= "table" then return nil end
    local prof = ns.Data.ProfById(ns.Num(base.professionID)) or ns.Data.ProfKey(ns.Str(base.professionName))
    if not prof then return nil end
    -- the skill: the expansion tier if there is one, else the base profession
    local child = ns.Call(t.GetChildProfessionInfo)
    local rank, max = ns.Num(base.skillLevel), ns.Num(base.maxSkillLevel)
    if type(child) == "table" and (ns.Num(child.maxSkillLevel) or 0) > 0 then
        rank, max = ns.Num(child.skillLevel), ns.Num(child.maxSkillLevel)
    end
    local recipes = {}
    local ids = ns.Call(t.GetAllRecipeIDs)
    for _, recipeID in ipairs(type(ids) == "table" and ids or {}) do
        local info = ns.Call(t.GetRecipeInfo, recipeID)
        if type(info) == "table" and info.learned == true and not info.isDummyRecipe and not info.isGatheringRecipe
            and not info.isRecraft then
            local sch = ns.Call(t.GetRecipeSchematic, recipeID, false)
            if type(sch) == "table" then
                -- the item it makes: outputItemID in the schematic, else the output data
                local item = ns.Num(sch.outputItemID) or ns.Num(sch.productItemID)
                if not item or item == 0 then
                    local out = ns.Call(t.GetRecipeOutputItemData or function() end, recipeID)
                    item = type(out) == "table" and ns.Num(out.itemID) or nil
                end
                if item == 0 then item = nil end
                -- long cooldowns (transmutes, Mooncloth …)
                ns.Cooldowns.FromRecipe(recipeID, prof, ns.Str(info.name), item)
                local reagents, ok = {}, true
                for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                    local required = slot.required ~= false and (slot.reagentType == nil or slot.reagentType == BASIC)
                    if required then
                        local first = slot.reagents and slot.reagents[1]
                        local id = first and ns.Num(first.itemID)
                        local count = ns.Num(slot.quantityRequired)
                        if id and count and count > 0 then reagents[#reagents + 1] = { id, count } else ok = false end
                    end
                end
                if ok then
                    recipes[(item and "i" .. item) or ("e" .. recipeID)] = {
                        -- 0.1/0.2-beta stored every recipe as "e<recipeID>": replace that key
                        old = item and ("e" .. recipeID) or nil,
                        item = item, spell = not item and recipeID or nil,
                        made = math.max(1, ns.Num(sch.quantityMin) or 1),
                        icon = ns.Plain(info.icon), prof = prof, name = ns.Str(info.name), reagents = reagents,
                    }
                end
            end
        end
    end
    return prof, rank, max, recipes
end
S._readModern = readModern

-- Scans the open window ("trade" or "craft" in the classic client). True if something changed.
function S.Run(kind)
    local prof, rank, max, recipes
    local t = modernApi()
    if t and kind ~= "craft" then
        prof, rank, max, recipes = readModern(t)
    else
        prof, rank, max, recipes = read(kind == "craft" and S.CRAFT or S.TRADE)
    end
    if not prof then return false end
    return ns.Data.SaveOwn(prof, rank, max, recipes)
end

S._read = read
