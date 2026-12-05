local _, ns = ...

-- Orders. Every client keeps every order of the group and the newest version
-- wins (server time, then account id). Gold and items change hands in the
-- normal trade window; Craftline only keeps the paperwork.
--
-- order = { id, buyer (account), buyerChar, seller (account or "" = anyone who can),
--   crafter (character or ""), key, qty, mode ("own" = buyer brings the mats,
--   "buy" = crafter buys them), mats (mat cost when ordered, copper), tip (copper),
--   note, status, matsIn (buyer's mats received), created, updated, by,
--   rating (0-5), review }
local O = {}
ns.Orders = O

O.STATUS = { "open", "accepted", "crafted", "done", "declined", "cancelled" }
local OPEN = { open = true, accepted = true, crafted = true }
O.OPEN = OPEN
local VALID = {}
for _, s in ipairs(O.STATUS) do VALID[s] = true end

local KEEP_DAYS = 60   -- closed orders are forgotten after this

function O.IsOpen(o) return OPEN[o.status] == true end

-- what the buyer pays the crafter
function O.Total(o)
    return (o.mode == "buy" and (o.mats or 0) or 0) + (o.tip or 0)
end

local function touch(o)
    o.updated = math.max(ns.Now(), (o.updated or 0) + 1)
    o.by = ns.db.account
end

-- New order from the player. p = { key, qty, seller, crafter, mode, tip, note }
function O.New(p)
    local def = ns.Data.Def(p.key)
    if not def then return nil end
    ns.db.orderSeq = (ns.db.orderSeq or 0) + 1
    local qty = math.max(1, math.min(200, math.floor(tonumber(p.qty) or 1)))
    local me = ns.Me()
    local o = {
        id = ns.db.account .. "-" .. ns.db.orderSeq,
        buyer = ns.db.account, buyerChar = me,
        seller = p.seller or "", crafter = p.crafter or "",
        key = p.key, qty = qty,
        mode = p.mode == "buy" and "buy" or "own",
        mats = (ns.Price.Mats(def, qty)), tip = math.max(0, math.floor(tonumber(p.tip) or 0)),
        note = tostring(p.note or ""):sub(1, 120),
        status = "open", matsIn = false, created = ns.Now(), rating = 0, review = "",
    }
    touch(o)
    ns.db.orders[o.id] = o
    return o
end

-- Who may do what. acc = the account acting (default: the player).
function O.Can(o, action, acc)
    acc = acc or ns.db.account
    if not o then return false end
    local isBuyer = o.buyer == acc
    local isSeller = o.seller ~= "" and o.seller == acc
    local s = o.status
    if action == "accept" then
        return s == "open" and not isBuyer and (isSeller or (o.seller == "" and ns.Data.CanCraft(acc, o.key) ~= nil))
    elseif action == "decline" then
        return isSeller and (s == "open" or s == "accepted")
    elseif action == "cancel" then
        return isBuyer and (s == "open" or s == "accepted")
    elseif action == "matsIn" then
        return isSeller and s == "accepted" and o.mode == "own" and not o.matsIn
    elseif action == "crafted" then
        return isSeller and s == "accepted"
    elseif action == "done" then
        return (isBuyer or isSeller) and s == "crafted"
    elseif action == "rate" then
        return isBuyer and s == "done"
    end
    return false
end

-- Applies an action by the player. Returns the order if it changed.
function O.Do(id, action, arg)
    local o = ns.db.orders[id]
    if not O.Can(o, action) then return nil end
    if action == "accept" then
        o.status = "accepted"
        if o.seller == "" then o.seller = ns.db.account end
        o.crafter = ns.Data.CanCraft(ns.db.account, o.key) or o.crafter
    elseif action == "decline" then
        o.status = "declined"
    elseif action == "cancel" then
        o.status = "cancelled"
    elseif action == "matsIn" then
        o.matsIn = true
    elseif action == "crafted" then
        o.status = "crafted"
    elseif action == "done" then
        o.status = "done"
    elseif action == "rate" then
        o.rating = math.max(1, math.min(5, math.floor(tonumber(arg) or 5)))
    end
    touch(o)
    return o
end

-- buyer's short review (after rating)
function O.Review(id, text)
    local o = ns.db.orders[id]
    if not O.Can(o, "rate") then return nil end
    o.review = tostring(text or ""):sub(1, 80)
    touch(o)
    return o
end

local function newer(a, b)
    if (a.updated or 0) ~= (b.updated or 0) then return (a.updated or 0) > (b.updated or 0) end
    return tostring(a.by or "") > tostring(b.by or "")
end

-- An order from the group: kept if valid and newer than ours. Returns the old
-- version (or false if it was unknown) when it was taken, nil otherwise.
function O.Merge(o)
    if type(o) ~= "table" or type(o.id) ~= "string" or not VALID[o.status] or not o.key or not o.buyer then return nil end
    local old = ns.db.orders[o.id]
    if old and not newer(o, old) then return nil end
    ns.db.orders[o.id] = o
    return old and { status = old.status, seller = old.seller, matsIn = old.matsIn } or false
end

local function sorted(list)
    table.sort(list, function(a, b)
        local oa, ob = O.IsOpen(a), O.IsOpen(b)
        if oa ~= ob then return oa end
        return (a.created or 0) > (b.created or 0)
    end)
    return list
end

function O.ForBuyer(acc)
    acc = acc or ns.db.account
    local out = {}
    for _, o in pairs(ns.db.orders) do
        if o.buyer == acc then out[#out + 1] = o end
    end
    return sorted(out)
end

-- orders for this crafter: addressed to them, or open to anyone and they can craft it
function O.ForSeller(acc)
    acc = acc or ns.db.account
    local out = {}
    for _, o in pairs(ns.db.orders) do
        if o.buyer ~= acc and (o.seller == acc or (o.seller == "" and o.status == "open" and ns.Data.CanCraft(acc, o.key))) then
            out[#out + 1] = o
        end
    end
    return sorted(out)
end

-- open orders waiting for the player as crafter (for the badge on the tab)
function O.Waiting(acc)
    local n = 0
    for _, o in ipairs(O.ForSeller(acc)) do
        if o.status == "open" then n = n + 1 end
    end
    return n
end

-- average stars and count for a crafter's account
function O.Rating(acc)
    local sum, n = 0, 0
    for _, o in pairs(ns.db.orders) do
        if o.seller == acc and (o.rating or 0) > 0 then sum, n = sum + o.rating, n + 1 end
    end
    if n == 0 then return nil, 0 end
    return sum / n, n
end

function O.Reviews(acc)
    local out = {}
    for _, o in pairs(ns.db.orders) do
        if o.seller == acc and (o.rating or 0) > 0 then out[#out + 1] = o end
    end
    table.sort(out, function(a, b) return (a.updated or 0) > (b.updated or 0) end)
    return out
end

-- Mats the player still lacks for their accepted orders where they buy the
-- mats: { [itemID] = missing }, summed over all orders.
function O.ShoppingList(acc)
    acc = acc or ns.db.account
    local need = {}
    for _, o in pairs(ns.db.orders) do
        if o.seller == acc and o.status == "accepted" and o.mode == "buy" then
            local def = ns.Data.Def(o.key)
            for _, r in ipairs(def and def.reagents or {}) do
                need[r[1]] = (need[r[1]] or 0) + r[2] * (o.qty or 1)
            end
        end
    end
    local missing = {}
    for id, count in pairs(need) do
        local have = ns.Num(ns.Call(_G.GetItemCount, id, true)) or 0
        if have < count then missing[id] = count - have end
    end
    return missing
end

-- Orders worth sending: open ones, and closed ones of the last days.
function O.Live()
    local out, cutoff = {}, ns.Now() - 14 * 86400
    for id, o in pairs(ns.db.orders) do
        if O.IsOpen(o) or (o.updated or 0) > cutoff then out[id] = o end
    end
    return out
end

function O.Prune()
    local cutoff = ns.Now() - KEEP_DAYS * 86400
    for id, o in pairs(ns.db.orders) do
        if not O.IsOpen(o) and (o.updated or 0) < cutoff then ns.db.orders[id] = nil end
    end
end

-- ---------------------------------------------------------------------------
-- Text form for the group
-- ---------------------------------------------------------------------------
local FIELDS = { "id", "buyer", "buyerChar", "seller", "crafter", "key", "qty", "mode", "mats", "tip",
    "note", "status", "matsIn", "created", "updated", "by", "rating", "review" }
local NUMBERS = { qty = true, mats = true, tip = true, created = true, updated = true, rating = true }

function O.Encode(o)
    local parts = {}
    for i, f in ipairs(FIELDS) do
        local v = o[f]
        if f == "matsIn" then v = v and "1" or "0" end
        parts[i] = ns.Esc(v == nil and "" or tostring(v))
    end
    return table.concat(parts, "~")
end

function O.Decode(text)
    local o, i = {}, 0
    for part in (tostring(text or "") .. "~"):gmatch("(.-)~") do
        i = i + 1
        local f = FIELDS[i]
        if not f then break end
        local v = ns.Unesc(part)
        if NUMBERS[f] then v = tonumber(v) or 0
        elseif f == "matsIn" then v = v == "1" end
        o[f] = v
    end
    if i < #FIELDS then return nil end
    return o
end
