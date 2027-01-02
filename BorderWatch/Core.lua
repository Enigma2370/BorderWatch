-- Border Watch: core (namespace, saved data, events, helpers, slash commands)
local ADDON, BW = ...
_G.BorderWatch = BW

-- Kept in the code (not just the .toc) because WoW only re-reads .toc files
-- on a full game restart, so the .toc version can be stale after a /reload.
BW.version = "0.9.32"
BW.modules = {}
BW.roster = {}

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}
local call = securecallfunction or function(fn, ...) return fn(...) end

-- Register a handler for a game event. Unknown events (API differences
-- between clients) are skipped quietly instead of throwing an error.
function BW:On(event, fn)
    if not handlers[event] then
        if not pcall(frame.RegisterEvent, frame, event) then return false end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do call(list[i], ...) end
end)

-- Tiny internal message bus so the UI can refresh when data changes.
local listeners = {}
function BW:Listen(msg, fn)
    listeners[msg] = listeners[msg] or {}
    table.insert(listeners[msg], fn)
end
function BW:Fire(msg, ...)
    for _, fn in ipairs(listeners[msg] or {}) do call(fn, ...) end
end

-- Run fn once, `delay` seconds after the first call; extra calls in between are ignored.
local pendingDebounce = {}
function BW:Debounce(key, delay, fn)
    if pendingDebounce[key] then return end
    pendingDebounce[key] = true
    C_Timer.After(delay, function()
        pendingDebounce[key] = nil
        fn()
    end)
end

function BW:NewModule(name)
    local m = { name = name }
    self[name] = m
    table.insert(self.modules, m)
    return m
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Midnight "secret values": in combat inside instances some game data
-- comes back hidden, and using it (e.g. as a table key) throws an error.
-- Reads of live game data wait until it's safe, and skip anything hidden.
---------------------------------------------------------------------------
function BW.IsSecret(v)
    return issecretvalue ~= nil and v ~= nil and issecretvalue(v) == true
end

function BW:Restricted()
    return InCombatLockdown() and (IsInInstance()) and true or false
end

-- Run fn now if it's safe, otherwise once combat ends.
local deferred = {}
function BW:WhenSafe(key, fn)
    if self:Restricted() then
        deferred[key] = fn
    else
        fn()
    end
end
BW:On("PLAYER_REGEN_ENABLED", function()
    local list = deferred
    deferred = {}
    for _, fn in pairs(list) do call(fn) end
end)

function BW:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff4fc3f7Border Watch|r: " .. tostring(msg))
end

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function BW.ToB36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local s = ""
    while n > 0 do
        local r = n % 36
        s = DIGITS:sub(r + 1, r + 1) .. s
        n = (n - r) / 36
    end
    return s
end

function BW.FromB36(s)
    return s and tonumber(s, 36)
end

-- Strip characters we use as separators in sync messages.
function BW.Clean(s, maxLen)
    s = tostring(s or ""):gsub("[~;,:|\r\n]", " ")
    if maxLen and #s > maxLen then s = s:sub(1, maxLen) end
    return s
end

