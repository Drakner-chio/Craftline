local _, ns = ...

-- A small door for other addons (e.g. Sideline): who in the group can craft
-- an item, put items on a collection list, show that list.
--
--   CraftlineAPI.version                  -> 1
--   CraftlineAPI.Ready()                  -> true once Craftline has loaded its data
--   CraftlineAPI.Crafters(itemID)         -> { { char, prof, me, current } } (empty: nobody)
--   CraftlineAPI.SetList(name, items, opts) -> listId, changed
--       items = { { id = itemID, qty = n, note = "…" } }
--       Finds your own list with that name (or makes it) and sets each line to
--       exactly qty. opts.replace = true also takes off lines not in items, so
--       the list follows the other addon. The group gets the list as usual.
--   CraftlineAPI.ShowList(listId)         -> opens Craftline on that list
local API = { version = 1 }
CraftlineAPI = API
ns.API = API

function API.Ready() return ns.db ~= nil and ns.Lists ~= nil end

function API.Crafters(item)
    item = tonumber(item)
    if not (API.Ready() and item) then return {} end
    local key = ns.Lists.CraftKey(item)
    if not key then return {} end
    local out = {}
    for _, cr in ipairs(ns.Data.Crafters(key)) do
        out[#out + 1] = { char = cr.char, prof = cr.prof, current = cr.current,
                          me = cr.account == ns.db.account }
    end
    return out
end

-- your own live list with that name (made by your account)
local function ownList(name)
    local prefix = tostring(ns.db.account) .. "-L"
    for _, l in ipairs(ns.Lists.All()) do
        if l.name == name and l.id:sub(1, #prefix) == prefix then return l end
    end
    return nil
end

function API.SetList(name, items, opts)
    if not API.Ready() or type(items) ~= "table" then return nil, 0 end
    opts = opts or {}
    name = tostring(name or ""):sub(1, 60)
    local l = ownList(name)
    local changed = 0
    if not l then l = ns.Lists.New(name, opts.note); changed = 1 end
    local want = {}
    for _, it in ipairs(items) do
        local id, qty = tonumber(it.id), math.floor(tonumber(it.qty) or 1)
        if id and id > 0 and qty > 0 then
            want[id] = true
            local e = l.entries and l.entries[id]
            if not e or e.del then
                if ns.Lists.Add(l.id, id, qty, it.note) then changed = changed + 1 end
            elseif ns.Lists.SetQty(l.id, id, qty) then
                changed = changed + 1
            end
        end
    end
    if opts.replace then
        for id, e in pairs(l.entries or {}) do
            if not e.del and not want[id] and ns.Lists.Remove(l.id, id) then changed = changed + 1 end
        end
    end
    if changed > 0 then ns.Lists.Commit(l) end
    return l.id, changed
end

function API.ShowList(id)
    if not API.Ready() then return false end
    if id and ns.Lists.Get(id) then ns.db.listSel = id end
    ns.UI.Show("lists")
    return true
end
