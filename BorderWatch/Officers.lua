-- Border Watch: Officers tab (Centurions and up).
--   Recruitment:  Shouts (recruitment posts, built by UI.lua) and Welcome
--                 (the messages offered when someone joins the guild)
--   Promotions:   built by UI.lua, shown here
--   Rulebreakers: rule strikes per member (at the limit: remove +
--                 blacklist) and players who must not rejoin
-- Data and syncing live in Discipline.lua and Welcome.lua.
local _, BW = ...
local O = BW:NewModule("OfficerUI")

local GOLD, GREY, RED = "|cffffd100", "|cff888888", "|cffff5050"

local function Lib() return BW.UI.lib end
local function Label(parent, text, font) return Lib().Label(parent, text, font) end

local function Esc(s) return (tostring(s or ""):gsub("|", "||")) end

local function Input(parent, w, maxLetters)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(w, 20)
    eb:SetAutoFocus(false)
    if maxLetters then eb:SetMaxLetters(maxLetters) end
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    return eb
end

-- A small movable dialog window.
local function Dialog(name, w, h, title)
    local T = BW.Theme
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    T:Panel(f, 0.97, true)
    f:SetSize(w, h)
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, name)
    BW.UI:Scaled(f)
    f.title = Label(f, title or "", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 16, -14)
    f.title:SetWidth(w - 32)
    f.title:SetWordWrap(false)
    f.close = T:Button(f, "Close", 70, 22)
    f.close:SetPoint("BOTTOMRIGHT", -14, 12)
    f.close:SetScript("OnClick", function() f:Hide() end)
    return f
end

local function MemberLine(name)
    local r = BW.roster[name]
    if r then
        return string.format("%s  %s%s, level %s|r", BW:ColorName(name), GREY, r.rankName or "?", r.level or "?")
    end
    return BW:Short(name) .. "  " .. GREY .. "(not in the guild right now)|r"
end

---------------------------------------------------------------------------
-- Add a strike
---------------------------------------------------------------------------
local strikeDlg
function O:AddStrike(member)
    local D = BW.Discipline
    if not strikeDlg then
        local f = Dialog("BorderWatchStrikeDialog", 460, 230, "Add a strike")
        local l1 = Label(f, "Member:", "GameFontHighlight")
        l1:SetPoint("TOPLEFT", 18, -50)
        f.who = Input(f, 200, 60)
        f.who:SetPoint("LEFT", l1, "RIGHT", 14, 0)
        f.whoInfo = Label(f, "", "GameFontHighlightSmall")
        f.whoInfo:SetPoint("TOPLEFT", 18, -74)
        f.whoInfo:SetWidth(420)
        f.whoInfo:SetWordWrap(false)
        function f.UpdateWho()
            local txt = f.who:GetText()
            if txt:match("%S") then
                local n = BW:NormalizeName(txt)
                local count = n and D:Count(n) or 0
                f.whoInfo:SetText(MemberLine(n or txt) .. (count > 0 and ("   " .. RED .. count .. "/" .. D:Limit() .. " strikes already|r") or ""))
            else
                f.whoInfo:SetText(GREY .. "Type a member's name.|r")
            end
        end
        f.who:SetScript("OnTextChanged", f.UpdateWho)
        local l2 = Label(f, "Rule:", "GameFontHighlight")
        l2:SetPoint("TOPLEFT", 18, -104)
        f.rule = "Other"
        f.ruleDD = Lib().Dropdown(f, 320, function() return f.rule end, function(v) f.rule = v; f.ruleDD:Refresh() end,
            function() return D:Rules() end)
        f.ruleDD:SetPoint("LEFT", l2, "RIGHT", 34, 0)
        local l3 = Label(f, "What happened:", "GameFontHighlight")
        l3:SetPoint("TOPLEFT", 18, -140)
        f.reason = Input(f, 300, D.MAX_REASON)
        f.reason:SetPoint("LEFT", l3, "RIGHT", 14, 0)
        f.add = BW.Theme:Button(f, "Add strike", 110, 22)
        f.add:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
        f.add:SetScript("OnClick", function()
            local who = f.who:GetText()
            if not who:match("%S") then BW:Print("Type the member's name.") return end
            if not f.reason:GetText():match("%S") then BW:Print("Say what happened (a few words is fine).") return end
            local name = BW:NormalizeName(who) or who
            local n = D:AddStrike(name, f.rule ~= "Other" and f.rule or nil, f.reason:GetText())
            if n then
                BW:Print(string.format("Strike added: %s now has %d/%d.", BW:Short(name), n, D:Limit()))
                f:Hide()
                if n >= D:Limit() then O:Enforce(name) end
            end
        end)
        f.reason:SetScript("OnEnterPressed", function() f.add:Click() end)
        strikeDlg = f
    end
    local f = strikeDlg
    f.rule = "Other"
    f.ruleDD:Refresh()
    f.who:SetText(member and BW:Short(member) or "")
    f.UpdateWho()
    f.reason:SetText("")
    f:Show()
    if member then f.reason:SetFocus() else f.who:SetFocus() end
