-- Border Watch: Roster page and member pop-out.
--
-- A rebuild of Blizzard's guild roster (name, level, class, rank, zone, note,
-- last online) with sorting, search and an offline toggle. Click a member to
-- open the pop-out: the details Blizzard's own member window shows, plus
-- their Border Watch professions, their Player notes and strikes (officers).
--
-- What can and can't be done from an addon:
--   Works here:   viewing everything, whisper, invite, and Player notes
--                 (add / delete, officers only).
--   Display only: Blizzard's public and officer notes (the game blocks
--                 addons from changing them), and promote / demote / remove.
--                 Those buttons open Blizzard's window, the same way "Edit
--                 MotD" does on the Home page.
local _, BW = ...
local RS = BW:NewModule("Roster")

local ROW_H, MAX_ROWS, GAP = 20, 800, 4
local CLASS_TEX = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
local function Label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetText(text or "")
    fs:SetJustifyH("LEFT")
    return fs
end

local function Esc(s) -- text typed by other players: no colour codes or links
    return (tostring(s or ""):gsub("|", "||"))
end

local function Whisper(name)
    local fn = ChatFrame_SendTell or (ChatFrameUtil and ChatFrameUtil.SendTell)
    if fn then fn(BW:Short(name)) end
end

local function Invite(name)
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or rawget(_G, "InviteUnit")
    if fn then pcall(fn, BW:Short(name)) end
end

local function RequestRoster()
    if time() - (RS.lastRequest or 0) < 30 then return end
    RS.lastRequest = time()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif rawget(_G, "GuildRoster") then GuildRoster() end
end

local function SetClassIcon(tex, classFile)
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
    if coords then
        tex:SetTexture(CLASS_TEX)
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        tex:SetTexture(QUESTION)
        tex:SetTexCoord(0, 1, 0, 1)
    end
end

local function ClassColored(classFile, text)
    local c = C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(classFile)
    if not c and RAID_CLASS_COLORS then c = RAID_CLASS_COLORS[classFile] end
    if c and c.WrapTextInColorCode then return c:WrapTextInColorCode(text) end
    if c then
        return string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5),
            math.floor(c.b * 255 + 0.5), text)
    end
    return text
end

local function ClassName(r)
    return r.classLocal or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[r.classFile]) or r.classFile or "?"
end

local function Grey(text) return "|cff888888" .. text .. "|r" end

-- How long ago an offline member was last seen ("Online" for online ones).
local function LastSeen(r)
    if r.online then return "|cff40ff40Online|r" end
    if not r.lastOnline then return Grey("?") end
    return Grey(BW.Ago(r.lastOnline))
end

local function SecondsAway(r)
    if r.online then return 0 end
    return r.lastOnline and math.max(0, time() - r.lastOnline) or math.huge
end

-- Permission checks. nil = this client has no such call.
local function Perm(fnName)
    local fn = rawget(_G, fnName) or (C_GuildInfo and C_GuildInfo[fnName])
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn)
    if not ok then return nil end
    return v and true or false
end

local function CanViewOfficer() return Perm("CanViewOfficerNote") == true end

