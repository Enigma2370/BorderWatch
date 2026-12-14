-- Border Watch: promotion tracking (rank requirements, event attendance, wanted rank)
local _, BW = ...
local Pr = BW:NewModule("Promotions")

---------------------------------------------------------------------------
-- Data
--   g.members[name] = { rank, since, guessed, checks = {key=true}, adj = {events=n, streak=n},
--                       note, u, editor, target, tu }
--     adj: officer corrections to the counters (days, events, streak)
--     u/editor: last officer edit (u = 0 means "only known locally")
--     target/tu: the rank the member is going for, and when it was set
--   g.events[id] = { id, t, name, attendees = {name=true}, u, editor }
---------------------------------------------------------------------------
local function Ladder(rank)
    return BW.RankConfig.ladder[rank or ""]
end

function Pr:Record(name)
    local g = BW:GuildDB()
    if not g then return nil end
    local rec = g.members[name]
    if not rec then
        local r = BW.roster[name]
        rec = { rank = r and r.rankName, since = time(), guessed = true, checks = {}, note = "", u = 0, tu = 0 }
        g.members[name] = rec
    end
    rec.checks = rec.checks or {}
    rec.adj = rec.adj or {}
    return rec
end

-- When someone's in-game rank changes, their progress starts over for the new rank.
function Pr:SyncRanks()
    local g = BW:GuildDB()
    if not g then return end
    local officer = BW:IsOfficer()
    for name, r in pairs(BW.roster) do
        local rec = self:Record(name)
        if r.rankName and rec.rank ~= r.rankName then
            local wasKnown = rec.rank ~= nil
            -- (time in the guild carries over; everything else is per rank)
            rec.rank, rec.since, rec.checks, rec.adj = r.rankName, time(), {}, { joined = rec.adj and rec.adj.joined }
            rec.guessed = not wasKnown or nil
            if rec.target == r.rankName then rec.target, rec.tu = nil, time() end
            if officer and wasKnown and rec.u > 0 then
                -- an officer saw the promotion happen: make that the shared truth
                rec.u, rec.editor = time(), BW:Me()
                self:Broadcast(name)
            else
                rec.u = 0
            end
        end
    end
    BW:Fire("PROMOS_CHANGED")
end

