local _, ns = ...

-- The shop's product list: every recipe the group can craft, with its
-- name and icon in the player's own language, a category, the crafters
-- (Express = their player is in the group right now) and filters.
local Cat = {}
ns.Catalog = Cat

-- categories in sidebar order; item class ids from the game
Cat.CATEGORIES = { "all", "weapon", "armor", "consumable", "enchant", "container", "tradegoods", "other" }
local BY_CLASS = { [0] = "consumable", [1] = "container", [2] = "weapon", [4] = "armor", [7] = "tradegoods" }

-- name, icon, quality, item class, required level, subclass of a recipe
-- (from the game if it knows the item yet; level nil until then)
function Cat.Info(key, def)
    def = def or ns.Data.Def(key)
    if not def then return "?", nil, 1, nil end
    local name, icon, quality, class, level, subclass, equipLoc
    if def.item then
        local _
        name, quality, _, level = ns.ItemInfo(def.item)
        icon, class, subclass, equipLoc = ns.ItemInstant(def.item)
        if equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP_IGNORE" or equipLoc == "INVTYPE_NON_EQUIP" then equipLoc = nil end
    elseif def.spell then
        name, icon = ns.SpellInfo(def.spell)
    end
    return name or def.name or "?", icon or def.icon, quality or 1, class, level, subclass, equipLoc
end

function Cat.Category(key, def)
    def = def or ns.Data.Def(key)
    if not def then return "other" end
    if not def.item then return "enchant" end
    local _, _, _, class = Cat.Info(key, def)
    return BY_CLASS[class or -1] or "other"
end

-- { r, g, b } of a rarity
function Cat.QualityRGB(q)
    local c = _G.ITEM_QUALITY_COLORS and _G.ITEM_QUALITY_COLORS[q or 1]
    if type(c) == "table" and c.r then return { c.r, c.g, c.b } end
    local hex = Cat.QualityHex(q)
    return { tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255 }
end

function Cat.QualityHex(q)
    local c = _G.ITEM_QUALITY_COLORS and _G.ITEM_QUALITY_COLORS[q or 1]
    if type(c) == "table" and c.hex then return (c.hex:gsub("^|c", "")) end
    local fallback = { [0] = "ff9d9d9d", "ffffffff", "ff1eff00", "ff0070dd", "ffa335ee", "ffff8000" }
    return fallback[q or 1] or "ffffffff"
end

-- how often the group ordered each recipe (for "bestsellers")
function Cat.Popularity()
    local count = {}
    for _, o in pairs(ns.db.orders) do
        if o.status ~= "cancelled" and o.status ~= "declined" then
            count[o.key] = (count[o.key] or 0) + (o.qty or 1)
        end
    end
    return count
end

