-- Border Watch: guild addon-message sync (chunking, throttled queue, reassembly)
local _, BW = ...
local Comm = BW:NewModule("Comm")

local PREFIX = "BWATCH"
local CHUNK = 220          -- payload bytes per message (addon messages max out at 255)
local queue = {}
local counter = 0
local recv = {}
local buffers = {}
local ticker

-- Numbers for Options > Troubleshooting > Sync status
Comm.stats = { sent = 0, received = 0, from = {}, lastResult = nil, blocked = nil, failed = 0 }

function Comm:Register(msgType, fn)
    recv[msgType] = fn
end

-- Split on byte count without cutting a UTF-8 character in half.
function Comm.Chunk(data, size)
    local parts, pos, len = {}, 1, #data
    if len == 0 then return { "" } end
    while pos <= len do
        local e = math.min(pos + size - 1, len)
        while e < len and e > pos do
            local b = data:byte(e + 1)
            if b >= 0x80 and b < 0xC0 then e = e - 1 else break end
        end
        parts[#parts + 1] = data:sub(pos, e)
        pos = e + 1
    end
    return parts
end

-- Midnight-era rules block addon messages in some situations (combat,
-- instances). We just hold the queue until we're out in the world again.
local function CanSend()
    if not IsInGuild() then return false, "not in a guild" end
    if InCombatLockdown() then return false, "in combat" end
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return false, "chat messaging lockdown"
    end
    if IsInInstance() then return false, "inside an instance" end
    return true
end
Comm.CanSend = CanSend

local function ResultName(res)
    local E = Enum and Enum.SendAddonMessageResult
    if E then for k, v in pairs(E) do if v == res then return k end end end
    return tostring(res)
end
Comm.ResultName = ResultName

local function Throttled(res)
    local E = Enum and Enum.SendAddonMessageResult
    if type(res) ~= "number" or not E then return false end
    return res == E.AddonMessageThrottle or res == E.ChannelThrottle
end

-- Sends one queued message (or waits if sending isn't allowed right now).
local function Step()
    if #queue == 0 then
        if ticker then ticker:Cancel() end
        ticker = nil
        return
    end
    local ok, why = CanSend()
    Comm.stats.blocked = not ok and why or nil
    if not ok then return end
    local item = queue[1]
    local res = C_ChatInfo.SendAddonMessage(PREFIX, item.msg, item.channel)
    Comm.stats.lastResult = res
    if not Throttled(res) then
        table.remove(queue, 1)
        if res == nil or res == true or res == 0 then
            Comm.stats.sent = Comm.stats.sent + 1
        else
            Comm.stats.failed = Comm.stats.failed + 1
        end
    end
end
Comm._Step = Step -- for the test harness

function Comm:Pump()
    if ticker then return end
    ticker = C_Timer.NewTicker(0.4, Step)
end

-- channel is "GUILD" (default) or "OFFICER". Officer-channel messages only
-- ever reach members whose rank can hear officer chat.
-- urgent = small control messages (ping, data requests) that go ahead of
-- whatever is queued, so they aren't stuck behind a big sync.
local MAX_QUEUE = 1500
function Comm:Send(msgType, data, channel, urgent)
    if not IsInGuild() then return end
    channel = channel or "GUILD"
    counter = (counter + 1) % 1296
    local id = BW.ToB36(counter)
    local parts = Comm.Chunk(data or "", CHUNK)
    for i, part in ipairs(parts) do
        local item = { msg = id .. ":" .. i .. ":" .. #parts .. ":" .. msgType .. ":" .. part, channel = channel, id = id }
        if urgent then table.insert(queue, i, item) else queue[#queue + 1] = item end
    end
    -- Something has gone very wrong; don't flood. Drop whole messages from
    -- the front, never half of one (a half message can't be put together
    -- again on the other side).
    while #queue > MAX_QUEUE do
        local drop = queue[1].id
        while queue[1] and queue[1].id == drop do table.remove(queue, 1) end
    end
    self:Pump()
end

function Comm:QueueLength()
    return #queue
end

function Comm:Dispatch(msgType, sender, data, channel)
    local fn = recv[msgType]
    if fn then fn(sender, data, channel or "GUILD") end
end

function Comm:OnInit()
    local res = C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    Comm.stats.registered = res
    C_Timer.NewTicker(30, function() -- drop half-received messages
        local now = GetTime()
        for k, buf in pairs(buffers) do
            if now - buf.t > 60 then buffers[k] = nil end
        end
    end)
end

BW:On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    if prefix ~= PREFIX or (channel ~= "GUILD" and channel ~= "OFFICER") then return end
    if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
    sender = BW:NormalizeName(sender)
    if not sender or sender == BW:Me() then return end
    Comm.stats.received = Comm.stats.received + 1
    Comm.stats.from[sender] = time()
    local id, i, n, msgType, part = text:match("^(%w+):(%d+):(%d+):(%w+):(.*)$")
    if not id then return end
    i, n = tonumber(i), tonumber(n)
    if n == 1 then return Comm:Dispatch(msgType, sender, part, channel) end
    local key = channel .. sender .. "#" .. id
    local buf = buffers[key]
    if not buf or buf.n ~= n or buf.type ~= msgType then
        buf = { n = n, got = 0, parts = {}, t = GetTime(), type = msgType }
        buffers[key] = buf
    end
    if not buf.parts[i] then
        buf.parts[i] = part
        buf.got = buf.got + 1
    end
    if buf.got == n then
        buffers[key] = nil
        Comm:Dispatch(msgType, sender, table.concat(buf.parts), channel)
    end
end)

Comm:Register("H", function(sender, data) BW:OnHello(sender, data) end)
Comm:Register("V", function(sender, data) BW:OnVersionReply(sender, data) end)

-- Ping guild (Options): everyone with the addon answers with their version.
-- Answers go to the whole guild, so only show them if *you* just pinged.
-- Both messages skip the queue so a big sync doesn't hold them up.
local PING_WINDOW = 60
Comm:Register("PI", function(sender, version)
    BW:NoteVersion(sender, version)
    Comm:Send("PO", BW.version, nil, true)
end)
Comm:Register("PO", function(sender, version)
    BW:NoteVersion(sender, version)
    if Comm.pingedAt and GetTime() - Comm.pingedAt < PING_WINDOW and not Comm.pingAnswers[sender] then
        Comm.pingAnswers[sender] = tostring(version)
        BW:Print("  " .. BW:Short(sender) .. " answered (v" .. tostring(version) .. ")")
    end
end)

function Comm:Ping()
    if not IsInGuild() then BW:Print("You're not in a guild.") return end
    local ok, why = CanSend()
    if not ok then BW:Print("Can't ping right now (" .. tostring(why) .. "). It will go out as soon as it can.") end
    self.pingedAt = GetTime()
    self.pingAnswers = {}
    local at = self.pingedAt
    BW:Print("Pinging the guild... You: v" .. BW.version .. ". Answers show here for the next minute.")
    self:Send("PI", BW.version, nil, true)
    C_Timer.After(PING_WINDOW, function()
        if Comm.pingedAt ~= at then return end -- a newer ping took over
        local n = 0
        for _ in pairs(Comm.pingAnswers) do n = n + 1 end
        if n == 0 then
            BW:Print("Ping: nobody answered. Nobody else may be online with Border Watch, or messages are blocked (Options > Sync status).")
        else
            BW:Print(string.format("Ping: %d guildmate%s answered.", n, n == 1 and "" or "s"))
        end
    end)
end
