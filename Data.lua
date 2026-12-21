local _, ns = ...

-- What everyone can craft, kept for good in CraftlineDB:
--   chars[Name-Realm]  = { account, class, stamp, profs = { [prof] = { rank, max, recipes = { [key] = true } } } }
--   recipes[key]       = { item, spell, made, icon, prof, name, reagents = { { id, count }, ... } }
--   accounts[id]       = { name, seen }   -- name: the character last seen on that account
-- A recipe key is "i<itemID>" for things that make an item, "e<spellID>" for
-- enchants that make none. One account id per WoW account groups mains and alts,
-- so a twink's recipes stay in the shop while you play your main.
local D = {}
ns.Data = D

-- Profession names as the client shows them -> one key in every language.
local PROF = {
    alchemy = { "Alchemy", "Alchimie", "Alchemie" },
    blacksmithing = { "Blacksmithing", "Schmiedekunst" },
    enchanting = { "Enchanting", "Verzauberkunst" },
    engineering = { "Engineering", "Ingenieurskunst" },
    leatherworking = { "Leatherworking", "Lederverarbeitung" },
    tailoring = { "Tailoring", "Schneiderei" },
    cooking = { "Cooking", "Kochkunst" },
    firstaid = { "First Aid", "Erste Hilfe" },
    mining = { "Mining", "Bergbau", "Smelting", "Verhüttung" },
    jewelcrafting = { "Jewelcrafting", "Juwelierskunst" },
    poisons = { "Poisons", "Gifte" },
    inscription = { "Inscription", "Inschriftenkunde" },
}
-- skill line ids of the professions (modern client)
local BY_ID = { [171] = "alchemy", [164] = "blacksmithing", [333] = "enchanting", [202] = "engineering",
    [165] = "leatherworking", [197] = "tailoring", [185] = "cooking", [129] = "firstaid", [186] = "mining",
    [755] = "jewelcrafting", [773] = "inscription" }
function D.ProfById(id) return id and BY_ID[id] or nil end
D.PROFS = { "alchemy", "blacksmithing", "enchanting", "engineering", "leatherworking", "tailoring",
    "cooking", "firstaid", "mining", "jewelcrafting", "inscription", "poisons" }
local byName = {}
for key, names in pairs(PROF) do
    for _, n in ipairs(names) do byName[n:lower()] = key end
end

function D.ProfKey(name)
    if type(name) ~= "string" then return nil end
    return byName[name:lower()]
end

function D.ProfName(key)
    return ns.L["PROF_" .. tostring(key)] or tostring(key)
end

function D.MyAccount() return ns.db.account end

-- ---------------------------------------------------------------------------
-- Accounts
-- ---------------------------------------------------------------------------
function D.SeeAccount(acc, charFull)
    if type(acc) ~= "string" or acc == "" then return end
    local a = ns.db.accounts[acc] or {}
    ns.db.accounts[acc] = a
    if charFull then a.name = ns.Bare(charFull) end
    a.seen = ns.Now()
end

function D.AccountName(acc)
    if acc == nil or acc == "" then return ns.L.ANYONE end
    local a = ns.db.accounts[acc]
    if a and a.name then return a.name end
    -- unknown account: the first character we know of it
    for full, c in pairs(ns.db.chars) do
        if c.account == acc then return ns.Bare(full) end
    end
    return "?"
end

