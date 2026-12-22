local _, ns = ...

-- Keeps everyone in the group up to date. Messages (fields split by "^"):
--   H^1^acc^char^version^digest      hello: who I am, my characters ("Name-Realm~stamp,…")
--   R^1^acc^names                    please send these characters of account acc
--   C^1^acc^char^stamp^class^profs   a character: "prof~rank~max~key.key.…;…"
--   N^1^acc^keys                     account acc, please send these recipe definitions
--   F^1^defs                         "key~item~spell~made~icon~prof~id*n.id*n;…"
--   D^1^acc^digest                   my orders: "id~updated,…"
--   Q^1^acc^ids                      account acc, please send these orders
--   O^1^orders                       orders, ";" between them
--   S^1^acc^lists^haves              my collection lists "id~fingerprint,…" and
--                                    whose item counts I know "acc~time,…"
--   K^1^list                         one collection list (Lists.Encode)
--   W^1^acc^time^counts              how many listed items account acc owns
--   Y^1^acc^time^cooldowns           long profession cooldowns of account acc's
--                                    characters (Cooldowns.Encode)
-- Everyone stores what they hear, so the group shares one copy, and a twink's
-- recipes stay known after that player logs over to their main.
local Sync = {}
ns.Sync = Sync

local PROTO = 1
local HELLO_EVERY = 5

local peers = {}          -- [account] = { char, version, at }
local lastHello = -1000
local sentDefs, askedDefs = {}, {}

local function now() return ns.Num(ns.Call(_G.GetTime)) or 0 end
local function send(...) return ns.Comm.Send(table.concat({ ... }, "^")) end

local function split(s, sep)
    local out = {}
    if s == nil or s == "" then return out end
    for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
    return out
end
Sync._split = split

-- accounts whose player is in the group right now (and our own)
function Sync.OnlineAccounts()
    local out = { [ns.db.account] = true }
    for acc in pairs(peers) do out[acc] = true end
    return out
end

function Sync.Peers() return peers end

function Sync.IsOnline(acc) return acc == ns.db.account or peers[acc] ~= nil end

