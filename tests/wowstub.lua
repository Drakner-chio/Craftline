-- Minimal WoW environment for loading Craftline outside the game.
-- Every write to a global from addon code is recorded in GLOBAL_WRITES.

local real = _G

local function noop() end

local function newFrame()
    local f = { scripts = {}, events = {}, shown = true, points = {} }
    local mt = {}
    mt.__index = function(t, k)
        if k == "SetScript" then return function(self, name, fn) self.scripts[name] = fn end end
        if k == "GetScript" then return function(self, name) return self.scripts[name] end end
        if k == "HookScript" then
            return function(self, name, fn)
                local old = self.scripts[name]
                self.scripts[name] = function(...) if old then old(...) end; fn(...) end
            end
        end
        if k == "RegisterEvent" then
            return function(self, e)
                -- like the game: an event the client doesn't know is an error
                local valid = STUB.validEvent
                if valid and not valid(e) then error('Attempt to register unknown event "' .. e .. '"') end
                self.events[e] = true
            end
        end
        if k == "UnregisterEvent" then return function(self, e) self.events[e] = nil end end
        if k == "Show" then
            return function(self)
                local was = self.shown
                self.shown = true
                if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
            end
        end
        if k == "Hide" then
            return function(self)
                local was = self.shown
                self.shown = false
                if was and self.scripts.OnHide then self.scripts.OnHide(self) end
            end
        end
        if k == "GetName" then return function(self) return self.globalName end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "CreateFontString" or k == "CreateTexture" or k == "CreateLine" then
            return function()
                local fs = newFrame()
                fs.SetText = function(self, s) self.text = s end
                return fs
            end
        end
        if k == "GetText" then return function(self) return self.text end end
        if k == "SetFont" then return function(self, font, size, flags) self.lastFont, self.lastFlags = font, flags; return true end end
        if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
        if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
        if k == "SetText" then
            return function(self, s)
                self.text = s
                if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
            end
        end
        if k == "Enable" then return function(self) self.enabled = true end end
        if k == "Disable" then return function(self) self.enabled = false end end
        if k == "Click" then return function(self) if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end end end
        -- widget methods start with a capital letter; other fields are plain nil like in the game
        if type(k) == "string" and k:match("^%u") then return noop end
        return nil
    end
    return setmetatable(f, mt)
end

STUB = {
    frames = {},
    locale = "deDE",
    now = 1000, clock = 1700000000,
    name = "Drakner", realm = "Forever", class = "WARRIOR",
    group = nil,          -- nil, "PARTY" or "RAID"
    party = {},           -- names of the other members
    sent = {},            -- addon messages sent: { prefix, text, channel }
    items = {},           -- [id] = { name, quality, classID, icon }
    bags = {},            -- [id] = count
    prices = {},          -- [id] = copper (Auctionator)
    vendor = {},          -- [id] = copper (Auctionator vendor)
    trade = nil,          -- open trade skill window: { name, rank, max, recipes = { { name, item, made, reagents = { { id, n } } } } }
}