function BW.Split(s, sep)
    local out = {}
    if s == nil or s == "" then return out end
    for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do
        out[#out + 1] = part
    end
    return out
end

function BW.Ago(t)
    if not t or t == 0 then return "never" end
    local d = time() - t
    if d < 60 then return "just now" end
    if d < 3600 then return string.format("%dm ago", d / 60) end
    if d < 86400 then return string.format("%dh ago", d / 3600) end
    return string.format("%dd ago", d / 86400)
end

-- Character names. Forever allows names with spaces or hyphens in them
-- (e.g. "Moist-Fleeb"), so we never split on "-" ourselves. Ambiguate()
-- lets the game strip the realm part, and anything that still doesn't match
-- is compared loosely (case, spaces and hyphens ignored) against the roster.
BW.rosterLoose = {}
BW.rosterGuid = {}

local function Key(name)
    local ok, short = pcall(Ambiguate, name, "none")
    if ok and type(short) == "string" and short ~= "" then name = short end
    -- Forever has no realm names, so some APIs hand back "Name-" with an
    -- empty realm (and older versions of this addon saved names that way).
    return (name:gsub("%-+$", ""))
end

local function Loose(name)
    return (name:lower():gsub("[%s%-]", ""))
end

function BW:NormalizeName(name)
    if type(name) ~= "string" or name == "" then return nil end
    local k = Key(name)
    if self.roster[k] then return k end
    local hit = self.rosterLoose[Loose(k)]
    if hit then return hit end
    -- maybe a realm suffix the game didn't recognise: drop "-Something" from the end
    local base = k
    while base:find("-", 1, true) do
        base = base:gsub("%-[^%-]*$", "")
        if self.roster[base] then return base end
        hit = self.rosterLoose[Loose(base)]
        if hit then return hit end
    end
    -- Forever first + last names: some APIs only give the first name ("Moist"
    -- for "Moist Fleeb"). Match it if exactly one roster name starts with it.
    local found
    local lk = Loose(k)
    if #lk >= 3 then
        for loose, full in pairs(self.rosterLoose) do
            if #loose > #lk and loose:sub(1, #lk) == lk then
                if found then return k end -- more than one match: don't guess
                found = full
            end
        end
    end
    return found or k
end

-- You, as the roster names you. Matched by character GUID, which doesn't
-- care how your name is spelled.
function BW:Me()
    local guid = UnitGUID and UnitGUID("player")
    if guid and self.rosterGuid[guid] then
        self.me = self.rosterGuid[guid]
    else
        local mine = UnitName("player")
        if mine then self.me = self:NormalizeName(mine) end
    end
    return self.me
end

-- Gold as "12g 34s 56c" with coin icons. Midnight moved the old global
-- helpers into C_CurrencyInfo, so try every spelling and fall back to our own.
function BW.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local fn = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or rawget(_G, "GetCoinTextureString")
        or rawget(_G, "GetMoneyString")
    if fn then
        local ok, text = pcall(fn, copper)
        if ok and text then return text end
    end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 or g > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    out[#out + 1] = c .. "|cffeda55fc|r"
    return table.concat(out, " ")
end

function BW:Short(name)
    if not name then return "?" end
    if name:sub(1, 1) == "#" then return name end
    return Ambiguate(name, "guild")
end

local ONLINE = "|TInterface\\COMMON\\Indicator-Green:12|t"
function BW:ColorName(name)
    local short = self:Short(name)
    local r = self.roster[name]
    if r and r.classFile and C_ClassColor then
        local c = C_ClassColor.GetClassColor(r.classFile)
        if c then short = c:WrapTextInColorCode(short) end
    end
    if r and r.online then short = short .. ONLINE end
    return short
end

function BW:IsOnline(name)
    local r = self.roster[name]
    return r and r.online
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local defaults = {
    guilds = {},        -- [guildKey] = { profs = {}, bank = {}, requests = {} }
    chars = {},         -- per-character settings, keyed "Name-Realm"
    theme = "blizzard",
    officerRank = 2,    -- fallback: rank index at or above which members count as officers (0 = GM)
    recruit = {
        messages = {
            "<{guild}> is recruiting! Casual world PvP, leveling buddies and dungeons. /w me for an invite!",
        },
        channel = "General",
        interval = 20,  -- minutes between reminders
        remind = true,
        idx = 1,
        lastPost = 0,
    },
}

local function Merge(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = type(v) == "table" and CopyTable(v) or v
        elseif type(v) == "table" and type(dst[k]) == "table" and k ~= "messages" then
            Merge(dst[k], v)
        end
    end
end

function BW:CharDB()
    local me = self:Me() or "?"
    self.db.chars[me] = self.db.chars[me] or {}
    return self.db.chars[me]
end

-- Data shared by the whole guild (profession lists, bank, requests).
-- Saved data is filed by guild name only. (Up to v0.7.4 it was
-- "guild@realm", but Forever's realm name is blank or not loaded yet at
-- login, so the same guild ended up under several keys and saved data
-- seemed to vanish between sessions. Those copies get merged back in.)
local function Newer(a, b)
    local ta = type(a) == "table" and (a.u or a.t) or 0
    local tb = type(b) == "table" and (b.u or b.t) or 0
    return tb > ta
end

local function MergeMap(dst, src) -- keep the newest entry per key
    for k, v in pairs(src or {}) do
        if dst[k] == nil or Newer(dst[k], v) then dst[k] = v end
    end
end

function BW.MergeGuild(dst, src)
    for who, e in pairs(src.profs or {}) do
        dst.profs[who] = dst.profs[who] and BW.MergeProfs(dst.profs[who], e) or e
    end
    for _, key in ipairs({ "requests", "members", "events", "recruit", "deletedEvents", "sched", "cds", "docs" }) do
        if src[key] then
            dst[key] = dst[key] or {}
            MergeMap(dst[key], src[key])
        end
    end
    for member, notes in pairs(src.onotes or {}) do
        dst.onotes = dst.onotes or {}
        dst.onotes[member] = dst.onotes[member] or {}
        MergeMap(dst.onotes[member], notes)
    end
    if src.vault then
        local v = dst.vault or { tabs = {}, gold = { t = 0, value = 0 } }
        dst.vault = v
        MergeMap(v.tabs, src.vault.tabs)
        if src.vault.gold and (src.vault.gold.t or 0) > (v.gold.t or 0) then v.gold = src.vault.gold end
        v.numTabs = math.max(v.numTabs or 0, src.vault.numTabs or 0)
        v.lastLocalScan = math.max(v.lastLocalScan or 0, src.vault.lastLocalScan or 0)
    end
end

function BW:GuildDB()
    if not self.db or not IsInGuild() then return nil end
    local gname = GetGuildInfo("player")
    if not gname or gname == "" then return nil end
    local g = self.db.guilds[gname]
    if not g then
        g = {}
        self.db.guilds[gname] = g
    end
    if not self.guildMigrated then
        self.guildMigrated = true
        g.profs, g.requests, g.members, g.events = g.profs or {}, g.requests or {}, g.members or {}, g.events or {}
        for key, old in pairs(self.db.guilds) do
            if key ~= gname and key:sub(1, #gname + 1) == gname .. "@" then
                self.MergeGuild(g, old)
                self.db.guilds[key] = nil
            end
        end
    end
    g.profs = g.profs or {}
    g.bank = nil -- (bank alt snapshots from older versions; the feature is gone)
    g.requests = g.requests or {}
    g.members = g.members or {}   -- promotion progress, keyed "Name-Realm"
    g.events = g.events or {}     -- guild event attendance
    return g
end

---------------------------------------------------------------------------
-- Guild roster (class colours, online status, officer checks)
---------------------------------------------------------------------------
-- Two profession entries for the same person: keep the newest skill levels,
-- but never lose a recipe list just because the other copy has none.
function BW.MergeProfs(a, b)
    local newer, older = a, b
    if (b.t or 0) > (a.t or 0) then newer, older = b, a end
    for name, p in pairs(older.list or {}) do
        local n = newer.list[name]
        if not n then
            newer.list[name] = p
        elseif #(n.recipes or {}) == 0 and #(p.recipes or {}) > 0 then
            n.recipes, n.link = p.recipes, n.link or p.link
        end
    end
    return newer
end

function BW:UpdateRoster()
    if self:Restricted() then
        return self:WhenSafe("roster", function() BW:UpdateRoster() end)
    end
    wipe(self.roster)
    wipe(self.rosterLoose)
    wipe(self.rosterGuid)
    for i = 1, (GetNumGuildMembers() or 0) do
        local name, rankName, rankIndex, level, classLocal, zone, note, officerNote, online, status, classFile,
            _, _, isMobile, _, _, guid = GetGuildRosterInfo(i)
        if type(name) == "string" and not BW.IsSecret(name) and name ~= "" then
            name = Key(name)
            self.rosterLoose[Loose(name)] = name
            if type(guid) == "string" then self.rosterGuid[guid] = name end
            -- when an offline member was last seen (the Roster page shows it)
            local lastOnline
            if not online and GetGuildRosterLastOnline then
                local y, m, d, h = GetGuildRosterLastOnline(i)
                if y then
                    lastOnline = time() - (((y * 365 + m * 30 + d) * 24 + h) * 3600)
                end
            end
            self.roster[name] = {
                rankName = rankName, rankIndex = rankIndex, level = level, zone = zone,
                online = online, classFile = classFile,
                -- extra fields for the Roster page
                classLocal = classLocal, index = i, guid = type(guid) == "string" and guid or nil,
                note = (type(note) == "string" and not BW.IsSecret(note)) and note or "",
                officerNote = (type(officerNote) == "string" and not BW.IsSecret(officerNote)) and officerNote or "",
                status = status, mobile = isMobile and true or nil, lastOnline = lastOnline,
            }
        end
    end
    self:Me()
    self:CleanupNames()
    self:Fire("ROSTER_CHANGED")
end

-- Older versions (and other clients) saved the same person under different
-- spellings: "Moist", "Moist-", "Moist-Fleeb", "Moist Fleeb". Merge them all
-- into one entry under the roster's spelling. Returns how many were merged.
function BW:CleanupNames()
    local g = self:GuildDB()
    local merged = 0
    if not g then return 0 end
    for _, key in ipairs({ "profs", "members", "cds" }) do
        local t = g[key]
        if t then
            local moves = {}
            for old in pairs(t) do
                local new = old:sub(1, 1) ~= "#" and self:NormalizeName(old)
                if new and new ~= old then moves[old] = new end
            end
            for old, new in pairs(moves) do
                local cur, data = t[new], t[old]
                if key == "profs" and cur then
                    t[new] = self.MergeProfs(cur, data)
                elseif not cur or (data.t or data.u or 0) > (cur.t or cur.u or 0) then
                    t[new] = data
                end
                t[old] = nil
                merged = merged + 1
            end
        end
    end
    -- event attendance and requests store names too
    for _, e in pairs(g.events or {}) do
        local att = {}
        for n in pairs(e.attendees or {}) do att[self:NormalizeName(n) or n] = true end
        e.attendees = att
    end
    for _, r in pairs(g.requests or {}) do
        r.by = self:NormalizeName(r.by) or r.by
        r.handler = r.handler and (self:NormalizeName(r.handler) or r.handler)
    end
    for old, data in pairs(self.db.chars) do
        local new = self:NormalizeName(old)
        if new and new ~= old and not self.db.chars[new] then
            self.db.chars[new] = data
            self.db.chars[old] = nil
        end
    end
    return merged
end

-- Officers: anyone whose rank name is in RankConfig.officerRanks, or (as a
-- fallback for renamed ranks) whose rank index is at or above db.officerRank.
function BW:IsOfficer(name)
    local rankName, rankIndex
    if name == nil or name == self:Me() then
        -- for yourself, ask the game directly instead of relying on the roster
        local _
        _, rankName, rankIndex = GetGuildInfo("player")
    else
        local r = self.roster[self:NormalizeName(name) or ""]
        if not r then return false end
        rankName, rankIndex = r.rankName, r.rankIndex
    end
    if type(rankName) == "string" then
        for _, rank in ipairs(self.RankConfig and self.RankConfig.officerRanks or {}) do
            if rankName:lower() == rank:lower() then return true end
        end
    end
    return rankIndex ~= nil and rankIndex <= (self.db.officerRank or 2)
end

BW:On("GUILD_ROSTER_UPDATE", function()
    BW:Debounce("roster", 1, function() BW:UpdateRoster() end)
end)

---------------------------------------------------------------------------
-- Relays: when someone logs in we re-share what we know about members who
-- are offline. Each client waits a random moment and skips anything it sees
-- someone else send first, so one person ends up answering, not everyone.
---------------------------------------------------------------------------
local relays, lastRelay = {}, {}
-- force = an explicit request for this data: skip the 2 minute "already
-- relayed it recently" rule (the asker may have missed that round).
function BW:ScheduleRelay(kind, owner, t, fn, force)
    local key = kind .. owner
    if relays[key] then return end
    if not force and lastRelay[key] and GetTime() - lastRelay[key] < 120 then return end
    relays[key] = t or 0
    C_Timer.After(2 + math.random() * 10, function()
        if relays[key] then
            relays[key] = nil
            lastRelay[key] = GetTime()
            fn()
        end
    end)
end

function BW:SawData(kind, owner, t)
    local key = kind .. owner
    if relays[key] and (t or 0) >= relays[key] then relays[key] = nil end
end

function BW:ShareAll(requester)
    for _, m in ipairs(self.modules) do
        if m.OnShare then call(m.OnShare, m, requester) end
    end
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
BW:On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    BorderWatchDB = BorderWatchDB or {}
    Merge(BorderWatchDB, defaults)
    BW.db = BorderWatchDB
    for _, m in ipairs(BW.modules) do
        if m.OnInit then call(m.OnInit, m) end
    end
end)

BW:On("PLAYER_LOGIN", function()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
    for _, m in ipairs(BW.modules) do
        if m.OnLogin then call(m.OnLogin, m) end
    end
    -- Full sync on login: once the roster has loaded (so names resolve),
    -- say hello and share everything; everyone online answers with theirs.
    -- A second round a minute later catches anyone whose client was slow.
    local function LoginSync()
        if BW.loginSynced or not IsInGuild() or not BW:GuildDB() then return end
        BW.loginSynced = true
        BW:FullSync()
        C_Timer.After(60, function() BW:FullSync() end)
    end
    BW:CheckRememberedVersion()
    BW:Listen("ROSTER_CHANGED", function() C_Timer.After(3, LoginSync) end)
    C_Timer.After(20, LoginSync) -- in case the roster is slow to arrive
end)

function BW:FullSync()
    if not IsInGuild() then return end
    self.Comm:Send("H", self.version)
    self:ShareAll()
end

---------------------------------------------------------------------------
-- Update check: compare versions with guild members' addons
--   Everyone says their version in the login hello (H). Anyone on a newer
--   version answers an older hello with V (target~version), so you also
--   hear about updates from people who were online before you. The newest
--   version seen is remembered (BW.db.newest), so the chat notice comes
--   back every login until you update. Options > Notifications turns it off.
---------------------------------------------------------------------------
local function VersionNumber(v)
    local a, b, c = tostring(v):match("^(%d+)%.(%d+)%.(%d+)$")
    if not a then return nil end
    return tonumber(a) * 1000000 + tonumber(b) * 1000 + tonumber(c)
end
BW.VersionNumber = VersionNumber

local announced, answered = false, {}
local REPLY_WINDOW = 600 -- answer the same player at most once in 10 minutes

function BW:UpdateNoticeOn() return self.db.updateNotice ~= false end

function BW:AnnounceUpdate(force)
    local n = self.db.newest
    if not n or not self:UpdateNoticeOn() or (announced and not force) then return end
    announced = true
    self:Print(string.format("|cff4fc3f7A newer version of Border Watch is out: |cffffd100v%s|r|cff4fc3f7 (you have v%s).|r " ..
        "%s has it. Get it from github.com/Enigma2370/BorderWatch/releases or from a guildmate.",
        n.v, self.version, n.by and self:Short(n.by) or "A guildmate"))
end

-- Remember a version someone else is running; tell the player if it's newer.
function BW:NoteVersion(sender, version)
    if version == "0.10.0" then version = "0.9.1" end -- 0.9.1 was briefly labelled 0.10.0
    local theirs, mine = VersionNumber(version), VersionNumber(self.version)
    if not theirs or not mine or theirs <= mine then return theirs end
    local n = self.db.newest
    if not n or theirs > (VersionNumber(n.v) or 0) then
        self.db.newest = { v = version, by = sender, t = time() }
        announced = false
    end
    self:AnnounceUpdate()
    return theirs
end

function BW:OnHello(sender, version)
    local theirs = self:NoteVersion(sender, version)
    local mine = VersionNumber(self.version)
    -- they're behind: tell them about this version (after a short random
    -- wait, so only one of the people online answers)
    if theirs and mine and theirs < mine and sender then
        local now = time()
        if not answered[sender] or now - answered[sender] > REPLY_WINDOW then
            C_Timer.After(2 + math.random() * 8, function()
                if answered[sender] and time() - answered[sender] <= REPLY_WINDOW then return end
                answered[sender] = time()
                self.Comm:Send("V", sender .. "~" .. self.version, nil, true)
            end)
        end
    end
    self:ShareAll(sender)
end

function BW:OnVersionReply(sender, data)
    local target, version = tostring(data):match("^(.-)~(.+)$")
    if not version then return end
    target = self:NormalizeName(target) or target
    -- someone already told them about this version (or a newer one)
    if (VersionNumber(version) or 0) >= (VersionNumber(self.version) or 0) then answered[target] = time() end
    self:NoteVersion(sender, version)
end

-- At login: forget a remembered version you've caught up with; otherwise
-- remind (after the chat window has settled).
function BW:CheckRememberedVersion()
    local n = self.db.newest
    if n and (VersionNumber(n.v) or 0) <= (VersionNumber(self.version) or 0) then self.db.newest = nil return end
    if n then C_Timer.After(12, function() self:AnnounceUpdate() end) end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_BORDERWATCH1 = "/bbw"
SLASH_BORDERWATCH2 = "/borderwatch"
SlashCmdList.BORDERWATCH = function(input)
    local cmd = (input or ""):match("^%s*(%S*)"):lower()
    if cmd == "" then
        BW.UI:Toggle()
    elseif cmd == "options" or cmd == "settings" or cmd == "config" then
        BW.UI:Build()
        if not BW.UI.frame:IsShown() then BW.UI.frame:Show() end
        BW.UI:ShowPage("settings")
    elseif cmd == "sr" or cmd == "reserves" then
        BW.Reserves:Slash((input:match("^%s*%S+%s*(.-)%s*$")))
    else
        BW:Print("Commands:")
        BW:Print("  /bbw - open or close Border Watch")
        BW:Print("  /bbw options - open the Options page (sync, scale, guild window, troubleshooting)")
        BW:Print("  /bbw sr - open the raid's soft reserves (/bbw sr help for the !sr commands)")
        BW:Print("  /bbw help - show this list")
        BW:Print("Everything else (sync, tour, bank alt, calendar check, status, resets) is in Options.")
    end
end

-- Wipes saved profession data and asks the guild for it again.
function BW:ResetProfessions()
    local g = self:GuildDB()
    if g then wipe(g.profs) end
    self:Fire("PROFS_CHANGED")
    self:Print("Cleared saved profession data. Re-syncing with the guild...")
    self.Professions:ScanSkills()
    self:FullSync()
end

-- The Sync now button works once every 2 minutes. Automatic syncing is
-- not limited by this.
local SYNC_COOLDOWN = 120
function BW:SyncCooldownLeft()
    if not self.lastManualSync then return 0 end
    local left = SYNC_COOLDOWN - (GetTime() - self.lastManualSync)
    return left > 0 and math.ceil(left) or 0
end

function BW:ManualSync()
    local left = self:SyncCooldownLeft()
    if left > 0 then
        self:Print(string.format("Sync was used recently. Try again in %d:%02d.", left / 60, left % 60))
        return false
    end
    self.lastManualSync = GetTime()
    self:FullSync()
    self:Print("Asked the guild for fresh data.")
    return true
end

function BW:PrintStatus()
    local C = self.Comm
    local st = C.stats
    local ok, why = C.CanSend()
    local g = self:GuildDB()
    local profs = 0
    for _ in pairs(g and g.profs or {}) do profs = profs + 1 end
    local roster = 0
    for _ in pairs(self.roster) do roster = roster + 1 end
    self:Print("Status for v" .. self.version)
    self:Print("  You: " .. tostring(self:Me()) .. "  |  guild: " .. tostring(GetGuildInfo("player")) ..
        "  |  officer: " .. tostring(self:IsOfficer()))
    self:Print("  Roster members seen: " .. roster .. "  |  members with profession data: " .. profs)
    self:Print("  Prefix registered: " .. tostring(C_ChatInfo.IsAddonMessagePrefixRegistered
        and C_ChatInfo.IsAddonMessagePrefixRegistered("BWATCH")))
    local chatRestricted = C_ChatInfo.AreOutgoingAddonChatMessagesRestricted and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()
    self:Print("  Addon chat posting (recruitment) restricted here: " .. tostring(chatRestricted == true))
    self:Print("  Can sync now: " .. (ok and "yes" or ("NO - " .. tostring(why))) ..
        "  |  waiting in queue: " .. C:QueueLength())
    self:Print("  Sent: " .. st.sent .. "  |  failed: " .. st.failed .. "  |  last result: " ..
        (st.lastResult ~= nil and C.ResultName(st.lastResult) or "none yet"))
    local from = {}
    for name, t in pairs(st.from) do from[#from + 1] = self:Short(name) .. " (" .. self.Ago(t) .. ")" end
    self:Print("  Received: " .. st.received .. (#from > 0 and (" from " .. table.concat(from, ", ")) or " - nothing from anyone yet"))
end

function BorderWatch_OnAddonCompartmentClick()
    BW.UI:Toggle()
end