-- Products after filters. filter = { category, prof, search, prime, mine, sort ("name" | "popular" | "price"),
--   qualities = { [q] = true }, levelMin, levelMax, subclass ("class:sub"), maxCost (copper), haveMats,
--   slot (equip slot, robes count as chest), wearable (the player's class and level can use it),
--   crafter (account) }
-- Works without a group too: everything Craftline remembers is in the list.
-- Level filters skip enchants and items the game hasn't loaded yet (they
-- show up once it has).
function Cat.List(filter)
    filter = filter or {}
    local online = ns.Sync and ns.Sync.OnlineAccounts() or {}
    local search = filter.search and filter.search ~= "" and filter.search:lower() or nil
    local popular = Cat.Popularity()
    local out = {}
    for key in pairs(ns.Data.AllKeys()) do
        local def = ns.Data.Def(key)
        if def then
            local name, icon, quality, class, level, subclass, equipLoc = Cat.Info(key, def)
            local slot = Cat.SLOT_GROUP[equipLoc] or equipLoc
            -- enchants: the slot they go on ("Armschiene - …")
            if not slot and not def.item then slot = Cat.EnchantSlot(def, name) end
            local category = Cat.Category(key, def)
            local crafters = ns.Data.Crafters(key)
            local prime = false
            for _, cr in ipairs(crafters) do
                cr.online = online[cr.account] and true or false
                if cr.online then prime = true end
            end
            local mine = false
            for _, cr in ipairs(crafters) do if cr.account == ns.db.account then mine = true end end
            local sub = class and subclass and (class .. ":" .. subclass) or nil
            local keep = (not filter.category or filter.category == "all" or filter.category == category)
                and (not filter.mine or mine)
                and (not filter.qualities or not next(filter.qualities) or filter.qualities[quality] == true)
                and (not filter.levelMin or (level and level >= filter.levelMin))
                and (not filter.levelMax or (level and level <= filter.levelMax))
                and (not filter.subclass or filter.subclass == sub)
                and (not filter.slot or filter.slot == slot)
                and (not filter.wearable or Cat.CanUse(class, subclass, level, equipLoc))
                and (not filter.crafter or Cat.HasCrafter(crafters, filter.crafter))
                and (not filter.prof or filter.prof == def.prof)
                and (not filter.prime or prime)
                and (not search or name:lower():find(search, 1, true) ~= nil)
            if keep then
                out[#out + 1] = {
                    key = key, def = def, name = name, icon = icon, quality = quality, category = category,
                    crafters = crafters, prime = prime, mine = mine, popular = popular[key] or 0,
                    level = level, class = class, subclass = subclass, sub = sub, slot = slot,
                }
            end
        end
    end
    -- filters that need prices or bag counts, only when set
    if filter.maxCost or filter.haveMats then
        local keep = {}
        for _, p in ipairs(out) do
            local cost, complete = ns.Price.Mats(p.def, 1)
            local ok = not filter.maxCost or (complete and cost <= filter.maxCost)
            if ok and filter.haveMats then ok = Cat.HaveMats(p.def, 1) end
            if ok then keep[#keep + 1] = p end
        end
        out = keep
    end
    local sort = filter.sort or "name"
    if sort == "price" then
        for _, p in ipairs(out) do p.price = (ns.Price.Mats(p.def, 1)) end
    end
    table.sort(out, function(a, b)
        if sort == "popular" and a.popular ~= b.popular then return a.popular > b.popular end
        if sort == "price" and a.price ~= b.price then return a.price < b.price end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return out
end

-- ---------------------------------------------------------------------------
-- Equip slots, "can I use it", crafters
-- ---------------------------------------------------------------------------
-- robes are chest pieces, ranged slots one group
Cat.SLOT_GROUP = { INVTYPE_ROBE = "INVTYPE_CHEST", INVTYPE_RANGEDRIGHT = "INVTYPE_RANGED" }
local SLOT_ORDER = { "INVTYPE_HEAD", "INVTYPE_NECK", "INVTYPE_SHOULDER", "INVTYPE_CLOAK", "INVTYPE_CHEST",
    "INVTYPE_BODY", "INVTYPE_TABARD", "INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS",
    "INVTYPE_FEET", "INVTYPE_FINGER", "INVTYPE_TRINKET", "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND",
    "INVTYPE_2HWEAPON", "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_RANGED",
    "INVTYPE_THROWN", "INVTYPE_AMMO", "INVTYPE_BAG", "INVTYPE_QUIVER", "WEAPON", "2HWEAPON" }
local SLOT_RANK = {}
for i, s in ipairs(SLOT_ORDER) do SLOT_RANK[s] = i end

-- Enchant recipes say where they go: "Enchant Bracer - Minor Health" (EN),
-- "Armschiene - Schwache Gesundheit" (DE). Weapon enchants fit every weapon,
-- so they get their own groups "WEAPON" and "2HWEAPON".
local ENCHANT_SLOT = {
    bracer = "INVTYPE_WRIST", armschiene = "INVTYPE_WRIST", bracers = "INVTYPE_WRIST",
    chest = "INVTYPE_CHEST", brust = "INVTYPE_CHEST",
    cloak = "INVTYPE_CLOAK", umhang = "INVTYPE_CLOAK",
    boots = "INVTYPE_FEET", stiefel = "INVTYPE_FEET",
    gloves = "INVTYPE_HAND", handschuhe = "INVTYPE_HAND",
    shield = "INVTYPE_SHIELD", schild = "INVTYPE_SHIELD",
    head = "INVTYPE_HEAD", kopf = "INVTYPE_HEAD",
    shoulder = "INVTYPE_SHOULDER", schulter = "INVTYPE_SHOULDER",
    legs = "INVTYPE_LEGS", beine = "INVTYPE_LEGS",
    ring = "INVTYPE_FINGER",
    weapon = "WEAPON", waffe = "WEAPON",
    ["2h weapon"] = "2HWEAPON", ["2h-waffe"] = "2HWEAPON", ["2h waffe"] = "2HWEAPON",
    zweihandwaffe = "2HWEAPON", ["zweihändige waffe"] = "2HWEAPON", ["two-handed weapon"] = "2HWEAPON",
}
function Cat.EnchantSlot(def, ...)
    local names = { ... }
    names[#names + 1] = def and def.name
    for _, name in ipairs(names) do
        if type(name) == "string" then
            local n = name:lower():gsub("^enchant%s+", ""):gsub("^verzaubern%s*:?%s*", "")
            local head = n:match("^(.-)%s+%-%s") or n:match("^(.-)%s*:%s")
            if head and ENCHANT_SLOT[head] then return ENCHANT_SLOT[head] end
        end
    end
    return nil
end

function Cat.SlotName(slot)
    return ns.L["SLOT_" .. tostring(slot)] or ns.Str(_G[slot]) or tostring(slot)
end

-- the equip slots among some products: { { slot, name, n } } in body order
function Cat.Slots(list)
    local seen, out = {}, {}
    for _, p in ipairs(list) do
        if p.slot then
            if not seen[p.slot] then
                seen[p.slot] = { slot = p.slot, name = Cat.SlotName(p.slot), n = 0 }
                out[#out + 1] = seen[p.slot]
            end
            seen[p.slot].n = seen[p.slot].n + 1
        end
    end
    table.sort(out, function(a, b) return (SLOT_RANK[a.slot] or 99) < (SLOT_RANK[b.slot] or 99) end)
    return out
end

-- Weapon and armor types each class can learn (classic rules: mail and plate
-- from level 40). Weapon subclasses: 0 1h axe, 1 2h axe, 2 bow, 3 gun, 4 1h mace,
-- 5 2h mace, 6 polearm, 7 1h sword, 8 2h sword, 10 staff, 13 fist, 15 dagger,
-- 16 thrown, 18 crossbow, 19 wand, 20 fishing pole. Armor: 1 cloth, 2 leather,
-- 3 mail, 4 plate, 6 shield.
local function set(...) local t = {}; for _, v in ipairs({ ... }) do t[v] = true end; return t end
local WEAPONS = {
    WARRIOR = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18, 20),
    PALADIN = set(0, 1, 4, 5, 6, 7, 8, 20),
    HUNTER = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18, 20),
    ROGUE = set(2, 3, 4, 7, 13, 15, 16, 18, 20),
    PRIEST = set(4, 10, 15, 19, 20),
    SHAMAN = set(0, 1, 4, 5, 10, 13, 15, 20),
    MAGE = set(7, 10, 15, 19, 20),
    WARLOCK = set(7, 10, 15, 19, 20),
    DRUID = set(4, 5, 10, 13, 15, 20),
}
-- best armor: { before 40, from 40 }, shields
local ARMOR = {
    WARRIOR = { 3, 4, true }, PALADIN = { 3, 4, true }, HUNTER = { 2, 3 }, SHAMAN = { 2, 3, true },
    ROGUE = { 2, 2 }, DRUID = { 2, 2 }, PRIEST = { 1, 1 }, MAGE = { 1, 1 }, WARLOCK = { 1, 1 },
}

function Cat.CanUse(class, subclass, level, equipLoc, playerClass, playerLevel)
    playerClass = playerClass or select(2, ns.Call(_G.UnitClass, "player"))
    playerLevel = playerLevel or ns.Num(ns.Call(_G.UnitLevel, "player")) or 1
    if level and level > playerLevel then return false end
    if class == 2 and WEAPONS[playerClass] and subclass then
        return WEAPONS[playerClass][subclass] == true
    end
    local armor = ARMOR[playerClass]
    if class == 4 and armor and subclass and equipLoc ~= "INVTYPE_CLOAK" then
        if subclass == 6 then return armor[3] == true end
        if subclass >= 1 and subclass <= 4 then
            return subclass <= (playerLevel >= 40 and armor[2] or armor[1])
        end
    end
    return true
end

function Cat.HasCrafter(crafters, acc)
    for _, cr in ipairs(crafters) do
        if cr.account == acc then return true end
    end
    return false
end

-- crafters among some products: { { account, n } }, most products first
function Cat.CrafterCounts(list)
    local seen, out = {}, {}
    for _, p in ipairs(list) do
        local done = {}
        for _, cr in ipairs(p.crafters) do
            if not done[cr.account] then
                done[cr.account] = true
                if not seen[cr.account] then
                    seen[cr.account] = { account = cr.account, n = 0 }
                    out[#out + 1] = seen[cr.account]
                end
                seen[cr.account].n = seen[cr.account].n + 1
            end
        end
    end
    table.sort(out, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.account < b.account
    end)
    return out
end

-- all mats for qty crafts in bags and bank?
function Cat.HaveMats(def, qty)
    for _, r in ipairs(def and def.reagents or {}) do
        if ns.ItemCount(r[1]) < r[2] * (qty or 1) then return false end
    end
    return def ~= nil
end

-- the item types (armor/weapon subclasses …) among some products: { { sub, name, n } }
function Cat.Subclasses(list)
    local seen, out = {}, {}
    for _, p in ipairs(list) do
        if p.sub and (p.class == 2 or p.class == 4) then
            if not seen[p.sub] then
                seen[p.sub] = { sub = p.sub, name = ns.SubclassName(p.class, p.subclass) or p.sub, n = 0 }
                out[#out + 1] = seen[p.sub]
            end
            seen[p.sub].n = seen[p.sub].n + 1
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- counts per category and per profession for the sidebar
function Cat.Counts()
    local cats, profs = { all = 0 }, {}
    for key in pairs(ns.Data.AllKeys()) do
        local def = ns.Data.Def(key)
        if def then
            local c = Cat.Category(key, def)
            cats[c] = (cats[c] or 0) + 1
            cats.all = cats.all + 1
            if def.prof then profs[def.prof] = (profs[def.prof] or 0) + 1 end
        end
    end
    return cats, profs
end
