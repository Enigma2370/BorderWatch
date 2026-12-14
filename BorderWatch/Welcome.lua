-- Border Watch: welcome messages for new members.
-- Like recruitment posts: officers keep a shared list of messages, and when
-- someone joins the guild a popup offers to welcome them in guild chat with
-- the next message ({name} = the new member). The post goes out through the
-- secure macro button (a real click), and once one officer has welcomed
-- them, everyone else's popup for that member closes.
--   g.welcome[id]  = { id, text, order, by, u }      (text "" = deleted)
--   BW.db.welcome  = { enabled, idx }                (per account)
--   WM: id~order~updated~by~text   (GUILD; only officers' edits count)
--   WD: name                       (GUILD; "I welcomed them")
local _, BW = ...
local W = BW:NewModule("Welcome")

W.MAX_LEN = 255

local PRESETS = {
    "Welcome to <{guild}>, {name}! Glad to have you with us. Join our Discord and tell a Centurion your Discord name to start on your first promotion.",
    "Lok'tar, {name}! Welcome to the Border Watch. Ask any Centurion if you need anything.",
    "Welcome aboard, {name}! Grab a seat by the fire. Our guild addon, Border Watch, is on the Discord.",
}

function W:Settings()
    BW.db.welcome = BW.db.welcome or {}
    local s = BW.db.welcome
    if s.enabled == nil then s.enabled = true end
    s.idx = s.idx or 1
    return s
end

function W:Store()
    local g = BW:GuildDB()
    if not g then return nil end
    if not g.welcome then
        g.welcome = {}
        for i, text in ipairs(PRESETS) do
            g.welcome["w" .. i] = { id = "w" .. i, text = text, order = i, u = 0 }
        end
    end
    return g.welcome
end

function W:Messages()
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

function W.Format(text, name)
    local guild = GetGuildInfo("player") or "the guild"
    text = tostring(text or "")
    text = text:gsub("{guild}", function() return guild end)
    text = text:gsub("{name}", function() return name and BW:Short(name) or "friend" end)
    if #text > W.MAX_LEN then text = text:sub(1, W.MAX_LEN) end
    return text
end

function W.Encode(m)
    return table.concat({ m.id, m.order or 0, BW.ToB36(m.u or 0), m.by or "" }, "~") .. "~" .. (m.text or "")
end

function W.Decode(data)
    local id, order, u, by, text = data:match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)~(.*)$")
    if not id or id == "" then return nil end
    return { id = id, order = tonumber(order) or 0, u = BW.FromB36(u) or 0, by = by ~= "" and by or nil, text = text }
end

function W:Save(id, text)
    if not BW:IsOfficer() then BW:Print("Only officers can edit welcome messages.") return end
    local store = self:Store()
    if not store then return end
    text = BW.Secure.Clean(text):sub(1, W.MAX_LEN)
    local m = id and store[id]
    if not m then
        local maxOrder = 0
        for _, x in pairs(store) do maxOrder = math.max(maxOrder, x.order or 0) end
        id = BW.ToB36(time()) .. BW.ToB36(math.random(0, 1295))
        m = { id = id, order = maxOrder + 1 }
        store[id] = m
    end
    m.text, m.by, m.u = text, BW:Me(), time()
    BW.Comm:Send("WM", W.Encode(m))
    BW:Fire("WELCOME_CHANGED")
end

function W:Delete(id)
    self:Save(id, "")
end

BW.Comm:Register("WM", function(sender, data)
    local m = W.Decode(data)
    if not m then return end
    m.by = m.by and BW:NormalizeName(m.by)
    BW:SawData("WM", m.id, m.u)
    if not m.by or not BW:IsOfficer(m.by) then return end
    local store = W:Store()
    if not store then return end
    local old = store[m.id]
    if old and m.u <= (old.u or 0) then return end
    store[m.id] = m
    BW:Fire("WELCOME_CHANGED")
end)

function W:OnShare(requester)
    if not requester then return end
    for id, m in pairs(self:Store() or {}) do
        if (m.u or 0) > 0 then
            BW:ScheduleRelay("WM", id, m.u, function() BW.Comm:Send("WM", W.Encode(m)) end)
        end
    end
end

function W:NextMessage()
    local msgs = self:Messages()
    if #msgs == 0 then return nil end
    local s = self:Settings()
    return msgs[((s.idx or 1) - 1) % #msgs + 1]
end

---------------------------------------------------------------------------
-- New members
---------------------------------------------------------------------------
W.pending = {} -- names waiting for a welcome, oldest first

local function Pending(name)
    for i, n in ipairs(W.pending) do if n == name then return i end end
end

function W:Done(name)
    local i = Pending(name)
    if i then table.remove(self.pending, i) end
    if BW.Notify:IsShowing("welcome") and BW.Notify.frame.welcomeName == name then
        BW.Notify:Hide("welcome")
    end
    self:ShowNext()
end

function W:ShowNext()
    local name = self.pending[1]
    if not name or BW.Notify:IsShowing("welcome") then return end
    if InCombatLockdown() then return end -- try again after combat
    local m = self:NextMessage()
    if not m then return end
    local text = W.Format(m.text, name)
    BW.Notify:Show("welcome",
        "|cffffd100" .. BW:Short(name) .. "|r just joined the guild!\n|cffaaaaaa\"" .. text .. "\"|r", {
            { "Welcome them", function() BW:Print("Can't post in combat. Try again in a moment.") end,
                attach = function(btn)
                    BW.Secure:Attach(btn, "/g " .. text, function()
                        local s = W:Settings()
                        s.idx = (s.idx or 1) + 1
                        BW.Comm:Send("WD", name, nil, true)
                        W:Done(name)
                    end)
                end },
            { "Skip", function() W:Done(name) end },
        })
    BW.Notify.frame.welcomeName = name
end

local joinPattern
local function JoinedName(msg)
    if type(msg) ~= "string" or (BW.IsSecret and BW.IsSecret(msg)) then return nil end
    if not joinPattern then
        local fmt = rawget(_G, "ERR_GUILD_JOIN_S") or "%s has joined the guild."
        local escaped = fmt:gsub("([%(%)%.%-%+%*%?%[%]%^%$])", "%%%1")
        joinPattern = "^" .. escaped:gsub("%%s", "(.+)") .. "$"
    end
    return msg:match(joinPattern)
end

BW:On("CHAT_MSG_SYSTEM", function(msg)
    local who = JoinedName(msg)
    if not who then return end
    who = BW:NormalizeName(who) or who
    BW:Fire("MEMBER_JOINED", who)
    W:OnJoin(who)
end)

function W:OnJoin(name)
    if not BW:IsOfficer() or name == BW:Me() or not self:Settings().enabled then return end
    if BW.Discipline and BW.Discipline:IsBlacklisted(name) then return end -- the blacklist warning shows instead
    if Pending(name) then return end
    self.pending[#self.pending + 1] = name
    self:ShowNext()
end

-- Someone else welcomed them: close ours.
BW.Comm:Register("WD", function(sender, name)
    name = BW:NormalizeName(name) or name
    if Pending(name) then
        BW:Print(BW:Short(sender) .. " welcomed " .. BW:Short(name) .. ".")
        W:Done(name)
    end
end)

BW:On("PLAYER_REGEN_ENABLED", function() W:ShowNext() end)
