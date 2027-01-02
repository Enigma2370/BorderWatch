-- Border Watch: welcome tour.
-- A short guided walk through every tab, starting with Home. It opens by
-- itself the first time the window is shown, and can be replayed with
-- the "Take the tour" button on the Options page.
-- Steps for things you can't use (officer-only tabs when you aren't an
-- officer) are skipped, and the text adapts to your rank.
--   BW.db.tourSeen = true once the tour has been offered
local _, BW = ...
local O = BW:NewModule("Onboarding")

local CARD_W = 340
local GOLD = "|cffffd100"

---------------------------------------------------------------------------
-- The steps. page = the tab to show; sub = a sub-tab on that page;
-- target(UI) = the button to highlight; when() = only show this step if true.
---------------------------------------------------------------------------
local function Officer() return BW:IsOfficer() end
local function NotOfficer() return not BW:IsOfficer() end

-- Your own rank name, if known.
local function MyRank()
    local rankName = select(2, GetGuildInfo("player"))
    if type(rankName) ~= "string" or rankName == "" then
        local me = BW:Me()
        local r = me and BW.roster[me]
        rankName = r and r.rankName
    end
    return rankName
end

-- Text is built per player so officers and members only read about what
-- applies to them. A step's text can be a string or a function returning one.
local STEPS = {
    {
        title = "Welcome to Border Watch",
        text = function()
            return "A toolbox for your guild: roster, professions, guild bank"
                .. (Officer() and ", recruitment" or "") .. " and promotions, kept in sync between guildmates who have the addon.\n\n"
                .. "This quick tour visits each tab, starting with Home. Use " .. GOLD .. "Next|r to move along, or " .. GOLD .. "Skip tour|r any time. "
                .. "You can replay it later from " .. GOLD .. "Options|r."
        end,
        page = "home", sub = "overview",
    },
    {
        title = "Home: Overview",
        text = function()
            return "Your guild at a glance: the Message of the Day, Guild Information, who's online, and upcoming guild events from the in-game calendar.\n\n"
                .. "Click an online name to whisper them, or right-click for their details."
                .. (Officer() and ("\n\nAs an officer you also get " .. GOLD .. "Edit MotD|r and " .. GOLD .. "Edit Information|r buttons.") or "")
        end,
        page = "home", sub = "overview", tab = "home", subTab = "overview",
    },
    {
        title = "Home: Guild Rules",
        text = function()
            return "The guild's rules, written by the officers. Everyone can read them."
                .. (Officer() and (" You get an " .. GOLD .. "Edit|r button with a small formatting toolbar for headings, colours and bullets.") or "")
        end,
        page = "home", sub = "rules", tab = "home", subTab = "rules",
    },
    {
        title = "Home: Ranks Info",
        text = function()
            return "What each rank means and what it takes to move up. "
                .. (Officer() and "Everyone's progress is under Officers > Promotions."
                    or ("Your own progress towards the next rank is in " .. GOLD .. "My Rank|r on the Roster tab."))
        end,
        page = "home", sub = "ranks", tab = "home", subTab = "ranks",
    },
    {
        title = "Roster",
        text = function()
            local t = "The guild roster: name, level, class, rank, zone, note and when someone was last online.\n\n"
                .. "Click a column title to sort, use the search box (names, ranks, zones, professions), and untick " .. GOLD .. "Show offline|r to hide offline members. "
                .. "Click a member for their details: notes, whisper, invite and their Border Watch professions"
            if Officer() then t = t .. ", plus your " .. GOLD .. "Player note|r and their " .. GOLD .. "Strikes|r" end
            t = t .. "."
            return t
        end,
        page = "roster", tab = "roster",
    },
    {
        title = "Roster: My Rank",
        text = function()
            local rank = MyRank()
            local cfg = rank and BW.RankConfig.ladder[rank]
            local t = "The " .. GOLD .. "My Rank|r button, next to the search box, opens your checklist for the next rank.\n\n"
            if cfg and cfg.next and #cfg.next > 1 then
                t = t .. "You're a " .. GOLD .. rank .. "|r. From here you can go on to " .. table.concat(cfg.next, ", ", 1, #cfg.next - 1)
                    .. " or " .. cfg.next[#cfg.next] .. ". Choose your path with the buttons in your details to see exactly what's left."
            elseif cfg and cfg.next and #cfg.next == 1 then
                t = t .. "You're a " .. GOLD .. rank .. "|r, and the next rank is " .. cfg.next[1] .. ". Your details show exactly what's left."
            elseif rank then
                t = t .. "You're a " .. GOLD .. rank .. "|r. Select a member to see their checklist."
            else
                t = t .. "A checklist for every member, built from the rank sheet. Select a name to see what's left."
            end
            t = t .. "\n\nTime at rank and event attendance are counted for you."
            if Officer() then
                t = t .. " As an officer you tick off Discord and council votes, and can pick a member's path."
            else
                t = t .. " Officers tick off Discord and council votes."
            end
            return t
        end,
        page = "roster", tab = "roster", when = NotOfficer,
    },
    {
        title = "Events",
        text = function()
            local t = "The guild's schedule. Click an event to see when and where it is, what it's about, and who's coming, then sign up: "
                .. GOLD .. "Going|r, " .. GOLD .. "Maybe|r or " .. GOLD .. "Can't go|r. You'll get a reminder shortly before events you signed up for.\n\n"
                .. GOLD .. "Information|r explains each kind of guild event."
            if Officer() then
                t = t .. "\n\nAs an officer you schedule events (from Information, then fill in the details for that night), edit or cancel them, and "
                    .. GOLD .. "Log attendance|r from the Going list. " .. GOLD .. "Attendance|r lists what's been logged."
            end
            return t
        end,
        page = "events", sub = "upcoming", tab = "events",
    },
    {
        title = "Raiding",
        text = "Soft reserves for raids. See what everyone has reserved and who you'd be rolling against, then pick your own under "
            .. GOLD .. "My picks|r.\n\n"
            .. "The raid leader or an assistant opens and locks the list, and their Border Watch runs the rolls and keeps the "
            .. GOLD .. "Loot log|r. Raiders without Border Watch take part by whispering them " .. GOLD .. "!sr|r and an item.",
        page = "raiding", sub = "reserves", tab = "raiding",
    },
    {
        title = "Crafting",
        text = "\"Who can make it?\" Search a recipe or a profession, or click a profession icon to list the guildmates who have it. The online ones are shown first.\n\n"
            .. "Open each of your own profession windows once so Border Watch can share your recipes with the guild. "
            .. "The " .. GOLD .. "Cooldowns|r button shows who's ready to transmute, make Mooncloth and so on.",
        page = "prof", tab = "prof",
    },
    {
        title = "Bank",
        text = function()
            return "A copy of the guild vault, with the same tabs and grid. It updates whenever someone with the addon opens the vault, so you can browse it from anywhere.\n\n"
                .. (Officer() and "Click an item to see it, and use the requests list to mark open requests done or denied."
                    or "Click an item to ask for it. An officer will see your request.")
        end,
        page = "bank", tab = "bank",
    },
    {
        title = "Officers",
        text = "Everything for running the guild, in one tab:\n\n"
            .. GOLD .. "Recruitment|r: " .. GOLD .. "Shouts|r (recruitment posts with a cooldown per channel, and a reminder when it's time to post) and "
            .. GOLD .. "Welcome|r (a popup to welcome new members in guild chat).\n"
            .. GOLD .. "Promotions|r: every member's checklist for their next rank.\n"
            .. GOLD .. "Rulebreakers|r: rule strikes, and at three, removal and the blacklist.",
        page = "officers", sub = "recruit", tab = "officers", when = Officer,
    },
    {
        title = "Officers: Promotions",
        text = function()
            local rank = MyRank()
            local cfg = rank and BW.RankConfig.ladder[rank]
            local t
            if cfg and cfg.next and #cfg.next > 1 then
                t = "You're a " .. GOLD .. rank .. "|r. From here you can go on to " .. table.concat(cfg.next, ", ", 1, #cfg.next - 1)
                    .. " or " .. cfg.next[#cfg.next] .. ". Choose your path with the buttons in your details to see exactly what's left."
            elseif cfg and cfg.next and #cfg.next == 1 then
                t = "You're a " .. GOLD .. rank .. "|r, and the next rank is " .. cfg.next[1] .. ". Your details show exactly what's left."
            elseif rank then
                t = "You're a " .. GOLD .. rank .. "|r. Select a member to see their checklist."
            else
                t = "A checklist for every member, built from the rank sheet. Select a name to see what's left."
            end
            t = t .. "\n\nTime at rank and event attendance are counted for you."
            if Officer() then
                t = t .. " As an officer you tick off Discord and council votes, and can pick a member's path."
            else
                t = t .. " Officers tick off Discord and council votes."
            end
            return t
        end,
        page = "officers", sub = "promos", tab = "officers", subTab = "promos", when = Officer,
    },
    {
        title = "Options",
        text = function()
            local t = "The " .. GOLD .. "Options|r button: switch theme, scale the window, open Border Watch beside the guild window (J), adjust notifications, sync with the guild"
            if Officer() then t = t .. ", and set the officer options" end
            return t .. "."
        end,
        page = "settings", tab = "settings",
    },
    {
        title = "You're all set",
        text = "That's every tab. A few last tips:\n\n"
            .. GOLD .. "/bbw|r opens or closes the window.\n"
            .. GOLD .. "/bbw options|r opens the Options page.\n"
            .. "Syncing works between guildmates who all have Border Watch, so tell your friends. You can replay this tour from Options.",
        page = "home", sub = "overview",
    },
}

---------------------------------------------------------------------------
-- The card and the highlights
---------------------------------------------------------------------------
local function Label(parent, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetJustifyH("LEFT")
    return fs
end

local function Highlight(strata)
    local h = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    h:SetFrameStrata(strata)
    if h.SetBackdrop then
        h:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
        h:SetBackdropBorderColor(1, 0.82, 0, 1)
    end
    h:EnableMouse(false)
    h:Hide()
    -- a gentle pulse, if the client has animation groups
    pcall(function()
        local ag = h:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.35)
        a:SetDuration(0.7)
        h.pulse = ag
    end)
    return h
end

function O:Card()
    if self.card then return self.card end
    local T = BW.Theme
    local f = CreateFrame("Frame", "BorderWatchTourFrame", UIParent, "BackdropTemplate")
    T:Panel(f, 0.98, true)
    f:SetSize(CARD_W, 220)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "BorderWatchTourFrame") -- Esc skips the tour

    f.step = Label(f, "GameFontDisableSmall")
    f.step:SetPoint("TOPLEFT", 16, -14)
    f.title = Label(f, "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 16, -30)
    f.title:SetWidth(CARD_W - 32)
    f.title:SetWordWrap(false)
    f.body = Label(f, "GameFontHighlight")
    f.body:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
    f.body:SetWidth(CARD_W - 32)
    f.body:SetJustifyV("TOP")
    f.body:SetWordWrap(true)

    f.skip = T:Button(f, "Skip tour", 80, 22)
    f.skip:SetPoint("BOTTOMLEFT", 14, 12)
    f.skip:SetScript("OnClick", function() O:Stop() end)
    f.next = T:Button(f, "Next", 84, 22)
    f.next:SetPoint("BOTTOMRIGHT", -14, 12)
    f.next:SetScript("OnClick", function() O:Go(1) end)
    f.back = T:Button(f, "Back", 64, 22)
    f.back:SetPoint("RIGHT", f.next, "LEFT", -6, 0)
    f.back:SetScript("OnClick", function() O:Go(-1) end)

    f:SetScript("OnHide", function() O:Stop(true) end)
    self.card = f
    self.hl = { Highlight("FULLSCREEN_DIALOG"), Highlight("FULLSCREEN_DIALOG") }
    return f
end

local function HideHighlights()
    for _, h in ipairs(O.hl or {}) do
        if h.pulse then h.pulse:Stop() end
        h:Hide()
    end
end

local function Mark(h, target)
    if not target or not target.IsShown or not target:IsShown() then h:Hide() return end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
    h:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
    h:Show()
    if h.pulse then h.pulse:Play() end
end

-- Put the card beside the main window if there's room, otherwise on the
-- other side, otherwise tucked inside its lower corner.
local function Place(card)
    local main = BW.UI.frame
    card:ClearAllPoints()
    local screenW = UIParent:GetWidth() or 1920
    local left, right = main:GetLeft(), main:GetRight()
    local scale = (main:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    if left and right then
        right, left = right * scale, left * scale
        if right + CARD_W + 12 <= screenW then
            card:SetPoint("TOPLEFT", main, "TOPRIGHT", 8, 0)
            return
        elseif left - CARD_W - 12 >= 0 then
            card:SetPoint("TOPRIGHT", main, "TOPLEFT", -8, 0)
            return
        end
    end
    card:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -16, 16)
end

---------------------------------------------------------------------------
-- Running the tour
---------------------------------------------------------------------------
function O:Steps()
    local list = {}
    for _, st in ipairs(STEPS) do
        if not st.when or st.when() then list[#list + 1] = st end
    end
    return list
end

function O:Render()
    local st = self.steps[self.index]
    if not st then return self:Stop() end
    local UI = BW.UI
    local card = self:Card()

    -- show the tab (and sub-tab) this step is about
    UI:ShowPage(st.page)
    local page = UI._pages[st.page]
    if st.sub and page and page.ShowView then page:ShowView(st.sub) end

    card.step:SetText(string.format("Step %d of %d", self.index, #self.steps))
    card.title:SetText(st.title)
    card.body:SetText(type(st.text) == "function" and st.text() or st.text)
    card.back:SetShown(self.index > 1)
    card.next:SetText(self.index == 1 and "Start tour" or (self.index == #self.steps and "Finish" or "Next"))
    card.skip:SetShown(self.index < #self.steps)
    card:SetHeight(math.max(150, (card.body:GetStringHeight() or 60) + 98))
    Place(card)
    card:Show()

    -- highlights: the tab, and the sub-tab if any
    local target = st.tab and UI.frame.tabs[st.tab] or nil
    Mark(self.hl[1], target)
    Mark(self.hl[2], st.subTab and page and page.tabs and page.tabs[st.subTab] or nil)
end

function O:Go(delta)
    if not self.active then return end
    local nextIndex = self.index + delta
    if nextIndex > #self.steps then
        self:Stop()
        BW.UI:ShowPage("home")
        return
    end
    if nextIndex < 1 then return end
    self.index = nextIndex
    self:Render()
end

function O:Start()
    if not BW.db then return end
    BW.UI:Build()
    BW.db.tourSeen = true
    if not BW.UI.frame:IsShown() then BW.UI.frame:Show() end
    self.active = true
    self.steps = self:Steps()
    self.index = 1
    self:Render()
end

function O:Stop(fromHide)
    if not self.active then return end
    self.active = false
    HideHighlights()
    if self.card and not fromHide then self.card:Hide() end
end

-- Called when the window is shown: offer the tour once, to anyone new.
function O:MaybeStart()
    if self.active or not BW.db or BW.db.tourSeen then return end
    C_Timer.After(0.5, function()
        if not self.active and BW.db and not BW.db.tourSeen and BW.UI.frame and BW.UI.frame:IsShown() then
            O:Start()
        end
    end)
end