-- A member's professions from the guild data Border Watch already syncs.
-- Returns a list { prof, skill, max, recipes = {ids}, link } and when it was updated.
local function ProfList(name)
    local P = BW.Professions
    local g = BW:GuildDB()
    local e = g and g.profs and g.profs[name]
    local out = {}
    for prof, p in pairs(e and e.list or {}) do
        out[#out + 1] = { prof = prof, skill = p.skill or 0, max = p.max or 0, recipes = p.recipes or {}, link = p.link }
    end
    local order = { crafting = 1, gathering = 2, hidden = 3 }
    table.sort(out, function(a, b)
        local ca, cb = order[P.Category(a.prof)] or 1, order[P.Category(b.prof)] or 1
        if ca ~= cb then return ca < cb end
        if a.skill ~= b.skill then return a.skill > b.skill end
        return a.prof < b.prof
    end)
    return out, e and e.t
end

local function ProfIcons(list)
    local P, out = BW.Professions, {}
    for _, p in ipairs(list) do
        if P.Category(p.prof) ~= "hidden" and #out < 4 then
            out[#out + 1] = "|T" .. P.ProfIcon(p.prof) .. ":14|t"
        end
    end
    return table.concat(out, " ")
end

local function SearchBox(parent, onChange)
    local ok, eb = pcall(CreateFrame, "EditBox", nil, parent, "SearchBoxTemplate")
    if not ok or not eb then eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate") end
    eb:SetSize(220, 20)
    eb:SetAutoFocus(false)
    eb:HookScript("OnTextChanged", function(self) onChange(self:GetText()) end)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    return eb
end

---------------------------------------------------------------------------
-- The member panel. Modelled on Blizzard's guild roster member window: a
-- narrow panel docked to the side of the Border Watch window (the way the
-- guild window's member details sit beside it), with label: value lines,
-- the two notes, Border Watch professions, and for officers Player notes
-- and strikes. It belongs to the Border Watch window, so it moves, scales
-- and closes with it.
---------------------------------------------------------------------------
local PANEL_W, PAD, LINE, PROF_H = 250, 14, 16, 18
local MAX_PROF_ROWS = 7

local function NoteBox(f)
    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    BW.Theme:Panel(box, 0.5)
    box:SetSize(PANEL_W - 2 * PAD, 34)
    box.text = Label(box, "", "GameFontHighlightSmall")
    box.text:SetPoint("TOPLEFT", 6, -5)
    box.text:SetPoint("BOTTOMRIGHT", -6, 5)
    box.text:SetJustifyV("TOP")
    box.text:SetWordWrap(true)
    return box
end

local function ProfRow(f)
    local T = BW.Theme
    local r = CreateFrame("Button", nil, f)
    r:SetSize(PANEL_W - 2 * PAD, PROF_H)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(PROF_H - 4, PROF_H - 4)
    r.icon:SetPoint("LEFT", 0, 0)
    r.open = T:Button(r, "Open", 44, PROF_H - 2)
    r.open:SetPoint("RIGHT", 0, 0)
    r.text = Label(r, "", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
    r.text:SetPoint("RIGHT", r.open, "LEFT", -4, 0)
    r.text:SetWordWrap(false)
    return r
end

-- "Zone:" style label with its value next to it.
local function Pair(f, caption)
    local l = Label(f, caption, "GameFontNormalSmall")
    local v = Label(f, "", "GameFontHighlightSmall")
    v:SetPoint("LEFT", l, "RIGHT", 4, 0)
    v:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    v:SetWordWrap(false)
    return { label = l, value = v }
end

function RS:MemberFrame()
    if self.mf then return self.mf end
    local T, P = BW.Theme, BW.Professions
    BW.UI:Build()
    local main = BW.UI.frame
    local f = CreateFrame("Frame", "BorderWatchMemberFrame", main, "BackdropTemplate")
    T:Panel(f, 0.97, true)
    f:SetWidth(PANEL_W)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:Hide()
    tinsert(UISpecialFrames, "BorderWatchMemberFrame")
    main:HookScript("OnHide", function() f:Hide() end)

    local close = T:Button(f, "x", 20, 18)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() f:Hide() end)

    -- header: class icon, name, level and class
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(30, 30)
    f.icon:SetPoint("TOPLEFT", PAD, -PAD)
    f.name = Label(f, "", "GameFontNormal")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.name:SetPoint("RIGHT", close, "LEFT", -4, 0)
    f.name:SetWordWrap(false)
    f.sub = Label(f, "", "GameFontHighlightSmall")
    f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
    f.sub:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    f.sub:SetWordWrap(false)

    f.zone = Pair(f, "Zone:")
    f.rank = Pair(f, "Rank:")
    f.seen = Pair(f, "Last online:")

    f.pubLabel = Label(f, "Note:", "GameFontNormalSmall")
    f.pub = NoteBox(f)
    f.offLabel = Label(f, "Officer note:", "GameFontNormalSmall")
    f.off = NoteBox(f)

    f.profHead = Label(f, "Professions", "GameFontNormalSmall")
    f.profMeta = Label(f, "", "GameFontDisableSmall")
    f.profMeta:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    f.profMeta:SetJustifyH("RIGHT")
    f.profRows = {}
    for i = 1, MAX_PROF_ROWS do f.profRows[i] = ProfRow(f) end
    f.profEmpty = Label(f, "", "GameFontDisableSmall")
    f.profEmpty:SetWidth(PANEL_W - 2 * PAD)
    f.profEmpty:SetWordWrap(true)

    -- officers: Player notes (latest one shown) and strikes
    f.pnHead = Label(f, "Player notes", "GameFontNormalSmall")
    f.pnLatest = Label(f, "", "GameFontHighlightSmall")
    f.pnLatest:SetWidth(PANEL_W - 2 * PAD)
    f.pnLatest:SetJustifyV("TOP")
    f.pnLatest:SetWordWrap(true)
    if f.pnLatest.SetMaxLines then f.pnLatest:SetMaxLines(3) end
    f.pnAll = T:Button(f, "Notes", 80, 20)
    f.pnAll:SetScript("OnClick", function() if f.member and BW.UI.OpenNotes then BW.UI.OpenNotes(f.member) end end)
    f.skBtn = T:Button(f, "Strikes", 100, 20)
    f.skBtn:SetPoint("LEFT", f.pnAll, "RIGHT", 6, 0)
    f.skBtn:SetScript("OnClick", function() if f.member and BW.OfficerUI then BW.OfficerUI:OpenStrikes(f.member) end end)
    f.pnParts = { f.pnHead, f.pnLatest, f.pnAll, f.skBtn }

    -- actions (like the guild window's Group Invite / Remove row)
    f.whisper = T:Button(f, "Whisper", 70, 22)
    f.whisper:SetPoint("BOTTOMLEFT", PAD, 12)
    f.whisper:SetScript("OnClick", function() Whisper(f.member) end)
    f.invite = T:Button(f, "Invite", 64, 22)
    f.invite:SetPoint("LEFT", f.whisper, "RIGHT", 4, 0)
    f.invite:SetScript("OnClick", function() Invite(f.member) end)
    f.guildBtn = T:Button(f, "Guild window", 84, 22)
    f.guildBtn:SetPoint("LEFT", f.invite, "RIGHT", 4, 0)
    f.guildBtn:SetScript("OnClick", function() BW.Docs.OpenGuildWindow() end)
    f.guildBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Blizzard's guild window")
        GameTooltip:AddLine("Promote, demote and remove members.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    f.guildBtn:SetScript("OnLeave", GameTooltip_Hide)

    -- Beside the Border Watch window: on its right, or its left if there
    -- isn't room on the screen.
    function f:Dock()
        self:ClearAllPoints()
        local right = main:GetRight()
        local screen = UIParent:GetRight() or 0
        local scale = (main:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        if right and (right + PANEL_W) * scale > screen then
            self:SetPoint("TOPRIGHT", main, "TOPLEFT", 2, -60)
        else
            self:SetPoint("TOPLEFT", main, "TOPRIGHT", -2, -60)
        end
    end

    -- Places the sections top to bottom (some are hidden) and sizes the panel.
    local function Put(w, y, h, x)
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", f, "TOPLEFT", x or PAD, y)
        return y - h
    end

    function f:RefreshNotes()
        if not self:IsShown() then return end
        self:Layout()
    end

    function f:Layout()
        local name = self.member
        local officer = BW:IsOfficer()
        local y = -PAD - 38
        y = Put(self.zone.label, y, LINE)
        y = Put(self.rank.label, y, LINE)
        y = Put(self.seen.label, y, LINE + 6)
        y = Put(self.pubLabel, y, 14)
        y = Put(self.pub, y, 34 + 6)
        local canSee = self.offShown
        self.offLabel:SetShown(canSee)
        self.off:SetShown(canSee)
        if canSee then
            y = Put(self.offLabel, y, 14)
            y = Put(self.off, y, 34 + 6)
        end
        y = Put(self.profHead, y, 16)
        self.profMeta:ClearAllPoints()
        self.profMeta:SetPoint("RIGHT", self, "RIGHT", -PAD, 0)
        self.profMeta:SetPoint("TOP", self.profHead, "TOP", 0, 0)
        local shown = 0
        for _, row in ipairs(self.profRows) do
            if row:IsShown() then y = Put(row, y, PROF_H); shown = shown + 1 end
        end
        if shown == 0 then
            y = Put(self.profEmpty, y, (self.profEmpty:GetStringHeight() or 24) + 2)
        else
            self.profEmpty:ClearAllPoints()
        end
        y = y - 8
        for _, w in ipairs(self.pnParts) do w:SetShown(officer and name ~= nil) end
        if officer and name then
            local notes = BW.Notes:For(name)
            self.pnHead:SetText(string.format("Player notes  |cff888888(%d)|r", #notes))
            local n = notes[1]
            self.pnLatest:SetText(n and (Esc(n.text) .. "  " .. Grey("- " .. BW:Short(n.by or "?") .. ", " .. BW.Ago(n.t)))
                or Grey("No notes yet."))
            y = Put(self.pnHead, y, 14)
            y = Put(self.pnLatest, y, (self.pnLatest:GetStringHeight() or 12) + 4)
            y = Put(self.pnAll, y, 26)
            local D = BW.Discipline
            if D then
                local c, limit = D:Count(name), D:Limit()
                self.skBtn:SetText(string.format("Strikes %s%d/%d|r", c >= limit and "|cffff5050" or (c > 0 and "|cffffd100" or ""), c, limit))
            end
        end
        self:SetHeight(-y + 12 + 22 + 8)
    end

    function f:Refresh()
        if not self:IsShown() or not self.member then return end
        local name = self.member
        local r = BW.roster[name]
        local online = r and r.online
        self:Dock()

        if r then
            SetClassIcon(self.icon, r.classFile)
            self.name:SetText(ClassColored(r.classFile, BW:Short(name)))
            self.sub:SetText(string.format("Level %s %s", tostring(r.level or "?"), ClassName(r)))
            self.zone.value:SetText(r.zone and r.zone ~= "" and Esc(r.zone) or Grey("unknown"))
            self.rank.value:SetText(Esc(r.rankName or "?"))
            self.seen.value:SetText(online and "|cff40ff40Online|r" or (r.lastOnline and BW.Ago(r.lastOnline)) or Grey("unknown"))
        else
            SetClassIcon(self.icon, nil)
            self.name:SetText(BW:Short(name))
            self.sub:SetText(Grey("Not in the guild roster right now"))
            self.zone.value:SetText("")
            self.rank.value:SetText("")
            self.seen.value:SetText("")
        end

        local isMe = name == BW:Me()
        self.whisper:SetEnabled(online and not isMe and true or false)
        self.invite:SetEnabled(online and not isMe and true or false)

        -- Blizzard's notes (read only)
        self.pub.text:SetText(r and r.note and r.note ~= "" and Esc(r.note) or Grey("(none)"))
        self.offShown = r and CanViewOfficer() or false
        if self.offShown then self.off.text:SetText(r.officerNote and r.officerNote ~= "" and Esc(r.officerNote) or Grey("(none)")) end

        -- professions
        local list, updated = ProfList(name)
        self.profMeta:SetText(updated and BW.Ago(updated) or "")
        for i, row in ipairs(self.profRows) do
            local p = list[i]
            if p then
                local maxed = p.max > 0 and p.skill >= p.max
                row.icon:SetTexture(P.ProfIcon(p.prof))
                row.text:SetText(string.format("|cffffd100%s|r  %s%d|r/%d", p.prof,
                    maxed and "|cff40ff40" or "|cffffffff", p.skill, p.max))
                if p.link and online then
                    row.open:Show()
                    row.open:SetScript("OnClick", function() P.OpenLink(name, p.prof, p.link) end)
                else
                    row.open:Hide()
                end
                row:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(BW:Short(name) .. " - " .. p.prof)
                    if #p.recipes == 0 then
                        GameTooltip:AddLine("Recipes not shared yet: they need to open this profession once with Border Watch installed.", 1, 0.5, 0.5, true)
                    else
                        local names = {}
                        for _, id in ipairs(p.recipes) do names[#names + 1] = P.RecipeName(id) end
                        table.sort(names)
                        GameTooltip:AddLine(#names .. " recipes", 0.7, 0.7, 0.7)
                        for n = 1, math.min(25, #names) do GameTooltip:AddLine(names[n], 0.85, 0.85, 0.85) end
                        if #names > 25 then GameTooltip:AddLine("+" .. (#names - 25) .. " more", 0.6, 0.6, 0.6) end
                    end
                    if p.link and online then
                        GameTooltip:AddLine("Open shows their real profession window", 0.5, 0.8, 1)
                    elseif p.link then
                        GameTooltip:AddLine("Offline: Open appears when they log in", 0.6, 0.6, 0.6)
                    end
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", GameTooltip_Hide)
                row:Show()
            else
                row:Hide()
            end
        end
        self.profEmpty:SetText(#list == 0 and Grey("No profession data yet. They need Border Watch, and to open each profession window once.") or "")
        self.profEmpty:SetShown(#list == 0)
        self:Layout()
    end

    BW:Listen("ROSTER_CHANGED", function() f:Refresh() end)
    BW:Listen("PROFS_CHANGED", function() f:Refresh() end)
    BW:Listen("NOTES_CHANGED", function() f:RefreshNotes() end)
    BW:Listen("STRIKES_CHANGED", function() f:RefreshNotes() end)
    BW:Listen("SETTINGS_CHANGED", function() if f:IsShown() then f:Dock() end end)
    main:HookScript("OnDragStop", function() if f:IsShown() then f:Dock() end end)
    f:SetScript("OnShow", function() f:Refresh() end)
    self.mf = f
    return f
end

-- Open the member panel (from the Roster page or the Home roster). It sits
-- beside the Border Watch window, so open that too.
function RS:OpenMember(name)
    if not name then return end
    name = BW:NormalizeName(name) or name
    local f = self:MemberFrame()
    if not BW.UI.frame:IsShown() then BW.UI.frame:Show() end
    f.member = name
    RequestRoster()
    f:Show()
    f:Refresh()
end

---------------------------------------------------------------------------
-- The Roster page
---------------------------------------------------------------------------
local COLS = {
    { key = "name",  title = "Name",        w = 110, sort = true },
    { key = "level", title = "Lvl",         w = 30,  sort = true },
    { key = "class", title = "Class",       w = 74,  sort = true },
    { key = "rank",  title = "Rank",        w = 92,  sort = true },
    { key = "zone",  title = "Zone",        w = 100, sort = true },
    { key = "profs", title = "Profs",       w = 58 },
    { key = "note",  title = "Note",        flex = true },
    { key = "last",  title = "Last online", w = 64,  sort = true },
}

local function SortValue(key, e)
    local r = e.r
    if key == "name" then return e.name:lower()
    elseif key == "level" then return tonumber(r.level) or 0
    elseif key == "class" then return ClassName(r):lower()
    elseif key == "rank" then return tonumber(r.rankIndex) or 99
    elseif key == "zone" then return tostring(r.zone or ""):lower()
    elseif key == "last" then return SecondsAway(r) end
    return 0
end

local CELL = {
    name = function(e) return e.online and ClassColored(e.classFile, Esc(BW:Short(e.name))) or Grey(Esc(BW:Short(e.name))) end,
    level = function(e) return e.online and tostring(e.r.level or "?") or Grey(tostring(e.r.level or "?")) end,
    class = function(e)
        local n = Esc(ClassName(e.r))
        return e.online and ClassColored(e.classFile, n) or Grey(n)
    end,
    rank = function(e) return e.online and Esc(e.r.rankName or "?") or Grey(Esc(e.r.rankName or "?")) end,
    zone = function(e)
        local z = Esc(e.r.zone or "")
        return e.online and z or Grey(z)
    end,
    profs = function(e) return e.profText end,
    note = function(e) return Grey(Esc(e.r.note or "")) end,
    last = function(e) return LastSeen(e.r) end,
}

-- Work out where each column goes for this width.
local function ComputeLayout(width)
    local active, used = {}, 0
    for _, c in ipairs(COLS) do
        active[#active + 1] = c
        if not c.flex then used = used + c.w + GAP end
    end
    local flexW = width - used - GAP - 2
    local layout, x = {}, 2
    for _, c in ipairs(active) do
        if c.flex then
            if flexW >= 90 then
                layout[#layout + 1] = { col = c, x = x, w = flexW }
                x = x + flexW + GAP
            end
        else
            layout[#layout + 1] = { col = c, x = x, w = c.w }
            x = x + c.w + GAP
        end
    end
    return layout
end

local function NewRow(child, i)
    local T = BW.Theme
    local r = CreateFrame("Button", nil, child)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetPoint("RIGHT", child, "RIGHT")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    if i % 2 == 0 then
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.03)
    end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW_H - 4, ROW_H - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.cells = {}
    for _, c in ipairs(COLS) do
        local fs = Label(r, "", "GameFontHighlightSmall")
        fs:SetWordWrap(false)
        r.cells[c.key] = fs
    end
    return r
end

local function RowTooltip(row, e)
    local r, tt = e.r, GameTooltip
    tt:SetOwner(row, "ANCHOR_RIGHT")
    tt:AddLine(ClassColored(e.classFile, BW:Short(e.name)))
    tt:AddLine(string.format("Level %s %s  -  %s", tostring(r.level or "?"), ClassName(r), tostring(r.rankName or "?")), 1, 1, 1)
    if r.zone and r.zone ~= "" then tt:AddLine(r.zone, 0.7, 0.7, 0.7) end
    tt:AddLine(r.online and "Online" or ("Last seen " .. (r.lastOnline and BW.Ago(r.lastOnline) or "a long time ago")),
        r.online and 0.25 or 0.6, r.online and 1 or 0.6, r.online and 0.25 or 0.6)
    if r.note and r.note ~= "" then tt:AddLine("Note: " .. r.note, 0.9, 0.9, 0.6, true) end
    if r.officerNote and r.officerNote ~= "" and CanViewOfficer() then
        tt:AddLine("Officer note: " .. r.officerNote, 0.6, 0.9, 0.9, true)
    end
    if #e.profs > 0 then
        tt:AddLine(" ")
        for _, p in ipairs(e.profs) do
            if BW.Professions.Category(p.prof) ~= "hidden" then
                tt:AddLine(string.format("%s  %d/%d", p.prof, p.skill, p.max), 0.85, 0.85, 0.85)
            end
        end
    end
    tt:AddLine(" ")
    tt:AddLine("Click for details, right-click to whisper", 0.5, 0.8, 1)
    tt:Show()
end

function RS:BuildPage(page)
    local T = BW.Theme
    self.page = page
    BW.db.rosterSort = BW.db.rosterSort or { key = "rank", desc = false }
    local sortState = BW.db.rosterSort
    local query = ""

    local title = Label(page, "Guild Roster", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 4, -2)
    page.count = Label(page, "", "GameFontDisableSmall")
    page.count:SetPoint("LEFT", title, "RIGHT", 12, -1)

    -- search / filters / actions
    page.search = SearchBox(page, function(t) query = t; page:Refresh() end)
    page.search:SetPoint("TOPLEFT", 6, -28)
    -- members: their own checklist for the next rank (officers have Officers > Promotions)
    page.myRank = T:Button(page, "My Rank", 80, 22)
    page.myRank:SetPoint("LEFT", page.search, "RIGHT", 8, 0)
    page.myRank:SetScript("OnClick", function() BW.UI:OpenMyRank() end)
    page.offline = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    page.offline:SetSize(24, 24)
    page.offline:SetPoint("LEFT", page.search, "RIGHT", 10, 0)
    page.offline.label = Label(page, "Show offline", "GameFontHighlightSmall")
    page.offline.label:SetPoint("LEFT", page.offline, "RIGHT", 2, 0)
    page.offline:SetScript("OnClick", function(self)
        BW.db.rosterHideOffline = (not self:GetChecked()) or nil
        page:Refresh()
    end)
    page.guildBtn = T:Button(page, "Guild window", 100, 22)
    page.guildBtn:SetPoint("TOPRIGHT", -4, -27)
    page.guildBtn:SetScript("OnClick", function() BW.Docs.OpenGuildWindow() end)
    page.guildBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Blizzard's guild window")
        GameTooltip:AddLine("Promote, demote, remove and other guild tools.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    page.guildBtn:SetScript("OnLeave", GameTooltip_Hide)
    page.refreshBtn = T:Button(page, "Refresh", 70, 22)
    page.refreshBtn:SetPoint("RIGHT", page.guildBtn, "LEFT", -6, 0)
    page.refreshBtn:SetScript("OnClick", function()
        RS.lastRequest = 0
        RequestRoster()
        page:Refresh()
    end)

    -- column headers
    local hdr = CreateFrame("Frame", nil, page)
    hdr:SetPoint("TOPLEFT", 0, -58)
    hdr:SetPoint("RIGHT", page, "RIGHT", -26, 0)
    hdr:SetHeight(18)
    local hbg = hdr:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(1, 1, 1, 0.06)
    hdr.cells = {}
    for _, c in ipairs(COLS) do
        local b = CreateFrame("Button", nil, hdr)
        b:SetHeight(18)
        b.text = Label(b, c.title, "GameFontNormalSmall")
        b.text:SetPoint("LEFT", 0, 0)
        b.text:SetWordWrap(false)
        if c.sort then
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.1)
            b:SetScript("OnClick", function()
                if sortState.key == c.key then sortState.desc = not sortState.desc
                else sortState.key, sortState.desc = c.key, false end
                page:Refresh()
            end)
        end
        hdr.cells[c.key] = b
    end

    -- the list
    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -78)
    scroll:SetPoint("BOTTOMRIGHT", -26, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(_, w)
        child:SetWidth(w)
        if page:IsVisible() then page:Refresh() end
    end)
    page.rows = {}

    function page:Refresh()
        local member = not BW:IsOfficer()
        self.myRank:SetShown(member)
        self.offline:ClearAllPoints()
        self.offline:SetPoint("LEFT", member and self.myRank or self.search, "RIGHT", 10, 0)
        if not IsInGuild() then
            self.count:SetText("Join a guild to see the roster.")
            for _, row in ipairs(self.rows) do row:Hide() end
            return
        end
        RequestRoster()
        self.offline:SetChecked(not BW.db.rosterHideOffline)
        local hideOffline = BW.db.rosterHideOffline

        -- gather
        local q = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local entries, total, online = {}, 0, 0
        for name, r in pairs(BW.roster) do
            total = total + 1
            if r.online then online = online + 1 end
            if r.online or not hideOffline then
                local profs = ProfList(name)
                local keep = true
                if q ~= "" then
                    local hay = { name, r.rankName, ClassName(r), r.zone, r.note }
                    for _, p in ipairs(profs) do hay[#hay + 1] = p.prof end
                    for i2 = 1, #hay do hay[i2] = tostring(hay[i2] or "") end
                    keep = table.concat(hay, " "):lower():find(q, 1, true) ~= nil
                end
                if keep then
                    entries[#entries + 1] = {
                        name = name, r = r, online = r.online, classFile = r.classFile,
                        profs = profs, profText = ProfIcons(profs),
                    }
                end
            end
        end
        table.sort(entries, function(a, b)
            local va, vb = SortValue(sortState.key, a), SortValue(sortState.key, b)
            if va ~= vb then
                if sortState.desc then return va > vb end
                return va < vb
            end
            return a.name:lower() < b.name:lower()
        end)
        self.count:SetText(string.format("%d online / %d members%s", online, total,
            #entries ~= total and ("  -  showing " .. #entries) or ""))

        -- layout
        local width = scroll:GetWidth()
        if not width or width < 50 then width = (self:GetWidth() or 730) - 26 end
        local layout = ComputeLayout(width)
        local shown = {}
        for _, l in ipairs(layout) do shown[l.col.key] = l end
        for _, c in ipairs(COLS) do
            local b, l = hdr.cells[c.key], shown[c.key]
            if l then
                b:ClearAllPoints()
                b:SetPoint("LEFT", hdr, "LEFT", l.x + (c.key == "name" and 20 or 0), 0)
                b:SetWidth(l.w - (c.key == "name" and 20 or 0))
                b.text:SetWidth(l.w - (c.key == "name" and 20 or 0) - 2)
                local arrow = ""
                if sortState.key == c.key then arrow = sortState.desc and "  v" or "  ^" end
                b.text:SetText(c.title .. arrow)
                b:Show()
            else
                b:Hide()
            end
        end

        -- rows
        local n = math.min(#entries, MAX_ROWS)
        for i = 1, n do
            local e = entries[i]
            local row = self.rows[i]
            if not row then
                row = NewRow(child, i)
                self.rows[i] = row
            end
            SetClassIcon(row.icon, e.classFile)
            row.icon:SetDesaturated(not e.online)
            for _, c in ipairs(COLS) do
                local fs, l = row.cells[c.key], shown[c.key]
                if l then
                    local off = c.key == "name" and 20 or 0
                    fs:ClearAllPoints()
                    fs:SetPoint("LEFT", row, "LEFT", l.x + off, 0)
                    fs:SetWidth(l.w - off)
                    fs:SetText(CELL[c.key](e))
                    fs:Show()
                else
                    fs:Hide()
                end
            end
            row:SetScript("OnClick", function(_, button)
                if button == "RightButton" then Whisper(e.name) else RS:OpenMember(e.name) end
            end)
            row:SetScript("OnEnter", function(self) RowTooltip(self, e) end)
            row:SetScript("OnLeave", GameTooltip_Hide)
            row:Show()
        end
        for i = n + 1, #self.rows do self.rows[i]:Hide() end
        child:SetHeight(math.max(1, n * ROW_H))
    end
end
