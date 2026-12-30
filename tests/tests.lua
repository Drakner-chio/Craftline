local failures, passed = 0, 0

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failures = failures + 1
        print("FAIL " .. name .. ": " .. tostring(err))
    end
end

local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local function reset()
    STUB.frames, STUB.sent, STUB.items, STUB.bags, STUB.prices, STUB.vendor = {}, {}, {}, {}, {}, {}
    STUB.name, STUB.realm, STUB.class, STUB.group, STUB.party = "Drakner", "Forever", "WARRIOR", nil, {}
    STUB.now, STUB.clock, STUB.trade, STUB.validEvent, STUB.bagsOf = 1000, 1700000000, nil, nil, nil
end

-- A client: its own addon instance and SavedVariables, playing one character.
local function client(name, db, class, extra)
    local c = { name = name, class = class or "WARRIOR" }
    local env, writes, store = MakeEnv()
    if db then rawset(env, "CraftlineDB", db) end
    for k, v in pairs(extra or {}) do rawset(env, k, v) end
    local ns = {}
    STUB.name, STUB.class = name, c.class
    LoadAddon(ReadToc(), env, ns)
    local frames = STUB.frames
    -- the event frame is the last one Main.lua made
    local eventFrame
    for i = #frames, 1, -1 do
        if frames[i].scripts.OnEvent then eventFrame = frames[i]; break end
    end
    c.ns, c.env, c.writes, c.store, c.events = ns, env, writes, store, eventFrame
    eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "Craftline")
    c.db = ns.db
    return c
end

-- runs fn as that client's character
local function as(c, fn, ...)
    STUB.name, STUB.class = c.name, c.class
    return fn(...)
end

local function fire(c, event, ...)
    local args = { ... }
    as(c, function() c.events.scripts.OnEvent(c.events, event, unpack(args)) end)
end

-- sends everything queued by `from` and hands it to the others, until quiet
local function deliver(clients)
    for _ = 1, 50 do
        local any = false
        for _, from in ipairs(clients) do
            STUB.sent = {}
            as(from, function()
                for _ = 1, 200 do
                    STUB.now = STUB.now + 2
                    from.ns.Comm.Pump(STUB.now)
                    if from.ns.Comm.Pending() == 0 then break end
                end
            end)
            local sent = STUB.sent
            STUB.sent = {}
            for _, m in ipairs(sent) do
                any = true
                for _, to in ipairs(clients) do
                    if to ~= from then
                        as(to, function() to.ns.Comm.Receive(m.prefix, m.text, m.channel, from.name .. "-Forever") end)
                    end
                end
            end
        end
        if not any then return end
    end
end

local TAILOR = {
    name = "Schneiderei", rank = 150, max = 225,
    recipes = {
        { name = "Stoffe", header = true },
        { name = "Bolzen aus Wollstoff", item = 2997, reagents = { { 2592, 3 } } },
        { name = "Kleiner Seidenbeutel", item = 4245, reagents = { { 4306, 4 }, { 2321, 1 } } },
        { name = "Blaues Leinenhemd", item = 2394, reagents = { { 2996, 2 }, { 2320, 1 }, { 2604, 1 } } },
    },
}

local function scanTailoring(c)
    STUB.trade = TAILOR
    fire(c, "TRADE_SKILL_SHOW")
    STUB.trade = nil
end

-- ---------------------------------------------------------------------------
test("only own globals are written (taint)", function()
    reset()
    local c = client("Drakner")
    local allowed = { CraftlineDB = true, SLASH_CRAFTLINE1 = true, SLASH_CRAFTLINE2 = true,
        CraftlineAPI = true, Craftline_OnCompartmentClick = true, Craftline_OnCompartmentEnter = true, Craftline_OnCompartmentLeave = true }
    for _, name in ipairs(c.writes) do
        if not allowed[name] then error("wrote global " .. name) end
    end
end)

test("money: format and read", function()
    reset()
    local ns = client("Drakner").ns
    eq(ns.FormatMoney(123456, true), "12g 34s 56c")
    eq(ns.FormatMoney(5000, true), "50s")
    eq(ns.FormatMoney(10005, true), "1g 0s 5c")
    eq(ns.FormatMoney(0, true), "0c")
    eq(ns.ParseMoney("1g 50s"), 15000)
    eq(ns.ParseMoney("75s"), 7500)
    eq(ns.ParseMoney("2"), 20000)
    eq(ns.ParseMoney("1,5"), 15000)
    eq(ns.ParseMoney(""), 0)
    eq(ns.ParseMoney("viel"), nil)
end)

test("escaping keeps separators out of messages", function()
    reset()
    local ns = client("Drakner").ns
    local s = "a^b~c;d,e:f|g.h*i%j\nk"
    local e = ns.Esc(s)
    assert(not e:find("[%^~;,:|%.%*\n]"), "separator left: " .. e)
    eq(ns.Unesc(e), s)
end)

test("profession names in both languages", function()
    reset()
    local ns = client("Drakner").ns
    eq(ns.Data.ProfKey("Schneiderei"), "tailoring")
    eq(ns.Data.ProfKey("Tailoring"), "tailoring")
    eq(ns.Data.ProfKey("Verzauberkunst"), "enchanting")
    eq(ns.Data.ProfKey("Beast Training"), nil)
end)