-- ---------------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------------
function Sync.Hello(force)
    if not ns.Comm.Channel() then return end
    local t = now()
    if not force and t - lastHello < HELLO_EVERY then return end
    lastHello = t
    local digest = {}
    for _, full in ipairs(ns.Data.CharsOf(ns.db.account)) do
        digest[#digest + 1] = full .. "~" .. tostring(ns.db.chars[full].stamp or 0)
    end
    send("H", PROTO, ns.db.account, (ns.Me()), ns.Esc(ns.version), table.concat(digest, ","))
    Sync.SendDigest()
    Sync.SendListDigest()
    Sync.SendCooldowns()
end

function Sync.EncodeChar(full)
    local c = ns.db.chars[full]
    if not c then return nil end
    local profs = {}
    for prof, p in pairs(c.profs or {}) do
        local keys = {}
        for key in pairs(p.recipes or {}) do keys[#keys + 1] = key end
        table.sort(keys)
        profs[#profs + 1] = table.concat({ prof, tostring(p.rank or 0), tostring(p.max or 0), table.concat(keys, ".") }, "~")
    end
    table.sort(profs)
    return table.concat({ "C", PROTO, c.account, full, tostring(c.stamp or 0), tostring(c.class or ""), table.concat(profs, ";") }, "^")
end

function Sync.SendChar(full)
    local msg = Sync.EncodeChar(full)
    if msg then ns.Comm.Send(msg) end
end

function Sync.EncodeDef(key)
    local d = ns.db.recipes[key]
    if not d then return nil end
    local reagents = {}
    for _, r in ipairs(d.reagents or {}) do reagents[#reagents + 1] = r[1] .. "*" .. r[2] end
    -- icons only for enchants: items have theirs in every client
    local icon = (not d.item and tonumber(d.icon)) and tostring(d.icon) or ""
    return table.concat({ key, tostring(d.item or ""), tostring(d.spell or ""), tostring(d.made or 1), icon,
        tostring(d.prof or ""), table.concat(reagents, ".") }, "~")
end

function Sync.DecodeDef(text)
    local f = split(text, "~")
    local key = f[1]
    if not key or not key:match("^[ie]%d+$") then return nil end
    local reagents = {}
    for _, r in ipairs(split(f[7] or "", ".")) do
        local id, n = r:match("^(%d+)%*(%d+)$")
        if id then reagents[#reagents + 1] = { tonumber(id), tonumber(n) } end
    end
    return key, {
        item = tonumber(f[2]), spell = tonumber(f[3]), made = tonumber(f[4]) or 1,
        icon = tonumber(f[5]), prof = f[6] ~= "" and f[6] or nil, reagents = reagents,
    }
end

function Sync.SendDefs(keys)
    local t, defs = now(), {}
    for _, key in ipairs(keys) do
        if not sentDefs[key] or t - sentDefs[key] > 30 then
            local d = Sync.EncodeDef(key)
            if d then defs[#defs + 1] = d; sentDefs[key] = t end
        end
    end
    if #defs > 0 then send("F", PROTO, table.concat(defs, ";")) end
end

function Sync.SendDigest()
    local digest = {}
    for id, o in pairs(ns.Orders.Live()) do digest[#digest + 1] = id .. "~" .. tostring(o.updated or 0) end
    table.sort(digest)
    send("D", PROTO, ns.db.account, table.concat(digest, ","))
end

function Sync.SendOrders(list)
    if #list == 0 then return end
    local enc = {}
    for _, o in ipairs(list) do enc[#enc + 1] = ns.Orders.Encode(o) end
    send("O", PROTO, table.concat(enc, ";"))
end

function Sync.SendOrder(o) if o then Sync.SendOrders({ o }) end end

-- collection lists: tombstones too, so removals reach everyone
function Sync.SendListDigest()
    local lists, haves = {}, {}
    for id, l in pairs(ns.db.lists or {}) do lists[#lists + 1] = ns.Esc(id) .. "~" .. ns.Lists.Digest(l) end
    for acc, h in pairs(ns.db.haves or {}) do haves[#haves + 1] = ns.Esc(acc) .. "~" .. tostring(h.u or 0) end
    table.sort(lists); table.sort(haves)
    send("S", PROTO, ns.db.account, table.concat(lists, ","), table.concat(haves, ","))
end

function Sync.SendList(l)
    if l then send("K", PROTO, ns.Lists.Encode(l)) end
end

function Sync.SendHave(acc)
    local h = ns.db.haves and ns.db.haves[acc or ns.db.account]
    if h then send("W", PROTO, acc or ns.db.account, tostring(h.u or 0), ns.Lists.EncodeCounts(h.n)) end
end

-- ---------------------------------------------------------------------------
-- Receiving
-- ---------------------------------------------------------------------------
local changedCb
function Sync.SendCooldowns()
    local u, text = ns.Cooldowns.Encode()
    if u then send("Y", PROTO, ns.db.account, tostring(u), text) end
end

function Sync.OnChange(fn) changedCb = fn end
local function changed(what, data) if changedCb then changedCb(what, data) end end

local H = {}

function H.H(sender, f)
    local acc, char, version, digest = f[3], f[4], ns.Unesc(f[5]), f[6]
    if not acc or acc == "" or acc == ns.db.account then return end
    local known = peers[acc] and peers[acc].char == char
    peers[acc] = { char = char or sender, version = version, at = now() }
    ns.Data.SeeAccount(acc, char or sender)
    local want = {}
    for _, entry in ipairs(split(digest, ",")) do
        local full, stamp = entry:match("^(.-)~(%d+)$")
        stamp = tonumber(stamp)
        local mine = full and ns.db.chars[full]
        if full and stamp and (not mine or (mine.stamp or 0) < stamp) then want[#want + 1] = full end
    end
    if #want > 0 then send("R", PROTO, acc, table.concat(want, ",")) end
    -- someone new: say hello back so they learn about us too
    if not known then Sync.Hello(true) end
    changed("peers")
end

function H.R(_, f)
    if f[3] ~= ns.db.account then return end
    for _, full in ipairs(split(f[4], ",")) do
        local c = ns.db.chars[full]
        if c and c.account == ns.db.account then Sync.SendChar(full) end
    end
end

function H.C(sender, f)
    local acc, full, stamp, class, profsText = f[3], f[4], tonumber(f[5]), f[6], f[7]
    if not (acc and full and stamp) then return end
    local profs = {}
    for _, ptext in ipairs(split(profsText or "", ";")) do
        local pf = split(ptext, "~")
        local prof = pf[1]
        if prof and prof ~= "" then
            local recipes = {}
            for _, key in ipairs(split(pf[4] or "", ".")) do
                if key:match("^[ie]%d+$") then recipes[key] = true end
            end
            profs[prof] = { rank = tonumber(pf[2]), max = tonumber(pf[3]), recipes = recipes }
        end
    end
    if ns.Data.StoreChar(full, { account = acc, class = class ~= "" and class or nil, stamp = stamp, profs = profs }) then
        local missing, t = {}, now()
        for _, key in ipairs(ns.Data.MissingDefs(full)) do
            if not askedDefs[key] or t - askedDefs[key] > 60 then
                missing[#missing + 1] = key
                askedDefs[key] = t
            end
        end
        if #missing > 0 then send("N", PROTO, acc, table.concat(missing, ",")) end
        changed("chars")
    end
end

function H.N(_, f)
    if f[3] ~= ns.db.account then return end
    Sync.SendDefs(split(f[4], ","))
end

function H.F(_, f)
    local any = false
    for _, text in ipairs(split(f[3] or "", ";")) do
        local key, def = Sync.DecodeDef(text)
        if key and ns.Data.StoreDef(key, def) then any = true end
    end
    if any then changed("recipes") end
end

function H.D(_, f)
    local acc = f[3]
    if not acc or acc == ns.db.account then return end
    local theirs, want = {}, {}
    for _, entry in ipairs(split(f[4] or "", ",")) do
        local id, upd = entry:match("^(.-)~(%d+)$")
        upd = tonumber(upd)
        if id and upd then
            theirs[id] = upd
            local mine = ns.db.orders[id]
            if not mine or (mine.updated or 0) < upd then want[#want + 1] = id end
        end
    end
    if #want > 0 then send("Q", PROTO, acc, table.concat(want, ",")) end
    -- what they lack or have older
    local give = {}
    for id, o in pairs(ns.Orders.Live()) do
        if not theirs[id] or theirs[id] < (o.updated or 0) then give[#give + 1] = o end
    end
    table.sort(give, function(a, b) return a.id < b.id end)
    Sync.SendOrders(give)
end

function H.Q(_, f)
    if f[3] ~= ns.db.account then return end
    local list = {}
    for _, id in ipairs(split(f[4] or "", ",")) do
        if ns.db.orders[id] then list[#list + 1] = ns.db.orders[id] end
    end
    Sync.SendOrders(list)
end

function H.O(_, f)
    for _, text in ipairs(split(f[3] or "", ";")) do
        local o = ns.Orders.Decode(text)
        local old = o and ns.Orders.Merge(o)
        if old ~= nil then changed("order", { order = o, old = old or nil }) end
    end
end

-- Their digest: send every list they lack or have in another version (both
-- sides do this, so edits on different lines meet), and newer item counts.
function H.S(_, f)
    local acc = f[3]
    if not acc or acc == ns.db.account then return end
    local theirs = {}
    for _, entry in ipairs(split(f[4] or "", ",")) do
        local id, v = entry:match("^(.-)~([%d%-]+)$")
        if id then theirs[ns.Unesc(id)] = v end
    end
    local ids = {}
    for id, l in pairs(ns.db.lists or {}) do
        if theirs[id] ~= ns.Lists.Digest(l) then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do Sync.SendList(ns.db.lists[id]) end
    local known = {}
    for _, entry in ipairs(split(f[5] or "", ",")) do
        local a, u = entry:match("^(.-)~(%d+)$")
        if a then known[ns.Unesc(a)] = tonumber(u) end
    end
    for a, h in pairs(ns.db.haves or {}) do
        if not known[a] or known[a] < (h.u or 0) then Sync.SendHave(a) end
    end
end

function H.K(_, f)
    local l = ns.Lists.Decode(f[3])
    if l and ns.Lists.Merge(l) then changed("list", l.id) end
end

function H.W(_, f)
    local acc, u = f[3], tonumber(f[4])
    if acc and u and ns.Lists.MergeHave(acc, u, ns.Lists.DecodeCounts(f[5])) then changed("have", acc) end
end

function H.Y(_, f)
    if ns.Cooldowns.Merge(f[3], tonumber(f[4]), f[5]) then changed("cooldowns", f[3]) end
end

function Sync.Handle(sender, msg)
    local f = split(msg, "^")
    if tonumber(f[2]) ~= PROTO then return end
    local fn = H[f[1]]
    if fn then fn(sender, f) end
end

-- After a roster change: forget who left, greet who came.
function Sync.Roster()
    if not ns.Comm.Channel() then
        if next(peers) then peers = {}; changed("peers") end
        return
    end
    local inGroup, count = {}, 0
    local raid = ns.IsTrue(ns.Call(_G.IsInRaid))
    local n = ns.Num(ns.Call(raid and _G.GetNumGroupMembers or _G.GetNumSubgroupMembers)) or 0
    for i = 1, n do
        local name, realm = ns.Call(_G.UnitName, (raid and "raid" or "party") .. i)
        name, realm = ns.Str(name), ns.Str(realm)
        if name then
            inGroup[name] = true
            if realm and realm ~= "" then inGroup[name .. "-" .. realm] = true end
            count = count + 1
        end
    end
    local gone = false
    for acc, p in pairs(peers) do
        if not (inGroup[p.char] or inGroup[ns.Bare(p.char)]) then peers[acc] = nil; gone = true end
    end
    if gone then changed("peers") end
    if Sync.lastCount ~= count then
        Sync.lastCount = count
        Sync.Hello(false)
    end
end

function Sync.Init()
    ns.Comm.OnMessage(Sync.Handle)
end

-- tests
function Sync._Reset() peers, lastHello, sentDefs, askedDefs = {}, -1000, {}, {}; Sync.lastCount = nil end
