-- Border Watch: recruitment messages
-- The message list is shared by the whole guild: officers add and edit
-- messages, anyone can post them. Blizzard only lets addons post in public
-- channels from a real click or key press, so instead of auto-posting we pop
-- a reminder with a Post button. When anyone posts, everyone's timer resets.
local _, BW = ...
local R = BW:NewModule("Recruit")

R.MAX_LEN = 255
R.COOLDOWN = 5 * 60 -- seconds between recruitment posts in the same channel, guild-wide

-- Starting presets for a brand new guild (officers can edit or delete them).
local PRESETS = {
    "<Barrens Border Watch> is recruiting! A small group of friends looking for more like-minded players interested in all types of gameplay. Dungeons, raids, laid-back roleplay, and of course PvP. Whisper me for more information or an invite!",
    "Looking for a guild? <Barrens Border Watch> is a small group of casual friends looking to expand our numbers. Leveling, dungeons, and laid back roleplay, with plans for Raids and organized PvP in the future. Whisper me for more info or an invite.",
    "<Barrens Border Watch> is expanding its roster! We're a small group of friends looking for more for PvE & PvP. RP-lite, themed ranks, promotion RP events, with larger events planned for the future. Whisper me for more information or an invite!",
    "Don't wait for conscription! <Barrens Border Watch> is an RP-lite guild with structured ranks and RP events, with plans for raids & large scale wPvP. Whisper me to enlist!",
}

function R:Settings()
    local s = BW.db.recruit
    if not R.IsAllowed(s.channel) then s.channel = "General" end
    s.posts = s.posts or {} -- [channel] = { t, by }, for per-channel cooldowns
    for k, p in pairs(s.posts) do
        if time() - (p.t or 0) > 86400 then s.posts[k] = nil end
    end
    return s
end

---------------------------------------------------------------------------
-- Shared message list:  g.recruit = { [id] = { id, text, order, by, u } }
-- (text == "" means deleted)
---------------------------------------------------------------------------
function R:Store()
    local g = BW:GuildDB()
    if not g then return nil end
    if not g.recruit then
        g.recruit = {}
        for i, text in ipairs(PRESETS) do
            g.recruit["p" .. i] = { id = "p" .. i, text = text, order = i, u = 0 }
        end
        -- carry over anything typed into the old (v0.1-0.4) text box
        local old = BW.db.recruit.messages
        if old and old[1] and not old[1]:find("{guild}> is recruiting! Casual world PvP", 1, true) then
            for i, text in ipairs(old) do
                if text:match("%S") then
                    g.recruit["o" .. i] = { id = "o" .. i, text = text, order = 100 + i, u = 0 }
                end
            end
        end
    end
    return g.recruit
end

function R:Messages()
    local list = {}
    for _, m in pairs(self:Store() or {}) do
        if m.text ~= "" then list[#list + 1] = m end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    return list
end

function R.Format(text)
    local guild = GetGuildInfo("player") or "our guild"
    text = text:gsub("{guild}", function() return guild end)
    if #text > R.MAX_LEN then text = text:sub(1, R.MAX_LEN) end
    return text
end

function R.Encode(m)
    return table.concat({ m.id, m.order or 0, BW.ToB36(m.u or 0), m.by or "" }, "~") .. "~" .. (m.text or "")
end

function R.Decode(data)
    local id, order, u, by, text = data:match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)~(.*)$")
    if not id or id == "" then return nil end
    return { id = id, order = tonumber(order) or 0, u = BW.FromB36(u) or 0, by = by ~= "" and by or nil, text = text }
end

