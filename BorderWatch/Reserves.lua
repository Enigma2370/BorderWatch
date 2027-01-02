-- Border Watch: soft reserves for raids (data, whisper commands, rolls).
-- The window is in ReservesPage.lua, the loot lists in RaidLoot.lua.
--
-- This does NOT use addon sync. One player (the raid leader or an assistant)
-- opens reserves and their game keeps the list. Everyone else, with or
-- without Border Watch, uses ordinary whispers:
--   !sr [item]           reserve (a link or the item's name)
--   !sr check [item]     who else has it
--   !sr list             your reserves, who you're against, how many are left
--   !sr left             how many you have left
--   !sr remove [item]    give one back     (!sr clear = all of them)
--   !sr all              everyone's reserves
-- Raid leader and assistants only:
--   !sr set Name [item]  /  !sr unset Name [item]  /  !sr lock  /  !sr unlock
-- If someone whispers an assistant who isn't keeping the list, the
-- assistant's Border Watch passes it on as "!sr for Name ...".
--
-- During a boss fight the game hides chat from addons and blocks them from
-- sending it. Replies wait and go out after the fight; whispers that
-- arrived in the meantime can't be read, so the raid is asked to resend.
--
-- Loot order: reserves, then main spec (fewest +1s first), then off spec.
-- Winning on main spec is a +1. Winning a reserve isn't. +1s last one raid.
local _, BW = ...
local R = BW:NewModule("Reserves")
local RL = BW.RaidLoot

local TAG = "[SR] "
local MAX = 240        -- letters per chat message (the game's limit is 255)
local GAP = 0.5        -- seconds between messages, so the server doesn't throttle us
local HISTORY = 10     -- finished raids kept in the loot log

local function Changed() BW:Fire("RESERVES_CHANGED") end
local function Count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many or (one .. "s")) end

---------------------------------------------------------------------------
-- The group. Names here are as the raid list shows them, realm removed.
-- (BW:NormalizeName is for guild members; raids have outsiders in them.)
---------------------------------------------------------------------------
local function Clean(name)
    if type(name) ~= "string" or BW.IsSecret(name) or name == "" then return nil end
    local ok, short = pcall(Ambiguate, name, "none")
    if ok and type(short) == "string" and short ~= "" then name = short end
    return (name:gsub("%-+$", ""))
end
local function Loose(name) return (name:lower():gsub("[%s%-]", "")) end

local group = { list = {}, byLoose = {} }
function R:ScanGroup()
    local list, byLoose = {}, {}
    local function Add(unit, name, rank, classFile, online)
        name = Clean(name)
        if not name then return false end
        local m = { name = name, rank = rank or 0, class = classFile, online = online ~= false, me = UnitIsUnit(unit, "player") and true or false }
        list[#list + 1] = m
        byLoose[Loose(name)] = m
        return true
    end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, rank, _, _, _, classFile, _, online = GetRaidRosterInfo(i)
            -- names hidden right now: keep the list we had
            if name and not Add("raid" .. i, name, rank, classFile, online) then return end
        end
    else
        local units = { "player" }
        if IsInGroup() then for i = 1, GetNumGroupMembers() - 1 do units[#units + 1] = "party" .. i end end
        for _, u in ipairs(units) do
            local name = u == "player" and BW:Me() or UnitName(u)
            local _, classFile = UnitClass(u)
            if name and not Add(u, name, UnitIsGroupLeader(u) and 2 or 0, classFile, UnitIsConnected(u)) then return end
        end
    end
    group.list, group.byLoose = list, byLoose
end

function R:Group() return group.list end

-- The group member a name belongs to (nil if they aren't in the group).
function R:Member(name)
    name = Clean(name)
    if not name then return nil end
    local key = Loose(name)
    if group.byLoose[key] then return group.byLoose[key] end
    -- "Name-Realm" the game didn't shorten
    local base = name:match("^(.-)%-[^%-]+$")
    if base and group.byLoose[Loose(base)] then return group.byLoose[Loose(base)] end
    -- Forever has first and last names, and some places only use the first.
    -- The raid list may have the short form...
    local first = name:match("^(%S+)%s")
    if first and group.byLoose[Loose(first)] then return group.byLoose[Loose(first)] end
    -- ...or the name we were given is the short one: use it if just one person fits
    local found
    if #key >= 3 then
        for loose, m in pairs(group.byLoose) do
            if loose:sub(1, #key) == key then
                if found then return nil end
                found = m
            end
        end
    end
    return found
end

function R:Me()
    for _, m in ipairs(group.list) do if m.me then return m.name end end
    return Clean(BW:Me()) or "?"
end

-- Raid leader or assistant (or nobody to ask: you're alone, setting up).
function R:IsManager(name)
    if not IsInGroup() then return name == nil or name == self:Me() end
    local m = self:Member(name or self:Me())
    return m ~= nil and m.rank >= 1
end

function R:Color(name)
    local m = self:Member(name)
    local class = m and m.class or (self.classes and self.classes[name])
    if class and C_ClassColor then
        self.classes = self.classes or {}
        self.classes[name] = class
        local c = C_ClassColor.GetClassColor(class)
        if c then return c:WrapTextInColorCode(name) end
    end
    return name
end

---------------------------------------------------------------------------
-- Sending chat: one line at a time, held back during boss fights
---------------------------------------------------------------------------
local queue, ticker, last = {}, nil, nil
R.queue = queue

function R:Locked()
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return true end
    return self.inFight == true
end

local function SendNow(item)
    local fn = C_ChatInfo.SendChatMessage or SendChatMessage
    last = item
    if item.to then
        return pcall(fn, item.text, "WHISPER", nil, item.to)
    end
    if not IsInGroup() then return true end -- nobody to tell
    return pcall(fn, item.text, IsInRaid() and "RAID" or "PARTY")
end

local function Step()
    if #queue == 0 then
        if ticker then ticker:Cancel() end
        ticker = nil
        return
    end
    if R:Locked() or R.clickOnly then return end
    local item = table.remove(queue, 1)
    if not SendNow(item) then
        item.tries = (item.tries or 0) + 1
        if item.tries < 5 then table.insert(queue, 1, item) end
    end
    if #queue == 0 then Changed() end
end
R._Step = Step -- for the test suite

local function Push(item)
    if #item.text > 255 then item.text = item.text:sub(1, 252) .. "..." end
    queue[#queue + 1] = item
    if not ticker then ticker = C_Timer.NewTicker(GAP, Step) end
end
local address = {} -- the exact name someone whispered from, for answering them
function R:Whisper(to, text) Push({ text = text, to = address[to] or to }) end
function R:Raid(text) Push({ text = TAG .. text }) end

-- If the game ever refuses chat that doesn't come from a click, keep the
-- message and let the Reserves page show a "Send" button for it.
local function Blocked(addon, func)
    if addon ~= "BorderWatch" or not tostring(func):find("SendChatMessage", 1, true) or not last then return end
    table.insert(queue, 1, last)
    last = nil
    if not R:Locked() then R.clickOnly = true end
    if not ticker then ticker = C_Timer.NewTicker(GAP, Step) end
    Changed()
end
BW:On("ADDON_ACTION_BLOCKED", Blocked)
BW:On("ADDON_ACTION_FORBIDDEN", Blocked)
function R:SendByClick()
    local item = not self:Locked() and table.remove(queue, 1)
    if item then SendNow(item) end
    Changed()
end

-- Join pieces into as few messages as possible.
local function Pack(pieces, sep, head)
    local out, cur = {}, nil
    local room = MAX - (head or 0)
    for _, p in ipairs(pieces) do
        if cur and #cur + #sep + #p <= room then
            cur = cur .. sep .. p
        else
            if cur then out[#out + 1] = cur end
            cur = p:sub(1, room)
        end
    end
    if cur then out[#out + 1] = cur end
    return out
end

---------------------------------------------------------------------------
-- The list. Kept by whoever opened reserves, in saved data so a reload or
-- a disconnect doesn't lose it.
--   session = { owner, raid, need, locked, t,
--               picks = { [player] = { itemName, ... } }, via = { [player] = how },
--               plus = { [player] = n }, won = { [itemName] = { [player] = true } },
--               drops = { ... }, log = { ... } }
-- Everyone else with Border Watch has a copy (R.remote) filled from the
-- keeper's whispers: { host, raid, need, locked, picks, t }.
---------------------------------------------------------------------------
function R:DB()
    BW.db.reserves = BW.db.reserves or { history = {} }
    return BW.db.reserves
end

function R:Session()
    local s = BW.db and self:DB().session
    if s and s.owner == BW:Me() then return s end
end

-- What this player can see: their own list, or the keeper's.
function R:View() return self:Session() or self.remote end

function R.DefaultNeed(raid) return raid.size >= 20 and 2 or 1 end

function R:Open(key, need)
    local raid = RL:Raid(key)
    if not raid then return end
    if not self:IsManager() then BW:Print("Only the raid leader or an assistant can open reserves.") return end
    if self.remote then
        BW:Print(self.remote.host .. " is already keeping the reserves for this raid.")
        return
    end
    self:DB().session = { owner = BW:Me(), raid = key, need = need or R.DefaultNeed(raid), t = time(),
        picks = {}, via = {}, plus = {}, won = {}, drops = {}, log = {} }
    self:Announce()
    Changed()
end

function R:Announce()
    local s = self:Session()
    if not s then return end
    self:Raid(string.format("Soft reserves are open for %s: %d each. Loot goes to reserves, then MS (+1), then OS.", RL:Raid(s.raid).name, s.need))
    self:Raid("Whisper me to reserve: !sr and the item link or name. Also: !sr check [item], !sr list, !sr left, !sr remove [item], !sr all.")
end

-- End of the raid: the loot goes to the log, reserves and +1s are cleared.
function R:Finish()
    local s = self:Session()
    if not s then return end
    local h = self:DB().history
    if #s.log > 0 then table.insert(h, 1, { raid = s.raid, t = s.t, log = s.log }) end
    while #h > HISTORY do table.remove(h) end
    self:DB().session = nil
    self:Raid("Soft reserves are closed. Thanks for raiding!")
    Changed()
end

function R:SetLocked(on)
    local s = self:Session()
    if s then
        if (s.locked and true or false) == on then return end
        s.locked = on or nil
        if on then
            local filled, total = self:Progress()
            self:Raid(string.format("Reserves are locked with %d of %d in. You can still use !sr check, !sr list and !sr all.", filled, total))
        else
            self:Raid("Reserves are open again.")
        end
        Changed()
    elseif self.remote and self:IsManager() then
        self:Whisper(self.remote.host, on and "!sr lock" or "!sr unlock")
    end
end

-- People who left the raid keep their reserves, but don't count until they're back.
function R:Here(name) return not IsInGroup() or self:Member(name) ~= nil end

function R:Picks(name) -- a player's reserves
    local v = self:View()
    return v and v.picks[name] or {}
end

-- Who has reserved an item, alphabetical. Anyone who already won it with
-- their reserve has used it up.
function R:Reservers(itemName, except)
    local v, out = self:View(), {}
    if not v then return out end
    local won = v.won and v.won[itemName]
    for name, list in pairs(v.picks) do
        if name ~= except and not (won and won[name]) and self:Here(name) then
            for _, n in ipairs(list) do if n == itemName then out[#out + 1] = name end end
        end
    end
    table.sort(out)
    return out
end

-- reserves in, reserves expected, and who still has some left
function R:Progress()
    local v = self:View()
    if not v then return 0, 0, {} end
    local filled, missing = 0, {}
    for _, m in ipairs(group.list) do
        local n = math.min(#(v.picks[m.name] or {}), v.need)
        filled = filled + n
        if n < v.need then missing[#missing + 1] = m.name end
    end
    return filled, #group.list * v.need, missing
end

local function Against(names)
    return #names == 0 and "nobody else" or table.concat(names, ", ")
end

local function LeftText(s, name)
    return string.format("You have %d of %d left.", math.max(0, s.need - #(s.picks[name] or {})), s.need)
end

-- Reserve for a player. force = set by the raid leader or an assistant (works while locked).
function R:Add(name, item, via, force)
    local s = self:Session()
    if not s then return false, "Reserves aren't open." end
    if s.locked and not force then return false, "Reserves are locked." end
    local list = s.picks[name] or {}
    for _, n in ipairs(list) do
        if n == item.name then
            return false, string.format("You already have [%s] (against: %s). %s", item.name, Against(self:Reservers(item.name, name)), LeftText(s, name))
        end
    end
    if #list >= s.need then
        return false, string.format("You have no reserves left (%s). To swap, whisper !sr remove and the item first.", table.concat(list, ", "))
    end
    list[#list + 1] = item.name
    s.picks[name], s.via[name] = list, via
    self:Color(name) -- remember their class
    Changed()
    return true, string.format("Reserved [%s]. Against: %s. %s", item.name, Against(self:Reservers(item.name, name)), LeftText(s, name))
end

function R:Drop(name, item, force)
    local s = self:Session()
    if not s then return false, "Reserves aren't open." end
    if s.locked and not force then return false, "Reserves are locked." end
    for i, n in ipairs(s.picks[name] or {}) do
        if n == item.name then
            table.remove(s.picks[name], i)
            if #s.picks[name] == 0 then s.picks[name] = nil end
            Changed()
            return true, string.format("Removed [%s]. %s", item.name, LeftText(s, name))
        end
    end
    return false, string.format("You don't have [%s] reserved.", item.name)
end

---------------------------------------------------------------------------
-- Whisper commands. Returns the lines to answer with.
---------------------------------------------------------------------------
local function AllLines(s)
    local raid = RL:Raid(s.raid)
    local pieces = {}
    for _, boss in ipairs(raid.bosses) do
        for _, item in ipairs(boss.items) do
            local who = R:Reservers(item.name)
            if #who > 0 then pieces[#pieces + 1] = item.name .. " - " .. table.concat(who, ", ") end
        end
    end
    local lines = Pack(pieces, "; ", 70)
    if #lines == 0 then lines[1] = "nothing yet" end
    for i, l in ipairs(lines) do
        lines[i] = string.format("All reserves %d/%d (%s, %d each, %s): %s", i, #lines, raid.name, s.need, s.locked and "locked" or "open", l)
    end
    return lines
end

-- "Moist Fleeb Dreampiercer" -> member, "Dreampiercer"
function R:SplitName(text)
    local best, rest
    local low = text:lower()
    for _, m in ipairs(group.list) do
        for _, n in ipairs({ m.name, m.name:match("^%S+") }) do
            if low:sub(1, #n) == n:lower() and (#low == #n or low:sub(#n + 1, #n + 1):find("[%s|%[]")) and (not best or #n > #best.match) then
                best, rest = { m = m, match = n }, text:sub(#n + 1):gsub("^%s+", "")
            end
        end
    end
    return best and best.m, rest
end

local lastAll = {}
function R:Command(name, text, via)
    local s = self:Session()
    local raid = RL:Raid(s.raid)
    local word, rest = text:match("^(%a+)%s*(.*)$")
    word = word and word:lower()
    local alone = rest == ""

    -- raid leader and assistants
    if (word == "lock" or word == "unlock") and alone then
        if not self:IsManager(name) then return { "Only the raid leader or an assistant can do that." } end
        self:SetLocked(word == "lock")
        return { word == "lock" and "Reserves are locked." or "Reserves are open." }
    elseif word == "for" or word == "set" or word == "unset" then
        if not self:IsManager(name) then return { "Only the raid leader or an assistant can do that." } end
        local m, what = self:SplitName(rest)
        if not m then return { "I can't find that raider. Use !sr " .. word .. " Name [item]." } end
        if word == "for" then -- passed on by an assistant: answer the raider directly
            for _, l in ipairs(self:Command(m.name, what, "Whisper")) do self:Whisper(m.name, TAG .. l) end
            return {}
        end
        local found, unknown = RL:Parse(raid, what)
        if #found == 0 then return { "I can't find \"" .. tostring(unknown[1] or what) .. "\" in " .. raid.name .. "'s loot." } end
        local out = {}
        for _, item in ipairs(found) do
            local ok, msg
            if word == "set" then ok, msg = self:Add(m.name, item, "Leader", true) else ok, msg = self:Drop(m.name, item, true) end
            if ok then
                out[#out + 1] = string.format("%s [%s] for %s.", word == "set" and "Set" or "Unset", item.name, m.name)
                if m.name ~= self:Me() then self:Whisper(m.name, TAG .. msg) end
            else
                out[#out + 1] = m.name .. ": " .. msg
            end
        end
        return out
    end

    if (word == "help" and alone) or text == "?" then
        return { "!sr [item] to reserve (link or name), !sr check [item] to see who else has it, !sr remove [item] to give it back.",
            "!sr list shows your reserves and who you're against, !sr left how many you have left, !sr all everyone's." }
    elseif text == "" or ((word == "list" or word == "mine") and alone) then
        local mine = s.picks[name] or {}
        if #mine == 0 then
            return { string.format("You have no reserves yet. %s %s", LeftText(s, name), s.locked and "Reserves are locked." or "Whisper !sr and an item to reserve it, or !sr help.") }
        end
        local parts = {}
        for _, n in ipairs(mine) do
            parts[#parts + 1] = (s.won[n] and s.won[n][name]) and (n .. " (won)") or (n .. " (against: " .. Against(self:Reservers(n, name)) .. ")")
        end
        parts[#parts] = parts[#parts] .. ". " .. LeftText(s, name)
        local out = Pack(parts, "; ", 20)
        out[1] = "Your reserves: " .. out[1]
        return out
    elseif (word == "left" or word == "remaining") and alone then
        return { LeftText(s, name) .. (s.locked and " Reserves are locked." or "") }
    elseif word == "all" and alone then
        if lastAll[name] and GetTime() - lastAll[name] < 15 then return { "I just sent you the list. Try again in a few seconds." } end
        lastAll[name] = GetTime()
        return AllLines(s)
    elseif word == "clear" and alone then
        if s.locked then return { "Reserves are locked." } end
        local n = #(s.picks[name] or {})
        s.picks[name] = nil
        Changed()
        return { "Cleared " .. Plural(n, "reserve") .. ". " .. LeftText(s, name) }
    end

    -- everything else is about items
    local action = "add"
    if word == "check" or word == "who" then action, text = "check", rest
    elseif word == "remove" or word == "cancel" or word == "delete" then action, text = "remove", rest
    elseif word == "reserve" or word == "add" then text = rest end
    if text == "" then return { "Which item? Use !sr " .. word .. " and the item link or name." } end

    local found, unknown, choices = RL:Parse(raid, text)
    local out = {}
    for i, item in ipairs(found) do
        if i > 4 then break end
        if action == "check" then
            local who = self:Reservers(item.name, name)
            local mine = false
            for _, n in ipairs(s.picks[name] or {}) do if n == item.name then mine = true end end
            out[#out + 1] = string.format("[%s] (%s): %s%s.", item.name, item.bossName,
                #who == 0 and (mine and "only you reserved it" or "nobody has reserved it") or (Plural(#who, mine and "competitor" or "reserve") .. ": " .. table.concat(who, ", ")),
                mine and #who > 0 and ", and you" or "")
        elseif action == "remove" then
            out[#out + 1] = select(2, self:Drop(name, item))
        else
            out[#out + 1] = select(2, self:Add(name, item, via))
        end
    end
    if choices then
        local names = {}
        for i, item in ipairs(choices) do if i <= 5 then names[i] = item.name end end
        out[#out + 1] = "Which one? " .. table.concat(names, ", ") .. (#choices > 5 and ", and " .. (#choices - 5) .. " more" or "") .. "."
    end
    if unknown[1] then
        out[#out + 1] = string.format("I can't find \"%s\" in %s's loot. Link the item or type more of its name.", unknown[1]:sub(1, 60), raid.name)
    end
    return out
end

-- Links are long; names are enough when passing a whisper on.
local function Unlink(text)
    return (text:gsub("|c[^|]*|Hitem:[^|]*|h%[(.-)%]|h|r", "%1"):gsub("|Hitem:[^|]*|h%[(.-)%]|h", "%1"))
end

-- "!sr ..." -> "..."
function R.IsCommand(text)
    local rest = text:match("^%s*!%s*[sS][rR](.*)$")
    if not rest or rest:match("^%w") then return nil end
    return (rest:gsub("^%s+", ""):gsub("%s+$", ""))
end

local missed = false
function R:OnWhisper(text, sender)
    if BW.IsSecret(text) or BW.IsSecret(sender) then
        -- a boss fight: it can't be read. Ask for it again afterwards.
        if self:Session() or (self.remote and self:IsManager()) then missed = true end
        return
    end
    local cmd = R.IsCommand(text)
    if not cmd then
        if self.remote and text:sub(1, #TAG) == TAG then self:OnKeeperReply(text:sub(#TAG + 1), sender) end
        return
    end
    local m = self:Member(sender)
    if not m or not IsInGroup() or m.me then return end -- raid members only
    address[m.name] = sender
    if self:Session() then
        for _, line in ipairs(self:Command(m.name, cmd, "Whisper")) do self:Whisper(m.name, TAG .. line) end
    elseif self:IsManager() then
        if self.remote and Loose(self.remote.host) ~= Loose(m.name) then
            self:Whisper(self.remote.host, "!sr for " .. m.name .. " " .. Unlink(cmd))
        elseif not self.remote then
            self:Whisper(m.name, TAG .. "Reserves aren't open right now.")
        end
    end
end
BW:On("CHAT_MSG_WHISPER", function(text, sender) R:OnWhisper(text, sender) end)

-- After a fight
function R:AfterFight()
    if self:Locked() then return end
    if missed then
        missed = false
        self:Raid("I couldn't read whispers during that fight. If you whispered me !sr, please send it again.")
    end
end
BW:On("ENCOUNTER_START", function() R.inFight = true end)
BW:On("ENCOUNTER_END", function()
    R.inFight = false
    C_Timer.After(2, function() R:AfterFight() end)
end)
BW:On("ADDON_RESTRICTION_STATE_CHANGED", function() C_Timer.After(1, function() R:AfterFight() end) end)
-- (a wipe or a reload can end a fight without the event above)
BW:On("PLAYER_REGEN_ENABLED", function()
    if R.inFight and not (IsEncounterInProgress and IsEncounterInProgress()) then R.inFight = false end
    C_Timer.After(3, function() R:AfterFight() end)
end)

---------------------------------------------------------------------------
-- Border Watch users who aren't keeping the list: follow the keeper's
-- chat, and turn clicks in the window into the same whispers.
---------------------------------------------------------------------------
local function OnGroupChat(text, sender)
    if BW.IsSecret(text) or BW.IsSecret(sender) or type(text) ~= "string" or text:sub(1, #TAG) ~= TAG then return end
    local m = R:Member(sender)
    if not m or m.me or m.rank < 1 then return end
    local raidName, need = text:match("Soft reserves are open for (.-): (%d+) each")
    local key = raidName and RL:ByName(raidName)
    local r = R.remote
    if key then
        if R:Session() then return end
        if not r or r.host ~= m.name or r.raid ~= key then r = { picks = {} } end
        r.host, r.raid, r.need, r.locked = m.name, key, tonumber(need), nil
        R.remote = r
    elseif r and r.host == m.name then
        if text:find("Reserves are locked", 1, true) then r.locked = true
        elseif text:find("Reserves are open again", 1, true) then r.locked = nil
        elseif text:find("Soft reserves are closed", 1, true) then R.remote = nil end
    end
    Changed()
end
for _, e in ipairs({ "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do BW:On(e, OnGroupChat) end

local function CopyAdd(r, name, item)
    local list = r.picks[name] or {}
    for _, n in ipairs(list) do if n == item then return end end
    list[#list + 1] = item
    r.picks[name] = list
end
local function CopyDrop(r, name, item)
    for i, n in ipairs(r.picks[name] or {}) do
        if n == item then table.remove(r.picks[name], i) return end
    end
end

local incoming
function R:OnKeeperReply(text, sender)
    local r, m = self.remote, self:Member(sender)
    if not r or not m or m.name ~= r.host then return end
    text = Unlink(text)
    local i, n, raidName, need, state, body = text:match("^All reserves (%d+)/(%d+) %((.-), (%d+) each, (%a+)%): (.*)$")
    if i then
        i, n = tonumber(i), tonumber(n)
        if i == 1 then incoming = {} end
        if not incoming then return end
        for part in (body .. ";"):gmatch("%s*(.-);") do
            local item, who = part:match("^(.-) %- (.+)$")
            if item then
                for name in (who .. ","):gmatch("%s*(.-),") do
                    local p = self:Member(name)
                    CopyAdd({ picks = incoming }, p and p.name or name, item)
                end
            end
        end
        if i == n then
            r.picks, r.t, incoming = incoming, time(), nil
            r.raid, r.need, r.locked = RL:ByName(raidName) or r.raid, tonumber(need), state == "locked" or nil
        end
    else
        local item = text:match("^Reserved %[(.-)%]")
        if item then CopyAdd(r, self:Me(), item) end
        item = text:match("^Removed %[(.-)%]")
        if item then CopyDrop(r, self:Me(), item) end
        local who
        item, who = text:match("^Set %[(.-)%] for (.-)%.$")
        if item then CopyAdd(r, who, item) end
        item, who = text:match("^Unset %[(.-)%] for (.-)%.$")
        if item then CopyDrop(r, who, item) end
        self.lastReply = text
    end
    Changed()
end

-- Ask for the whole list. If nobody has announced reserves, ask the raid leader.
function R:Ask()
    if self:Session() or not IsInGroup() then return end
    if not self.remote then
        for _, m in ipairs(group.list) do
            if m.rank == 2 and not m.me then self.remote = { host = m.name, raid = RL.order[1], need = 1, picks = {}, guess = true } end
        end
    end
    if self.remote then self.asked = GetTime(); self:Whisper(self.remote.host, "!sr all") end
end

-- The window's buttons. They work the same for the keeper and for everyone else.
function R:Say(msg) self.lastReply = msg; Changed() end
function R:Reserve(item)
    if self:Session() then self:Say(select(2, self:Add(self:Me(), item, "You")))
    elseif self.remote then self:Whisper(self.remote.host, "!sr " .. item.name) end
end
function R:Unreserve(item)
    if self:Session() then self:Say(select(2, self:Drop(self:Me(), item)))
    elseif self.remote then self:Whisper(self.remote.host, "!sr remove " .. item.name) end
end
function R:SetFor(name, item, on)
    if self:Session() then
        self:Say(table.concat(self:Command(self:Me(), (on and "set " or "unset ") .. name .. " " .. item.name), " "))
    elseif self.remote and self:IsManager() then
        self:Whisper(self.remote.host, (on and "!sr set " or "!sr unset ") .. name .. " " .. item.name)
    end
end
function R:Remind(name)
    local s = self:Session()
    if not s then return end
    self:Whisper(name, TAG .. string.format("You have %s left for %s. Whisper me !sr and the item link or name, or !sr help.",
        Plural(s.need - #(s.picks[name] or {}), "reserve"), RL:Raid(s.raid).name))
end
function R:PostMissing()
    local _, _, missing = self:Progress()
    if #missing == 0 then return self:Raid("Everyone's reserves are in.") end
    for i, l in ipairs(Pack(missing, ", ", 40)) do self:Raid((i == 1 and "Still need reserves from: " or "and: ") .. l) end
end

---------------------------------------------------------------------------
-- Loot and rolls (the keeper's game runs these; raiders just /roll)
--   drop = { item, state = "new" | "rolling" | "done", kind = "reserve" | "open",
--            rolls = { [player] = { v, os } }, only = { [player] = true }, winner, how }
---------------------------------------------------------------------------
function R:AddDrop(item, key)
    local s = self:Session()
    if not s then return end
    if key then
        for _, d in ipairs(s.drops) do if d.key == key then return d end end
    end
    local d = { item = item.name, key = key, state = "new", rolls = {}, t = time() }
    table.insert(s.drops, 1, d)
    while #s.drops > 60 do table.remove(s.drops) end
    Changed()
    return d
end

function R:DropKind(d)
    if d.kind then return d.kind end
    return #self:Reservers(d.item) > 0 and "reserve" or "open"
end

-- The drop people are rolling on right now (only one at a time: a /roll doesn't say what it's for).
function R:Rolling()
    local s = self:Session()
    for _, d in ipairs(s and s.drops or {}) do if d.state == "rolling" then return d end end
end

function R:StartRoll(d, only)
    local s = self:Session()
    if not s or d.state == "done" then return end
    local other = self:Rolling()
    if other and other ~= d then other.state = "rolled" end
    local who = self:Reservers(d.item)
    d.kind = #who > 0 and "reserve" or "open"
    d.state = "rolling"
    if only then -- a tie: just those players, again
        d.only = {}
        for _, n in ipairs(only) do d.only[n] = true; d.rolls[n] = nil end
        self:Raid(string.format("%s: tie! %s, please /roll again%s.", d.item, table.concat(only, " and "), d.onlyOS and " (/roll 99)" or ""))
    else
        d.only, d.rolls = nil, {}
        if d.kind == "reserve" then
            self:Raid(string.format("%s is reserved by %s. Only they /roll now.", d.item, table.concat(who, ", ")))
        else
            self:Raid(d.item .. " has no reserves. /roll for main spec, /roll 99 for off spec. Fewest +1s wins main spec.")
        end
    end
    Changed()
end

function R:OnRoll(name, v, lo, hi)
    local d = self:Rolling()
    local m = d and self:Member(name)
    if not m or lo ~= 1 or (hi ~= 100 and hi ~= 99) then return end
    name = m.name
    if d.only and not d.only[name] then return end
    if d.rolls[name] then return end -- the first roll counts
    if d.kind == "reserve" then
        if hi ~= 100 then return end
        local ok
        for _, n in ipairs(self:Reservers(d.item)) do if n == name then ok = true end end
        if not ok then return end
    end
    d.rolls[name] = { v = v, os = hi == 99 or nil }
    Changed()
end

-- RANDOM_ROLL_RESULT is "%s rolls %d (%d-%d)", in the player's language
local rollPattern
local function RollPattern()
    if not rollPattern then
        local p = (RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"):gsub("([%(%)%.%-%+%*%?%[%]%^])", "%%%1")
        rollPattern = "^" .. p:gsub("%%%d?%$?s", "(.+)"):gsub("%%%d?%$?d", "(%%d+)") .. "$"
    end
    return rollPattern
end
BW:On("CHAT_MSG_SYSTEM", function(text)
    if BW.IsSecret(text) or type(text) ~= "string" or not R:Rolling() then return end
    local name, v, lo, hi = text:match(RollPattern())
    if name then R:OnRoll(name, tonumber(v), tonumber(lo), tonumber(hi)) end
end)

-- Everyone who rolled, best first, and the names tied for the top.
function R:Ranking(d)
    local s, out = self:Session(), {}
    for name, r in pairs(d.rolls) do out[#out + 1] = { name = name, v = r.v, os = r.os, plus = s and s.plus[name] or 0 } end
    local open = self:DropKind(d) == "open"
    local function Cmp(a, b) -- <0 when a wins
        if open then
            if (a.os and 1 or 0) ~= (b.os and 1 or 0) then return (a.os and 1 or 0) - (b.os and 1 or 0) end
            if not a.os and a.plus ~= b.plus then return a.plus - b.plus end
        end
        return b.v - a.v
    end
    table.sort(out, function(a, b) local c = Cmp(a, b) if c ~= 0 then return c < 0 end return a.name < b.name end)
    local tie = {}
    for _, r in ipairs(out) do if Cmp(out[1], r) == 0 then tie[#tie + 1] = r.name end end
    return out, #tie > 1 and tie or nil
end

-- how: "reserve", "ms" or "os"
function R:Award(d, name, how)
    local s = self:Session()
    if not s or d.state == "done" then return end
    local ranking = self:Ranking(d)
    local mine, others = nil, {}
    for _, r in ipairs(ranking) do if r.name == name then mine = r.v else others[#others + 1] = r.v end end
    d.kind = self:DropKind(d)
    d.state, d.winner, d.how = "done", name, how
    local text
    if how == "reserve" then
        s.won[d.item] = s.won[d.item] or {}
        s.won[d.item][name] = true
        text = mine and "Reserve roll" or "Only reserve"
    elseif how == "ms" then
        s.plus[name] = (s.plus[name] or 0) + 1
        text = "Main spec"
    else
        text = "Off spec"
    end
    if mine then text = text .. ", " .. mine .. (#others > 0 and how == "reserve" and (" over " .. table.concat(others, ", ")) or "") end
    local item = RL:Raid(s.raid).items[d.item]
    d.log = { item = d.item, boss = item and item.bossName, who = name, how = text, plus = how == "ms" or nil, t = time() }
    table.insert(s.log, 1, d.log)
    self:Raid(string.format("%s goes to %s (%s)%s.", d.item, name, how == "reserve" and "reserve" or how == "ms" and "main spec" or "off spec",
        how == "ms" and (", now +" .. s.plus[name]) or ""))
    Changed()
end

function R:Undo(d)
    local s = self:Session()
    if not s or d.state ~= "done" then return end
    if d.how == "reserve" and s.won[d.item] then s.won[d.item][d.winner] = nil end
    if d.how == "ms" then
        s.plus[d.winner] = (s.plus[d.winner] or 1) - 1
        if s.plus[d.winner] <= 0 then s.plus[d.winner] = nil end
    end
    -- (after a reload the log entry is a copy, so compare what's in it)
    for i, l in ipairs(s.log) do
        if l == d.log or (d.log and l.item == d.log.item and l.who == d.log.who and l.t == d.log.t) then table.remove(s.log, i) break end
    end
    self:Raid(string.format("Correction: %s has not been given to %s.", d.item, d.winner))
    d.state, d.winner, d.how, d.log = next(d.rolls) and "rolled" or "new", nil, nil, nil
    if d.state == "new" then d.kind = nil end
    Changed()
end

function R:Forget(d)
    local s = self:Session()
    for i, x in ipairs(s and s.drops or {}) do if x == d then table.remove(s.drops, i) break end end
    Changed()
end

-- Opening a boss's loot fills the loot window by itself.
function R:ScanLoot()
    local s = self:Session()
    if not s or not GetNumLootItems then return end
    local raid, added, seen = RL:Raid(s.raid), false, {}
    for slot = 1, GetNumLootItems() or 0 do
        local link = GetLootSlotLink(slot)
        if type(link) == "string" and not BW.IsSecret(link) then
            local found = RL:Parse(raid, link)
            local item = found[1]
            if item and item.slot ~= "Recipe" then
                seen[item.name] = (seen[item.name] or 0) + 1
                local src = GetLootSourceInfo and GetLootSourceInfo(slot)
                if not src or BW.IsSecret(src) then src = item.bossName .. "@" .. math.floor(time() / 900) end
                local before = #s.drops
                self:AddDrop(item, src .. ":" .. item.name .. ":" .. seen[item.name])
                if #s.drops ~= before then added = true end
            end
        end
    end
    if added then BW:Fire("RESERVES_LOOT") end
end
BW:On("LOOT_OPENED", function() R:ScanLoot() end)

---------------------------------------------------------------------------
-- Item tooltips: who reserved it
---------------------------------------------------------------------------
function R:TooltipLines(id)
    local v = self:View()
    local raid = v and RL:Raid(v.raid)
    local item = raid and raid.byId[id]
    local who = item and self:Reservers(item.name)
    if not who or #who == 0 then return nil end
    for i, n in ipairs(who) do who[i] = self:Color(n) end
    return "Soft reserved by " .. #who, table.concat(who, ", ")
end

function R:OnInit()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            local id = data and data.id
            if not id or BW.IsSecret(id) or not tt.AddLine then return end
            local a, b = R:TooltipLines(id)
            if a then tt:AddLine(a, 1, 0.82, 0); tt:AddLine(b, 1, 1, 1, true) end
        end)
    end
end

local function GroupChanged()
    R:ScanGroup()
    if not IsInGroup() then R.remote = nil end
    if R.remote and not R:Member(R.remote.host) then R.remote = nil end -- the keeper left
    Changed()
end
BW:On("GROUP_ROSTER_UPDATE", function() BW:Debounce("srgroup", 0.3, GroupChanged) end)
function R:OnLogin()
    GroupChanged()
    if self:Session() then
        C_Timer.After(6, function()
            local s = R:Session()
            if s then BW:Print("You're still keeping the soft reserves for " .. RL:Raid(s.raid).name .. " (/bbw sr).") end
        end)
    end
end

-- /bbw sr            open the page
-- /bbw sr <anything> the same commands as the whispers
function R:Slash(text)
    if text == "" then return BW.UI:OpenReserves() end
    if self:Session() then
        for _, l in ipairs(self:Command(self:Me(), text, "You")) do BW:Print(l) end
    elseif self.remote then
        self:Whisper(self.remote.host, "!sr " .. text)
    else
        BW:Print("Reserves aren't open. The raid leader or an assistant opens them under Raiding > Reserves.")
    end
end