test("scanning a profession window", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    local ch = c.db.chars["Drakner-Forever"]
    assert(ch, "no char")
    eq(ch.account, c.db.account)
    eq(ch.profs.tailoring.rank, 150)
    eq(c.ns.Data.RecipeCount("Drakner-Forever"), 3)
    local d = c.db.recipes.i4245
    eq(#d.reagents, 2); eq(d.reagents[1][1], 4306); eq(d.reagents[1][2], 4); eq(d.prof, "tailoring")
    -- unchanged window: nothing new
    STUB.trade = TAILOR
    eq(as(c, c.ns.Scan.Run, "trade"), false)
    -- a header collapsed: nothing is lost
    STUB.trade = { name = "Schneiderei", rank = 150, max = 225, recipes = { TAILOR.recipes[2] } }
    eq(as(c, c.ns.Scan.Run, "trade"), false)
    eq(c.ns.Data.RecipeCount("Drakner-Forever"), 3)
    STUB.trade = nil
end)

-- The modern client's professions API (WoW Forever), with Tailoring open.
local function modernTrade()
    local valid = { TRADE_SKILL_SHOW = true, TRADE_SKILL_LIST_UPDATE = true, TRADE_SKILL_DATA_SOURCE_CHANGED = true,
        NEW_RECIPE_LEARNED = true, PLAYER_ENTERING_WORLD = true, CHAT_MSG_ADDON = true, GROUP_ROSTER_UPDATE = true,
        GET_ITEM_INFO_RECEIVED = true, BAG_UPDATE_DELAYED = true, ADDON_LOADED = true }
    local recipes = {
        [3915] = { info = { learned = true, name = "Bolzen aus Wollstoff", icon = 1 },
            sch = { outputItemID = 2997, quantityMin = 1, reagentSlotSchematics = {
                { reagentType = 1, required = true, quantityRequired = 3, reagents = { { itemID = 2592 } } } } } },
        [7867] = { info = { learned = true, name = "Kleiner Seidenbeutel", icon = 2 },
            sch = { outputItemID = 4245, quantityMin = 1, reagentSlotSchematics = {
                { reagentType = 1, required = true, quantityRequired = 4, reagents = { { itemID = 4306 } } },
                { reagentType = 1, required = true, quantityRequired = 1, reagents = { { itemID = 2321 } } },
                { reagentType = 0, required = false, quantityRequired = 1, reagents = { { itemID = 9999 } } } } } },
        [9999] = { info = { learned = false, name = "Noch nicht gelernt" }, sch = { outputItemID = 1, reagentSlotSchematics = {} } },
        [7418] = { info = { learned = true, name = "Armschiene - Schwache Gesundheit", icon = 3 },
            sch = { quantityMin = 1, reagentSlotSchematics = {
                { reagentType = 1, required = true, quantityRequired = 1, reagents = { { itemID = 10940 } } } } } },
    }
    local state = { linked = false }
    local api = {
        IsTradeSkillReady = function() return true end,
        IsTradeSkillLinked = function() return state.linked end,
        GetBaseProfessionInfo = function() return { professionID = 197, professionName = "Schneiderei", skillLevel = 120, maxSkillLevel = 150 } end,
        GetChildProfessionInfo = function() return { professionID = 0, skillLevel = 0, maxSkillLevel = 0 } end,
        GetAllRecipeIDs = function() local out = {}; for id in pairs(recipes) do out[#out + 1] = id end; table.sort(out); return out end,
        GetRecipeInfo = function(id) return recipes[id].info end,
        GetRecipeSchematic = function(id) return recipes[id].sch end,
    }
    local registered = {}
    return {
        C_TradeSkillUI = api,
        C_EventUtils = { IsEventValid = function(e) return valid[e] == true end },
    }, state
end

test("modern client: unknown events are skipped, the professions window is read", function()
    reset()
    local extra, state = modernTrade()
    STUB.validEvent = extra.C_EventUtils.IsEventValid
    local c = client("Drakner", nil, nil, extra)
    assert(c.events.events.CHAT_MSG_ADDON, "CHAT_MSG_ADDON not registered")
    assert(c.events.events.TRADE_SKILL_LIST_UPDATE, "list update not registered")
    eq(c.events.events.CRAFT_SHOW, nil)
    eq(c.events.events.TRADE_SKILL_UPDATE, nil)
    fire(c, "TRADE_SKILL_LIST_UPDATE")
    local ch = c.db.chars["Drakner-Forever"]
    assert(ch, "nothing scanned")
    eq(ch.profs.tailoring.rank, 120); eq(ch.profs.tailoring.max, 150)
    eq(c.ns.Data.RecipeCount("Drakner-Forever"), 3)
    eq(#c.db.recipes.i4245.reagents, 2, "optional reagent left out")
    local ench = c.db.recipes.e7418
    assert(ench, "enchant missing"); eq(ench.spell, 7418); eq(ench.item, nil)
    eq(c.ns.Catalog.Category("e7418"), "enchant")
    -- a recipe saved by 0.2.0-beta as "e<recipeID>" moves to its item key
    local tailoring = c.db.chars["Drakner-Forever"].profs.tailoring
    tailoring.recipes = { e7867 = true }
    c.db.recipes.e7867 = { spell = 7867, made = 1, prof = "tailoring", reagents = { { 4306, 4 } } }
    eq(as(c, c.ns.Scan.Run, "trade"), true)
    eq(tailoring.recipes.e7867, nil, "old key left")
    eq(tailoring.recipes.i4245, true)
    -- someone else's linked profession is not ours
    state.linked = true
    local c2 = client("Elara", nil, nil, extra)
    fire(c2, "TRADE_SKILL_SHOW")
    eq(c2.db.chars["Elara-Forever"], nil)
end)

test("long messages are split and put back together", function()
    reset()
    local ns = client("Drakner").ns
    local got
    ns.Comm.OnMessage(function(sender, msg) got = msg end)
    local long = string.rep("abcdefghij", 80)
    local pieces = ns.Comm.Split(long)
    assert(#pieces > 1, "not split")
    for _, p in ipairs(pieces) do assert(#p <= 255, "piece too long") end
    -- out of order
    for i = #pieces, 1, -1 do ns.Comm.Receive("Craftline", pieces[i], "PARTY", "Elara-Forever") end
    eq(got, long)
    got = nil
    ns.Comm.Receive("Craftline", "!kurz", "PARTY", "Elara-Forever")
    eq(got, "kurz")
    got = nil
    ns.Comm.Receive("Craftline", "!eigenes", "PARTY", "Drakner-Forever")
    eq(got, nil, "own message")
    ns.Comm.Receive("Craftline", "!whisper", "WHISPER", "Elara-Forever")
    eq(got, nil, "only the group")
end)

test("the queue stays under the message limit", function()
    reset()
    STUB.group = "PARTY"
    local ns = client("Drakner").ns
    for i = 1, 20 do ns.Comm.Send("m" .. i) end
    STUB.sent = {}
    ns.Comm.Pump(STUB.now)
    eq(#STUB.sent, 8, "burst")
    ns.Comm.Pump(STUB.now + 0.5)
    eq(#STUB.sent, 8)
    ns.Comm.Pump(STUB.now + 3)
    eq(#STUB.sent, 11)
end)

test("prices: vendor or auction, missing prices", function()
    reset()
    local ns = client("Drakner").ns
    STUB.prices[2996], STUB.prices[2320], STUB.vendor[2320] = 500, 80, 10
    local def = { reagents = { { 2996, 2 }, { 2320, 1 }, { 2604, 1 } } }
    local cost, complete, rows = ns.Price.Mats(def, 2)
    eq(cost, 2 * (2 * 500 + 10))
    eq(complete, false)
    eq(rows[2].each, 10)
    STUB.prices[2604] = 30
    cost, complete = ns.Price.Mats(def, 1)
    eq(cost, 1040); eq(complete, true)
end)

test("orders: who may do what", function()
    reset()
    local buyer = client("Elara")
    local O = buyer.ns.Orders
    buyer.db.recipes.i2997 = { item = 2997, made = 1, prof = "tailoring", reagents = { { 2592, 3 } } }
    STUB.prices[2592] = 100
    local o = as(buyer, O.New, { key = "i2997", qty = 2, seller = "acc-x", crafter = "Drakner-Forever", mode = "buy", tip = 5000, note = "danke!" })
    eq(o.mats, 600); eq(O.Total(o), 5600); eq(o.status, "open")
    eq(O.Can(o, "accept"), false, "buyer accepts own")
    eq(O.Can(o, "cancel"), true)
    eq(O.Can(o, "accept", "acc-x"), true)
    eq(O.Can(o, "crafted", "acc-x"), false, "crafted before accepted")
    o.status = "accepted"
    eq(O.Can(o, "matsIn", "acc-x"), false, "crafter buys the mats")
    eq(O.Can(o, "crafted", "acc-x"), true)
    o.status = "crafted"
    eq(O.Can(o, "done"), true); eq(O.Can(o, "rate"), false)
    as(buyer, O.Do, o.id, "done")
    eq(o.status, "done")
    as(buyer, O.Do, o.id, "rate", 4)
    eq(o.rating, 4)
    local avg, n = O.Rating("acc-x")
    eq(avg, 4); eq(n, 1)
end)

test("orders: newest version wins, text form round trip", function()
    reset()
    local c = client("Elara")
    local O = c.ns.Orders
    c.db.recipes.i2997 = { item = 2997, made = 1, prof = "tailoring", reagents = { { 2592, 3 } } }
    local o = as(c, O.New, { key = "i2997", qty = 1, seller = "", mode = "own", tip = 100, note = "Bitte ^ bis 20:00; danke|x" })
    local copy = O.Decode(O.Encode(o))
    for _, f in ipairs({ "id", "buyer", "key", "qty", "mode", "tip", "note", "status", "updated", "matsIn" }) do
        eq(copy[f], o[f], f)
    end
    local older = O.Decode(O.Encode(o)); older.updated = o.updated - 5; older.status = "cancelled"
    eq(O.Merge(older), nil, "older taken")
    local newer = O.Decode(O.Encode(o)); newer.updated = o.updated + 5; newer.status = "accepted"; newer.seller = "acc-y"
    local old = O.Merge(newer)
    eq(old.status, "open")
    eq(c.db.orders[o.id].status, "accepted")
    eq(O.Merge({ id = "bad", status = "nope", key = "i1", buyer = "a" }), nil)
end)

test("catalog: categories, search and Prime", function()
    reset()
    local c = client("Drakner")
    STUB.items[2997] = { name = "Bolzen aus Wollstoff", classID = 7 }
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", classID = 1, quality = 2 }
    STUB.items[2394] = { name = "Blaues Leinenhemd", classID = 4 }
    scanTailoring(c)
    local Cat = c.ns.Catalog
    eq(Cat.Category("i4245"), "container")
    eq(#Cat.List({}), 3)
    eq(#Cat.List({ category = "armor" }), 1)
    local found = Cat.List({ search = "beutel" })
    eq(#found, 1); eq(found[1].name, "Kleiner Seidenbeutel"); eq(found[1].quality, 2)
    -- the player is always "online" for himself
    eq(#Cat.List({ prime = true }), 3)
    local cats, profs = Cat.Counts()
    eq(cats.all, 3); eq(profs.tailoring, 3)
end)

test("group sync: recipes, twinks and an order", function()
    reset()
    STUB.group = "PARTY"
    -- Drakner's account: main and a twink with tailoring
    local a = client("Drakbank")
    scanTailoring(a)
    a.name = "Drakner"
    local b = client("Elara", nil, "MAGE")
    STUB.party = { "Elara" }
    fire(b, "PLAYER_ENTERING_WORLD")
    STUB.party = { "Drakner" }
    fire(a, "PLAYER_ENTERING_WORLD")
    deliver({ a, b })

    -- Elara knows the twink's recipes, as Drakner's
    local twink = b.db.chars["Drakbank-Forever"]
    assert(twink, "twink not synced")
    eq(twink.account, a.db.account)
    eq(b.ns.Data.RecipeCount("Drakbank-Forever"), 3)
    assert(b.db.recipes.i4245, "definition missing")
    eq(b.db.recipes.i4245.reagents[2][1], 2321)
    eq(b.ns.Data.AccountName(a.db.account), "Drakner")
    assert(b.ns.Sync.IsOnline(a.db.account), "Drakner not online")
    local list = as(b, b.ns.Catalog.List, { prime = true })
    eq(#list, 3)

    -- Elara orders a bag from Drakner (crafted by the twink)
    local o = as(b, b.ns.Orders.New, { key = "i4245", qty = 1, seller = a.db.account, crafter = "Drakbank-Forever", mode = "own", tip = 2000 })
    as(b, b.ns.Sync.SendOrder, o)
    deliver({ a, b })
    local theirs = a.db.orders[o.id]
    assert(theirs, "order not received")
    assert(STUB.lastPrint and STUB.lastPrint:find("Elara"), "no message for the crafter: " .. tostring(STUB.lastPrint))
    eq(as(a, a.ns.Orders.Waiting), 1)

    -- Drakner accepts on his main; Elara sees it
    local acc = as(a, a.ns.Orders.Do, o.id, "accept")
    eq(acc.crafter, "Drakbank-Forever")
    as(a, a.ns.Sync.SendOrder, acc)
    deliver({ a, b })
    eq(b.db.orders[o.id].status, "accepted")
    assert(STUB.lastPrint:find("Angenommen"), "no status message: " .. tostring(STUB.lastPrint))
end)

test("orders sync for someone who joins later", function()
    reset()
    STUB.group = "PARTY"
    local a = client("Drakner")
    scanTailoring(a)
    local b = client("Elara")
    local c = client("Thorgar")
    STUB.party = { "Elara" }
    fire(a, "PLAYER_ENTERING_WORLD"); fire(b, "PLAYER_ENTERING_WORLD")
    deliver({ a, b })
    -- a wish to anyone while Thorgar is away
    local o = as(b, b.ns.Orders.New, { key = "i2997", qty = 5, seller = "", mode = "buy", tip = 0 })
    as(b, b.ns.Sync.SendOrder, o)
    deliver({ a, b })
    assert(a.db.orders[o.id], "a lacks the wish")
    eq(as(a, a.ns.Orders.Can, a.db.orders[o.id], "accept"), true)
    -- Thorgar joins: gets recipes and the order
    STUB.party = { "Elara", "Thorgar" }
    fire(c, "PLAYER_ENTERING_WORLD")
    deliver({ a, b, c })
    assert(c.db.orders[o.id], "late joiner lacks the order")
    eq(c.ns.Data.RecipeCount("Drakner-Forever"), 3)
end)

test("someone leaving the group is no longer Prime", function()
    reset()
    STUB.group = "PARTY"
    local a = client("Drakner")
    local b = client("Elara")
    STUB.party = { "Elara" }
    fire(a, "PLAYER_ENTERING_WORLD"); fire(b, "PLAYER_ENTERING_WORLD")
    deliver({ a, b })
    assert(a.ns.Sync.IsOnline(b.db.account), "not online")
    STUB.party = {}
    fire(a, "GROUP_ROSTER_UPDATE")
    eq(a.ns.Sync.IsOnline(b.db.account), false)
    STUB.group = nil
    fire(a, "GROUP_ROSTER_UPDATE")
    eq(next(a.ns.Sync.Peers()), nil)
end)

test("solo: own and remembered recipes in the shop, orders wait for the group", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    c.db.chars["Elara-Forever"] = { account = "acc-e", stamp = 1, profs = { alchemy = { rank = 1, max = 75, recipes = { i118 = true } } } }
    c.db.recipes.i118 = { item = 118, made = 1, prof = "alchemy", reagents = { { 2447, 1 }, { 765, 1 } } }
    local Cat = c.ns.Catalog
    eq(#as(c, Cat.List, {}), 4, "everything remembered")
    eq(#as(c, Cat.List, { mine = true }), 3, "only mine")
    eq(#as(c, Cat.List, { prime = true }), 3, "Prime solo = own")
    -- ordering while alone: kept, sent when the group forms
    local o = as(c, c.ns.Orders.New, { key = "i118", qty = 1, seller = "acc-e", crafter = "Elara-Forever", mode = "own", tip = 0 })
    as(c, c.ns.Sync.SendOrder, o)
    eq(c.ns.Comm.Pending(), 0)
    assert(c.db.orders[o.id], "order lost")
    as(c, function()
        c.ns.UI.Show("shop")
        c.ns.Shop.filter.mine = true; c.ns.Shop.Render()
        c.ns.Shop.Open("i2997")
    end)
end)

test("cart: lines add up, checkout places the orders", function()
    reset()
    local c = client("Drakner")
    c.db.recipes.i118 = { item = 118, made = 1, prof = "alchemy", reagents = { { 2447, 1 }, { 765, 1 } } }
    c.db.recipes.i2997 = { item = 2997, made = 1, prof = "tailoring", reagents = { { 2592, 3 } } }
    STUB.prices[2447], STUB.prices[765], STUB.prices[2592] = 50, 20, 100
    local Cart = c.ns.Cart
    as(c, Cart.Add, { key = "i118", qty = 2, seller = "acc-e", crafter = "Elara-Forever", mode = "buy", tip = 100 })
    as(c, Cart.Add, { key = "i118", qty = 3, seller = "acc-e", crafter = "Elara-Forever", mode = "buy", tip = 50 })
    as(c, Cart.Add, { key = "i2997", qty = 1, seller = "", mode = "own", tip = 500 })
    eq(#Cart.Items(), 2); eq(Cart.Count(), 6)
    local total = Cart.Total()
    eq(total, 5 * 70 + 150 + 500)
    local orders = as(c, Cart.Checkout)
    eq(#orders, 2); eq(#Cart.Items(), 0)
    eq(#as(c, c.ns.Orders.ForBuyer), 2)
    -- "customers also ordered"
    eq(c.ns.Shop.AlsoBought("i118")[1], "i2997")
end)

test("ESC closes the product window first, then the shop", function()
    reset()
    local special = {}
    local c = client("Drakner", nil, nil, { UISpecialFrames = special })
    scanTailoring(c)
    local function has(name) for _, n in ipairs(special) do if n == name then return true end end return false end
    as(c, function()
        c.ns.UI.Show("shop")
        assert(has("CraftlineWindow"), "shop not closable")
        c.ns.Shop.Open("i4245")
        assert(has("CraftlineProductWindow"), "product not closable")
        eq(has("CraftlineWindow"), false, "ESC would close both")
    end)
    local prodFrame
    for _, f in ipairs(STUB.frames) do if f.globalName == "CraftlineProductWindow" then prodFrame = f end end
    as(c, function() prodFrame:Hide() end)
    assert(has("CraftlineWindow"), "shop not closable again")
    eq(has("CraftlineProductWindow"), false)
end)

test("shift-click on an item puts it into the shop search", function()
    reset()
    local hooks = {}
    local env = {
        hooksecurefunc = function(name, fn) hooks[name] = fn end,
    }
    local c = client("Drakner", nil, nil, env)
    scanTailoring(c)
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", classID = 1 }
    assert(hooks.ChatEdit_InsertLink, "not hooked")
    -- shop closed: nothing happens
    as(c, hooks.ChatEdit_InsertLink, "|cff1eff00|Hitem:4245::::|h[Kleiner Seidenbeutel]|h|r")
    eq(c.ns.Shop.filter.search, "")
    as(c, function() c.ns.UI.Show("shop"); c.ns.Shop.Open("i2997") end)
    as(c, hooks.ChatEdit_InsertLink, "|cff1eff00|Hitem:4245::::|h[Kleiner Seidenbeutel]|h|r")
    eq(c.ns.Shop.filter.search, "Kleiner Seidenbeutel")
    eq(c.ns.Shop.ProductShown(), false, "product window still open")
    eq(#as(c, c.ns.Catalog.List, c.ns.Shop.filter), 1)
    -- a recipe link from the professions window
    as(c, hooks.ChatEdit_InsertLink, "|cffffd000|Henchant:3915|h[Schneiderei: Bolzen aus Wollstoff]|h|r")
    eq(c.ns.Shop.filter.search, "Bolzen aus Wollstoff")
end)

test("filters: rarity, level, type, mat cost, mats in bags", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    -- bolt: trade goods; bag: uncommon container, level 15; shirt: cloth armor, level 8
    STUB.items[2997] = { name = "Bolzen aus Wollstoff", classID = 7, minLevel = 0 }
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", classID = 1, quality = 2, minLevel = 15 }
    STUB.items[2394] = { name = "Blaues Leinenhemd", classID = 4, subclassID = 1, minLevel = 8 }
    c.db.chars["Drakner-Forever"].profs.blacksmithing = { rank = 1, max = 75, recipes = { i2865 = true } }
    c.db.recipes.i2865 = { item = 2865, made = 1, prof = "blacksmithing", reagents = { { 2840, 6 } } }
    STUB.items[2865] = { name = "Grobe Bronzebrustplatte", classID = 4, subclassID = 4, minLevel = 22 }
    STUB.prices[2592], STUB.prices[4306], STUB.prices[2321], STUB.prices[2996], STUB.prices[2320], STUB.prices[2604], STUB.prices[2840] =
        100, 500, 10, 300, 20, 30, 1000
    local L = c.ns.Catalog.List
    local function n(f) return #as(c, L, f) end
    eq(n({}), 4)
    eq(n({ qualities = { [2] = true } }), 1, "uncommon")
    eq(n({ qualities = { [1] = true, [2] = true } }), 4)
    eq(n({ levelMin = 10 }), 2, "level from 10")
    eq(n({ levelMin = 5, levelMax = 20 }), 2, "level 5-20")
    eq(n({ levelMax = 0 }), 1, "level 0")
    local types = c.ns.Catalog.Subclasses(as(c, L, { category = "armor" }))
    eq(#types, 2); eq(types[1].name, "Platte"); eq(types[2].name, "Stoff")
    eq(n({ category = "armor", subclass = "4:4" }), 1)
    eq(n({ maxCost = 1000 }), 2, "cost up to 10s")    -- bolt 3s, shirt 6s50c; bag 20s10c, plate 60s
    STUB.bags[2592] = 3
    eq(n({ haveMats = true }), 1, "mats in bags")
    as(c, function()
        local ns = c.ns
        ns.UI.Show("shop")
        ns.Shop.SetCategory("armor")
        ns.Shop.page.quality[1]:Click()
        ns.Shop.page.lvlFrom:GetScript("OnTextChanged")(ns.Shop.page.lvlFrom, true)
        ns.Shop.page.myLevel:Click()
        eq(ns.Shop.filter.levelMax, 20)
        ns.Shop.page.maxCost:SetText("1g")
        eq(ns.Shop.filter.maxCost, 10000)
        ns.Shop.page.haveMats:Click()
        ns.Shop.page.reset:Click()
        eq(ns.Shop.filter.maxCost, nil); eq(ns.Shop.filter.levelMax, nil); eq(ns.Shop.filter.haveMats, false)
        eq(ns.Shop.filter.category, "armor", "reset keeps the category")
    end)
end)

test("filters: slot, usable by me, crafter", function()
    reset()
    local c = client("Drakner")   -- a warrior
    scanTailoring(c)
    STUB.items[2394] = { name = "Blaues Leinenhemd", classID = 4, subclassID = 1, minLevel = 8, equipLoc = "INVTYPE_BODY" }
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", classID = 1, equipLoc = "INVTYPE_BAG" }
    -- Elara (another player) makes a robe and a wand
    c.db.chars["Elara-Forever"] = { account = "acc-e", stamp = 1, profs = { tailoring = { rank = 1, max = 75,
        recipes = { i6241 = true, i5208 = true, i2394 = true } } } }
    c.db.recipes.i6241 = { item = 6241, made = 1, prof = "tailoring", reagents = { { 2996, 3 } } }
    c.db.recipes.i5208 = { item = 5208, made = 1, prof = "enchanting", reagents = { { 4470, 1 } } }
    STUB.items[6241] = { name = "Weiße Leinenrobe", classID = 4, subclassID = 1, minLevel = 10, equipLoc = "INVTYPE_ROBE" }
    STUB.items[5208] = { name = "Glatter Zauberstab", classID = 2, subclassID = 19, minLevel = 13, equipLoc = "INVTYPE_RANGEDRIGHT" }
    local L = c.ns.Catalog.List
    local function n(f) return #as(c, L, f) end
    eq(n({}), 5)
    -- robes count as chest
    eq(n({ slot = "INVTYPE_CHEST" }), 1)
    local slots = c.ns.Catalog.Slots(as(c, L, {}))
    eq(slots[1].slot, "INVTYPE_CHEST", "body order")
    -- a level 20 warrior: no wand; cloth is fine
    STUB.level = 20
    eq(n({ wearable = true }), 4, "warrior can't use wands")
    STUB.level = 9
    eq(n({ wearable = true }), 3, "robe needs level 10")
    STUB.level = nil
    local CanUse = c.ns.Catalog.CanUse
    eq(CanUse(4, 4, 40, nil, "PALADIN", 40), true, "plate from 40")
    eq(CanUse(4, 4, 30, nil, "PALADIN", 39), false, "no plate before 40")
    eq(CanUse(4, 6, 10, nil, "MAGE", 20), false, "mages have no shields")
    eq(CanUse(4, 2, 10, "INVTYPE_CLOAK", "MAGE", 20), true, "cloaks for everyone")
    -- crafters
    eq(n({ crafter = "acc-e" }), 3)
    eq(n({ crafter = c.db.account }), 3)
    local counts = c.ns.Catalog.CrafterCounts(as(c, L, {}))
    eq(#counts, 2)
    as(c, function()
        c.ns.UI.Show("shop")
        c.ns.Shop.page.crafterBtns[1]:Click()
        assert(c.ns.Shop.filter.crafter, "crafter filter not set")
        c.ns.Shop.page.wearable:Click()
        c.ns.Shop.page.reset:Click()
        eq(c.ns.Shop.filter.crafter, nil); eq(c.ns.Shop.filter.wearable, false)
    end)
end)

test("one crafter entry per player, even with main and twink", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    -- the twink can sew the same bag
    c.db.chars["Drakbank-Forever"] = { account = c.db.account, stamp = 1,
        profs = { tailoring = { rank = 1, max = 75, recipes = { i4245 = true } } } }
    c.db.chars["Elara-Forever"] = { account = "acc-e", stamp = 1, profs = { tailoring = { rank = 1, max = 75, recipes = { i4245 = true } } } }
    local list = as(c, c.ns.Data.Crafters, "i4245")
    eq(#list, 2, "one per player")
    for _, cr in ipairs(list) do
        if cr.account == c.db.account then eq(cr.char, "Drakner-Forever", "the character played now") end
    end
end)

test("price snapshot for foreverline.de: items, locale, keep old prices", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    STUB.items[2592] = { name = "Wollstoff", icon = 132911 }
    STUB.prices[2592], STUB.vendor[2321] = 120, 10
    STUB.clock = 1700000100
    as(c, c.ns.Snapshot.Update, true)
    local items = c.db.items
    eq(c.db.locale, "deDE")
    -- mats and crafted items
    for _, id in ipairs({ 2592, 4306, 2321, 2996, 2320, 2604, 2997, 4245, 2394 }) do
        assert(items[id], "missing item " .. id)
    end
    eq(items[2592].n, "Wollstoff"); eq(items[2592].i, 132911); eq(items[2592].ah, 120); eq(items[2592].t, 1700000100)
    eq(items[2321].v, 10); eq(items[2321].ah, nil)
    -- vendor share of a stack: whole copper
    STUB.vendor[2320] = 4.6
    as(c, c.ns.Snapshot.UpdateItem, 2320, 1)
    eq(items[2320].v, 5)
    eq(items[4306].t, nil, "no price, no time")
    -- Auctionator has no price now: old value stays, time stays
    STUB.prices[2592] = nil
    STUB.clock = 1700009999
    as(c, c.ns.Snapshot.Update, true)
    eq(items[2592].ah, 120, "price lost"); eq(items[2592].t, 1700000100)
    -- a new price updates value and time
    STUB.prices[2592] = 150
    STUB.clock = 1700020000
    as(c, c.ns.Snapshot.Update, true)
    eq(items[2592].ah, 150); eq(items[2592].t, 1700020000)
    -- opening the shop: at most every 10 minutes
    STUB.prices[2592] = 160
    STUB.clock = 1700020100
    eq(as(c, c.ns.Snapshot.Update, false), false)
    STUB.clock = 1700020700
    eq(as(c, c.ns.Snapshot.Update, false), true)
    eq(items[2592].ah, 160)
    -- details for the web shop: quality, levels, class, slot
    STUB.items[2997] = { name = "Bolzen Wollstoff", quality = 1, ilvl = 15, minLevel = 0, classID = 7, subclassID = 5 }
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", quality = 2, ilvl = 25, minLevel = 20, classID = 4, subclassID = 1, equipLoc = "INVTYPE_CHEST" }
    as(c, c.ns.Snapshot.UpdateItem, 4245, 1)
    as(c, c.ns.Snapshot.UpdateItem, 2997, 1)
    eq(items[4245].q, 2); eq(items[4245].lvl, 25); eq(items[4245].req, 20)
    eq(items[4245].cls, 4); eq(items[4245].sub, 1); eq(items[4245].slot, "INVTYPE_CHEST")
    eq(items[2997].q, 1); eq(items[2997].req, 0); eq(items[2997].cls, 7); eq(items[2997].slot, nil, "no slot for mats")
    -- a name and details that arrive later
    eq(items[4306].q, nil)
    STUB.items[4306] = { name = "Seidenstoff", quality = 1, ilvl = 20, classID = 7, subclassID = 5 }
    fire(c, "GET_ITEM_INFO_RECEIVED", 4306, true)
    eq(items[4306].n, "Seidenstoff"); eq(items[4306].q, 1); eq(items[4306].lvl, 20)
    -- logout writes a fresh snapshot
    STUB.prices[2592] = 170
    fire(c, "PLAYER_LOGOUT")
    eq(items[2592].ah, 170)
    -- never sent to the group
    local sync = io.open(ROOT .. "/Sync.lua"):read("*a")
    assert(not sync:find("db%.items"), "Sync.lua sends CraftlineDB.items")
end)

test("prices from other auction addons, no Auctionator needed", function()
    reset()
    local tsmPrices = { [2592] = 300, [2321] = 40 }
    local tsmVendor = { [2320] = 9 }
    local env = {
        Auctionator = false,
        TSM_API = { GetCustomPriceValue = function(src, item)
            local id = tonumber(item:match("^i:(%d+)$"))
            if src == "DBMinBuyout" then return tsmPrices[id] end
            if src == "VendorBuy" then return tsmVendor[id] end
            if src == "DBMarket" then return id == 4306 and 777 or nil end
            error("bad price source")
        end },
        AHAtlas_GetPrice = function(id) return ({ [2592] = 250, [2604] = 55 })[id] end,
        Hammerprice = { GetPrice = function(id) return id == 2996 and 1234 or nil end },
        AucAdvanced = { API = { GetMarketValue = function(link) return link:find("item:2997") and 999 or nil end } },
    }
    local c = client("Drakner", nil, nil, env)
    scanTailoring(c)
    local P = c.ns.Price
    eq(P.Available(), true)
    local names = {}
    for _, s in ipairs(P.Loaded()) do names[#names + 1] = s.key end
    eq(table.concat(names, ","), "tsm,auctioneer,ahatlas,hammerprice")
    -- automatic: first source with a price
    local v, from = P.Auction(2592)
    eq(v, 300); eq(from, "TradeSkillMaster")
    eq(P.Auction(4306), 777, "TSM market value as fallback")
    eq(P.Auction(2604), 55, "AHAtlas fills a gap")
    eq(P.Auction(2996), 1234, "Hammerprice")
    eq(P.Auction(2997), 999, "Auctioneer")
    eq(P.Auction(4245), nil)
    -- a chosen source is asked first
    c.db.priceSource = "ahatlas"
    eq(P.Auction(2592), 250)
    eq(P.Auction(2321), 40, "the others still fill in")
    c.db.priceSource = "auctionator"   -- not loaded: automatic order
    eq(P.Auction(2592), 300)
    -- vendor price from TSM
    eq(P.Vendor(2320), 9)
    -- the snapshot works without Auctionator
    STUB.clock = 1700000100
    as(c, c.ns.Snapshot.Update, true)
    eq(c.db.items[2592].ah, 300); eq(c.db.items[2320].v, 9)
end)

test("vendor prices seen at a merchant, without any auction addon", function()
    reset()
    local merchant = {
        { id = 2320, price = 10, stack = 1 },          -- Grober Faden
        { id = 2604, price = 50, stack = 1 },          -- Roter Farbstoff
        { id = 2321, price = 115, stack = 5 },         -- a stack of five
        { id = 4306, price = 1, stack = 1, ext = true }, -- costs a token: ignored
        { id = 6948, price = 1, stack = 1 },           -- no recipe needs it: ignored
    }
    local c = client("Drakner", nil, nil, {
        Auctionator = false,
        GetMerchantNumItems = function() return #merchant end,
        GetMerchantItemID = function(i) return merchant[i].id end,
        GetMerchantItemInfo = function(i)
            local m = merchant[i]
            return "x", 134400, m.price, m.stack, -1, true, true, m.ext or false
        end,
    })
    scanTailoring(c)
    eq(c.ns.Price.Available(), false)
    eq(c.ns.Price.Item(2320), nil)
    fire(c, "MERCHANT_SHOW")
    eq(c.db.vendorBuy[2320], 10); eq(c.db.vendorBuy[2321], 23)
    eq(c.db.vendorBuy[4306], nil, "token price"); eq(c.db.vendorBuy[6948], nil, "not a mat")
    eq(c.ns.Price.Item(2604), 50)
    local cost, complete = c.ns.Price.Mats({ reagents = { { 2320, 2 }, { 2604, 1 } } }, 1)
    eq(cost, 70); eq(complete, true)
    -- the modern merchant API
    local c2 = client("Drakner", nil, nil, {
        Auctionator = false,
        GetMerchantNumItems = function() return 1 end,
        GetMerchantItemID = function() return 2320 end,
        C_MerchantFrame = { GetItemInfo = function() return { price = 12, stackCount = 1, hasExtendedCost = false } end },
    })
    scanTailoring(c2)
    fire(c2, "MERCHANT_UPDATE")
    eq(c2.db.vendorBuy[2320], 12)
end)

test("price snapshot: tooltip lines for the web shop", function()
    reset()
    local color = function(r, g, b) return { GetRGB = function() return r, g, b end } end
    local c = client("Drakner", nil, nil, {
        C_TooltipInfo = { GetItemByID = function(id)
            if id ~= 4245 then return nil end
            return { lines = {
                { leftText = "Kleiner Seidenbeutel", leftColor = color(0.12, 1, 0) },
                { leftText = "" },
                { leftText = "Beutel", leftColor = color(1, 1, 1), rightText = "6 Plätze", rightColor = color(1, 1, 1) },
                { leftText = "  " .. string.rep("x", 300), leftColor = { r = 1, g = 0.82, b = 0 } },
            } }
        end },
    })
    scanTailoring(c)
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", quality = 2 }
    as(c, c.ns.Snapshot.Update, true)
    local tt = c.db.items[4245].tt
    assert(tt, "no tooltip")
    eq(#tt, 3, "empty line left out")
    eq(tt[1][1], "Kleiner Seidenbeutel"); eq(tt[1][2], "1fff00")
    eq(tt[2][3], "6 Plätze"); eq(tt[2][4], "ffffff")
    eq(#tt[3][1], 160); eq(tt[3][2], "ffd100")
    -- not known to the game yet: no tooltip, read later when it arrives
    eq(c.db.items[4306].tt, nil)
    -- a new language: read again
    c.db.locale = "enUS"
    c.ns.InitDB()
    eq(c.db.items[4245].tt, nil)
end)

test("old recipe definitions nobody uses are forgotten", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    -- a leftover from 0.2.0-beta2 and one an order still points at
    c.db.recipes.e3915 = { spell = 3915, made = 1, prof = "tailoring", reagents = { { 2592, 3 } } }
    c.db.recipes.e2546 = { spell = 2546, made = 1, prof = "cooking", reagents = { { 2677, 1 } } }
    c.db.orders.x1 = { id = "x1", key = "e2546", buyer = "a", status = "done" }
    eq(as(c, c.ns.Data.PruneDefs), 1)
    eq(c.db.recipes.e3915, nil)
    assert(c.db.recipes.e2546, "order's recipe removed")
    assert(c.db.recipes.i4245, "known recipe removed")
    -- the snapshot takes only recipes someone can craft
    c.db.recipes.e9999 = { spell = 9999, made = 1, prof = "cooking", reagents = { { 77777, 1 } } }
    local ids = c.ns.Snapshot.ItemIds()
    eq(ids[77777], nil); eq(ids[2592], true)
end)

test("collection lists: lines, quantities, removal, text form", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    local Li = c.ns.Lists
    as(c, function()
        local l = Li.New("T0.5 Krieger", "Questreihe")
        eq(#Li.All(), 1)
        Li.Add(l.id, 2592, 20, "Schritt 1")
        Li.Add(l.id, 2592, 5)
        eq(l.entries[2592].qty, 25, "same item adds up")
        eq(l.entries[2592].note, "Schritt 1")
        Li.Add(l.id, 4245, 2)
        eq(#Li.Entries(l), 2)
        Li.SetQty(l.id, 4245, 0)
        eq(#Li.Entries(l), 1, "qty 0 removes")
        assert(l.entries[4245].del, "tombstone kept")
        Li.SetEntryNote(l.id, 2592, "für Anthion")
        Li.Rename(l.id, "T0.5")
        -- text form round trip, with separators in the texts
        l.note = "a~b;c,d.e*f^g|h"
        local back = Li.Decode(Li.Encode(l))
        eq(back.id, l.id); eq(back.name, "T0.5"); eq(back.note, l.note)
        eq(back.entries[2592].qty, 25); eq(back.entries[2592].note, "für Anthion")
        eq(back.entries[4245].del, true)
        eq(Li.Version(back), Li.Version(l))
        -- counts in the bags: the list's items only
        STUB.bags = { [2592] = 7, [2604] = 3 }
        eq(Li.CountOwn(), true)
        eq(Li.CountOwn(), false, "nothing changed")
        local who, total = Li.Have(2592)
        eq(total, 7); eq(who[1].chars[1].name, "Drakner")
        local have, want, missing = Li.Progress(l)
        eq(have, 7); eq(want, 25); eq(missing, 1)
        -- finding items by name
        STUB.items[2592] = { name = "Wollstoff" }
        STUB.items[4306] = { name = "Seidenstoff" }
        c.db.items[2592] = { n = "Wollstoff" }
        local found = Li.Find("stoff")
        assert(#found >= 2, "not found")
        eq(Li.Find("Wollstoff")[1].id, 2592, "exact name first")
        eq(Li.Find("4306")[1].id, 4306)
        eq(Li.Find("|Hitem:4245::|h[x]|h")[1].id, 4245)
        -- the snapshot covers list items too
        Li.Add(l.id, 18335, 1)
        assert(c.ns.Snapshot.ItemIds()[18335], "list item not in the snapshot")
        -- deleting
        Li.Delete(l.id)
        eq(#Li.All(), 0)
        assert(c.db.lists[l.id].del, "tombstone kept")
    end)
end)

test("collection lists sync: edits on different lines meet, who has what", function()
    reset()
    STUB.group = "PARTY"
    local a = client("Drakner")
    scanTailoring(a)
    local b = client("Elara", nil, "MAGE")
    STUB.party = { "Elara" }
    fire(a, "PLAYER_ENTERING_WORLD"); fire(b, "PLAYER_ENTERING_WORLD")
    deliver({ a, b })
    -- Drakner starts a list
    local l = as(a, a.ns.Lists.New, "T0.5", "Questreihe")
    as(a, a.ns.Lists.Add, l.id, 2592, 20)
    as(a, a.ns.Lists.Commit, l)
    deliver({ a, b })
    local theirs = b.db.lists[l.id]
    assert(theirs, "list not received")
    eq(theirs.name, "T0.5"); eq(theirs.entries[2592].qty, 20)
    -- both change different lines at the same time (Elara offline for a bit)
    STUB.clock = STUB.clock + 10
    as(a, a.ns.Lists.Add, l.id, 4306, 4)
    as(b, b.ns.Lists.SetQty, l.id, 2592, 30)
    -- Elara comes back: hello brings both together
    as(a, a.ns.Sync.Hello, true); as(b, b.ns.Sync.Hello, true)
    deliver({ a, b })
    for _, c in ipairs({ a, b }) do
        local x = c.db.lists[l.id]
        eq(x.entries[2592].qty, 30, c.name .. " qty")
        eq(x.entries[4306].qty, 4, c.name .. " new line")
    end
    -- Elara owns some wool: Drakner sees it
    STUB.bagsOf = { Elara = { [2592] = 12 }, Drakner = {} }
    fire(b, "BAG_UPDATE_DELAYED")
    deliver({ a, b })
    local who, total = as(a, a.ns.Lists.Have, 2592)
    eq(total, 12); eq(who[1].name, "Elara")
    -- Drakner has 5 himself
    STUB.bagsOf.Drakner = { [2592] = 5 }
    fire(a, "BAG_UPDATE_DELAYED")
    deliver({ a, b })
    local _, total2 = as(b, b.ns.Lists.Have, 2592)
    eq(total2, 17)
    -- a removed line and a deleted list reach the others
    as(a, a.ns.Lists.Commit, as(a, a.ns.Lists.Remove, l.id, 4306))
    deliver({ a, b })
    eq(#as(b, b.ns.Lists.Entries, b.db.lists[l.id]), 1)
    as(b, b.ns.Lists.Commit, as(b, b.ns.Lists.Delete, l.id))
    deliver({ a, b })
    eq(#as(a, a.ns.Lists.All), 0)
    -- someone joining later gets the lists
    local l2 = as(a, a.ns.Lists.New, "Feuerwiderstand")
    as(a, a.ns.Lists.Add, l2.id, 2592, 1)
    local c = client("Thorgar")
    STUB.party = { "Elara", "Thorgar" }
    fire(c, "PLAYER_ENTERING_WORLD")
    deliver({ a, b, c })
    assert(c.db.lists[l2.id], "late joiner lacks the list")
    eq(c.db.haves[b.db.account].n[2592], 12, "late joiner lacks the counts")
    -- whose stock counts: Drakner leaves Elara's wool out (only on his side)
    local x = a.db.lists[l2.id]
    as(a, function()
        local _, all = a.ns.Lists.Have(2592, x)
        assert(all >= 12, "Elara's wool missing")
        a.ns.Lists.SetCounts(l2.id, b.db.account, false)
        local rows, mine = a.ns.Lists.Have(2592, x)
        eq(mine, all - 12)
        for _, r in ipairs(rows) do if r.account == b.db.account then eq(r.off, true) end end
        eq((a.ns.Lists.Progress(x)), math.min(1, all - 12), "progress uses the counted stock only")
        a.ns.Lists.SetCountsAll(l2.id, false, { a.db.account, b.db.account })
        eq(select(2, a.ns.Lists.Have(2592, x)), 0, "have switched off")
        a.ns.Lists.SetCountsAll(l2.id, true, { a.db.account, b.db.account })
        eq(select(2, a.ns.Lists.Have(2592, x)), all)
        eq(a.db.listCount[l2.id], nil, "nothing left over")
        a.db.listSel = l2.id
        a.ns.UI.Show("lists")
        a.ns.ListsUI.PickCounted(a.env.UIParent)
    end)
    local _, theirs = as(b, b.ns.Lists.Have, 2592, b.db.lists[l2.id])
    assert(theirs >= 12, "Elara's view is her own")
    STUB.bagsOf = nil
end)

test("collection lists as text, per player, foreverline.de import", function()
    reset()
    STUB.group = "PARTY"
    local a = client("Drakner")
    scanTailoring(a)
    local b = client("Elara", nil, "MAGE")
    STUB.party = { "Elara" }
    fire(a, "PLAYER_ENTERING_WORLD"); fire(b, "PLAYER_ENTERING_WORLD")
    deliver({ a, b })
    local text = io.open(ROOT .. "/docs/lists/t05-teil-2-4.txt"):read("*a")
    local l, n = as(a, a.ns.Lists.Import, text)
    eq(n, 10)
    eq(l.id, "I-t05"); eq(l.per, "player")
    eq(l.entries[13423].qty, 10); eq(l.entries[13423].note, "Teil 2 - Alchemie")
    -- nobody ticked yet: nothing needed
    eq(as(a, a.ns.Lists.Need, l, l.entries[13423]), 0)
    as(a, a.ns.Lists.Commit, as(a, a.ns.Lists.SetMember, l.id, a.db.account, true))
    deliver({ a, b })
    -- Elara ticks herself on her side at the same time as Drakner ticks Fluffy's account
    STUB.clock = STUB.clock + 5
    as(b, b.ns.Lists.SetMember, l.id, b.db.account, true)
    as(a, a.ns.Lists.SetMember, l.id, "acc-fluffy", true)
    as(a, a.ns.Sync.Hello, true); as(b, b.ns.Sync.Hello, true)
    deliver({ a, b })
    for _, c in ipairs({ a, b }) do
        local x = c.db.lists["I-t05"]
        eq(#as(c, c.ns.Lists.Members, x), 3, c.name .. " members")
        eq(as(c, c.ns.Lists.Need, x, x.entries[13423]), 30, c.name .. " need")
    end
    -- the one-line form for chat, and export/import round trip
    local one = as(a, a.ns.Lists.Export, l):gsub("\n", ";")
    local t = as(a, a.ns.Lists.ParseText, one)
    eq(#t.items, 10); eq(t.key, "t05"); eq(t.per, "player")
    -- importing again with other numbers updates the same list
    local l2 = as(a, a.ns.Lists.Import, "key: t05;name: T0.5;per: player;13423 12 mehr Öl")
    eq(l2, l); eq(l.entries[13423].qty, 12); eq(l.entries[16006].qty, 1, "other lines stay")
    -- garbage
    eq(as(a, a.ns.Lists.Import, "hello world"), nil)
    -- foreverline.de: ForeverlineData.craftline.lists, once per version
    local c = client("Thorgar", nil, nil, { ForeverlineData = { craftline = { lists = {
        { key = "fire", v = 1, text = "name: Feuerwiderstand\n7078 5 Essenz des Feuers" } } } } })
    STUB.party = { "Elara", "Thorgar" }
    fire(c, "PLAYER_ENTERING_WORLD")
    local fl = c.db.lists["I-fire"]
    assert(fl, "not taken over from ForeverlineData")
    eq(fl.entries[7078].qty, 5)
    as(c, c.ns.Lists.SetQty, "I-fire", 7078, 9)
    fire(c, "PLAYER_ENTERING_WORLD")
    eq(fl.entries[7078].qty, 9, "imported again although the version is the same")
    deliver({ a, b, c })
    assert(a.db.lists["I-fire"], "group lacks the list from foreverline.de")
    -- the page with a per-player list and the text window
    as(a, function()
        a.db.listSel = "I-t05"
        a.ns.UI.Show("lists")
        a.ns.ListsUI.TextWindow(a.ns.Lists.Export(l))
        a.ns.UI.Render()
    end)
end)

test("collection lists page: add box, shift-click, shop button, order", function()
    reset()
    local hooks = {}
    local c = client("Drakner", nil, nil, { hooksecurefunc = function(name, fn) hooks[name] = fn end })
    scanTailoring(c)
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", classID = 1, quality = 2 }
    STUB.items[2592] = { name = "Wollstoff" }
    STUB.prices[4306], STUB.prices[2321], STUB.prices[4245], STUB.prices[2592] = 120, 10, 9000, 30
    as(c, function()
        local ns = c.ns
        ns.UI.Show("lists")   -- no list yet: empty page
        eq(ns.ListsUI.Current(), nil)
        -- shift-click with the lists page open: a list is made and the item goes on it
        hooks.ChatEdit_InsertLink("|cff1eff00|Hitem:4245::::|h[Kleiner Seidenbeutel]|h|r")
        local l = ns.ListsUI.Current()
        assert(l, "no list made")
        eq(l.entries[4245].qty, 1)
        eq(ns.Shop.filter.search, "", "went into the shop search")
        -- the add box: picking a suggestion adds it
        ns.ListsUI.PickSuggestion(2592)
        eq(l.entries[2592].qty, 1)
        ns.UI.Render()
        -- the pick-a-list menu (shop product window) opens and closes
        ns.ListsUI.PickList(c.env.UIParent, function() end)
        ns.ListsUI.PickList(c.env.UIParent, function() end)
        -- crafting the bag (480 copper mats) is cheaper than buying it (9000)
        local each, how = ns.ListsUI.BestPrice(4245)
        eq(how, "craft"); eq(each, 4 * 120 + 10)
        -- the product window's button
        ns.Shop.Open("i2997")
        ns.ListsUI.AddItem(2997, 3, l.id)
        eq(l.entries[2997].qty, 3)
        -- order the missing bags from the list
        STUB.bags = { [4245] = 0 }
        ns.Lists.SetQty(l.id, 4245, 3)
        ns.Lists.CountOwn()
        ns.Shop.Open("i4245", 3)
        ns.UI.Show("lists")
        ns.UI.Show("shop")
        -- the shop search still works with the lists page closed
        hooks.ChatEdit_InsertLink("|cff1eff00|Hitem:2592::::|h[Wollstoff]|h|r")
        eq(ns.Shop.filter.search, "Wollstoff")
    end)
    local allowed = { CraftlineDB = true, SLASH_CRAFTLINE1 = true, SLASH_CRAFTLINE2 = true,
        CraftlineAPI = true, Craftline_OnCompartmentClick = true, Craftline_OnCompartmentEnter = true, Craftline_OnCompartmentLeave = true }
    for _, name in ipairs(c.writes) do
        if not allowed[name] then error("wrote global " .. name) end
    end
end)

test("craftsman's writs: data, prices, places learned in the game, page", function()
    reset()
    local done, onQuest, pins = {}, {}, {}
    local c = client("Drakner", nil, nil, {
        C_QuestLog = {
            IsQuestFlaggedCompleted = function(q) return done[q] == true end,
            IsOnQuest = function(q) return onQuest[q] == true end,
            GetNextWaypoint = function(q) if q == 94333 then return 1452, 0.612, 0.384 end end,
        },
        C_Map = {
            GetMapInfo = function(m) return ({ [1430] = { name = "Gebirgspass der Totenwinde" } })[m] end,
            GetBestMapForUnit = function() return 1445 end,
            GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.25 end } end,
            SetUserWaypoint = function(point) pins[#pins + 1] = point end,
        },
        UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end },
        UnitName = function(u) if u == "npc" then return "Somebody" end return "Drakner" end,
    })
    scanTailoring(c)
    local Wr = c.ns.Writs
    as(c, function()
        -- 149 writs, quest IDs follow the item IDs, every writ asks for an item
        local n, ranks = 0, {}
        for w, d in pairs(c.ns.WritData) do
            n = n + 1
            assert(type(d[1]) == "number" and d[1] > 0, "writ without item " .. w)
            ranks[d[3]] = (ranks[d[3]] or 0) + 1
            eq(Wr.WritOfQuest(Wr.QuestOf(w)), w)
        end
        eq(n, 149); eq(ranks.J, 44); eq(ranks.E, 60); eq(ranks.A, 45)
        eq(Wr.Info(264043).item, 7371, "Heavy Quiver")
        eq(Wr.Info(264037).count, 200, "Crafted Solid Shot")
        -- places: localized zone name from the map ID, English fallback
        local p = Wr.Place(264155)            -- Tuxedo Jacket, Hastings
        eq(p.zone, "Gebirgspass der Totenwinde"); eq(p.npc, "Hastings")
        eq(Wr.Place(264043).zone, "Stonetalon Mountains")
        eq(Wr.Place(264043).x, 59.0)
        assert(not Wr.Place(264080).sure, "Mechanical Dragonling is not confirmed")
        eq(Wr.Place(264129), nil, "Imperial Plate Chest: customer unknown")
        -- zones: Deadwind Pass has 4 (3 known + Mithril Spurs reported)
        local zones = Wr.Zones({})
        local dw
        for _, z in ipairs(zones) do if z.key == "m1430" then dw = z end end
        eq(dw.count, 4)
        eq(#Wr.List({ zone = "m1430" }), 4)
        eq(#Wr.List({ rank = "J" }), 44)
        eq(#Wr.List({ prof = "tailoring", rank = "J" }), 9)
        -- prices: writ + item; the Small Silk Pack can be crafted in the group
        STUB.prices[264050], STUB.prices[4245] = 2000, 9000
        STUB.prices[4306], STUB.prices[2321] = 120, 10
        local cost = Wr.Cost(264050)
        eq(cost.writ, 2000); eq(cost.how, "craft"); eq(cost.item, 4 * 120 + 10)
        eq(cost.total, 2000 + 490)
        eq(#Wr.List({ craftable = true }) >= 1, true)
        -- daily: handed in today, mine
        done[94250] = true
        eq(Wr.Done(264050), true)
        eq(#Wr.List({ zone = "m1431", hideDone = true }), 4)
        STUB.bags = { [264043] = 1 }
        eq(#Wr.List({ mine = true }), 1)
        -- learning: quest accepted -> map marker; handed in -> where we stood
        eq(Wr.OnAccepted(94333), true)
        eq(Wr.Place(264133).map, 1452); eq(Wr.Place(264133).x, 61.2)
        eq(Wr.OnAccepted(12345), false, "not a writ")
        eq(Wr.OnTurnedIn(94329), true)        -- Imperial Plate Chest
        local learned = Wr.Place(264129)
        eq(learned.map, 1445); eq(learned.npc, "Somebody"); eq(learned.x, 50); eq(learned.y, 25)
        assert(learned.learned, "not marked as learned")
        -- map pin
        eq(Wr.Waypoint(264129), true)
        eq(pins[1].m, 1445); eq(pins[1].x, 0.5)
        -- the snapshot covers writs and their items
        local ids = c.ns.Snapshot.ItemIds()
        assert(ids[264043] and ids[7371], "writs missing from the snapshot")
        -- the page, grouped and sorted by cost, with a zone chosen
        c.ns.UI.Show("writs")
        c.ns.WritsUI.filter.sort = "total"
        c.ns.UI.Render()
        c.ns.WritsUI.filter.zone = "m1430"
        c.ns.WritsUI.filter.sort = "zone"
        c.ns.UI.Render()
    end)
    -- the event path
    fire(c, "QUEST_TURNED_IN", 94243, 0, 0)
    eq(c.db.writZones[264043].m, 1445)
end)

test("craftsman's writs: completed once per character, owned, over all own characters", function()
    reset()
    local done, tipHook = { [94252] = true }, nil       -- Red Woolen Boots done earlier
    local env = {
        C_QuestLog = { IsQuestFlaggedCompleted = function(q) return done[q] == true end,
            IsOnQuest = function(q) return q == 94220 end },
        C_Map = { GetBestMapForUnit = function() return 1442 end },
        TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) tipHook = fn end },
        Enum = { TooltipDataType = { Item = 0 } },
    }
    local c = client("Drakner", nil, nil, env)
    scanTailoring(c)
    local Wr = c.ns.Writs
    as(c, function()
        -- Drakner has two Heavy Quiver writs and accepted the Pearl-Handled Dagger one
        STUB.bags = { [264043] = 2 }
        eq(Wr.ScanOwn(), true)
        eq(Wr.ScanOwn(), false)
        local me = c.ns.Me()
        eq(c.db.writsOwn[me][264043], 2)
        eq(c.db.writsOwn[me][264020], 1, "accepted quest counts")
        assert(c.db.writsDone[me][264052], "completed writ not read from the game")
        -- a twink of the same account: what it had and had done at its last login
        c.db.writsOwn["Drakbank"] = { [264050] = 1 }
        c.db.writsDone["Drakbank"] = { [264050] = 1700000000 }
        local s = Wr.Status(264050)
        eq(#s.own, 1); eq(s.own[1].name, "Drakbank")
        eq(s.done[1], "Drakbank"); eq(s.open[1], "Drakner")
        -- handing in: completed for good
        Wr.OnTurnedIn(94243)
        done[94243] = true
        local h = Wr.Status(264043)
        eq(h.doneMe, true); eq(h.done[1], "Drakner"); eq(h.open[1], "Drakbank")
        assert(c.db.writsDone[me][264043], "hand-in not stored")
        -- both characters done: no use any more
        c.db.writsDone["Drakbank"][264043] = 1700000000
        eq(#Wr.Status(264043).open, 0)
        local tip = Wr.TooltipLines(264043)
        eq(#tip >= 2, true)
        -- filter: hide what I have
        local all = #Wr.List({ rank = "J" })
        eq(#Wr.List({ rank = "J", hideOwned = true }), all - 3)   -- quiver, dagger, the twink's silk pack
        eq(#Wr.List({ rank = "J", hideDone = true }), all - 2)    -- boots, quiver (this character)
        -- tooltip lines
        local lines = Wr.TooltipLines(264050)
        assert(lines[1][1]:find("Drakbank"), "tooltip lacks who completed it")
        assert(lines[2][1]:find("Drakner"), "tooltip lacks who can still use it")
        assert(lines[3][1]:find("Drakbank 1"), "tooltip lacks who owns it")
        eq(Wr.TooltipLines(4245), nil, "not a writ")
        eq(Wr.REP.A, 300)
        c.ns.UI.Show("writs")
        c.ns.WritsUI.filter.hideOwned = true
        c.ns.UI.Render()
    end)
    -- the tooltip hook
    assert(tipHook, "tooltip not hooked")
    local added = {}
    tipHook({ AddLine = function(_, text) added[#added + 1] = text end }, { id = 264050 })
    eq(added[1], "Craftline")
end)

test("long profession cooldowns: scan, cast, ready message, twinks, group, items", function()
    reset()
    STUB.group = "PARTY"
    local spellCd, itemCd = {}, {}
    local DAY2 = 172800
    local recipes = {
        [17187] = { name = "Transmutieren: Arkanit", item = 12360, base = DAY2 },
        [11479] = { name = "Transmutieren: Eisen in Gold", item = 3577, base = DAY2 },
        [2330] = { name = "Schwacher Heiltrank", item = 118 },
    }
    local left = {}
    local extra = {
        C_TradeSkillUI = {
            IsTradeSkillReady = function() return true end,
            GetBaseProfessionInfo = function() return { professionID = 171, professionName = "Alchimie", skillLevel = 275, maxSkillLevel = 300 } end,
            GetAllRecipeIDs = function() return { 2330, 11479, 17187 } end,
            GetRecipeInfo = function(id) return { learned = true, name = recipes[id].name, icon = 1 } end,
            GetRecipeSchematic = function(id) return { outputItemID = recipes[id].item, quantityMin = 1, reagentSlotSchematics = {
                { reagentType = 1, required = true, quantityRequired = 1, reagents = { { itemID = 3575 } } } } } end,
            GetRecipeCooldown = function(id) return left[id] end,
        },
        GetSpellBaseCooldown = function(id) return recipes[id] and recipes[id].base and recipes[id].base * 1000 or 0, 0 end,
        C_Spell = {
            GetSpellName = function(id) return recipes[id] and recipes[id].name or ("Spell " .. id) end,
            GetSpellTexture = function() return 1 end,
            GetSpellCooldown = function(id)
                local c = spellCd[id]
                return { startTime = c and c[1] or 0, duration = c and c[2] or 0, isEnabled = true }
            end,
        },
        C_Container = { GetItemCooldown = function(id) local c = itemCd[id]; if c then return c[1], c[2], 1 end return 0, 0, 1 end },
    }
    local a = client("Drakner", nil, nil, extra)
    local b = client("Elara", nil, "MAGE", extra)
    local CD = a.ns.Cooldowns
    fire(a, "TRADE_SKILL_LIST_UPDATE")
    local mine = a.db.cds["Drakner-Forever"]
    assert(mine, "no cooldowns stored")
    assert(mine.e.s17187 and mine.e.s11479, "transmutes missing")
    eq(mine.e.s2330, nil, "a potion has no cooldown")
    eq(mine.e.s17187.rk, "i12360"); eq(mine.e.s17187.d, DAY2); eq(mine.e.s17187.r, 0)
    local groups = as(a, CD.Groups, "Drakner-Forever")
    eq(#groups, 1, "transmutes are one cooldown")
    eq(groups[1].name, "Transmutieren")
    eq(as(a, CD.Check), 0, "never on cooldown: nothing to tell")

    -- a transmute: both recipes go on cooldown
    spellCd[17187] = { STUB.now, DAY2 }; spellCd[11479] = { STUB.now, DAY2 }
    fire(a, "UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 17187)
    local r = mine.e.s17187.r
    assert(math.abs(r - (STUB.clock + DAY2)) < 5, "ready time " .. tostring(r))
    assert(math.abs(mine.e.s11479.r - r) < 5, "shared cooldown not seen")
    assert(as(a, CD.Line, "Drakner-Forever"):find("2T"), as(a, CD.Line, "Drakner-Forever"))

    -- after a login the game says nothing: the time stays
    spellCd = {}
    as(a, CD.Refresh)
    eq(mine.e.s17187.r, r)
    -- the open window says ready early (a reset): believed
    fire(a, "TRADE_SKILL_LIST_UPDATE")
    assert(mine.e.s17187.r <= STUB.clock, "window said ready")
    -- cooling down again, the window counts down
    left[17187], left[11479] = 3600 * 5, 3600 * 5
    fire(a, "TRADE_SKILL_LIST_UPDATE")
    r = mine.e.s17187.r
    assert(math.abs(r - (STUB.clock + 18000)) < 5, "window time " .. tostring(r))
    eq(as(a, CD.Check), 0, "not ready yet")

    -- the group hears about it
    STUB.party = { "Elara" }; fire(b, "PLAYER_ENTERING_WORLD")
    STUB.party = { "Drakner" }; fire(a, "PLAYER_ENTERING_WORLD")
    deliver({ a, b })
    local g = as(b, b.ns.Cooldowns.ForRecipe, "Drakner-Forever", "i12360")
    assert(g, "Elara doesn't see Drakner's cooldown")
    assert(math.abs(g.r - r) < 5, tostring(g.r) .. " vs " .. tostring(r) .. " mine " .. tostring(mine.e.s17187.r) .. "/" .. tostring(mine.e.s11479.r))
    -- the shop shows it next to the crafter
    as(b, function()
        b.ns.UI.Show("crafters")
        b.ns.Shop.Open("i12360")
        b.ns.Shop.RenderProduct()
    end)

    -- five hours later: ready, told once
    STUB.clock, STUB.now = STUB.clock + 18010, STUB.now + 18010
    STUB.lastPrint = nil
    eq(as(a, CD.Check), 1)
    assert(STUB.lastPrint and STUB.lastPrint:find("Transmutieren"), tostring(STUB.lastPrint))
    eq(as(a, CD.Check), 0, "told twice")
    -- nobody else is told about Drakner's cooldown
    eq(as(b, b.ns.Cooldowns.Check), 0)

    -- a twink's cooldown ready while playing the main
    a.db.cds["Drakbank-Forever"] = { acc = a.db.account, u = 1, e = { s18560 = { r = STUB.clock - 60, d = 345600, prof = "tailoring", n = "Mondstoff", rk = "i14342" } } }
    eq(as(a, CD.Check), 1)
    assert(STUB.lastPrint:find("Drakbank"), STUB.lastPrint)
    -- switched off: still marked, no message
    a.db.cdNotify = false
    a.db.cds["Drakbank-Forever"].e.s18560.r = STUB.clock - 30
    STUB.lastPrint = nil
    eq(as(a, CD.Check), 1); eq(STUB.lastPrint, nil)
    a.db.cdNotify = true

    -- an item with a use cooldown (Salt Shaker)
    STUB.bags[15846] = 1
    itemCd[15846] = { STUB.now, 259200 }
    fire(a, "BAG_UPDATE_COOLDOWN")
    local salt = mine.e.i15846
    assert(salt and math.abs(salt.r - (STUB.clock + 259200)) < 5, "salt shaker")
    eq(salt.rk, "i15409")

    -- after a computer restart the game reports long cooldowns 49.7 days off
    local WRAP = 2 ^ 32 / 1000
    spellCd[17187] = { STUB.now + WRAP - 3600, DAY2 }   -- really: 2 days minus 1 hour left
    spellCd[11479] = spellCd[17187]
    mine.e.s17187.r, mine.e.s11479.r = 0, 0
    as(a, CD.Refresh)
    local want = STUB.clock + DAY2 - 3600
    assert(math.abs(mine.e.s17187.r - want) < 5, "wrapped start not fixed: " .. (mine.e.s17187.r - STUB.clock))
    -- a wrong time saved by 0.3.8 is repaired at the next load
    mine.e.s17187.r = math.floor(want + WRAP)
    as(a, CD.Prune)
    assert(math.abs(mine.e.s17187.r - want) < 5, "saved wrong time not repaired")
    -- and from someone still on the old version
    eq(as(b, b.ns.Cooldowns.Merge, "acc-y", STUB.clock + 99, "Mortisha-Forever~s18560~" .. math.floor(STUB.clock + 39600 + WRAP) .. "~345600~tailoring~i14342"), true)
    local m = b.db.cds["Mortisha-Forever"].e.s18560
    assert(math.abs(m.r - (STUB.clock + 39600)) < 5, "group time not fixed")
    spellCd = {}

    -- someone else's old cooldowns are forgotten after 60 days
    b.db.cds["Alt-Forever"] = { acc = "acc-x", u = STUB.clock - 61 * 86400, e = {} }
    as(b, b.ns.Cooldowns.Prune)
    eq(b.db.cds["Alt-Forever"], nil)
    assert(b.db.cds["Drakner-Forever"], "fresh one kept")
end)

test("enchants: filter by the slot they go on, saved for the web too", function()
    reset()
    local a = client("Drakner")
    as(a, function()
        local R = { { 10940, 1 } }
        a.ns.Data.SaveOwn("enchanting", 200, 300, {
            e7779 = { spell = 7779, prof = "enchanting", name = "Armschiene - Schwache Beweglichkeit", reagents = R },
            e7857 = { spell = 7857, prof = "enchanting", name = "Brust - Gesundheit", reagents = R },
            e13529 = { spell = 13529, prof = "enchanting", name = "Enchant 2H Weapon - Lesser Impact", reagents = R },
            e7788 = { spell = 7788, prof = "enchanting", name = "Enchant Weapon - Minor Striking", reagents = R },
            e9999 = { spell = 9999, prof = "enchanting", name = "Runenverzierte Kupferrute", reagents = R },
        })
    end)
    local Cat = a.ns.Catalog
    local list = as(a, Cat.List, { category = "enchant" })
    local slots = {}
    for _, sl in ipairs(as(a, Cat.Slots, list)) do slots[sl.slot] = sl.n end
    eq(slots.INVTYPE_WRIST, 1); eq(slots.INVTYPE_CHEST, 1); eq(slots["2HWEAPON"], 1); eq(slots.WEAPON, 1)
    eq(#as(a, Cat.List, { category = "enchant", slot = "INVTYPE_WRIST" }), 1)
    eq(as(a, Cat.SlotName, "WEAPON"), "Waffe")
    as(a, a.ns.Snapshot.Update, true)
    eq(a.db.recipes.e7779.slot, "INVTYPE_WRIST")
    eq(a.db.recipes.e13529.slot, "2HWEAPON")
    eq(a.db.recipes.e9999.slot, nil)
end)

test("the window: every tab, the product window and an order", function()
    reset()
    local c = client("Drakner")
    scanTailoring(c)
    STUB.items[4245] = { name = "Kleiner Seidenbeutel", classID = 1 }
    STUB.prices[4306], STUB.prices[2321] = 120, 10
    -- an order for Drakner from someone else and one of his own
    c.db.chars["Elara-Forever"] = { account = "acc-e", stamp = 1, profs = { alchemy = { rank = 1, max = 75, recipes = { i118 = true } } } }
    c.db.recipes.i118 = { item = 118, made = 1, prof = "alchemy", reagents = { { 2447, 1 }, { 765, 1 } } }
    c.db.orders["acc-e-1"] = { id = "acc-e-1", buyer = "acc-e", buyerChar = "Elara-Forever", seller = c.db.account, crafter = "Drakner-Forever",
        key = "i4245", qty = 1, mode = "buy", mats = 500, tip = 100, note = "", status = "open", matsIn = false,
        created = 1, updated = 1, by = "acc-e", rating = 0, review = "" }
    as(c, function()
        local ns = c.ns
        for _, tab in ipairs({ "shop", "cart", "orders", "sales", "crafters", "lists", "writs" }) do ns.UI.Show(tab) end
        ns.Shop.SetCategory("container")
        ns.Shop.filter.minRating = 4; ns.Shop.Render(); ns.Shop.filter.minRating = nil
        ns.Shop.filter.sort = "rating"; ns.Shop.Render()
        ns.UI.Show("shop")
        ns.Shop.filter.sort = "popular"; ns.Shop.Render()
        ns.Shop.filter.sort = "price"; ns.Shop.Render()
        ns.UI.search:SetText("beutel")
        ns.Shop.Open("i118")
        ns.Shop.RenderProduct()
        ns.Shop.PlaceOrder()
        local mine = ns.Orders.ForBuyer()
        eq(#mine, 1)
        eq(mine[1].key, "i118"); eq(mine[1].seller, "")
        ns.UI.Show("sales")
        eq(ns.Orders.Waiting(), 1)
        c.env.SlashCmdList.CRAFTLINE("seide")
        c.env.SlashCmdList.CRAFTLINE("version")
    end)
    -- nothing leaked into globals while using the window either
    local allowed = { CraftlineDB = true, SLASH_CRAFTLINE1 = true, SLASH_CRAFTLINE2 = true,
        CraftlineAPI = true, Craftline_OnCompartmentClick = true, Craftline_OnCompartmentEnter = true, Craftline_OnCompartmentLeave = true }
    for _, name in ipairs(c.writes) do
        if not allowed[name] then error("wrote global " .. name) end
    end
end)

test("API: other addons see crafters and keep a collection list in step", function()
    reset()
    local c = client("Drakner")
    c.db.chars["Elara-Forever"] = { account = "acc-e", stamp = 1, profs = { alchemy = { rank = 1, max = 75, recipes = { i118 = true } } } }
    c.db.recipes.i118 = { item = 118, made = 1, prof = "alchemy", reagents = { { 2447, 1 } } }
    local API = c.env.CraftlineAPI
    eq(API.version, 1)
    eq(API.Ready(), true)
    local cr = as(c, API.Crafters, 118)
    eq(#cr, 1); eq(cr[1].char, "Elara-Forever"); eq(cr[1].me, false)
    eq(#as(c, API.Crafters, 999), 0)
    local id, n = as(c, API.SetList, "Sideline: Drakner", { { id = 118, qty = 2 }, { id = 2447, qty = 10 } }, { replace = true })
    eq(n, 3)
    local l = c.ns.Lists.Get(id)
    eq(l.entries[118].qty, 2); eq(l.entries[2447].qty, 10)
    -- same name again: same list, exact amounts, lines not sent any more go
    local id2, n2 = as(c, API.SetList, "Sideline: Drakner", { { id = 118, qty = 1 } }, { replace = true })
    eq(id2, id); eq(n2, 2)
    eq(l.entries[118].qty, 1); eq(l.entries[2447].del, true)
    local _, n3 = as(c, API.SetList, "Sideline: Drakner", { { id = 118, qty = 1 } }, { replace = true })
    eq(n3, 0)
    eq(as(c, API.ShowList, id), true)
    eq(c.db.listSel, id)
end)

test("recipe finder: recipes from QuestieDB, who knows them, where they come from", function()
    reset()
    -- 9001 Recipe (alchemy, sold by Npc1), 9002 Pattern (tailoring, mob drop), 9003 Plans (boss in a dungeon),
    -- 9004 world drop, 118 an ordinary item
    local items = {
        [9001] = { name = "Rezept: Kleiner Heiltrank", class = 9, sub = 6, vendors = { 1 } },
        [9002] = { name = "Muster: Leinenhemd", class = 9, sub = 2, drops = { 2 } },
        [9003] = { name = "Pläne: Großes Schwert", class = 9, sub = 4, drops = { 3 } },
        [9004] = { name = "Formel: Verzaubern", class = 9, sub = 8, drops = {} },
        [118] = { name = "Kleiner Heiltrank", class = 0, sub = 0 },
    }
    for i = 1, 20 do items[9004].drops[i] = 100 + i end
    local npcs = { [1] = { name = "Händlerin", spawns = { [14] = { { 50, 60 } } }, faction = "AH" },
                   [2] = { name = "Wolf", spawns = { [14] = { { 30, 30 } } } },
                   [3] = { name = "Boss", spawns = { [99] = { { 40, 40 } } } } }
    local lib = {
        RequireContract = function() return true end,
        Item = {
            GetAllIds = function() return { 118, 9001, 9002, 9003, 9004 } end,
            class = function(id) return items[id] and items[id].class end,
            subClass = function(id) return items[id] and items[id].sub end,
            name = function(id) return items[id] and items[id].name end,
            vendors = function(id) return items[id] and items[id].vendors end,
            npcDrops = function(id) return items[id] and items[id].drops end,
            objectDrops = function() return nil end,
            questRewards = function() return nil end,
        },
        Npc = {
            name = function(id) return npcs[id] and npcs[id].name end,
            spawns = function(id) return npcs[id] and npcs[id].spawns end,
            friendlyToFaction = function(id) return npcs[id] and npcs[id].faction end,
        },
        Support = { Get = function(n)
            if n == "ZoneDB" then return { private = { areaIdToUiMapId = "return {[14] = 1411, [99] = 9999}" } } end
        end },
    }
    local farmed
    local c = client("Drakner", nil, "WARRIOR", {
        LibQuestieDB = lib,
        UnitFactionGroup = function() return "Horde" end,
        SidelineAPI = { version = 1, Ready = function() return true end,
                        FarmGuide = function(list, title) farmed = { list = list, title = title }; return true end },
    })
    -- the map names and the dungeon map
    c.env.C_Map = c.env.C_Map or {}
    c.env.C_Map.GetMapInfo = function(m) return m == 9999 and { name = "Kloster", mapType = 4 } or { name = "Durotar", mapType = 3 } end
    as(c, function()
        local R = c.ns.Recipes
        R._Reset()
        eq(R.Ready(), true)
        eq(#R.All(), 4, "only recipe items")
        -- someone in the group knows the healing potion
        c.db.recipes.i118 = { item = 118, prof = "alchemy", name = "Kleiner Heiltrank", reagents = {} }
        c.db.chars["Elara-Forever"] = { account = "acc-e", stamp = 1,
            profs = { alchemy = { rank = 120, max = 150, recipes = { i118 = true } }, tailoring = { rank = 40, max = 75, recipes = {} } } }
        local all = R.List({})
        eq(#all, 4)
        local by = {}
        for _, e in ipairs(all) do by[e.r.id] = e end
        eq(by[9001].known[1], "Elara")
        eq(by[9001].src.kind, "vendor"); eq(by[9001].src.vendors[1].zone, "Durotar")
        eq(by[9002].src.kind, "drop")
        eq(by[9003].src.kind, "dungeon"); eq(by[9003].src.drops[1].zone, "Kloster")
        eq(by[9004].src.kind, "world"); eq(by[9004].src.world, 20)
        eq(R.SourceText(by[9001].src), "verkauft Händlerin (Durotar)")
        -- only the ones nobody knows; by profession; by source
        eq(#R.List({ missing = true }), 3)
        eq(#R.List({ prof = "tailoring" }), 1)
        eq(#R.List({ kind = "vendor" }), 1)
        eq(R.Learners("tailoring")[1].char, "Elara")
        -- the page, then a farm guide through Sideline
        c.ns.UI.Show("recipes")
        c.ns.UI.Render()
        eq(R.FarmGuide({ { id = 9002, count = 1 } }, "Rezepte"), true)
        eq(farmed.list[1].id, 9002); eq(farmed.title, "Rezepte")
        local pin
        c.env.TomTom = { AddWaypoint = function(_, m, x, y) pin = { m, x, y } end }
        eq(R.Waypoint(by[9001].src), true)
        eq(pin[1], 1411); eq(pin[2], 0.5)
    end)
end)

print(string.format("%d passed, %d failed", passed, failures))
return failures > 0