-- the characters of one account, sorted by name
function D.CharsOf(acc)
    local out = {}
    for full, c in pairs(ns.db.chars) do
        if c.account == acc then out[#out + 1] = full end
    end
    table.sort(out)
    return out
end

function D.Accounts()
    local seen, out = {}, {}
    for _, c in pairs(ns.db.chars) do
        if c.account and not seen[c.account] then
            seen[c.account] = true
            out[#out + 1] = c.account
        end
    end
    table.sort(out, function(a, b) return D.AccountName(a):lower() < D.AccountName(b):lower() end)
    return out
end

-- ---------------------------------------------------------------------------
-- Recipes
-- ---------------------------------------------------------------------------
local function validDef(def)
    return type(def) == "table" and (tonumber(def.item) or tonumber(def.spell)) and type(def.reagents) == "table"
end

function D.Def(key) return ns.db.recipes[key] end

-- stores a recipe definition; true if it was new or changed
function D.StoreDef(key, def)
    if type(key) ~= "string" or not validDef(def) then return false end
    local old = ns.db.recipes[key]
    local same = old and old.made == def.made and #old.reagents == #def.reagents and old.prof == def.prof
    if same then
        for i, r in ipairs(def.reagents) do
            if not old.reagents[i] or old.reagents[i][1] ~= r[1] or old.reagents[i][2] ~= r[2] then same = false; break end
        end
    end
    if same then
        -- keep a known name, take a missing icon
        if not old.icon and def.icon then old.icon = def.icon end
        if not old.name and def.name then old.name = def.name end
        return false
    end
    ns.db.recipes[key] = {
        item = tonumber(def.item), spell = tonumber(def.spell), made = tonumber(def.made) or 1,
        icon = def.icon, prof = def.prof, name = def.name, reagents = def.reagents,
    }
    return true
end

-- The player's own scan of one profession. Adds recipes, never removes them
-- (a collapsed header or a filter in the window hides some). True if anything changed.
function D.SaveOwn(prof, rank, max, recipes)
    if not prof then return false end
    local me = ns.Me()
    local c = ns.db.chars[me] or { profs = {} }
    ns.db.chars[me] = c
    c.account = ns.db.account
    c.class = select(2, ns.Call(_G.UnitClass, "player")) or c.class
    c.profs = type(c.profs) == "table" and c.profs or {}
    local p = c.profs[prof] or { recipes = {} }
    c.profs[prof] = p
    local changed = not c.stamp
    if rank and p.rank ~= rank then p.rank = rank; changed = true end
    if max and p.max ~= max then p.max = max; changed = true end
    for key, def in pairs(recipes or {}) do
        if D.StoreDef(key, def) then changed = true end
        if not p.recipes[key] then p.recipes[key] = true; changed = true end
        if def.old and p.recipes[def.old] then p.recipes[def.old] = nil; changed = true end
    end
    if changed then c.stamp = ns.Now() end
    D.SeeAccount(ns.db.account, me)
    return changed
end

-- removes a profession from one of the player's own characters (unlearned)
function D.ForgetProf(full, prof)
    local c = ns.db.chars[full]
    if not (c and c.account == ns.db.account and c.profs and c.profs[prof]) then return false end
    c.profs[prof] = nil
    c.stamp = ns.Now()
    return true
end

-- A character's data from the group; kept only if it is newer than ours.
-- Our own account's characters are never overwritten from outside.
function D.StoreChar(full, entry)
    if type(full) ~= "string" or type(entry) ~= "table" or not entry.account then return false end
    if entry.account == ns.db.account then return false end
    local old = ns.db.chars[full]
    if old and (old.stamp or 0) >= (entry.stamp or 0) then return false end
    ns.db.chars[full] = entry
    return true
end

-- recipe keys someone can craft that we have no definition for
function D.MissingDefs(full)
    local c = ns.db.chars[full]
    local out = {}
    for _, p in pairs(c and c.profs or {}) do
        for key in pairs(p.recipes or {}) do
            if not ns.db.recipes[key] then out[#out + 1] = key end
        end
    end
    table.sort(out)
    return out
end

-- Who can craft a recipe: { { char, account, prof } }, one entry per player
-- (account). If a main and a twink both can, the character the player is on
-- right now wins, else the first by name.
function D.Crafters(key)
    local best = {}
    local peers = ns.Sync and ns.Sync.Peers() or {}
    local me = ns.Me()
    for full, c in pairs(ns.db.chars) do
        for prof, p in pairs(c.profs or {}) do
            if p.recipes and p.recipes[key] then
                local acc = c.account
                local current = (acc == ns.db.account and full == me) or (peers[acc] and peers[acc].char == full)
                local old = best[acc]
                if not old or (current and not old.current) or (current == old.current and full < old.char) then
                    best[acc] = { char = full, account = acc, prof = prof, current = current or false }
                end
                break
            end
        end
    end
    local out = {}
    for _, cr in pairs(best) do out[#out + 1] = cr end
    table.sort(out, function(a, b) return a.char < b.char end)
    return out
end

function D.CanCraft(acc, key)
    for _, cr in ipairs(D.Crafters(key)) do
        if cr.account == acc then return cr.char end
    end
    return nil
end

-- every recipe key at least one known character can craft
function D.AllKeys()
    local set = {}
    for _, c in pairs(ns.db.chars) do
        for _, p in pairs(c.profs or {}) do
            for key in pairs(p.recipes or {}) do set[key] = true end
        end
    end
    return set
end

-- Forgets recipe definitions nobody needs any more: no character can craft
-- them and no order or cart line points at them (e.g. the "e<recipeID>" keys
-- 0.1/0.2-beta2 stored before items were read correctly). Returns the count.
function D.PruneDefs()
    local used = D.AllKeys()
    for _, o in pairs(ns.db.orders or {}) do if o.key then used[o.key] = true end end
    for _, it in ipairs(ns.db.cart or {}) do if it.key then used[it.key] = true end end
    local n = 0
    for key in pairs(ns.db.recipes) do
        if not used[key] then ns.db.recipes[key] = nil; n = n + 1 end
    end
    return n
end

function D.RecipeCount(full)
    local c = ns.db.chars[full]
    local n = 0
    for _, p in pairs(c and c.profs or {}) do
        for _ in pairs(p.recipes or {}) do n = n + 1 end
    end
    return n
end
