local ADDON, ns = ...

local L

-- Chat lines about orders that concern the player.
local function notify(o, old)
    if not ns.Opt("notify") then return end
    local me = ns.db.account
    local name = ns.Catalog.Info(o.key)
    local item = (o.qty or 1) .. "× " .. name
    if o.buyer ~= me then
        local forMe = o.seller == me or (o.seller == "" and ns.Data.CanCraft(me, o.key))
        if forMe and old == nil and o.status == "open" then
            ns.Print(string.format(o.seller == "" and L.NOTIFY_WISH or L.NOTIFY_NEW, ns.Bare(o.buyerChar), item))
        elseif o.seller == me and old and old.status ~= o.status and o.status == "cancelled" then
            ns.Print(string.format(L.NOTIFY_CANCELLED, ns.Bare(o.buyerChar), item))
        end
    elseif old and old.status ~= o.status then
        local who = o.seller ~= "" and ns.Data.AccountName(o.seller) or L.ANYONE
        ns.Print(string.format(L.NOTIFY_STATUS, item, who, L["STATUS_" .. o.status] or o.status))
    elseif old and o.matsIn and not old.matsIn then
        ns.Print(string.format(L.NOTIFY_MATS_IN, ns.Data.AccountName(o.seller), item))
    end
end

local function onSync(what, data)
    if what == "order" then notify(data.order, data.old) end
    -- a list with new lines: maybe we own some of them
    if what == "list" and ns.Lists.CountOwn() then ns.Sync.SendHave() end
    ns.UI.RenderSoon()
    if ns.Shop.ProductShown() then ns.Shop.RenderProduct() end
end

-- Scans an open profession window a moment after it changes (the game sends
-- many updates in a row) and tells the group if something new turned up.
local scanPending = {}
local function scanSoon(kind)
    if scanPending[kind] then return end
    scanPending[kind] = true
    local function run()
        scanPending[kind] = false
        if ns.Scan.Run(kind) then
            ns.Sync.SendChar((ns.Me()))
            ns.UI.RenderSoon()
        end
        if ns.Cooldowns.Commit() then ns.UI.RenderSoon() end
    end
    if _G.C_Timer and _G.C_Timer.After then _G.C_Timer.After(0.5, run) else run() end
end

-- the message queue, a few times a second
local pump = CreateFrame("Frame")
local acc, cleanAcc = 0, 0
pump:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < 0.2 then return end
    cleanAcc = cleanAcc + acc
    acc = 0
    ns.Comm.Pump()
    if cleanAcc > 30 then
        cleanAcc = 0
        ns.Comm.Clean()
        -- a long profession cooldown ready again?
        if ns.Cooldowns.Check() > 0 then ns.UI.RenderSoon() end
    end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        ns.InitDB()
        L = ns.L
        ns.Orders.Prune()
        ns.Data.PruneDefs()
        ns.Lists.Prune()
        ns.Cooldowns.Prune()
        ns.Comm.Init()
        ns.Sync.Init()
        ns.Sync.OnChange(onSync)
        ns.UpdateMinimapButton()
        ns.Options.Register()
        ns.Writs.HookTooltip()
        -- shift-click on items while the shop is open fills its search
        if _G.hooksecurefunc and type(_G.ChatEdit_InsertLink) == "function" then
            _G.hooksecurefunc("ChatEdit_InsertLink", function(link)
                -- lists page open: onto the list; else into the shop search
                if not ns.ListsUI.AddLink(link) then ns.Shop.SearchLink(link) end
            end)
        end
        -- the modern client has TRADE_SKILL_LIST_UPDATE, the classic one
        -- TRADE_SKILL_UPDATE and CRAFT_*; only known events get registered
        ns.RegisterEvents(self, { "PLAYER_ENTERING_WORLD", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE",
            "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_DELAYED", "PLAYER_LOGOUT", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
            "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED", "TRADE_SKILL_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE",
            "MERCHANT_SHOW", "MERCHANT_UPDATE", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED",
            "QUEST_ACCEPTED", "QUEST_TURNED_IN", "BAG_UPDATE_COOLDOWN" })
        -- casts: only the player's own (a raid sends many)
        if self.RegisterUnitEvent then pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SUCCEEDED", "player")
        else ns.RegisterEvents(self, { "UNIT_SPELLCAST_SUCCEEDED" }) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.Data.SeeAccount(ns.db.account, (ns.Me()))
        local me = ns.Me()
        local c = ns.db.chars[me]
        if c then c.class = select(2, ns.Call(_G.UnitClass, "player")) or c.class end
        ns.UI.Restyle()
        -- lists from foreverline.de (Discord bot, web page) via ForeverlineData
        for _, l in ipairs(ns.Lists.ImportForeverline()) do
            ns.Lists.Commit(l)
            ns.Print(string.format(L.LIST_FROM_WEB, l.name))
        end
        ns.Lists.CountSoon()
        ns.Writs.ScanSoon()
        -- cooldowns: what the game says after the login, then what got ready while away
        local function cds()
            ns.Cooldowns.Refresh()
            ns.Cooldowns.Check()
            ns.UI.RenderSoon()
        end
        if _G.C_Timer and _G.C_Timer.After then _G.C_Timer.After(5, cds) else cds() end
        -- the first roster check after a login or /reload says hello to the group
        ns.Sync.Roster()
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE"
        or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "NEW_RECIPE_LEARNED" then
        scanSoon("trade")
    elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
        scanSoon("craft")
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- (unit, castGUID, spellID)
        if arg1 == "player" and ns.Num(arg3) then
            local id = ns.Num(arg3)
            local function run() if ns.Cooldowns.OnCast(id) then ns.UI.RenderSoon() end end
            if _G.C_Timer and _G.C_Timer.After then _G.C_Timer.After(1, run) else run() end
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        if ns.Cooldowns.Refresh() then ns.UI.RenderSoon() end
    elseif event == "CHAT_MSG_ADDON" then
        ns.Comm.Receive(arg1, arg2, arg3, arg4)
    elseif event == "GROUP_ROSTER_UPDATE" then
        ns.Sync.Roster()
        ns.UI.RenderSoon()
    elseif event == "QUEST_ACCEPTED" then
        -- writs: the quest marks the customer on the map
        -- (questID) in the modern client, (logIndex, questID) in the classic one
        local questID = tonumber(arg2) or tonumber(arg1) or 0
        if ns.Writs.OnAccepted(questID) then ns.UI.RenderSoon() end
        if ns.Writs.WritOfQuest(questID) then ns.Writs.ScanSoon() end
    elseif event == "QUEST_TURNED_IN" then
        -- writs: remember where the customer stands
        if ns.Writs.OnTurnedIn(tonumber(arg1) or 0) then ns.UI.RenderSoon() end
    elseif event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
        ns.Lists.CountSoon()
        ns.Writs.ScanSoon()
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        -- vendor prices for mats, also without an auction addon
        if ns.Price.RecordMerchant() > 0 then ns.UI.RenderSoon() end
    elseif event == "PLAYER_LOGOUT" then
        -- last price snapshot before SavedVariables are written
        ns.Snapshot.Update(true)
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "BAG_UPDATE_DELAYED" then
        if event == "BAG_UPDATE_DELAYED" then ns.Lists.CountSoon(); ns.Writs.ScanSoon() end
        if event == "GET_ITEM_INFO_RECEIVED" and ns.Num(arg1) then ns.Snapshot.FillName(arg1) end
        ns.UI.RenderSoon()
        if ns.Shop.ProductShown() then ns.Shop.RenderProduct(true) end
    end
