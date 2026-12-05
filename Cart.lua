local _, ns = ...

-- The shopping cart: items collected in the shop, ordered all at once at
-- checkout. Kept per WoW account in CraftlineDB.cart.
-- item = { key, qty, seller, crafter, mode, tip, note }
local Cart = {}
ns.Cart = Cart

local function list()
    ns.db.cart = type(ns.db.cart) == "table" and ns.db.cart or {}
    return ns.db.cart
end

function Cart.Items() return list() end

-- the same recipe from the same crafter with the same mats choice adds up
function Cart.Add(item)
    if not (item and item.key and ns.Data.Def(item.key)) then return nil end
    local items = list()
    for _, it in ipairs(items) do
        if it.key == item.key and it.seller == item.seller and it.mode == item.mode then
            it.qty = math.min(200, it.qty + (item.qty or 1))
            it.tip = (it.tip or 0) + (item.tip or 0)
            if item.note and item.note ~= "" then it.note = item.note end
            return it
        end
    end
    local it = {
        key = item.key, qty = math.max(1, math.min(200, item.qty or 1)), seller = item.seller or "",
        crafter = item.crafter or "", mode = item.mode == "buy" and "buy" or "own",
        tip = item.tip or 0, note = item.note or "",
    }
    items[#items + 1] = it
    return it
end

function Cart.SetQty(i, qty)
    local it = list()[i]
    if it then it.qty = math.max(1, math.min(200, qty)) end
end

function Cart.Remove(i) table.remove(list(), i) end

-- number of things (quantities added up)
function Cart.Count()
    local n = 0
    for _, it in ipairs(list()) do n = n + (it.qty or 1) end
    return n
end

-- what one cart line costs the buyer now: total, complete prices?
function Cart.Price(it)
    local cost, complete = ns.Price.Mats(ns.Data.Def(it.key), it.qty)
    return (it.mode == "buy" and cost or 0) + (it.tip or 0), complete or it.mode ~= "buy"
end

function Cart.Total()
    local sum, complete = 0, true
    for _, it in ipairs(list()) do
        local p, c = Cart.Price(it)
        sum = sum + p
        complete = complete and c
    end
    return sum, complete
end

-- Turns every line into an order and empties the cart. Returns the orders.
function Cart.Checkout()
    local out = {}
    for _, it in ipairs(list()) do
        local o = ns.Orders.New(it)
        if o then out[#out + 1] = o end
    end
    ns.db.cart = {}
    if #out > 0 then ns.Sync.SendOrders(out) end
    return out
end
