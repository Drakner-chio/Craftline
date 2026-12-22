local ADDON, ns = ...

ns.name = ADDON
-- the packager writes the version into the TOC; "dev" for a git checkout
do
    local get = (_G.C_AddOns and _G.C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
    local ok, v = pcall(get or function() end, ADDON, "Version")
    ns.version = (ok and type(v) == "string" and not v:find("@", 1, true)) and v or "dev"
end

-- version of another addon, nil if it isn't loaded
function ns.AddonVersion(name)
    local A = _G.C_AddOns
    local loaded = A and A.IsAddOnLoaded or _G.IsAddOnLoaded
    local okL, isLoaded = pcall(loaded or function() end, name)
    if not okL or isLoaded ~= true then return nil end
    local get = (A and A.GetAddOnMetadata) or _G.GetAddOnMetadata
    local ok, v = pcall(get or function() end, name, "Version")
    if ok and type(v) == "string" and v ~= "" and not v:find("@", 1, true) then return v end
    return "?"
end

-- Secret values: game queries may return protected values. Never compare or
-- do arithmetic on them directly; only plain values pass these helpers.
local issecretvalue = _G.issecretvalue

function ns.Plain(value)
    if value == nil then return nil end
    if issecretvalue then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then return nil end
    end
    return value
end

function ns.Num(value)
    value = ns.Plain(value)
    if type(value) == "number" then return value end
    return nil
end

function ns.Str(value)
    value = ns.Plain(value)
    if type(value) == "string" then return value end
    return nil
end

function ns.IsTrue(value)
    return ns.Plain(value) == true
end

local function passResults(ok, ...)
    if ok then return ... end
    return nil
end

-- Calls fn safely; returns nothing on error.
function ns.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return passResults(pcall(fn, ...))
end

-- Item and spell queries: C_Item / C_Spell in the modern client, the old
-- globals as fallback.
local function pick(ns2, name)
    local t = _G[ns2]
    if type(t) == "table" and type(t[name]) == "function" then return t[name] end
    return _G[name]
end

-- name, quality, item level, required level (nil while the game doesn't know the item yet)
function ns.ItemInfo(id)
    local name, _, quality, ilvl, minLevel = ns.Call(pick("C_Item", "GetItemInfo"), id)
    return ns.Str(name), ns.Num(quality), ns.Num(ilvl), ns.Num(minLevel)
end

-- icon, item class id, subclass id, equip slot (known at once)
function ns.ItemInstant(id)
    local _, _, _, equipLoc, icon, class, subclass = ns.Call(pick("C_Item", "GetItemInfoInstant"), id)
    return ns.Plain(icon), ns.Num(class), ns.Num(subclass), ns.Str(equipLoc)
end

-- "Platte", "Dolche" … for a class and subclass
function ns.SubclassName(class, subclass)
    local fn = pick("C_Item", "GetItemSubClassInfo")
    return ns.Str((ns.Call(fn, class, subclass)))
end

-- count in bags and bank
function ns.ItemCount(id)
    return ns.Num(ns.Call(pick("C_Item", "GetItemCount"), id, true)) or 0
end

-- name, icon of a spell
function ns.SpellInfo(id)
    local S = _G.C_Spell
    if type(S) == "table" and type(S.GetSpellName) == "function" then
        return ns.Str(ns.Call(S.GetSpellName, id)), ns.Plain(ns.Call(S.GetSpellTexture, id))
    end
    local name, _, icon = ns.Call(_G.GetSpellInfo, id)
    return ns.Str(name), ns.Plain(icon)
end

-- Registers events the client knows; unknown ones are skipped instead of
-- raising an error (classic and modern clients differ).
function ns.RegisterEvents(frame, list)
    local valid = _G.C_EventUtils and _G.C_EventUtils.IsEventValid
    for _, e in ipairs(list) do
        if not valid or ns.Call(valid, e) == true then
            pcall(frame.RegisterEvent, frame, e)
        end
    end
end

-- Server time (the same on every client), else the local clock.
function ns.Now()
    return ns.Num(ns.Call(_G.GetServerTime)) or ns.Num(ns.Call(_G.time)) or 0
end

-- "Name-Realm" of the player
function ns.Me()
    local name = ns.Str(ns.Call(_G.UnitName, "player")) or "?"
    local realm = ns.Str(ns.Call(_G.GetNormalizedRealmName)) or ns.Str(ns.Call(_G.GetRealmName)) or ""
    realm = realm:gsub("%s", "")
    return realm ~= "" and (name .. "-" .. realm) or name, name, realm
end

function ns.Bare(full) return (tostring(full or ""):gsub("%-.*", "")) end

-- 123456 copper -> "12g 34s 56c" with coin icons (plain = no icons, for tests and chat)
function ns.FormatMoney(copper, plain)
    copper = math.floor((tonumber(copper) or 0) + 0.5)
    if copper < 0 then copper = 0 end
    local g, s, c = math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100
    local G = plain and "g" or "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
    local S = plain and "s" or "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
    local Cc = plain and "c" or "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. G end
    if s > 0 or (g > 0 and c > 0) then parts[#parts + 1] = s .. S end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. Cc end
    return table.concat(parts, " ")
end

-- "12g 5s", "3s", "1g" -> copper; plain numbers are gold. nil if it can't be read.
function ns.ParseMoney(text)
    text = tostring(text or ""):lower():gsub("%s+", "")
    if text == "" then return 0 end
    if text:match("^%d+[,.]?%d*$") then
        return math.floor((tonumber((text:gsub(",", "."))) or 0) * 10000 + 0.5)
    end
    local total, rest = 0, text
    for n, unit in text:gmatch("(%d+)([gsck])") do
        n = tonumber(n)
        if unit == "g" then total = total + n * 10000
        elseif unit == "s" then total = total + n * 100
        else total = total + n end
    end
    rest = rest:gsub("%d+[gsck]", "")
    if rest ~= "" then return nil end
    return total
end

-- Free text inside group messages: the separators (and "|", which the chat
-- would read as a code) become %XX.
function ns.Esc(s)
    return (tostring(s or ""):gsub("[%%%^~;,:|%.%*\r\n]", function(c) return string.format("%%%02X", c:byte()) end))
end

function ns.Unesc(s)
    return (tostring(s or ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

function ns.Print(msg)
    local frame = _G.DEFAULT_CHAT_FRAME
    if frame and frame.AddMessage then
        frame:AddMessage("|cff4fc3f7Craftline|r: " .. tostring(msg))
    end
end

ns.defaults = {
    minimapButton = true,
    look = "auto",
    ownLook = false,
    notify = true,          -- chat line when an order for you comes in or changes
    cdNotify = true,        -- chat line and sound when a long profession cooldown is ready
    tipPercent = 10,        -- suggested tip on top of the mat cost when the crafter buys the mats
}

local function randomId()
    local chars = "abcdefghijklmnopqrstuvwxyz0123456789"
    local out = {}
    for i = 1, 8 do
        local k = math.random(1, #chars)
        out[i] = chars:sub(k, k)
    end
    return table.concat(out)
end

function ns.InitDB()
    CraftlineDB = type(CraftlineDB) == "table" and CraftlineDB or {}
    ns.db = CraftlineDB
    for k, v in pairs(ns.defaults) do
        if ns.db[k] == nil then ns.db[k] = v end
    end
    for _, k in ipairs({ "chars", "recipes", "orders", "accounts", "cart", "items", "lists", "haves", "bags", "writZones", "writsOwn", "writsDone", "cds" }) do
        ns.db[k] = type(ns.db[k]) == "table" and ns.db[k] or {}
    end
    -- one id per WoW account (all characters share this file): it groups mains and alts
    if type(ns.db.account) ~= "string" or ns.db.account == "" then ns.db.account = randomId() end
    ns.db.orderSeq = tonumber(ns.db.orderSeq) or 0
    -- names in CraftlineDB.items are in this language (foreverline.de uploader)
    local locale = ns.Str(ns.Call(_G.GetLocale)) or ns.db.locale
    if ns.db.locale and locale ~= ns.db.locale then
        -- tooltip texts are in the client's language: read them again
        for _, it in pairs(ns.db.items) do it.tt = nil end
    end
    ns.db.locale = locale
end

function ns.Opt(key)
    if ns.db and ns.db[key] ~= nil then return ns.db[key] end
    return ns.defaults[key]
end
