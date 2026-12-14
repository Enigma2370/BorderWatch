-- Border Watch: Roster page and member pop-out.
--
-- A rebuild of Blizzard's guild roster (name, level, class, rank, zone, note,
-- last online) with sorting, search and an offline toggle. Click a member to
-- open the pop-out: the details Blizzard's own member window shows, plus
-- their Border Watch professions, their Player notes (the same notes as the
-- Promotions tab) and a TRP Profile button for Total RP 3.
--
-- What can and can't be done from an addon:
--   Works here:   viewing everything, whisper, invite, opening the TRP3
--                 profile, and Player notes (add / delete, officers only).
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
-- The pop-out
---------------------------------------------------------------------------
local MAX_PROF_ROWS = 7

-- A read-only boxed line (Blizzard's public and officer notes).
local function NoteField(f, y, caption)
    local T = BW.Theme
    local cap = Label(f, caption, "GameFontNormalSmall")
    cap:SetPoint("TOPLEFT", 18, y)
    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    T:Panel(box, 0.6)
    box:SetPoint("TOPLEFT", 16, y - 16)
    box:SetPoint("TOPRIGHT", -16, y - 16)
    box:SetHeight(24)
    local text = Label(box, "", "GameFontHighlightSmall")
    text:SetPoint("LEFT", 8, 0)
    text:SetPoint("RIGHT", -8, 0)
    text:SetWordWrap(false)
    return { caption = cap, box = box, text = text }
end

local function ProfRow(f, i, y)
    local T = BW.Theme
    local r = CreateFrame("Button", nil, f)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 16, y - (i - 1) * ROW_H)
    r:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW_H - 4, ROW_H - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.open = T:Button(r, "Open", 50, ROW_H - 4)
    r.open:SetPoint("RIGHT", -2, 0)
    r.text = Label(r, "", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.text:SetPoint("RIGHT", r.open, "LEFT", -4, 0)
    r.text:SetWordWrap(false)
    return r
end

function RS:MemberFrame()
    if self.mf then return self.mf end
    local T, TRP, P = BW.Theme, BW.TRP3, BW.Professions
    local f = CreateFrame("Frame", "BorderWatchMemberFrame", UIParent, "BackdropTemplate")
    T:Panel(f, 0.97, true)
    f:SetSize(420, 730)
    f:SetPoint("CENTER", UIParent, "CENTER", 600, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "BorderWatchMemberFrame")
    BW.UI:Scaled(f)

    -- header
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(40, 40)
    f.icon:SetPoint("TOPLEFT", 16, -14)
    f.name = Label(f, "", "GameFontNormalLarge")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -1)
    f.name:SetWidth(250)
    f.name:SetWordWrap(false)
    f.sub = Label(f, "", "GameFontHighlightSmall")
    f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
    f.sub:SetWidth(280)
    f.sub:SetWordWrap(false)
    f.where = Label(f, "", "GameFontDisableSmall")
    f.where:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -2)
    f.where:SetWidth(280)
    f.where:SetWordWrap(false)
    local close = T:Button(f, "Close", 60, 22)
    close:SetPoint("TOPRIGHT", -12, -12)
    close:SetScript("OnClick", function() f:Hide() end)

    -- actions
    local function Tip(btn, fn)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            fn(GameTooltip)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", GameTooltip_Hide)
    end
    f.whisper = T:Button(f, "Whisper", 80, 22)
    f.whisper:SetPoint("TOPLEFT", 16, -68)
    f.whisper:SetScript("OnClick", function() Whisper(f.member) end)
    f.invite = T:Button(f, "Invite", 80, 22)
    f.invite:SetPoint("LEFT", f.whisper, "RIGHT", 6, 0)
    f.invite:SetScript("OnClick", function() Invite(f.member) end)
    f.rp = T:Button(f, "TRP Profile", 100, 22)
    f.rp:SetPoint("LEFT", f.invite, "RIGHT", 6, 0)
    f.rp:SetScript("OnClick", function()
        if f.rpMode == "open" then TRP:Open(f.member) elseif f.rpMode == "request" then TRP:Request(f.member) end
    end)
    Tip(f.rp, function(tt)
        tt:AddLine("Total RP 3")
        tt:AddLine(f.rpTip or "", 0.8, 0.8, 0.8, true)
    end)
    f.guildBtn = T:Button(f, "Guild window", 100, 22)
    f.guildBtn:SetPoint("LEFT", f.rp, "RIGHT", 6, 0)
    f.guildBtn:SetScript("OnClick", function() BW.Docs.OpenGuildWindow() end)
    Tip(f.guildBtn, function(tt)
        tt:AddLine("Blizzard's guild window")
        tt:AddLine("Promote, demote and remove members.", 0.8, 0.8, 0.8, true)
    end)

    -- Blizzard's notes (read only: the game doesn't let addons change them)
    f.pub = NoteField(f, -100, "Public note")
    f.off = NoteField(f, -148, "Officer note")

    -- Total RP 3
    f.rpHead = Label(f, "Roleplay  |cff888888Total RP 3|r", "GameFontNormal")
    f.rpHead:SetPoint("TOPLEFT", 18, -198)
    local rpBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    T:Panel(rpBox, 0.35)
    rpBox:SetPoint("TOPLEFT", 16, -216)
    rpBox:SetPoint("TOPRIGHT", -16, -216)
    rpBox:SetHeight(150)
    f.rpBox = rpBox
    f.rpIcon = rpBox:CreateTexture(nil, "ARTWORK")
    f.rpIcon:SetSize(34, 34)
    f.rpIcon:SetPoint("TOPLEFT", 8, -8)
    f.rpName = Label(rpBox, "", "GameFontNormal")
    f.rpName:SetPoint("TOPLEFT", f.rpIcon, "TOPRIGHT", 8, -1)
    f.rpName:SetWidth(330)
    f.rpName:SetWordWrap(false)
    f.rpTitle = Label(rpBox, "", "GameFontDisableSmall")
    f.rpTitle:SetPoint("TOPLEFT", f.rpName, "BOTTOMLEFT", 0, -2)
    f.rpTitle:SetWidth(330)
    f.rpTitle:SetWordWrap(false)
    f.rpBody = Label(rpBox, "", "GameFontHighlightSmall")
    f.rpBody:SetPoint("TOPLEFT", 10, -48)
    f.rpBody:SetWidth(374)
    f.rpBody:SetJustifyV("TOP")
    f.rpBody:SetWordWrap(true)
    f.rpReq = T:Button(rpBox, "Request profile", 130, 22)
    f.rpReq:SetPoint("BOTTOM", 0, 10)
    f.rpReq:SetScript("OnClick", function() TRP:Request(f.member) end)

    -- professions (Border Watch data)
    f.profHead = Label(f, "Professions  |cff888888Border Watch|r", "GameFontNormal")
    f.profHead:SetPoint("TOPLEFT", 18, -376)
    f.profMeta = Label(f, "", "GameFontDisableSmall")
    f.profMeta:SetPoint("TOPRIGHT", -18, -378)
    f.profMeta:SetJustifyH("RIGHT")
    f.profRows = {}
    for i = 1, MAX_PROF_ROWS do f.profRows[i] = ProfRow(f, i, -396) end
    f.profEmpty = Label(f, "", "GameFontDisableSmall")
    f.profEmpty:SetPoint("TOPLEFT", 18, -400)
    f.profEmpty:SetWidth(384)
    f.profEmpty:SetWordWrap(true)

    -- Player notes (Border Watch's own notes, shared with the Promotions tab)
    local N = BW.Notes
    local PN_TOP = -548
    f.pnHead = Label(f, "Player notes", "GameFontNormal")
    f.pnHead:SetPoint("TOPLEFT", 18, PN_TOP)
    f.pnAll = T:Button(f, "Open window", 100, 18)
    f.pnAll:SetPoint("TOPRIGHT", -16, PN_TOP + 3)
    f.pnAll:SetScript("OnClick", function() if f.member and BW.UI.OpenNotes then BW.UI.OpenNotes(f.member) end end)
    -- strikes (Officers tab), officers only like the notes
    f.skBtn = T:Button(f, "Strikes", 90, 18)
    f.skBtn:SetPoint("RIGHT", f.pnAll, "LEFT", -6, 0)
    f.skBtn:SetScript("OnClick", function() if f.member and BW.OfficerUI then BW.OfficerUI:OpenStrikes(f.member) end end)
    local pnBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    T:Panel(pnBox, 0.35)
    pnBox:SetPoint("TOPLEFT", 16, PN_TOP - 18)
    pnBox:SetPoint("TOPRIGHT", -16, PN_TOP - 18)
    pnBox:SetHeight(92)
    f.pnBox = pnBox
    local pnScroll = CreateFrame("ScrollFrame", nil, pnBox, "UIPanelScrollFrameTemplate")
    pnScroll:SetPoint("TOPLEFT", 4, -4)
    pnScroll:SetPoint("BOTTOMRIGHT", -24, 4)
    local pnChild = CreateFrame("Frame", nil, pnScroll)
    pnChild:SetSize(1, 1)
    pnScroll:SetScrollChild(pnChild)
    pnScroll:SetScript("OnSizeChanged", function(_, w) pnChild:SetWidth(w) end)
    f.pnChild, f.pnCards = pnChild, {}
    f.pnEmpty = Label(pnBox, "", "GameFontDisableSmall")
    f.pnEmpty:SetPoint("TOPLEFT", 10, -10)
    local addBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    T:Panel(addBox, 0.6)
    addBox:SetPoint("TOPLEFT", 16, PN_TOP - 116)
    addBox:SetPoint("TOPRIGHT", -88, PN_TOP - 116)
    addBox:SetHeight(46)
    local pnEdit = CreateFrame("EditBox", nil, addBox)
    pnEdit:SetMultiLine(true)
    pnEdit:SetAutoFocus(false)
    pnEdit:SetFontObject(ChatFontNormal)
    pnEdit:SetMaxLetters(N.MAX_LEN)
    pnEdit:SetPoint("TOPLEFT", 6, -5)
    pnEdit:SetPoint("BOTTOMRIGHT", -6, 5)
    pnEdit:SetScript("OnEscapePressed", pnEdit.ClearFocus)
    addBox:EnableMouse(true)
    addBox:SetScript("OnMouseDown", function() pnEdit:SetFocus() end)
    f.pnEdit, f.pnAddBox = pnEdit, addBox
    f.pnAdd = T:Button(f, "Add note", 66, 46)
    f.pnAdd:SetPoint("TOPRIGHT", -16, PN_TOP - 116)
    f.pnAdd:SetScript("OnClick", function()
        local text = pnEdit:GetText()
        if f.member and text and text:match("%S") then
            N:Add(f.member, text)
            pnEdit:SetText("")
            pnEdit:ClearFocus()
        end
    end)
    f.pnParts = { f.pnHead, f.pnAll, f.skBtn, pnBox, addBox, f.pnAdd }

    function f:RefreshNotes()
        if not self:IsShown() then return end
        local officer = BW:IsOfficer()
        for _, w in ipairs(self.pnParts) do w:SetShown(officer) end
        self:SetHeight(officer and 730 or 560)
        if not officer or not self.member then return end
        local notes = N:For(self.member)
        self.pnHead:SetText("Player notes  |cff888888(" .. #notes .. ")|r")
        local D = BW.Discipline
        if D then
            local n, limit = D:Count(self.member), D:Limit()
            self.skBtn:SetText(string.format("Strikes %s%d/%d|r", n >= limit and "|cffff5050" or (n > 0 and "|cffffd100" or ""), n, limit))
        end
        local y = 0
        for i, n in ipairs(notes) do
            local c = self.pnCards[i]
            if not c then
                c = CreateFrame("Frame", nil, self.pnChild, "BackdropTemplate")
                T:Panel(c, 0.35)
                c.meta = Label(c, "", "GameFontDisableSmall")
                c.meta:SetPoint("TOPLEFT", 6, -4)
                c.text = Label(c, "", "GameFontHighlightSmall")
                c.text:SetPoint("TOPLEFT", 6, -18)
                c.text:SetWordWrap(true)
                c.del = T:Button(c, "Delete", 50, 16)
                c.del:SetPoint("TOPRIGHT", -4, -3)
                self.pnCards[i] = c
            end
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, -y)
            c:SetPoint("RIGHT", self.pnChild, "RIGHT")
            c.text:SetWidth(math.max(100, (self.pnChild:GetWidth() or 340) - 12))
            c.meta:SetText(BW:ColorName(n.by or "?"):gsub("|T.-|t", "") .. "  |cff888888" .. date("%m/%d/%Y %I:%M %p", n.t) .. "|r")
            c.text:SetText(Esc(n.text))
            local h = (c.text:GetStringHeight() or 12) + 24
            c:SetHeight(h)
            c.del:SetScript("OnClick", function() N:Delete(self.member, n.id) end)
            c:Show()
            y = y + h + 4
        end
        for i = #notes + 1, #self.pnCards do self.pnCards[i]:Hide() end
        self.pnChild:SetHeight(math.max(1, y))
        self.pnEmpty:SetText(#notes == 0 and "No notes yet. Type one below and press Add note." or "")
    end

    function f:Refresh()
        if not self:IsShown() or not self.member then return end
        local name = self.member
        local r = BW.roster[name]
        local online = r and r.online

        -- header
        if r then
            SetClassIcon(self.icon, r.classFile)
            self.name:SetText(ClassColored(r.classFile, BW:Short(name)))
            self.sub:SetText(string.format("Level %s %s  -  %s", tostring(r.level or "?"), ClassName(r), tostring(r.rankName or "?")))
            if online then
                self.where:SetText("|cff40ff40Online|r" .. (r.zone and r.zone ~= "" and ("  -  " .. Esc(r.zone)) or ""))
            else
                self.where:SetText("Offline" .. (r.lastOnline and ("  -  last seen " .. BW.Ago(r.lastOnline)) or ""))
            end
        else
            SetClassIcon(self.icon, nil)
            self.name:SetText(BW:Short(name))
            self.sub:SetText(Grey("Not in the guild roster right now"))
            self.where:SetText("")
        end

        -- actions
        local isMe = name == BW:Me()
        self.whisper:SetEnabled(online and not isMe and true or false)
        self.invite:SetEnabled(online and not isMe and true or false)
        if not TRP:Available() then
            self.rpMode, self.rpTip = nil, "Total RP 3 isn't installed. With it, guild members' roleplay profiles open from here."
            self.rp:SetText("TRP Profile"); self.rp:SetEnabled(false)
        elseif TRP:UnitID(name) then
            self.rpMode, self.rpTip = "open", "Open their profile in Total RP 3."
            self.rp:SetText("TRP Profile"); self.rp:SetEnabled(true)
        elseif online and not isMe and TRP:CanRequest() then
            self.rpMode, self.rpTip = "request", "You haven't seen a profile for them yet. Ask them for it."
            self.rp:SetText("Request TRP"); self.rp:SetEnabled(true)
        else
            self.rpMode, self.rpTip = nil, "No Total RP 3 profile seen for them yet. Profiles arrive when you're near them while they're online."
            self.rp:SetText("TRP Profile"); self.rp:SetEnabled(false)
        end

        -- Blizzard's notes (read only)
        self.pub.text:SetText(r and r.note and r.note ~= "" and Esc(r.note) or Grey("(none)"))
        local canSee = r and CanViewOfficer() or false
        for _, w in ipairs({ self.off.caption, self.off.box }) do w:SetShown(canSee) end
        if canSee then self.off.text:SetText(r.officerNote and r.officerNote ~= "" and Esc(r.officerNote) or Grey("(none)")) end
        self:RefreshNotes()

        -- Total RP 3
        local info = TRP:Available() and TRP:Info(name) or nil
        self.rpReq:Hide()
        if not TRP:Available() then
            self.rpIcon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
            self.rpName:SetText(Grey("Total RP 3 not installed"))
            self.rpTitle:SetText("")
            self.rpBody:SetText(Grey("Install Total RP 3 to see roleplay profiles here."))
        elseif not info then
            self.rpIcon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
            self.rpName:SetText(Grey("No profile seen yet"))
            self.rpTitle:SetText("")
            self.rpBody:SetText(Grey("Total RP 3 shares profiles between players who are near each other. "
                .. "Get close to " .. Esc(BW:Short(name)) .. " or ask for it."))
            self.rpReq:SetShown(self.rpMode == "request")
        else
            TRP:SetIcon(self.rpIcon, info)
            self.rpName:SetText(TRP.ColoredName(info) or Grey("Profile has no name"))
            self.rpTitle:SetText(info.title or "")
            local lines = {}
            local st = {}
            if info.status then st[#st + 1] = info.status == "IC" and "|cff40ff40In character|r" or "|cffaaaaaaOut of character|r" end
            if info.xp then st[#st + 1] = info.xp end
            if #st > 0 then lines[#lines + 1] = table.concat(st, "  -  ") end
            local who = {}
            if info.race then who[#who + 1] = info.race end
            if info.class then who[#who + 1] = info.class end
            if info.age then who[#who + 1] = "Age " .. info.age end
            if #who > 0 then lines[#lines + 1] = table.concat(who, "  ") end
            if info.residence then lines[#lines + 1] = "|cffffd100Lives in|r " .. info.residence end
            if info.currently then lines[#lines + 1] = "|cffffd100Currently|r " .. info.currently end
            if info.ooc then lines[#lines + 1] = "|cffffd100OOC|r " .. info.ooc end
            if info.about then lines[#lines + 1] = "|cffffd100About|r " .. info.about end
            if #lines == 0 then lines[1] = Grey("Nothing filled in on their profile.") end
            self.rpBody:SetText(table.concat(lines, "\n"))
        end

        -- professions
        local list, updated = ProfList(name)
        self.profMeta:SetText(updated and ("Updated " .. BW.Ago(updated)) or "")
        for i, row in ipairs(self.profRows) do
            local p = list[i]
            if p then
                local maxed = p.max > 0 and p.skill >= p.max
                row.icon:SetTexture(P.ProfIcon(p.prof))
                row.text:SetText(string.format("|cffffd100%s|r   %s%d|r/%d   %s", p.prof,
                    maxed and "|cff40ff40" or "|cffffffff", p.skill, p.max,
                    Grey(#p.recipes > 0 and (#p.recipes .. " recipes") or "recipes not shared yet")))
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
                        GameTooltip:AddLine("They need to open this profession once with Border Watch installed.", 1, 0.5, 0.5, true)
                    else
                        local names = {}
                        for _, id in ipairs(p.recipes) do names[#names + 1] = P.RecipeName(id) end
                        table.sort(names)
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
        if #list == 0 then
            self.profEmpty:SetText(Grey("No profession data for " .. BW:Short(name) .. " yet. They need Border Watch, "
                .. "and to open each profession window once."))
        else
            self.profEmpty:SetText("")
        end
    end

    BW:Listen("ROSTER_CHANGED", function() f:Refresh() end)
    BW:Listen("PROFS_CHANGED", function() f:Refresh() end)
    BW:Listen("TRP3_CHANGED", function() f:Refresh() end)
    BW:Listen("NOTES_CHANGED", function() f:RefreshNotes() end)
    BW:Listen("STRIKES_CHANGED", function() f:RefreshNotes() end)
    f:SetScript("OnShow", function() f:Refresh() end)
    self.mf = f
    return f
end

-- Open the pop-out for a member (from the Roster page or the Home roster).
function RS:OpenMember(name)
    if not name then return end
    name = BW:NormalizeName(name) or name
    local f = self:MemberFrame()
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
    if BW.TRP3:Available() then BW.TRP3:AddTooltip(tt, e.name) end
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
        BW.TRP3:Invalidate()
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