local api = {
    GetLocale = function() return STUB.locale end,
    GetTime = function() return STUB.now end,
    GetServerTime = function() return STUB.clock end,
    time = function() return STUB.clock end,
    date = function(fmt, t) return "05.12. 20:00" end,
    UnitName = function(unit)
        if unit == "player" then return STUB.name end
        local i = tonumber(tostring(unit):match("party(%d+)"))
        if i and STUB.party[i] then return STUB.party[i] end
        return nil
    end,
    GetRealmName = function() return STUB.realm end,
    GetNormalizedRealmName = function() return STUB.realm end,
    UnitClass = function() return "Krieger", STUB.class end,
    IsInRaid = function() return STUB.group == "RAID" end,
    IsInGroup = function() return STUB.group ~= nil end,
    GetNumSubgroupMembers = function() return #STUB.party end,
    GetNumGroupMembers = function() return #STUB.party + 1 end,
    C_ChatInfo = {
        RegisterAddonMessagePrefix = function() return true end,
        SendAddonMessage = function(prefix, text, channel)
            STUB.sent[#STUB.sent + 1] = { prefix = prefix, text = text, channel = channel }
            return 0
        end,
    },
    GetItemInfo = function(id)
        local it = STUB.items[id]
        if not it then return nil end
        return it.name, "item:" .. id, it.quality or 1, it.ilvl or 10, it.minLevel
    end,
    GetItemSubClassInfo = function(class, sub) return ({ [4] = { [1] = "Stoff", [4] = "Platte" } })[class] and ({ [4] = { [1] = "Stoff", [4] = "Platte" } })[class][sub] end,
    UnitLevel = function() return STUB.level or 20 end,
    GetItemInfoInstant = function(id)
        local it = STUB.items[id] or {}
        return id, nil, nil, it.equipLoc or "", it.icon or 134400, it.classID or 15, it.subclassID or 0
    end,
    GetItemCount = function(id)
        -- per character when set (group tests), else the shared bags
        local own = STUB.bagsOf and STUB.bagsOf[STUB.name]
        return (own or STUB.bags)[id] or 0
    end,
    GetSpellInfo = function(id) return "Enchant " .. id, nil, 136244 end,
    GetTradeSkillLine = function() local t = STUB.trade; if t then return t.name, t.rank, t.max end return "UNKNOWN", 0, 0 end,
    GetNumTradeSkills = function() return STUB.trade and #STUB.trade.recipes or 0 end,
    GetTradeSkillInfo = function(i)
        local r = STUB.trade.recipes[i]
        return r.name, r.header and "header" or "optimal", 0
    end,
    GetTradeSkillItemLink = function(i)
        local r = STUB.trade.recipes[i]
        return r.item and ("|cffffffff|Hitem:" .. r.item .. "::::|h[" .. r.name .. "]|h|r") or nil
    end,
    GetTradeSkillNumReagents = function(i) return #(STUB.trade.recipes[i].reagents or {}) end,
    GetTradeSkillReagentItemLink = function(i, r) return "|Hitem:" .. STUB.trade.recipes[i].reagents[r][1] .. "|h" end,
    GetTradeSkillReagentInfo = function(i, r) return "x", 134400, STUB.trade.recipes[i].reagents[r][2], 0 end,
    GetTradeSkillNumMade = function(i) return STUB.trade.recipes[i].made or 1, STUB.trade.recipes[i].made or 1 end,
    GetTradeSkillIcon = function() return 134400 end,
    Auctionator = {
        API = { v1 = {
            GetAuctionPriceByItemID = function(caller, id) return STUB.prices[id] end,
            GetVendorPriceByItemID = function(caller, id) return STUB.vendor[id] end,
        } },
    },
    CreateFrame = function(kind, name, ...)
        local f = newFrame()
        f.globalName = name
        STUB.frames[#STUB.frames + 1] = f
        return f
    end,
    UIParent = newFrame(),
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) STUB.lastPrint = msg end },
    SlashCmdList = {},
    C_Timer = { After = function(_, fn) fn() end },
    ChatEdit_InsertLink = function(link) STUB.chatLink = link; return false end,
}

-- Builds an environment for addon files: reads fall back to the stub API and
-- the real Lua globals; writes are recorded.
function MakeEnv()
    local store = {}
    local writes = {}
    local env = setmetatable({}, {
        __index = function(_, k)
            if store[k] ~= nil then return store[k] end
            if api[k] ~= nil then return api[k] end
            return real[k]
        end,
        __newindex = function(_, k, v)
            writes[#writes + 1] = k
            store[k] = v
        end,
    })
    rawset(env, "_G", env)
    return env, writes, store
end

function LoadAddon(files, env, ns)
    for _, file in ipairs(files) do
        local path = ROOT .. "/" .. file
        local fh = assert(io.open(path, "r"))
        local src = fh:read("*a")
        fh:close()
        local chunk = assert(loadstring(src, "@" .. file))
        setfenv(chunk, env)
        chunk("Craftline", ns)
    end
end

function ReadToc()
    local files = {}
    local fh = assert(io.open(ROOT .. "/Craftline.toc", "r"))
    for line in fh:lines() do
        line = line:gsub("\r", "")
        if line ~= "" and not line:find("^#") then files[#files + 1] = line end
    end
    fh:close()
    return files
end
