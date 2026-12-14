-- Border Watch: rule strikes and the guild blacklist (officers only).
-- Guild Rules: "Rulebreakers get 3 strikes, breaking any rule for a 3rd time
-- results in guild kick + blacklist." Officers log strikes against members;
-- at the limit Border Watch offers to remove the member and blacklist them.
-- Officers are warned when a blacklisted player joins the guild or is
-- invited, or is found on the roster.
--
-- Like the Player note, all of this only travels over the guild's OFFICER addon
-- channel, so it never reaches a non-officer's computer.
--   g.strikes[id]    = { id, member, rule, reason, by, t, u, deleted }
--   g.blacklist[key] = { key, name, reason, by, t, u, removed }
--   SK: id~member~rule~by~created~updated~deleted~reason
--   BL: key~name~by~created~updated~removed~reason
local _, BW = ...
local D = BW:NewModule("Discipline")

D.MAX_REASON = 200

function D:Limit()
    return (BW.RankConfig and BW.RankConfig.strikeLimit) or 3
end

local function Clean(text, max)
    text = tostring(text or ""):gsub("[|~\r\n]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    return text:sub(1, max or D.MAX_REASON)
end

-- Blacklist entries are keyed by a loose spelling, so "Moist Fleeb",
-- "moistfleeb" and "Moist-Fleeb" are the same person.
function D.Key(name)
    return (tostring(name or ""):lower():gsub("[%s%-']", ""))
end

local function Store(kind)
    local g = BW:GuildDB()
    if not g or not BW:IsOfficer() then return nil end
    g[kind] = g[kind] or {}
    return g[kind]
end

---------------------------------------------------------------------------
-- Strikes
---------------------------------------------------------------------------
function D:StrikesFor(member)
    local list = {}
    for _, s in pairs(Store("strikes") or {}) do
        if not s.deleted and s.member == member then list[#list + 1] = s end
    end
    table.sort(list, function(a, b) return a.t < b.t end)
    return list
end

function D:Count(member)
    return #self:StrikesFor(member)
end

-- Every member with at least one strike, most strikes first.
function D:Members()
    local by = {}
    for _, s in pairs(Store("strikes") or {}) do
        if not s.deleted then
            local e = by[s.member] or { member = s.member, count = 0, latest = s }
            e.count = e.count + 1
            if s.t > e.latest.t then e.latest = s end
            by[s.member] = e
        end
    end
    local out = {}
    for _, e in pairs(by) do out[#out + 1] = e end
    table.sort(out, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.latest.t > b.latest.t
    end)
    return out
end

function D.EncodeStrike(s)
    return table.concat({ s.id, s.member, s.rule or "", s.by or "", BW.ToB36(s.t), BW.ToB36(s.u),
        s.deleted and "1" or "0" }, "~") .. "~" .. (s.reason or "")
end

function D.DecodeStrike(data)
    local id, member, rule, by, t, u, del, reason =
        data:match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~(.*)$")
    if not id or id == "" or member == "" then return nil end
    return { id = id, member = member, rule = rule ~= "" and rule or nil, by = by ~= "" and by or nil,
        t = BW.FromB36(t) or 0, u = BW.FromB36(u) or 0, deleted = del == "1" or nil, reason = reason }
end

local function NewID()
    return BW.ToB36(time()) .. BW.ToB36(math.random(0, 46655))
end

-- Returns the member's strike count after adding, or nil.
function D:AddStrike(member, rule, reason)
    if not BW:IsOfficer() then return nil end
    member = BW:NormalizeName(member) or member
    reason = Clean(reason)
    if not member or member == "" then return nil end
    local store = Store("strikes")
    if not store then return nil end
    local now = time()
    local s = { id = NewID(), member = member, rule = Clean(rule, 80) ~= "" and Clean(rule, 80) or nil,
        reason = reason, by = BW:Me(), t = now, u = now }
    store[s.id] = s
    BW.Comm:Send("SK", D.EncodeStrike(s), "OFFICER")
    BW:Fire("STRIKES_CHANGED")
    local n = self:Count(member)
    if n >= self:Limit() then BW:Fire("STRIKE_LIMIT", member, n) end
    return n
end

function D:RemoveStrike(id)
    local store = Store("strikes")
    local s = store and store[id]
    if not s or s.deleted then return end
    s.deleted, s.u = true, time()
    BW.Comm:Send("SK", D.EncodeStrike(s), "OFFICER")
    BW:Fire("STRIKES_CHANGED")
end

BW.Comm:Register("SK", function(sender, data, channel)
    if channel ~= "OFFICER" or not BW:IsOfficer() then return end
    local s = D.DecodeStrike(data)
    if not s then return end
    BW:SawData("SK", s.id, s.u)
    s.member = BW:NormalizeName(s.member) or s.member
    s.by = s.by and BW:NormalizeName(s.by)
    if not BW:IsOfficer(sender) then return end
    local store = Store("strikes")
    if not store then return end
    local old = store[s.id]
    if old and s.u <= (old.u or 0) then return end
    store[s.id] = s
    BW:Fire("STRIKES_CHANGED")
end)

---------------------------------------------------------------------------
-- Blacklist
---------------------------------------------------------------------------
function D:IsBlacklisted(name)
    local e = (Store("blacklist") or {})[D.Key(name)]
    if e and not e.removed then return e end
    return nil
end

function D:BlacklistEntries()
    local out = {}
    for _, e in pairs(Store("blacklist") or {}) do
        if not e.removed then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.t > b.t end)
    return out
end

function D.EncodeBlack(e)
    return table.concat({ e.key, e.name, e.by or "", BW.ToB36(e.t), BW.ToB36(e.u), e.removed and "1" or "0" }, "~")
        .. "~" .. (e.reason or "")
end

function D.DecodeBlack(data)
    local key, name, by, t, u, rem, reason = data:match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~(.*)$")
    if not key or key == "" or name == "" then return nil end
    return { key = key, name = name, by = by ~= "" and by or nil, t = BW.FromB36(t) or 0, u = BW.FromB36(u) or 0,
        removed = rem == "1" or nil, reason = reason }
end

function D:AddBlacklist(name, reason)
    if not BW:IsOfficer() then return nil end
    name = Clean(BW:NormalizeName(name) or name, 60)
    if name == "" then return nil end
    local store = Store("blacklist")
    if not store then return nil end
    local key = D.Key(name)
    local old = store[key]
    local now = time()
    local e = { key = key, name = name, reason = Clean(reason), by = BW:Me(),
        t = (old and not old.removed) and old.t or now, u = now }
    store[key] = e
    BW.Comm:Send("BL", D.EncodeBlack(e), "OFFICER")
    BW:Fire("STRIKES_CHANGED")
    return e
end

function D:RemoveBlacklist(key)
    local store = Store("blacklist")
    local e = store and store[key]
    if not e or e.removed then return end
    e.removed, e.u, e.by = true, time(), BW:Me()
    BW.Comm:Send("BL", D.EncodeBlack(e), "OFFICER")
    BW:Fire("STRIKES_CHANGED")
end

BW.Comm:Register("BL", function(sender, data, channel)
    if channel ~= "OFFICER" or not BW:IsOfficer() then return end
    local e = D.DecodeBlack(data)
    if not e then return end
    BW:SawData("BL", e.key, e.u)
    e.by = e.by and BW:NormalizeName(e.by)
    if not BW:IsOfficer(sender) then return end
    local store = Store("blacklist")
    if not store then return end
    local old = store[e.key]
    if old and e.u <= (old.u or 0) then return end
    store[e.key] = e
    BW:Fire("STRIKES_CHANGED")
end)

-- When another officer logs in, fill them in (officer channel only).
function D:OnShare(requester)
    if not requester or not BW:IsOfficer() or not BW:IsOfficer(requester) then return end
    for id, s in pairs(Store("strikes") or {}) do
        BW:ScheduleRelay("SK", id, s.u, function() BW.Comm:Send("SK", D.EncodeStrike(s), "OFFICER") end)
    end
    for key, e in pairs(Store("blacklist") or {}) do
        BW:ScheduleRelay("BL", key, e.u, function() BW.Comm:Send("BL", D.EncodeBlack(e), "OFFICER") end)
    end
end

---------------------------------------------------------------------------
-- Rules, for the "which rule" choice: the numbered lines of the Guild Rules
-- page ("1. Treat others how you want to be treated.").
---------------------------------------------------------------------------
-- Ranks.lua strikeRules lists the rule numbers a strike can be given for
-- (some rules are guild policy, not something you can break).
function D:Strikeable(n)
    local list = BW.RankConfig and BW.RankConfig.strikeRules
    if not list then return true end
    for _, r in ipairs(list) do if r == n then return true end end
    return false
end

function D:Rules()
    local text = BW.Docs and BW.Docs:Get("rules") or ""
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        line = line:gsub("%[/?%w+[^%]]*%]", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local n, body = line:match("^%s*(%d+)[%.%)]%s*(.+)$")
        if n and D:Strikeable(tonumber(n)) then
            body = body:gsub("%s+$", "")
            if #body > 60 then body = body:sub(1, 57) .. "..." end
            out[#out + 1] = "Rule " .. n .. ": " .. body
        end
    end
    out[#out + 1] = "Other"
    return out
end

---------------------------------------------------------------------------
-- Removing a member: /gremove through the secure macro button, because the
-- game only allows it from a real click.
---------------------------------------------------------------------------
function D.RemoveMacro(name)
    return "/gremove " .. BW:Short(name)
end

---------------------------------------------------------------------------
-- Warnings for officers
---------------------------------------------------------------------------
local warned = {}
function D:Warn(name, why)
    local e = self:IsBlacklisted(name)
    if not e or not BW:IsOfficer() then return false end
    local k = e.key .. why
    if warned[k] and GetTime() - warned[k] < 60 then return true end
    warned[k] = GetTime()
    local text = string.format("|cffff4040Blacklist:|r %s %s.\n|cffaaaaaaReason: %s  (added by %s, %s)|r",
        BW:Short(e.name), why, e.reason ~= "" and e.reason or "none given", BW:Short(e.by or "?"), date("%m/%d/%Y", e.t))
    BW:Print(text:gsub("\n", " "))
    BW.Notify:Show("blacklist", text, { { "OK" } })
    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959) end
    return true
end

-- Someone joined the guild (Welcome.lua listens to the same message).
BW:Listen("MEMBER_JOINED", function(name) D:Warn(name, "just joined the guild") end)

-- Guild invites: warn the officer sending one to a blacklisted player.
local function OnInvite(name)
    if type(name) == "string" and name ~= "" then D:Warn(name, "was just invited to the guild") end
end
if type(rawget(_G, "GuildInvite")) == "function" then hooksecurefunc("GuildInvite", OnInvite) end
if C_GuildInfo and type(C_GuildInfo.Invite) == "function" then hooksecurefunc(C_GuildInfo, "Invite", OnInvite) end

-- Blacklisted names still in the guild (e.g. blacklisted while away).
BW:Listen("ROSTER_CHANGED", function()
    if not BW:IsOfficer() then return end
    BW:Debounce("blacklistscan", 10, function()
        for name in pairs(BW.roster) do
            if D:IsBlacklisted(name) then D:Warn(name, "is in the guild") end
        end
    end)
end)
