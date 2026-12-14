-- Border Watch: private officer notes on members ("Player note").
-- One note per member, shown and edited like Blizzard's public and officer
-- notes (a box you click to edit). Older versions kept several notes per
-- member; the newest one is shown, and saving replaces them all.
-- Notes are only ever sent over the guild's OFFICER addon channel, so they
-- never reach a non-officer's computer, and non-officers keep no copy.
--   g.onotes[member][id] = { id, member, text, by, t, u, deleted }
--   ON: id~member~by~created~updated~deleted~text
local _, BW = ...
local N = BW:NewModule("Notes")
N.MAX_LEN = 200

function N:Store()
    local g = BW:GuildDB()
    if not g or not BW:IsOfficer() then return nil end
    g.onotes = g.onotes or {}
    return g.onotes
end

function N:For(member)
    local list = {}
    local store = self:Store()
    for _, n in pairs(store and store[member] or {}) do
        if not n.deleted then list[#list + 1] = n end
    end
    table.sort(list, function(a, b) return a.t > b.t end)
    return list
end

-- Every member who has at least one note, newest note first.
function N:Members()
    local out = {}
    for member in pairs(self:Store() or {}) do
        local list = self:For(member)
        if #list > 0 then out[#out + 1] = { member = member, count = #list, latest = list[1] } end
    end
    table.sort(out, function(a, b) return a.latest.t > b.latest.t end)
    return out
end

-- The member's note (the newest, if there are older ones), or nil.
function N:Get(member)
    return self:For(member)[1]
end

-- Set (or with empty text, clear) the member's note.
function N:Set(member, text)
    if not BW:IsOfficer() or not member then return end
    text = tostring(text or ""):gsub("|", "/"):gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local now = time()
    local store = self:Store()
    if not store then return end
    local id = "pn-" .. member:gsub("[~%s]", "")
    -- retire any older notes (from the several-notes days)
    for oid, n in pairs(store[member] or {}) do
        if oid ~= id and not n.deleted then
            n.deleted, n.text, n.u = true, "", now
            BW.Comm:Send("ON", N.Encode(n), "OFFICER")
        end
    end
    local old = store[member] and store[member][id]
    local n = { id = id, member = member, text = text:sub(1, N.MAX_LEN), by = BW:Me(),
        t = (old and not old.deleted) and old.t or now, u = now, deleted = text == "" or nil }
    store[member] = store[member] or {}
    store[member][id] = n
    BW.Comm:Send("ON", N.Encode(n), "OFFICER")
    BW:Fire("NOTES_CHANGED")
end

-- Edit box popup, like Blizzard's "Set Note".
StaticPopupDialogs["BORDERWATCH_PLAYER_NOTE"] = {
    text = "Player note for %s\n|cff888888Only officers can see this.|r",
    button1 = ACCEPT or "Accept",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    maxLetters = 200,
    editBoxWidth = 320,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnShow = function(self, member)
        local eb = (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox
        local n = N:Get(member)
        if eb then eb:SetText(n and n.text or ""); eb:HighlightText() end
    end,
    OnAccept = function(self, member)
        local eb = (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox
        N:Set(member, eb and eb:GetText() or "")
    end,
    EditBoxOnEnterPressed = function(self)
        local popup = self:GetParent()
        StaticPopupDialogs.BORDERWATCH_PLAYER_NOTE.OnAccept(popup, popup.data)
        popup:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

function N:Edit(member)
    if not BW:IsOfficer() or not member then return end
    StaticPopup_Show("BORDERWATCH_PLAYER_NOTE", BW:Short(member), nil, member)
end

function N.Encode(n)
    return table.concat({ n.id, n.member, n.by or "", BW.ToB36(n.t), BW.ToB36(n.u), n.deleted and "1" or "0" }, "~")
        .. "~" .. (n.text or "")
end

function N.Decode(data)
    local id, member, by, t, u, del, text = data:match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~(.*)$")
    if not id or id == "" or member == "" then return nil end
    return { id = id, member = member, by = by ~= "" and by or nil, t = BW.FromB36(t) or 0,
        u = BW.FromB36(u) or 0, deleted = del == "1" or nil, text = text }
end

local function Put(n)
    local store = N:Store()
    if not store then return end
    store[n.member] = store[n.member] or {}
    store[n.member][n.id] = n
end

local function Send(n)
    BW.Comm:Send("ON", N.Encode(n), "OFFICER")
end

function N:Add(member, text)
    if not BW:IsOfficer() then return end
    text = tostring(text or ""):gsub("|", "/"):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return end
    local now = time()
    local n = {
        id = BW.ToB36(now) .. BW.ToB36(math.random(0, 46655)), member = member,
        text = text:sub(1, N.MAX_LEN), by = BW:Me(), t = now, u = now,
    }
    Put(n)
    Send(n)
    BW:Fire("NOTES_CHANGED")
end

function N:Delete(member, id)
    local store = self:Store()
    local n = store and store[member] and store[member][id]
    if not n then return end
    n.deleted, n.text, n.u = true, "", time()
    Send(n)
    BW:Fire("NOTES_CHANGED")
end

BW.Comm:Register("ON", function(sender, data, channel)
    if channel ~= "OFFICER" or not BW:IsOfficer() then return end
    local n = N.Decode(data)
    if not n then return end
    BW:SawData("ON", n.id, n.u)
    n.member = BW:NormalizeName(n.member) or n.member
    n.by = n.by and BW:NormalizeName(n.by)
    if not n.by or not BW:IsOfficer(n.by) then return end
    local store = N:Store()
    local old = store and store[n.member] and store[n.member][n.id]
    if old and n.u <= (old.u or 0) then return end
    Put(n)
    BW:Fire("NOTES_CHANGED")
end)

-- When another officer logs in, fill them in (over the officer channel only).
function N:OnShare(requester)
    if not requester or not BW:IsOfficer() or not BW:IsOfficer(requester) then return end
    for _, notes in pairs(self:Store() or {}) do
        for id, n in pairs(notes) do
            BW:ScheduleRelay("ON", id, n.u, function() Send(n) end)
        end
    end
end

-- Once we know our rank: officers turn old single-line notes (v0.2-0.6)
-- into proper notes; anyone who isn't an officer keeps no notes at all.
local tidied
BW:Listen("ROSTER_CHANGED", function()
    if tidied then return end
    local g = BW:GuildDB()
    -- Only act once the game has actually told us our rank. Early in login
    -- the rank can be missing, which used to look like "not an officer"
    -- and wiped every note.
    local _, rankName = GetGuildInfo("player")
    if not g or not rankName or rankName == "" then return end
    tidied = true
    local officer = BW:IsOfficer()
    if not officer then g.onotes = nil end
    for member, rec in pairs(g.members or {}) do
        if rec.note and rec.note ~= "" and officer then
            local n = {
                id = "old-" .. member, member = member, text = rec.note,
                by = rec.editor or BW:Me(), t = rec.u or time(), u = rec.u or time(),
            }
            Put(n)
            Send(n)
        end
        rec.note = nil
    end
end)
