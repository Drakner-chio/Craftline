local _, ns = ...

-- Addon messages in the group (party or raid) only. Long messages are cut
-- into parts and put back together on the other side; everything goes
-- through a queue that stays under the game's limit for addon messages
-- (a short burst, then about one message a second).
local Comm = {}
ns.Comm = Comm

Comm.PREFIX = "Craftline"
local MAX = 250            -- the game allows 255 bytes per message
local BURST, EVERY = 8, 1.0

local queue = {}
local tokens, lastRefill = BURST, nil
local seq = 0
local parts = {}           -- [sender .. seq] = { n, got, [i] = text, at }
local handler

function Comm.OnMessage(fn) handler = fn end

function Comm.Channel()
    if ns.IsTrue(ns.Call(_G.IsInRaid)) then return "RAID" end
    if ns.IsTrue(ns.Call(_G.IsInGroup)) then return "PARTY" end
    return nil
end

function Comm.Init()
    local chat = _G.C_ChatInfo
    if chat and chat.RegisterAddonMessagePrefix then
        ns.Call(chat.RegisterAddonMessagePrefix, Comm.PREFIX)
    elseif _G.RegisterAddonMessagePrefix then
        ns.Call(_G.RegisterAddonMessagePrefix, Comm.PREFIX)
    end
end

-- Cuts a message into wire pieces: "!" text for one piece, else
-- "#<seq>,<i>,<n>:" text.
function Comm.Split(msg)
    if #msg + 1 <= MAX then return { "!" .. msg } end
    seq = seq % 9999 + 1
    local head = "#" .. seq .. ",%d,%d:"
    local size = MAX - #string.format(head, 999, 999)
    local n = math.ceil(#msg / size)
    local out = {}
    for i = 1, n do
        out[i] = string.format(head, i, n) .. msg:sub((i - 1) * size + 1, i * size)
    end
    return out
end

-- Queues a message for the group. Nothing happens outside a group.
function Comm.Send(msg)
    if not Comm.Channel() then return false end
    for _, piece in ipairs(Comm.Split(msg)) do queue[#queue + 1] = { text = piece, tries = 0 } end
    return true
end

local function rawSend(text, channel)
    local chat = _G.C_ChatInfo
    local fn = chat and chat.SendAddonMessage or _G.SendAddonMessage
    if not fn then return false end
    local ok, result = pcall(fn, Comm.PREFIX, text, channel)
    if not ok then return false end
    -- newer clients return a result code (0 = sent), older ones nothing or true
    if result == nil or result == true or result == 0 then return true end
    return false
end

-- Sends what the limit allows. Called a few times a second.
function Comm.Pump(now)
    now = now or ns.Num(ns.Call(_G.GetTime)) or 0
    lastRefill = lastRefill or now
    if now > lastRefill then
        tokens = math.min(BURST, tokens + (now - lastRefill) / EVERY)
        lastRefill = now
    end
    local channel = Comm.Channel()
    if not channel then
        queue = {}
        return
    end
    while #queue > 0 and tokens >= 1 do
        local item = queue[1]
        tokens = tokens - 1
        if rawSend(item.text, channel) then
            table.remove(queue, 1)
        else
            item.tries = item.tries + 1
            if item.tries >= 3 then table.remove(queue, 1) end
            break
        end
    end
end

function Comm.Pending() return #queue end

-- An incoming wire piece; the handler gets whole messages.
function Comm.Receive(prefix, text, channel, sender)
    if prefix ~= Comm.PREFIX or type(text) ~= "string" then return end
    if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return end
    sender = ns.Str(sender)
    if not sender then return end
    local me, myName = ns.Me()
    if sender == me or sender == myName then return end
    local kind = text:sub(1, 1)
    if kind == "!" then
        if handler then handler(sender, text:sub(2)) end
        return
    end
    if kind ~= "#" then return end
    local s, i, n, body = text:match("^#(%d+),(%d+),(%d+):(.*)$")
    i, n = tonumber(i), tonumber(n)
    if not (s and i and n and i >= 1 and i <= n and n <= 400) then return end
    local id = sender .. "#" .. s
    local p = parts[id]
    if not p or p.n ~= n then
        p = { n = n, got = 0 }
        parts[id] = p
    end
    if not p[i] then
        p[i] = body
        p.got = p.got + 1
    end
    p.at = ns.Num(ns.Call(_G.GetTime)) or 0
    if p.got == n then
        parts[id] = nil
        local whole = table.concat(p, "", 1, n)
        if handler then handler(sender, whole) end
    end
end

-- drops half-received messages older than a minute
function Comm.Clean(now)
    now = now or ns.Num(ns.Call(_G.GetTime)) or 0
    for id, p in pairs(parts) do
        if now - (p.at or 0) > 60 then parts[id] = nil end
    end
end

-- tests
function Comm._Reset()
    queue, parts, tokens, lastRefill, seq = {}, {}, BURST, nil, 0
end
function Comm._Queue() return queue end