end)

-- for bug reports
function ns.PrintVersion()
    local parts = { "Craftline " .. ns.version }
    local names = {}
    for _, s in ipairs(ns.Price.Loaded()) do names[#names + 1] = s.name end
    parts[#parts + 1] = L.PRICES_FROM .. ": " .. (#names > 0 and table.concat(names, ", ") or ("|cff9aa0aa" .. L.NO_PRICE_ADDON .. "|r"))
    ns.Print(table.concat(parts, " · "))
end

SLASH_CRAFTLINE1 = "/craftline"
SLASH_CRAFTLINE2 = "/crl"
SlashCmdList["CRAFTLINE"] = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if not ns.db then return end
    local cmd = msg:match("^(%S+)")
    cmd = cmd and cmd:lower()
    if not cmd then
        ns.UI.Toggle()
    elseif cmd == "orders" or cmd == "bestellungen" then
        ns.UI.Show("orders")
    elseif cmd == "sales" or cmd == "auftraege" or cmd == "aufträge" then
        ns.UI.Show("sales")
    elseif cmd == "crafter" or cmd == "crafters" then
        ns.UI.Show("crafters")
    elseif cmd == "cd" or cmd == "cds" or cmd == "cooldowns" then
        ns.Cooldowns.Refresh()
        local any = false
        for _, full in ipairs(ns.Data.CharsOf(ns.db.account)) do
            local line = ns.Cooldowns.Line(full)
            if line ~= "" then any = true; ns.Print(ns.Bare(full) .. ": " .. line) end
        end
        if not any then ns.Print(L.CD_NONE) end
    elseif cmd == "sync" then
        ns.Sync.Hello(true)
    elseif cmd == "minimap" then
        ns.db.minimapButton = not ns.db.minimapButton
        ns.UpdateMinimapButton()
    elseif cmd == "options" or cmd == "optionen" or cmd == "settings" or cmd == "einstellungen" then
        ns.Options.Open()
    elseif cmd == "look" then
        ns.db.look = ns.db.look == "own" and "auto" or "own"
        ns.db.ownLook = ns.db.look == "own"
        ns.UI.Restyle()
    elseif cmd == "version" or cmd == "ver" or cmd == "v" then
        ns.PrintVersion()
    else
        -- anything else: search the shop
        ns.UI.Show("shop")
        if ns.UI.search then ns.UI.search:SetText(msg) end
    end
end
