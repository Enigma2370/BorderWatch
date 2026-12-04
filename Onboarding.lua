-- Border Watch: welcome tour.
-- A short guided walk through every tab, starting with Home. It opens by
-- itself the first time the window is shown, and can be replayed with
-- /bbw tour or the "Take the tour" button on the Settings page.
-- Steps for things you can't use (officer-only tabs when you aren't an
-- officer) are skipped, and the Total RP 3 notes only appear if it's installed.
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

local STEPS = {
    {
        title = "Welcome to Border Watch",
        text = "A toolbox for your guild: roster, professions, guild bank, recruitment and promotions, kept in sync between guildmates who have the addon.\n\n"
            .. "This quick tour visits every tab, starting with Home. Use " .. GOLD .. "Next|r to move along, or " .. GOLD .. "Skip tour|r any time. "
            .. "You can replay it later with " .. GOLD .. "/bbw tour|r or from the Settings page.",
        page = "home", sub = "overview",
    },
    {
        title = "Home: Overview",
        text = "Your guild at a glance: the Message of the Day, Guild Information, who's online, and upcoming guild events from the in-game calendar.\n\n"
            .. "Click an online name to whisper them, or right-click for their details. Officers also get " .. GOLD .. "Edit MotD|r and " .. GOLD
            .. "Edit Information|r buttons; those open Blizzard's guild window, because an addon can't change them directly.",
        page = "home", sub = "overview", tab = "home", subTab = "overview",
    },
    {
        title = "Home: Guild Rules",
        text = "The guild's rules, written by the officers. Everyone can read them. Officers get an " .. GOLD .. "Edit|r button with a small formatting toolbar for headings, colours and bullets.",
        page = "home", sub = "rules", tab = "home", subTab = "rules",
    },
    {
        title = "Home: Ranks Info",
        text = "What each rank means and what it takes to move up. Your own progress towards the next rank is tracked on the Promotions tab.",
        page = "home", sub = "ranks", tab = "home", subTab = "ranks",
    },
    {
        title = "Home: Events Info",
        text = "How guild events and roleplay events work: when they happen, how to sign up, and what's expected. Attending events counts towards promotions.",
        page = "home", sub = "events", tab = "home", subTab = "events",
    },
    {
        title = "Roster",
        text = "Blizzard's guild roster, rebuilt: name, level, class, rank, zone, note and when someone was last online.\n\n"
            .. "Click a column title to sort, use the search box (names, ranks, zones, professions), and untick " .. GOLD .. "Show offline|r to hide offline members. "
            .. "Click a member for their details: notes, whisper, invite, Border Watch professions, and their " .. GOLD .. "Player notes|r if you're an officer.\n\n"
            .. "Promote, demote and remove can't be done by an addon, so the " .. GOLD .. "Guild window|r button opens Blizzard's own.",
        extra = function()
            if BW.TRP3 and BW.TRP3:Available() then
                return "\n\nTotal RP 3 found: the pop-out has a " .. GOLD .. "TRP Profile|r button that opens a member's roleplay profile."
            end
            return "\n\nIf you install Total RP 3, the pop-out gets a " .. GOLD .. "TRP Profile|r button for roleplay profiles."
        end,
        page = "roster", tab = "roster",
    },
    {
        title = "Professions",
        text = "\"Who can make it?\" Search a recipe or a profession, or click a profession icon to list the guildmates who have it. The online ones are shown first.\n\n"
            .. "Open each of your own profession windows once so Border Watch can share your recipes with the guild. "
            .. "The " .. GOLD .. "Cooldowns|r button shows who's ready to transmute, make Mooncloth and so on.",
        page = "prof", tab = "prof",
    },
    {
        title = "Guild Bank",
        text = "A copy of the real guild vault, with the same tabs and grid. It updates whenever someone with the addon opens the vault, so you can browse it from anywhere.\n\n"
            .. "Click an item to ask for it. Officers see the open requests and mark them done or denied.",
        page = "bank", tab = "bank",
    },
    {
        title = "Recruitment",
        text = "Officers only: shared recruitment messages, with a cooldown per channel that the whole guild respects. You'll get a reminder when it's time to post.\n\n"
            .. "Blizzard only allows a post from a real click, so use the " .. GOLD .. "Post|r buttons.",
        page = "recruit", tab = "recruit", when = Officer,
    },
    {
        title = "Promotions: Members",
        text = "A checklist for every member, built from the rank sheet. Days at rank and event attendance are counted for you; officers tick off roleplay events, Discord and council votes.\n\n"
            .. "Pick the rank you're going for to see exactly what's left.",
        page = "promos", sub = "members", tab = "promos", subTab = "members",
    },
    {
        title = "Promotions: Events",
        text = "Upcoming guild events from the in-game calendar (sign up in the calendar itself). Officers press " .. GOLD .. "Log event|r to record who is in their group, which counts towards promotions.",
        page = "promos", sub = "events", tab = "promos", subTab = "events",
    },
    {
        title = "Promotions: Player notes",
        text = "Officers only: private, timestamped notes on each member. They only travel over the officer channel, so non-officers never receive them.\n\n"
            .. "The same notes show in the Roster pop-out, and you can add or delete them from either place.",
        page = "promos", sub = "notes", tab = "promos", subTab = "notes", when = Officer,
    },
    {
        title = "Settings",
        text = "The gear icon: switch theme, open Border Watch beside the guild window (J), resize and move notifications, sync with the guild, officer options, and the full list of slash commands.",
        page = "settings", gear = true,
    },
    {
        title = "You're all set",
        text = "That's every tab. A few last tips:\n\n"
            .. GOLD .. "/bbw|r opens or closes the window.\n"
            .. GOLD .. "/bbw sync|r asks the guild for fresh data. Everyone needs Border Watch for syncing to work.\n"
            .. GOLD .. "/bbw tour|r replays this tour.",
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
    card.body:SetText(st.text .. (st.extra and st.extra() or ""))
    card.back:SetShown(self.index > 1)
    card.next:SetText(self.index == 1 and "Start tour" or (self.index == #self.steps and "Finish" or "Next"))
    card.skip:SetShown(self.index < #self.steps)
    card:SetHeight(math.max(150, (card.body:GetStringHeight() or 60) + 98))
    Place(card)
    card:Show()

    -- highlights: the tab, and the sub-tab if any
    local target = (st.tab and UI.frame.tabs[st.tab]) or (st.gear and UI.frame.gear) or nil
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
