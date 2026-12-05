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
    local name, icon, quality, class, level, subclass
    if def.item then
        local _
        name, quality, _, level = ns.ItemInfo(def.item)
        icon, class, subclass = ns.ItemInstant(def.item)
    elseif def.spell then
        name, icon = ns.SpellInfo(def.spell)
    end
    return name or def.name or "?", icon or def.icon, quality or 1, class, level, subclass
end

function Cat.Category(key, def)
    def = def or ns.Data.Def(key)
    if not def then return "other" end
    if not def.item then return "enchant" end
    local _, _, _, class = Cat.Info(key, def)
    return BY_CLASS[class or -1] or "other"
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
--   qualities = { [q] = true }, levelMin, levelMax, subclass ("class:sub"), maxCost (copper), haveMats }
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
            local name, icon, quality, class, level, subclass = Cat.Info(key, def)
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
                and (not filter.prof or filter.prof == def.prof)
                and (not filter.prime or prime)
                and (not search or name:lower():find(search, 1, true) ~= nil)
            if keep then
                out[#out + 1] = {
                    key = key, def = def, name = name, icon = icon, quality = quality, category = category,
                    crafters = crafters, prime = prime, mine = mine, popular = popular[key] or 0,
                    level = level, class = class, subclass = subclass, sub = sub,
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