end

---------------------------------------------------------------------------
-- At the strike limit: remove from the guild and blacklist
---------------------------------------------------------------------------
local enforceDlg
function O:Enforce(member)
    local D = BW.Discipline
    if not enforceDlg then
        local f = Dialog("BorderWatchEnforceDialog", 460, 200, "Strike limit reached")
        f.text = Label(f, "", "GameFontHighlight")
        f.text:SetPoint("TOPLEFT", 18, -46)
        f.text:SetWidth(424)
        f.text:SetWordWrap(true)
        f.remove = BW.Theme:Button(f, "Remove + blacklist", 150, 22)
        f.remove:SetPoint("BOTTOMLEFT", 14, 12)
        f.black = BW.Theme:Button(f, "Blacklist only", 110, 22)
        f.black:SetPoint("LEFT", f.remove, "RIGHT", 6, 0)
        f.close:SetText("Later")
        enforceDlg = f
    end
    local f = enforceDlg
    local strikes = D:StrikesFor(member)
    local reasons = {}
    for _, s in ipairs(strikes) do reasons[#reasons + 1] = s.reason ~= "" and s.reason or (s.rule or "strike") end
    local reason = string.format("%d strikes: %s", #strikes, table.concat(reasons, "; "))
    local inGuild = BW.roster[member] ~= nil
    f.text:SetText(string.format("%s has %s%d/%d strikes|r.\n\nGuild rules: breaking a rule for the third time means removal from the guild and the blacklist.\n\n%s",
        BW:ColorName(member), RED, #strikes, D:Limit(),
        inGuild and (GREY .. "Remove + blacklist removes them from the guild (as if you typed /gremove) and adds them to the blacklist.|r")
            or (GREY .. "They aren't in the guild right now, so only the blacklist applies.|r")))
    f.remove:SetShown(inGuild)
    f.remove:SetScript("OnClick", function() BW:Print("Can't do that in combat.") end)
    f.remove:SetScript("OnEnter", function(self)
        BW.Secure:Attach(self, D.RemoveMacro(member), function()
            D:AddBlacklist(member, reason)
            BW:Print(BW:Short(member) .. " was removed from the guild and blacklisted.")
            f:Hide()
        end, function(tt)
            tt:AddLine("Remove " .. BW:Short(member) .. " from the guild")
            tt:AddLine("and add them to the blacklist.", 0.8, 0.8, 0.8)
        end)
    end)
    f.black:SetScript("OnClick", function()
        D:AddBlacklist(member, reason)
        BW:Print(BW:Short(member) .. " was added to the blacklist.")
        f:Hide()
    end)
    f:Show()
end

---------------------------------------------------------------------------
-- One member's strikes
---------------------------------------------------------------------------
local memberWin
function O:OpenStrikes(member)
    local D = BW.Discipline
    if not memberWin then
        local f = Dialog("BorderWatchStrikesFrame", 520, 300, "")
        f.info = Label(f, "", "GameFontHighlightSmall")
        f.info:SetPoint("TOPLEFT", 16, -38)
        f.list = Lib().MakeList(f, 22)
        f.list.scroll:SetPoint("TOPLEFT", 14, -58)
        f.list.scroll:SetPoint("BOTTOMRIGHT", -36, 44)
        f.add = BW.Theme:Button(f, "Add strike", 100, 22)
        f.add:SetPoint("BOTTOMLEFT", 14, 12)
        f.enforce = BW.Theme:Button(f, "Remove / blacklist", 140, 22)
        f.enforce:SetPoint("LEFT", f.add, "RIGHT", 6, 0)
        function f:Refresh()
            if not self:IsShown() or not self.member then return end
            local m = self.member
            local strikes = D:StrikesFor(m)
            local n, limit = #strikes, D:Limit()
            self.title:SetText(string.format("Strikes: %s  %s%d/%d|r", BW:Short(m), n >= limit and RED or GOLD, n, limit))
            local black = D:IsBlacklisted(m)
            self.info:SetText(MemberLine(m) .. (black and ("   " .. RED .. "on the blacklist|r") or ""))
            local data = {}
            for i, s in ipairs(strikes) do
                data[#data + 1] = {
                    text = string.format("%s%d.|r %s%s|r  %s  %s(%s, %s)|r", GOLD, i, GREY, s.rule or "Other", Esc(s.reason),
                        GREY, BW:Short(s.by or "?"), date("%m/%d/%Y", s.t)),
                    buttons = { { label = "Remove", onClick = function() D:RemoveStrike(s.id) end } },
                    tooltip = function(tt)
                        tt:AddLine(s.rule or "Other")
                        tt:AddLine(Esc(s.reason), 1, 1, 1, true)
                        tt:AddLine("Added by " .. BW:Short(s.by or "?") .. " on " .. date("%m/%d/%Y %I:%M %p", s.t), 0.7, 0.7, 0.7)
                    end,
                }
            end
            if #data == 0 then data[1] = { text = GREY .. "No strikes.|r" } end
            self.list:SetData(data)
            self.add:SetScript("OnClick", function() O:AddStrike(m) end)
            self.enforce:SetShown(n >= limit and not black)
            self.enforce:SetScript("OnClick", function() O:Enforce(m) end)
        end
        f:SetScript("OnShow", f.Refresh)
        BW:Listen("STRIKES_CHANGED", function() f:Refresh() end)
        memberWin = f
    end
    memberWin.member = BW:NormalizeName(member) or member
    memberWin:Show()
    memberWin:Refresh()
end

---------------------------------------------------------------------------
-- Add to the blacklist by hand
---------------------------------------------------------------------------
local blackDlg
function O:AddBlacklist(name)
    local D = BW.Discipline
    if not blackDlg then
        local f = Dialog("BorderWatchBlacklistDialog", 460, 170, "Add to the blacklist")
        local l1 = Label(f, "Player:", "GameFontHighlight")
        l1:SetPoint("TOPLEFT", 18, -52)
        f.who = Input(f, 220, 60)
        f.who:SetPoint("LEFT", l1, "RIGHT", 14, 0)
        local l2 = Label(f, "Reason:", "GameFontHighlight")
        l2:SetPoint("TOPLEFT", 18, -88)
        f.reason = Input(f, 320, D.MAX_REASON)
        f.reason:SetPoint("LEFT", l2, "RIGHT", 10, 0)
        f.add = BW.Theme:Button(f, "Add", 90, 22)
        f.add:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
        f.add:SetScript("OnClick", function()
            local who = f.who:GetText()
            if not who:match("%S") then BW:Print("Type the player's name.") return end
            local e = D:AddBlacklist(who, f.reason:GetText())
            if e then BW:Print(BW:Short(e.name) .. " was added to the blacklist.") end
            f:Hide()
        end)
        f.reason:SetScript("OnEnterPressed", function() f.add:Click() end)
        blackDlg = f
    end
    blackDlg.who:SetText(name or "")
    blackDlg.reason:SetText("")
    blackDlg:Show()
    if name then blackDlg.reason:SetFocus() else blackDlg.who:SetFocus() end
end

StaticPopupDialogs["BORDERWATCH_UNBLACKLIST"] = {
    text = "Take %s off the blacklist?",
    button1 = "Remove",
    button2 = "Cancel",
    OnAccept = function(_, key) BW.Discipline:RemoveBlacklist(key) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

---------------------------------------------------------------------------
-- Welcome message editor
---------------------------------------------------------------------------
local editor
function O:EditWelcome(msg)
    local W = BW.Welcome
    if not editor then
        local f = Dialog("BorderWatchWelcomeEditor", 540, 220, "")
        local hint = Label(f, "{name} becomes the new member's name, {guild} the guild name. Posted in guild chat.", "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
        local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
        BW.Theme:Panel(box, 0.6)
        box:SetPoint("TOPLEFT", 14, -56)
        box:SetPoint("BOTTOMRIGHT", -14, 44)
        local eb = CreateFrame("EditBox", nil, box)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetMaxLetters(W.MAX_LEN)
        eb:SetPoint("TOPLEFT", 8, -8)
        eb:SetPoint("BOTTOMRIGHT", -8, 8)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        box:EnableMouse(true)
        box:SetScript("OnMouseDown", function() eb:SetFocus() end)
        f.eb = eb
        f.save = BW.Theme:Button(f, "Save", 90, 22)
        f.save:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
        f.close:SetText("Cancel")
        f.delete = BW.Theme:Button(f, "Delete", 90, 22)
        f.delete:SetPoint("BOTTOMLEFT", 14, 12)
        editor = f
    end
    editor.title:SetText(msg and "Edit welcome message" or "New welcome message")
    editor.eb:SetText(msg and msg.text or "Welcome to <{guild}>, {name}!")
    editor.delete:SetShown(msg ~= nil)
    editor.save:SetScript("OnClick", function()
        local text = editor.eb:GetText()
        if not text:match("%S") then BW:Print("The message is empty.") return end
        W:Save(msg and msg.id, text)
        editor:Hide()
    end)
    editor.delete:SetScript("OnClick", function()
        if msg then W:Delete(msg.id) end
        editor:Hide()
    end)
    editor:Show()
    editor.eb:SetFocus()
end

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------
local function Header(view, title, hint)
    local t = Label(view, title, "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 4, -2)
    local h = Label(view, hint, "GameFontDisableSmall")
    h:SetPoint("TOPLEFT", 4, -24)
    h:SetWidth(560)
    h:SetWordWrap(true)
    return t, h
end

local function ListBelow(view, top)
    local list = Lib().MakeList(view, 24)
    list.scroll:SetPoint("TOPLEFT", 0, top)
    list.scroll:SetPoint("BOTTOMRIGHT", -26, 0)
    return list
end

-- Strikes on top, the blacklist below.
local function BuildDiscipline(view)
    local D = BW.Discipline
    Header(view, "Strikes", "Rule strikes, private to officers. At " .. D:Limit()
        .. " strikes the member is removed from the guild and blacklisted (Guild Rules). Click a member to see or remove their strikes.")
    view.add = BW.Theme:Button(view, "+ Add strike", 120, 22)
    view.add:SetPoint("TOPRIGHT", -4, 0)
    view.add:SetScript("OnClick", function() O:AddStrike(nil) end)
    view.strikes = Lib().MakeList(view, 24)
    view.strikes.scroll:SetPoint("TOPLEFT", 0, -52)
    view.strikes.scroll:SetPoint("RIGHT", -26, 0)
    view.strikes.scroll:SetHeight(168)

    local bt = Label(view, "Blacklist", "GameFontNormalLarge")
    bt:SetPoint("TOPLEFT", 4, -232)
    local bh = Label(view, "Players who aren't welcome back. Officers are warned when one joins the guild, is invited, or is on the roster.", "GameFontDisableSmall")
    bh:SetPoint("TOPLEFT", 4, -254)
    bh:SetWidth(560)
    view.addBlack = BW.Theme:Button(view, "+ Add to blacklist", 140, 22)
    view.addBlack:SetPoint("TOPRIGHT", -4, -230)
    view.addBlack:SetScript("OnClick", function() O:AddBlacklist(nil) end)
    view.black = ListBelow(view, -276)

    function view:Refresh()
        local data, limit = {}, D:Limit()
        for _, e in ipairs(D:Members()) do
            local black = D:IsBlacklisted(e.member)
            local s = e.latest
            local buttons = { { label = "Open", onClick = function() O:OpenStrikes(e.member) end } }
            if e.count >= limit and not black then
                buttons[2] = { label = "Enforce", width = 70, onClick = function() O:Enforce(e.member) end }
            end
            data[#data + 1] = {
                text = string.format("%s  %s%d/%d|r%s   %slatest:|r %s %s(%s)|r", BW:ColorName(e.member),
                    e.count >= limit and RED or GOLD, e.count, limit, black and (RED .. "  blacklisted|r") or "",
                    GREY, Esc(s.reason), GREY, BW.Ago(s.t)),
                buttons = buttons,
                onClick = function() O:OpenStrikes(e.member) end,
            }
        end
        if #data == 0 then data[1] = { text = GREY .. "No strikes. Good guild!|r" } end
        self.strikes:SetData(data)

        data = {}
        for _, e in ipairs(D:BlacklistEntries()) do
            data[#data + 1] = {
                text = string.format("%s%s|r  %s  %s(added by %s, %s)|r", RED, Esc(e.name),
                    e.reason ~= "" and Esc(e.reason) or (GREY .. "no reason given|r"), GREY, BW:Short(e.by or "?"), date("%m/%d/%Y", e.t)),
                buttons = { { label = "Remove", onClick = function()
                    StaticPopup_Show("BORDERWATCH_UNBLACKLIST", Esc(e.name), nil, e.key)
                end } },
            }
        end
        if #data == 0 then data[1] = { text = GREY .. "Nobody is on the blacklist.|r" } end
        self.black:SetData(data)
    end
end

local function BuildWelcome(view)
    local W = BW.Welcome
    Header(view, "Welcome messages", "When someone joins, officers get a popup to welcome them in guild chat with the next message. Once one officer has, the popup closes for everyone. {name} = the new member.")
    view.add = BW.Theme:Button(view, "+ New message", 130, 22)
    view.add:SetPoint("TOPRIGHT", -4, 0)
    view.add:SetScript("OnClick", function() O:EditWelcome(nil) end)
    view.tick = CreateFrame("CheckButton", nil, view, "UICheckButtonTemplate")
    view.tick:SetSize(24, 24)
    view.tick:SetPoint("TOPLEFT", 0, -46)
    view.tickLabel = Label(view, "Show me the welcome popup when someone joins", "GameFontHighlightSmall")
    view.tickLabel:SetPoint("LEFT", view.tick, "RIGHT", 2, 0)
    view.tick:SetScript("OnClick", function(self) W:Settings().enabled = self:GetChecked() and true or false end)
    view.list = ListBelow(view, -76)
    function view:Refresh()
        self.tick:SetChecked(W:Settings().enabled)
        local data = {}
        local nextMsg = W:NextMessage()
        for i, m in ipairs(W:Messages()) do
            local isNext = nextMsg and m.id == nextMsg.id
            data[#data + 1] = {
                text = string.format("%s%d.|r %s%s", isNext and "|cff4fc3f7" or GOLD, i, Esc(W.Format(m.text, "Newbie")),
                    isNext and (GREY .. "  (next)|r") or ""),
                buttons = {
                    { label = "Delete", onClick = function() W:Delete(m.id) end },
                    { label = "Edit", onClick = function() O:EditWelcome(m) end },
                },
                tooltip = function(tt)
                    tt:AddLine("Welcome message " .. i)
                    tt:AddLine(Esc(m.text), 1, 1, 1, true)
                    if m.by and (m.u or 0) > 0 then
                        tt:AddLine("Edited by " .. BW:Short(m.by) .. " on " .. date("%m/%d/%Y", m.u), 0.7, 0.7, 0.7)
                    end
                end,
            }
        end
        if #data == 0 then data[1] = { text = GREY .. "No welcome messages. Add one with + New message.|r" } end
        self.list:SetData(data)
    end
end

-- Recruitment: Shouts (recruitment posts) and Welcome (new members), one
-- section with a switch at the top.
local function BuildRecruitment(view)
    local L = Lib()
    local parts, btns, current = {}, {}, "shouts"
    local defs = {
        { key = "shouts", label = "Shouts", build = function(v) L.BuildRecruit(v) end },
        { key = "welcome", label = "Welcome", build = BuildWelcome },
    }
    for i, def in ipairs(defs) do
        local b = BW.Theme:Button(view, def.label, 110, 20)
        b:SetPoint("TOPLEFT", (i - 1) * 114, 0)
        b:SetScript("OnClick", function() current = def.key; view:Refresh() end)
        btns[def.key] = b
        local v = CreateFrame("Frame", nil, view)
        v:SetPoint("TOPLEFT", 0, -26)
        v:SetPoint("BOTTOMRIGHT")
        v:Hide()
        def.build(v)
        parts[def.key] = v
    end
    view.parts, view.btns = parts, btns
    function view:ShowPart(key) if parts[key] then current = key; view:Refresh() end end
    function view:Refresh()
        for _, def in ipairs(defs) do
            BW.Theme:SetSelected(btns[def.key], def.key == current)
            parts[def.key]:SetShown(def.key == current)
        end
        parts[current]:Refresh()
    end
end

-- Promotions: the members list, plus the rank editor (your guild's own
-- ranks, officer ranks and promotion requirements).
local function BuildPromotions(v)
    local L = Lib()
    local hint = L.Label(v, "", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 4, -4)
    hint:SetPoint("RIGHT", v, "RIGHT", -130, 0)
    hint:SetWordWrap(false)
    local edit = BW.Theme:Button(v, "Edit ranks...", 120, 20)
    edit:SetPoint("TOPRIGHT", 0, 0)
    edit:SetScript("OnClick", function() BW.RanksUI:Open() end)
    v.editRanks = edit
    local members = CreateFrame("Frame", nil, v)
    members:SetPoint("TOPLEFT", 0, -26)
    members:SetPoint("BOTTOMRIGHT")
    L.BuildMembersView(members, members)
    v.members = members
    function v:Refresh()
        local RS = BW.RankSetup
        local cfg = RS:Setup()
        local n = 0
        for _, r in pairs(cfg and cfg.ranks or {}) do n = n + #(r.reqs or {}) end
        if cfg and (cfg.u or 0) > 0 then
            hint:SetText(string.format("%d ranks, %d requirements. Last changed by %s, %s.",
                #(cfg.order or {}), n, BW:Short(cfg.by or "?"), BW.Ago(cfg.u)))
        else
            hint:SetText("Using a starting setup. Press Edit ranks to set up your guild's ranks and requirements.")
        end
        members:Refresh()
    end
end

-- Officers tab: Recruitment (Shouts + Welcome), Promotions, Rulebreakers.
function O:BuildPage(page)
    local L = Lib()
    local views, tabs, current = {}, {}, "recruit"
    local defs = {
        { key = "recruit", label = "Recruitment", build = BuildRecruitment },
        { key = "promos", label = "Promotions", build = BuildPromotions },
        { key = "discipline", label = "Rulebreakers", build = BuildDiscipline },
    }
    local w = 182
    for i, def in ipairs(defs) do
        local b = BW.Theme:Button(page, def.label, w, 20)
        b:SetPoint("TOPLEFT", (i - 1) * (w + 4), 0)
        b:SetScript("OnClick", function() current = def.key; page:Refresh() end)
        tabs[def.key] = b
        local v = CreateFrame("Frame", nil, page)
        v:SetPoint("TOPLEFT", 0, -28)
        v:SetPoint("BOTTOMRIGHT")
        v:Hide()
        def.build(v)
        views[def.key] = v
    end
    page.views, page.tabs = views, tabs
    function page:ShowView(key)
        if key == "welcome" or key == "shouts" then views.recruit:ShowPart(key); key = "recruit" end
        if views[key] then current = key; page:Refresh() end
    end
    function page:Refresh()
        for _, def in ipairs(defs) do
            BW.Theme:SetSelected(tabs[def.key], def.key == current)
            views[def.key]:SetShown(def.key == current)
        end
        views[current]:Refresh()
    end
end

for _, msg in ipairs({ "STRIKES_CHANGED", "WELCOME_CHANGED", "RECRUIT_CHANGED", "PROMOS_CHANGED", "RANKS_CHANGED" }) do
    BW:Listen(msg, function() BW:Debounce("uirefresh", 0.2, function() BW.UI:Refresh() end) end)
end

-- (the Events tab uses the same dialog pieces)
O.Dialog, O.Input = Dialog, Input