local function Sanitize(text)
    return (tostring(text or ""):gsub("[|\r\n]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

function R:Save(id, text)
    if not BW:IsOfficer() then BW:Print("Only officers can edit recruitment messages.") return end
    local store = self:Store()
    if not store then return end
    text = Sanitize(text):sub(1, R.MAX_LEN)
    local m = id and store[id]
    if not m then
        local maxOrder = 0
        for _, x in pairs(store) do maxOrder = math.max(maxOrder, x.order or 0) end
        id = BW.ToB36(time()) .. BW.ToB36(math.random(0, 1295))
        m = { id = id, order = maxOrder + 1 }
        store[id] = m
    end
    m.text, m.by, m.u = text, BW:Me(), time()
    BW.Comm:Send("RM", R.Encode(m))
    BW:Fire("RECRUIT_CHANGED")
end

function R:Delete(id)
    self:Save(id, "")
end

BW.Comm:Register("RM", function(sender, data)
    local m = R.Decode(data)
    if not m then return end
    m.by = m.by and BW:NormalizeName(m.by)
    BW:SawData("RM", m.id, m.u)
    if not m.by or not BW:IsOfficer(m.by) then return end
    local store = R:Store()
    if not store then return end
    local old = store[m.id]
    if old and m.u <= (old.u or 0) then return end
    store[m.id] = m
    BW:Fire("RECRUIT_CHANGED")
end)

---------------------------------------------------------------------------
-- Channels
---------------------------------------------------------------------------
R.SPECIAL = { Say = "SAY", Yell = "YELL" }

-- The channels recruitment can post in. Kept short on purpose.
R.ALLOWED = { "General", "Trade", "OOC" }

function R.IsAllowed(name)
    for _, n in ipairs(R.ALLOWED) do if n == name then return true end end
    return false
end

function R.ChannelChoices()
    local out = {}
    for i, n in ipairs(R.ALLOWED) do out[i] = n end
    return out
end

-- Channel number for a short name. Matches the whole name, or the name
-- followed by " - <zone>", so "Trade" never matches "TradeLocal" (or
-- "Trade (Local)") just because it starts with the same letters.
function R.FindChannel(want)
    want = tostring(want or "")
    local n = tonumber(want)
    if n then
        local id = GetChannelName(n)
        return (id and id > 0) and id or nil
    end
    want = want:lower()
    local list = { GetChannelList() }
    for i = 1, #list, 3 do
        local id, name, disabled = list[i], list[i + 1], list[i + 2]
        if type(name) == "string" and not disabled then
            local l = name:lower()
            if l == want or l:sub(1, #want + 3) == want .. " - " then return id end
        end
    end
end

-- Is the selected channel usable? Returns ok, message for the status line.
function R:ChannelStatus()
    local ch = self:Settings().channel
    if R.SPECIAL[ch] or self.FindChannel(ch) then
        local key = self:ChannelKey()
        local wait = self:CooldownLeft(key)
        if wait > 0 then
            return true, string.format("%s: next post in %d:%02d. Other channels are still open.", key, wait / 60, wait % 60)
        end
        return true, "Ready to post in " .. key .. "."
    end
    return false, "You're not in " .. ch .. ". Join it or pick another channel."
end

---------------------------------------------------------------------------
-- Posting (must come from a click or a typed slash command)
---------------------------------------------------------------------------
-- Work out what a Post click would send. Returns a plan, or nil and the
-- reason it can't post right now (not an officer, cooldown, ...).
function R:Prepare(id)
    if not BW:IsOfficer() then return nil, "Recruitment posting is for officers." end
    local s = self:Settings()
    local msgs = self:Messages()
    if #msgs == 0 then return nil, "No recruitment messages yet. Type /bbw and open Officers > Recruitment." end
    local special = R.SPECIAL[s.channel]
    local channel = not special and self.FindChannel(s.channel)
    if not special and not channel then
        return nil, "You're not in a channel called \"" .. tostring(s.channel) .. "\". Join it, or pick another under Officers > Recruitment."
    end
    local key = self:ChannelKey()
    local wait = self:CooldownLeft(key)
    if wait > 0 then
        local last = s.posts[key]
        return nil, string.format("%s is on cooldown for %d:%02d (last post by %s). Other channels are still open.",
            key, wait / 60, wait % 60, BW:Short(last and last.by or "?"))
    end
    local idx
    if id then
        for i, x in ipairs(msgs) do if x.id == id then idx = i end end
    else
        idx = ((s.idx or 1) - 1) % #msgs + 1
    end
    if not idx then return nil, "That message no longer exists." end
    local text = R.Format(msgs[idx].text)
    local slash = special == "SAY" and "/s" or special == "YELL" and "/y" or ("/" .. channel)
    return { macro = slash .. " " .. text, key = key, idx = idx }
end

-- Bookkeeping after a post went out (cooldown, rotation, tell the guild).
function R:AfterPost(plan)
    local s = self:Settings()
    s.idx = plan.idx + 1
    s.lastPost = time()
    s.lastBy = BW:Me()
    s.lastChannel = plan.key
    s.posts[plan.key] = { t = time(), by = BW:Me() }
    BW.Comm:Send("A", BW.Clean(plan.key, 60))
    self:HideToast()
    BW:Fire("RECRUIT_CHANGED")
end

---------------------------------------------------------------------------
-- Posting. On realms where addons can't send chat themselves (Forever),
-- the only allowed way is a macro button: the game treats it as you typing
-- the line. One hidden secure macro button is laid over whichever Post
-- button the mouse is on, set up with "/1 <message>" just before you click.
-- (Kept separate from our windows so they never get locked in combat.)
---------------------------------------------------------------------------
local overlay
local function Overlay()
    if overlay then return overlay end
    local o = CreateFrame("Button", "BorderWatchPostButton", UIParent, "SecureActionButtonTemplate")
    o:RegisterForClicks("AnyUp", "AnyDown")
    o:SetAttribute("type", "macro")
    o:SetAttribute("macrotext", "")
    o:Hide()
    o:SetScript("OnLeave", function(self)
        if self.visual then self.visual:UnlockHighlight() end
        if not InCombatLockdown() then self:Hide() end
        GameTooltip_Hide()
    end)
    -- runs after the macro: only once per click (the secure button reacts on
    -- either key down or key up, depending on a game setting)
    o:SetScript("PostClick", function(self, _, down)
        local getBool = (C_CVar and C_CVar.GetCVarBool) or rawget(_G, "GetCVarBool")
        local useDown = getBool and getBool("ActionButtonUseKeyDown")
        if (down and true or false) ~= (useDown and true or false) then return end
        local plan, why = self.plan, self.why
        if plan then
            R:AfterPost(plan)
        elseif why then
            BW:Print(why)
        end
        if not InCombatLockdown() then
            -- re-arm for the next click on the same button (it'll be on
            -- cooldown now), or step aside if that button went away
            if self.visual and self.visual:IsVisible() then
                R:AttachPost(self.visual, self.msgID)
            else
                self:Hide()
            end
        end
    end)
    overlay = o
    return o
end

-- Call from a visual Post button's OnEnter. id = message id, or nil for "next".
function R:AttachPost(visual, id)
    if not visual or InCombatLockdown() or not visual:IsVisible() then return end
    local o = Overlay()
    local plan, why = self:Prepare(id)
    o.plan, o.why, o.visual, o.msgID = plan, why, visual, id
    o:SetAttribute("macrotext", plan and plan.macro or "")
    o:ClearAllPoints()
    o:SetAllPoints(visual)
    o:SetFrameStrata(visual:GetFrameStrata())
    o:SetFrameLevel((visual:GetFrameLevel() or 1) + 10)
    o:Show()
    visual:LockHighlight()
end

-- Take the macro button off a visual button that's being reused for
-- something else (e.g. the notification turning into the anchor preview).
function R:DetachPost(visual)
    local o = overlay
    if not o or (visual and o.visual ~= visual) then return end
    if o.visual then o.visual:UnlockHighlight() end
    o.plan, o.why, o.visual = nil, nil, nil
    if not InCombatLockdown() then
        o:SetAttribute("macrotext", "")
        o:Hide()
    end
end

-- Typed commands can't post (Blizzard blocks it), so point to the button.
function R:Post()
    if not BW:IsOfficer() then
        BW:Print("Recruitment posting is for officers.")
        return
    end
    BW:Print("Click a Post button under Officers > Recruitment (or Post it on the reminder) to post."
        .. " Blizzard doesn't let addons post from a typed command.")
    BW.UI:Build()
    if not BW.UI.frame:IsShown() then BW.UI.frame:Show() end
    BW.UI:ShowPage("recruit")
end

-- Which channel a post goes to, as a cooldown key. Zone channels include the
-- zone ("General - The Barrens"), so General in Orgrimmar has its own timer.
function R:ChannelKey(chName)
    chName = chName or self:Settings().channel
    if R.SPECIAL[chName] then return chName end
    local id = self.FindChannel(chName)
    if id then
        local _, full = GetChannelName(id)
        if type(full) == "string" and full ~= "" then return full end
    end
    return tostring(chName)
end

-- Seconds until anyone in the guild can post in that channel again (0 = ready).
function R:CooldownLeft(key)
    local s = self:Settings()
    local last = s.posts[key or self:ChannelKey()]
    return last and math.max(0, last.t + R.COOLDOWN - time()) or 0
end

function R:NextIndex()
    local msgs = self:Messages()
    if #msgs == 0 then return nil end
    return ((self:Settings().idx or 1) - 1) % #msgs + 1
end

BW.Comm:Register("A", function(sender, key)
    local s = R:Settings()
    s.lastPost = time()
    s.lastBy = sender
    s.lastChannel = (key and key ~= "" and key ~= "1") and key or nil
    if key and key ~= "" and key ~= "1" then -- "1" = older versions, no channel info
        s.posts[key] = { t = time(), by = sender }
    end
    R:HideToast()
    BW:Fire("RECRUIT_CHANGED")
end)

function R:OnShare(requester)
    if not requester then return end
    for id, m in pairs(self:Store() or {}) do
        if (m.u or 0) > 0 then
            BW:ScheduleRelay("RM", id, m.u, function() BW.Comm:Send("RM", R.Encode(m)) end)
        end
    end
end

---------------------------------------------------------------------------
-- Reminder toast
---------------------------------------------------------------------------
function R:HideToast()
    BW.Notify:Hide("recruit")
end

-- "12 minutes", "1 minute", "2 hours 5 minutes"
local function Minutes(sec)
    local m = math.floor(math.max(0, sec) / 60)
    if m < 1 then return nil end
    local h = math.floor(m / 60)
    m = m % 60
    local function Unit(v, word) return v .. " " .. word .. (v == 1 and "" or "s") end
    if h == 0 then return Unit(m, "minute") end
    return Unit(h, "hour") .. (m > 0 and (" " .. Unit(m, "minute")) or "")
end

-- Channel keys look like "General - The Barrens" or "OOC".
local function SplitKey(key)
    local ch, zone = tostring(key or ""):match("^(.-) %- (.+)$")
    return ch or key, zone
end

-- "Moist Fleeb posted in The Barrens (General) 12 minutes ago."
function R:LastPostLine()
    local s = self:Settings()
    if not s.lastPost or s.lastPost == 0 then return "No recruitment posts seen yet." end
    local ch, zone = SplitKey(s.lastChannel)
    local where
    if zone then
        where = zone .. " (" .. ch .. ")"
    elseif ch and ch ~= "" then
        where = ch
    else
        where = "chat"
    end
    local who = s.lastBy and BW:Short(s.lastBy) or "Someone"
    local ago = Minutes(time() - s.lastPost)
    return string.format("%s posted in %s %s.", who, where, ago and (ago .. " ago") or "just now")
end

function R:ToastText()
    local s = self:Settings()
    local line = "Time for a recruitment post in |cffffd100" .. tostring(s.channel) .. "|r"
    local wait = self:CooldownLeft(self:ChannelKey())
    if wait > 0 then
        line = line .. string.format("\n|cffff8040%s is on cooldown for %d:%02d.|r", s.channel, wait / 60, wait % 60)
    elseif not R.SPECIAL[s.channel] and not self.FindChannel(s.channel) then
        line = line .. "\n|cffff8040You're not in " .. tostring(s.channel) .. ".|r"
    end
    return line .. "\n|cffaaaaaa" .. self:LastPostLine() .. "|r"
end

-- The channel row on the reminder. Picking one changes the Recruitment
-- channel (same setting as the dropdown under Officers > Recruitment).
function R:ToastChoices()
    return {
        items = R.ChannelChoices(),
        selected = function(name) return R:Settings().channel == name end,
        label = function(name)
            local wait = R:CooldownLeft(R:ChannelKey(name))
            if wait > 0 then return string.format("%s %d:%02d", name, wait / 60, wait % 60) end
            return name
        end,
        tooltip = function(name)
            local wait = R:CooldownLeft(R:ChannelKey(name))
            if not R.SPECIAL[name] and not R.FindChannel(name) then return "You're not in " .. name .. "." end
            if wait > 0 then return string.format("%s is on cooldown for %d:%02d.", name, wait / 60, wait % 60) end
            return "Post in " .. name .. "."
        end,
        onPick = function(name)
            R:Settings().channel = name
            BW:Fire("RECRUIT_CHANGED") -- also refreshes the reminder
        end,
    }
end

function R:ShowToast()
    BW.Notify:Show("recruit", self:ToastText(), {
        { "Post it", nil, attach = function(btn) R:AttachPost(btn) end },
        { "Not now", function() R:Settings().snoozed = time() end },
    }, nil, self:ToastChoices())
end

-- Keep the "X minutes ago" and cooldowns current while the reminder is up.
function R:RefreshToast()
    if BW.Notify:IsShowing("recruit") then
        BW.Notify:Update("recruit", self:ToastText(), self:ToastChoices())
    end
end

local function CheckReminder()
    local s = R:Settings()
    if not s.remind or not IsInGuild() or not BW:IsOfficer() or InCombatLockdown() or IsInInstance() then return end
    if #R:Messages() == 0 then return end
    if BW.Notify:IsShowing("recruit") then R:RefreshToast() return end
    local wait = math.max(5, tonumber(s.interval) or 20) * 60
    local now = time()
    if now - (s.lastPost or 0) >= wait and now - (s.snoozed or 0) >= wait then
        if not BW.Notify:IsShowing("recruit") then R:ShowToast() end
    end
end

function R:OnLogin()
    C_Timer.NewTicker(30, CheckReminder)
    -- countdowns on the reminder's channel buttons
    C_Timer.NewTicker(5, function() R:RefreshToast() end)
    BW:Listen("RECRUIT_CHANGED", function() R:RefreshToast() end)
end