function Pr:SortedEvents()
    local g = BW:GuildDB()
    local list = {}
    if not g then return list end
    for _, e in pairs(g.events) do list[#list + 1] = e end
    table.sort(list, function(a, b) return a.t > b.t end)
    return list
end

-- Requirement checklist for one member.
function Pr:Progress(name)
    local rec = self:Record(name)
    if not rec then return nil end
    local roster = BW.roster[name]
    local rank = (roster and roster.rankName) or rec.rank
    local cfg = Ladder(rank)
    local out = { name = name, rank = rank, rec = rec, items = {}, done = 0, total = 0, cfg = cfg }
    if not cfg then return out end

    local since = rec.since or time()
    local attended, streak, broken = 0, 0, false
    for _, e in ipairs(self:SortedEvents()) do
        if e.t >= since then
            local here = e.attendees[name]
            if here then attended = attended + 1 end
            if not broken then
                if here then streak = streak + 1 else broken = true end
            end
        end
    end
    local days = math.max(0, math.floor((time() - since) / 86400) + (rec.adj.days or 0))
    -- days in the guild: from "Joined on", or from "Rank since" if we don't know it
    local joinedAt = rec.joined or since
    local member = math.max(0, math.floor((time() - joinedAt) / 86400) + (rec.adj.joined or 0))
    attended = math.max(0, attended + (rec.adj.events or 0))
    streak = math.max(0, streak + (rec.adj.streak or 0))

    for _, req in ipairs(cfg.reqs) do
        local item = { req = req, label = req.label }
        if req.type == "joined" then
            item.ok = member >= req.days
            item.progress = math.min(member, req.days) .. "/" .. req.days .. " days in guild"
                .. ((not rec.joined or rec.joinedGuess) and "*" or "")
        elseif req.type == "days" then
            item.ok = days >= req.days
            item.progress = math.min(days, req.days) .. "/" .. req.days .. " days" .. (rec.guessed and "*" or "")
        elseif req.type == "events" then
            item.ok = attended >= req.count
            item.progress = math.min(attended, req.count) .. "/" .. req.count .. " events"
        elseif req.type == "streak" then
            item.ok = streak >= req.count
            item.progress = math.min(streak, req.count) .. "/" .. req.count .. " in a row"
        else
            item.ok = rec.checks[req.key] == true
            item.manual = true
        end
        out.items[#out.items + 1] = item
        out.total = out.total + 1
        if item.ok then out.done = out.done + 1 end
    end
    out.ready = out.total > 0 and out.done == out.total
    out.days, out.events, out.streak, out.joined = days, attended, streak, member
    out.goal = rec.target or (#cfg.next == 1 and cfg.next[1]) or nil
    return out
end

-- Which classes the class-path table says fit a rank, as readable names.
local CLASS_NAMES = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}
function Pr:ClassesFor(rank)
    local out = {}
    for class, paths in pairs(BW.RankConfig.classPaths or {}) do
        for part in tostring(paths):gmatch("[^/]+") do
            if part:gsub("^%s+", ""):gsub("%s+$", "") == rank then out[#out + 1] = CLASS_NAMES[class] or class end
        end
    end
    table.sort(out)
    return out
end

-- The ranks that suit this member's class ("Scout / Mystic"); with options,
-- only those among the ranks they can be promoted to next.
function Pr:SuggestedPath(name, options)
    local r = BW.roster[name]
    local paths = r and r.classFile and BW.RankConfig.classPaths[r.classFile]
    if not paths or not options then return paths end
    local out = {}
    for part in tostring(paths):gmatch("[^/]+") do
        part = part:gsub("^%s+", ""):gsub("%s+$", "")
        for _, o in ipairs(options) do if o == part then out[#out + 1] = part end end
    end
    return #out > 0 and table.concat(out, " / ") or nil
end

---------------------------------------------------------------------------
-- Encoding
--   M:  name~rank~since~guessed~checks~note~u~editor~target~tu~adj
--   MT: name~target~tu                    (a member choosing their own goal)
--   E:  id~t~name~attendee,attendee~u~editor   (event name "-" = deleted)
---------------------------------------------------------------------------
function Pr.EncodeAdj(adj)
    local out = {}
    for k, v in pairs(adj or {}) do
        if v ~= 0 then out[#out + 1] = k .. ":" .. v end
    end
    table.sort(out)
    return table.concat(out, ",")
end

function Pr.EncodeRecord(name, rec)
    local checks = {}
    for k, v in pairs(rec.checks or {}) do if v then checks[#checks + 1] = BW.Clean(k) end end
    table.sort(checks)
    return table.concat({ name, BW.Clean(rec.rank or ""), BW.ToB36(rec.since or 0), rec.guessed and "1" or "0",
        table.concat(checks, ","), "", BW.ToB36(rec.u or 0), rec.editor or "", -- (old note field: never sent)
        BW.Clean(rec.target or ""), BW.ToB36(rec.tu or 0), Pr.EncodeAdj(rec.adj),
        rec.joined and BW.ToB36(rec.joined) or "", rec.joinedGuess and "1" or "0" }, "~")
end

function Pr.DecodeRecord(data)
    local f = BW.Split(data, "~")
    if not f[1] or f[1] == "" or not BW.FromB36(f[7]) then return nil end
    local checks = {}
    for k in (f[5] or ""):gmatch("[^,]+") do checks[k] = true end
    local adj = {}
    for k, v in (f[11] or ""):gmatch("(%a+):(%-?%d+)") do adj[k] = tonumber(v) end
    return f[1], {
        rank = f[2] ~= "" and f[2] or nil, since = BW.FromB36(f[3]) or time(), guessed = f[4] == "1" or nil,
        checks = checks, u = BW.FromB36(f[7]), editor = f[8] ~= "" and f[8] or nil,
        target = (f[9] or "") ~= "" and f[9] or nil, tu = BW.FromB36(f[10]) or 0, adj = adj,
        joined = (f[12] or "") ~= "" and BW.FromB36(f[12]) or nil, joinedGuess = f[13] == "1" or nil,
    }
end

function Pr.EncodeEvent(e)
    local names = {}
    for n in pairs(e.attendees) do names[#names + 1] = n end
    table.sort(names)
    return table.concat({ e.id, BW.ToB36(e.t), BW.Clean(e.name, 50), table.concat(names, ","),
        BW.ToB36(e.u or 0), e.editor or "" }, "~")
end

function Pr.DecodeEvent(data)
    local f = BW.Split(data, "~")
    local e = { id = f[1], t = BW.FromB36(f[2]), name = f[3], attendees = {}, u = BW.FromB36(f[5]), editor = f[6] }
    if not e.id or e.id == "" or not e.t or not e.u then return nil end
    for n in (f[4] or ""):gmatch("[^,]+") do e.attendees[n] = true end
    return e
end

function Pr:Broadcast(name)
    local g = BW:GuildDB()
    local rec = g and g.members[name]
    if rec then BW.Comm:Send("M", Pr.EncodeRecord(name, rec)) end
end

---------------------------------------------------------------------------
-- Officer actions
---------------------------------------------------------------------------
local function OfficerOnly()
    if BW:IsOfficer() then return true end
    BW:Print("Only officers can change promotion progress.")
    return false
end

local function Touch(rec)
    rec.u, rec.editor = time(), BW:Me()
end

function Pr:SetCheck(name, key, value)
    if not OfficerOnly() then return end
    local rec = self:Record(name)
    rec.checks[key] = value or nil
    Touch(rec)
    self:Broadcast(name)
    BW:Fire("PROMOS_CHANGED")
end

-- The +/- buttons next to counted requirements store a correction on top
-- of what the addon counted (days since "Rank since", logged events).
function Pr:Adjust(name, reqType, delta)
    if not OfficerOnly() then return end
    local rec = self:Record(name)
    local current = self:Progress(name)[reqType] or 0
    if current + delta < 0 then return end
    rec.adj[reqType] = (rec.adj[reqType] or 0) + delta
    Touch(rec)
    self:Broadcast(name)
    BW:Fire("PROMOS_CHANGED")
end

-- "Joined on". guess = true for "first seen" estimates.
function Pr:SetJoined(name, t, guess)
    if not OfficerOnly() then return end
    local rec = self:Record(name)
    rec.joined, rec.joinedGuess = t, guess or nil
    Touch(rec)
    self:Broadcast(name)
    BW:Fire("PROMOS_CHANGED")
end

function Pr:SetSince(name, t)
    if not OfficerOnly() then return end
    local rec = self:Record(name)
    rec.since, rec.guessed = t, nil
    Touch(rec)
    self:Broadcast(name)
    BW:Fire("PROMOS_CHANGED")
end


-- Officers can set anyone's goal; members can set their own.
function Pr:SetTarget(name, target)
    local me = BW:Me()
    if name ~= me and not OfficerOnly() then return end
    local rec = self:Record(name)
    rec.target, rec.tu = target, time()
    if BW:IsOfficer() then
        Touch(rec)
        self:Broadcast(name)
    else
        BW.Comm:Send("MT", table.concat({ name, BW.Clean(target or ""), BW.ToB36(rec.tu) }, "~"))
    end
    BW:Fire("PROMOS_CHANGED")
end

-- Attendance comes from your group/raid, or from online guildies in your
-- zone if you aren't grouped. Fix individual members afterwards in the panel.
function Pr:LogEvent(eventName)
    if not OfficerOnly() then return end
    local g = BW:GuildDB()
    if not g then return end
    local attendees, count = {}, 0
    local function add(name)
        name = BW:NormalizeName(name)
        if name and BW.roster[name] and not attendees[name] then
            attendees[name] = true
            count = count + 1
        end
    end
    if IsInGroup() then
        local n = GetNumGroupMembers()
        if IsInRaid() then
            for i = 1, n do add(GetUnitName("raid" .. i, true)) end
        else
            add(GetUnitName("player", true))
            for i = 1, n - 1 do add(GetUnitName("party" .. i, true)) end
        end
    else
        local zone = GetRealZoneText()
        for name, r in pairs(BW.roster) do
            if r.online and r.zone == zone then add(name) end
        end
    end
    add(BW:Me())
    local now = time()
    local e = {
        id = BW.ToB36(now) .. BW.ToB36(math.random(0, 1295)), t = now, name = BW.Clean(eventName, 50),
        attendees = attendees, u = now, editor = BW:Me(),
    }
    g.events[e.id] = e
    BW.Comm:Send("E", Pr.EncodeEvent(e))
    BW:Fire("PROMOS_CHANGED")
    BW:Print(string.format("Logged \"%s\" with %d attendees. Fix anyone missing under Officers > Events.", e.name, count))
end

-- Log an event with a known attendee list (e.g. the "Going" sign-ups).
function Pr:LogEventWith(eventName, attendees, when)
    if not OfficerOnly() then return end
    local g = BW:GuildDB()
    if not g then return end
    local list, count = {}, 0
    for name in pairs(attendees or {}) do
        name = BW:NormalizeName(name)
        if name and not list[name] then list[name] = true; count = count + 1 end
    end
    local now = time()
    local e = {
        id = BW.ToB36(now) .. BW.ToB36(math.random(0, 1295)), t = when or now, name = BW.Clean(eventName, 50),
        attendees = list, u = now, editor = BW:Me(),
    }
    g.events[e.id] = e
    BW.Comm:Send("E", Pr.EncodeEvent(e))
    BW:Fire("PROMOS_CHANGED")
    BW:Print(string.format("Logged \"%s\" with %d attendees from the sign-ups. Fix anyone missing under Officers > Events.", e.name, count))
end

function Pr:SetAttendance(eventId, name, here)
    if not OfficerOnly() then return end
    local g = BW:GuildDB()
    local e = g and g.events[eventId]
    if not e then return end
    e.attendees[name] = here or nil
    e.u, e.editor = time(), BW:Me()
    BW.Comm:Send("E", Pr.EncodeEvent(e))
    BW:Fire("PROMOS_CHANGED")
end

function Pr:DeleteEvent(eventId)
    if not OfficerOnly() then return end
    local g = BW:GuildDB()
    local e = g and g.events[eventId]
    if not e then return end
    g.events[eventId] = nil
    e.name, e.attendees, e.u, e.editor = "-", {}, time(), BW:Me()
    BW.Comm:Send("E", Pr.EncodeEvent(e))
    BW:Fire("PROMOS_CHANGED")
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
BW.Comm:Register("M", function(sender, data)
    local name, inc = Pr.DecodeRecord(data)
    name = BW:NormalizeName(name)
    if not name then return end
    inc.editor = inc.editor and BW:NormalizeName(inc.editor)
    BW:SawData("M", name, inc.u)
    if not inc.editor or not BW:IsOfficer(inc.editor) then return end
    local g = BW:GuildDB()
    if not g then return end
    local rec = g.members[name]
    if rec and inc.u <= (rec.u or 0) then
        -- still take a newer goal
        if inc.tu > (rec.tu or 0) then rec.target, rec.tu = inc.target, inc.tu; BW:Fire("PROMOS_CHANGED") end
        return
    end
    if rec and (rec.tu or 0) > inc.tu then inc.target, inc.tu = rec.target, rec.tu end
    if rec and rec.joined and not inc.joined then inc.joined, inc.joinedGuess = rec.joined, rec.joinedGuess end
    g.members[name] = inc
    Pr:SyncRanks() -- in case that record is from before a rank change we already saw
end)

BW.Comm:Register("MT", function(sender, data)
    local f = BW.Split(data, "~")
    local name, target, tu = BW:NormalizeName(f[1]), f[2], BW.FromB36(f[3])
    if not name or not tu or (sender ~= name and not BW:IsOfficer(sender)) then return end
    local rec = Pr:Record(name)
    if rec and tu > (rec.tu or 0) then
        rec.target, rec.tu = (target ~= "" and target or nil), tu
        BW:Fire("PROMOS_CHANGED")
    end
end)

BW.Comm:Register("E", function(sender, data)
    local e = Pr.DecodeEvent(data)
    if not e then return end
    local att = {}
    for n in pairs(e.attendees) do att[BW:NormalizeName(n) or n] = true end
    e.attendees = att
    BW:SawData("E", e.id, e.u)
    if not BW:IsOfficer(e.editor) then return end
    local g = BW:GuildDB()
    if not g then return end
    local old = g.events[e.id]
    if old and e.u <= (old.u or 0) then return end
    if e.name == "-" then
        g.events[e.id] = nil
        g.deletedEvents = g.deletedEvents or {}
        g.deletedEvents[e.id] = e.u
    elseif not (g.deletedEvents and g.deletedEvents[e.id]) then
        g.events[e.id] = e
    end
    BW:Fire("PROMOS_CHANGED")
end)

function Pr:OnShare(requester)
    if not requester then return end
    local g = BW:GuildDB()
    if not g then return end
    for name, rec in pairs(g.members) do
        if (rec.u or 0) > 0 then
            BW:ScheduleRelay("M", name, rec.u, function() BW.Comm:Send("M", Pr.EncodeRecord(name, rec)) end)
        end
    end
    for id, e in pairs(g.events) do
        BW:ScheduleRelay("E", id, e.u, function() BW.Comm:Send("E", Pr.EncodeEvent(e)) end)
    end
end

function Pr:OnLogin()
    C_Timer.NewTicker(300, function() Pr:CheckReady() end) -- day counts tick over on their own
    local g = BW:GuildDB()
    if not g then return end
    local cutoff = time() - 120 * 86400 -- forget events older than ~4 months
    for id, e in pairs(g.events) do
        if e.t < cutoff then g.events[id] = nil end
    end
end

BW:Listen("ROSTER_CHANGED", function() Pr:SyncRanks() end)

---------------------------------------------------------------------------
-- Join dates, tracked automatically where possible:
--  * "X has joined the guild." in chat gives the exact day.
--  * Otherwise, someone new on the roster gets "first seen" as an estimate.
-- Officers' clients share what they find; everyone else just keeps it locally.
-- Officers can always type the real date in.
---------------------------------------------------------------------------
local function NoteJoin(name, when, guess)
    local rec = Pr:Record(name)
    if not rec or (rec.joined and not rec.joinedGuess) then return end
    if rec.joined and guess then return end -- keep the earlier estimate
    if BW:IsOfficer() then
        Pr:SetJoined(name, when, guess)
    else
        rec.joined, rec.joinedGuess = when, guess or nil
        BW:Fire("PROMOS_CHANGED")
    end
end

local joinPattern
BW:On("CHAT_MSG_SYSTEM", function(msg)
    if type(msg) ~= "string" or BW.IsSecret(msg) then return end
    if not joinPattern then
        local fmt = rawget(_G, "ERR_GUILD_JOIN_S") or "%s has joined the guild."
        local escaped = fmt:gsub("([%(%)%.%-%+%*%?%[%]%^%$])", "%%%1")
        joinPattern = "^" .. escaped:gsub("%%s", "(.+)") .. "$"
    end
    local who = msg:match(joinPattern)
    if not who then return end
    -- the roster needs a moment to include them
    C_Timer.After(5, function()
        if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
        C_Timer.After(3, function() NoteJoin(BW:NormalizeName(who) or who, time(), false) end)
    end)
end)

BW:Listen("ROSTER_CHANGED", function()
    local g = BW:GuildDB()
    if not g or not next(BW.roster) then return end
    local first = g.knownMembers == nil
    g.knownMembers = g.knownMembers or {}
    for name in pairs(BW.roster) do
        if not g.knownMembers[name] then
            g.knownMembers[name] = true
            -- (on the very first run everyone is "new"; don't guess for them)
            if not first then NoteJoin(name, time(), true) end
        end
    end
end)

---------------------------------------------------------------------------
-- Ready for promotion: members get told to contact an officer, officers
-- get told who's ready. Each only once per rank/goal.
---------------------------------------------------------------------------
function Pr:WhisperOfficer()
    local me = BW:Me()
    for name, r in pairs(BW.roster) do
        if r.online and name ~= me and BW:IsOfficer(name) then
            local fn = rawget(_G, "ChatFrame_SendTell") or (ChatFrameUtil and ChatFrameUtil.SendTell)
            if fn then fn(BW:Short(name)) end
            return true
        end
    end
    BW:Print("No officers are online right now. Try again later, or reach out on Discord.")
    return false
end

local function OpenPromotions()
    BW.UI:Build()
    if not BW.UI.frame:IsShown() then BW.UI.frame:Show() end
    BW.UI:ShowPage("promos")
end

function Pr:CheckReady()
    local g = BW:GuildDB()
    if not g or not next(BW.roster) then return end
    BW.db.readyNotified = BW.db.readyNotified or {}
    local seen = BW.db.readyNotified
    local me = BW:Me()
    if BW:IsOfficer() then
        local fresh = {}
        for name in pairs(BW.roster) do
            if name ~= me then
                local p = self:Progress(name)
                local key = p and p.ready and (tostring(p.rank) .. ">" .. tostring(p.goal)) or nil
                if key and seen[name] ~= key then fresh[#fresh + 1] = { name = name, goal = p.goal } end
                seen[name] = key
            end
        end
        if #fresh > 0 then
            table.sort(fresh, function(a, b) return a.name < b.name end)
            local lines = {}
            for i, f in ipairs(fresh) do
                if i > 4 then lines[#lines + 1] = "and " .. (#fresh - 4) .. " more"; break end
                lines[#lines + 1] = BW:ColorName(f.name) .. (f.goal and (" > " .. f.goal) or "")
            end
            BW.Notify:Show("promo", "|cff40ff40Ready for promotion|r\n" .. table.concat(lines, "\n"),
                { { "Open Promotions", OpenPromotions }, { "Later" } })
        end
    else
        local p = self:Progress(me)
        local key = p and p.ready and (tostring(p.rank) .. ">" .. tostring(p.goal)) or nil
        if key and seen.self ~= key then
            BW.Notify:Show("promo", "|cff40ff40You're ready for promotion" .. (p.goal and (" to " .. p.goal) or "")
                .. "!|r\nEverything is ticked off. Contact an officer to get promoted.",
                { { "Whisper an officer", function() Pr:WhisperOfficer() end }, { "OK" } })
        end
        seen.self = key
    end
end

BW:Listen("PROMOS_CHANGED", function() BW:Debounce("readycheck", 3, function() Pr:CheckReady() end) end)
BW:Listen("ROSTER_CHANGED", function() BW:Debounce("readycheck", 3, function() Pr:CheckReady() end) end)
