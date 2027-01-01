-- Border Watch: on-screen notifications (recruitment reminder, new bank
-- requests). One popup, movable and resizable from the Settings page.
-- Notifications can't be used in combat, so they stay out of the way then:
-- one that's showing hides when combat starts and comes back afterwards,
-- and one that arrives during combat waits until it's over.
--   BW.db.notify = { point, relPoint, x, y, scale, unlocked }
local _, BW = ...
local N = BW:NewModule("Notify")

N.MIN_SCALE, N.MAX_SCALE = 0.6, 2.0

function N:Settings()
    BW.db.notify = BW.db.notify or {}
    local s = BW.db.notify
    s.scale = s.scale or 1
    return s
end

local function ApplyPosition(f)
    local s = N:Settings()
    f:ClearAllPoints()
    if s.point then
        f:SetPoint(s.point, UIParent, s.relPoint or s.point, s.x or 0, s.y or 0)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -140)
    end
    f:SetScale(s.scale)
end

function N:Frame()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "BorderWatchNotification", UIParent, "BackdropTemplate")
    f:SetSize(340, 80)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    BW.Theme:Panel(f, 0.92)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOP", 0, -12)
    f.text:SetWidth(316)
    f.text:SetWordWrap(true)
    f.btns = {}
    for i = 1, 2 do
        local b = BW.Theme:Button(f, "", 120, 22)
        if i == 1 then
            b:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 10)
        else
            b:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 10)
        end
        f.btns[i] = b
    end
    -- drag handle, only while unlocked
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if N:Settings().unlocked then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        local s = N:Settings()
        s.point, s.relPoint, s.x, s.y = point, relPoint, x, y
    end)
    f.anchor = f:CreateTexture(nil, "OVERLAY")
    f.anchor:SetAllPoints()
    f.anchor:SetColorTexture(BW.Theme.accent[1], BW.Theme.accent[2], BW.Theme.accent[3], 0.18)
    f.anchor:Hide()
    f:Hide()
    ApplyPosition(f)
    self.frame = f
    return f
end

-- Optional row of small toggle buttons above the main buttons (the
-- recruitment reminder uses it to switch channels).
--   choices = { items = { ... }, label = fn(item), selected = fn(item),
--               onPick = fn(item), tooltip = fn(item) or nil }
local CHOICE_W, CHOICE_H, CHOICE_GAP = 96, 20, 4
local function LayoutChoices(f, choices)
    f.choiceBtns = rawget(f, "choiceBtns") or {}
    local items = choices and choices.items or {}
    local total = #items * CHOICE_W + math.max(0, #items - 1) * CHOICE_GAP
    for i = 1, math.max(#items, #f.choiceBtns) do
        local b = f.choiceBtns[i]
        local item = items[i]
        if item and not b then
            b = BW.Theme:Button(f, "", CHOICE_W, CHOICE_H)
            f.choiceBtns[i] = b
        end
        if b then
            b:SetShown(item ~= nil)
            if item then
                b:ClearAllPoints()
                b:SetPoint("BOTTOMLEFT", f, "BOTTOM", -total / 2 + (i - 1) * (CHOICE_W + CHOICE_GAP), 40)
                b:SetText(choices.label and choices.label(item) or tostring(item))
                BW.Theme:SetSelected(b, choices.selected and choices.selected(item) or false)
                b:SetScript("OnClick", function() if choices.onPick then choices.onPick(item) end end)
                b:SetScript("OnEnter", choices.tooltip and function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(choices.tooltip(item), 1, 1, 1, 1, true)
                    GameTooltip:Show()
                end or nil)
                b:SetScript("OnLeave", choices.tooltip and GameTooltip_Hide or nil)
            end
        end
    end
    f.choices = choices
    return #items > 0
end

-- Combat: the notification waiting for combat to end ({ tag, autoHide }).
local inCombat, held = false, nil
function N:InCombat() return inCombat or (InCombatLockdown() and true or false) end

local function StartTimer(f, tag, autoHide)
    if N.hideTimer then N.hideTimer:Cancel() end
    N.hideTimer = autoHide and C_Timer.NewTimer(autoHide, function()
        if f.tag == tag then f:Hide() end
    end) or nil
end

-- Take Blizzard's macro buttons ("Post it" and the like) off ours.
local function DetachButtons(f)
    for _, b in ipairs(f.btns) do
        if BW.Recruit and BW.Recruit.DetachPost then BW.Recruit:DetachPost(b) end
        if BW.Secure then BW.Secure:Detach(b) end
    end
end

local function Resize(f)
    local c = rawget(f, "choices")
    local extra = (c and c.items and #c.items > 0) and (CHOICE_H + 8) or 0
    f:SetHeight(math.max(80, (f.text:GetStringHeight() or 14) + 56 + extra))
end

-- Show a notification. tag lets the owner hide only its own ("recruit").
-- buttons = { { label, onClick }, ... } (up to 2); no buttons = just "OK".
-- choices = optional toggle row, see LayoutChoices above.
function N:Show(tag, text, buttons, autoHide, choices)
    local f = self:Frame()
    if self:Settings().unlocked then return end -- don't fight the anchor preview
    f.tag, f.autoHide = tag, autoHide
    f.text:SetText(text)
    buttons = buttons or { { "OK" } }
    for i, b in ipairs(f.btns) do
        local spec = buttons[i]
        b:SetShown(spec ~= nil)
        if spec then
            b:SetText(spec[1])
            b:SetScript("OnClick", function()
                f:Hide()
                if spec[2] then spec[2]() end
            end)
            -- e.g. "Post it": a macro button gets laid over this one on hover
            b:SetScript("OnEnter", spec.attach and function(self) spec.attach(self) end or nil)
            -- drop any macro button left over from an earlier popup
            if BW.Recruit and BW.Recruit.DetachPost then BW.Recruit:DetachPost(b) end
            if BW.Secure then BW.Secure:Detach(b) end
        end
    end
    -- a single button sits in the middle
    f.btns[1]:ClearAllPoints()
    if #buttons == 1 then
        f.btns[1]:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    else
        f.btns[1]:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 10)
    end
    LayoutChoices(f, choices)
    Resize(f)
    f:EnableMouse(true)
    if self:InCombat() then
        -- keep it for after combat (its auto-hide timer starts then)
        if self.hideTimer then self.hideTimer:Cancel(); self.hideTimer = nil end
        held = { tag = tag, autoHide = autoHide }
        f:Hide()
        return
    end
    held = nil
    f:Show()
    StartTimer(f, tag, autoHide)
end

-- Change the text (and choices) of a notification that is already showing.
function N:Update(tag, text, choices)
    local f = self.frame
    if not (f and (f:IsShown() or held) and f.tag == tag) then return end
    f.text:SetText(text)
    LayoutChoices(f, choices or rawget(f, "choices"))
    Resize(f)
end

function N:Hide(tag)
    local f = self.frame
    if held and (tag == nil or held.tag == tag) then held = nil end
    if f and f:IsShown() and (tag == nil or f.tag == tag) and not self:Settings().unlocked then f:Hide() end
end

function N:IsShowing(tag)
    local f = self.frame
    return (f and f.tag == tag and (f:IsShown() or held ~= nil)) and true or false
end

-- Combat starts (this fires just before Blizzard locks protected frames,
-- so the macro buttons can still be taken off): put the notification away.
BW:On("PLAYER_REGEN_DISABLED", function()
    inCombat = true
    local f = N.frame
    if not f or not f:IsShown() or N:Settings().unlocked then return end
    DetachButtons(f)
    held = { tag = f.tag, autoHide = f.autoHide }
    if N.hideTimer then N.hideTimer:Cancel(); N.hideTimer = nil end
    f:Hide()
end)

-- Combat's over: bring back whatever was waiting.
BW:On("PLAYER_REGEN_ENABLED", function()
    inCombat = false
    local h = held
    held = nil
    local f = N.frame
    if not h or not f or N:Settings().unlocked or f.tag ~= h.tag then return end
    f:Show()
    StartTimer(f, h.tag, h.autoHide)
end)

-- Unlocked: the popup stays up as a drag handle so you can place it.
function N:SetUnlocked(on)
    local s = self:Settings()
    s.unlocked = on or nil
    local f = self:Frame()
    if on then held = nil end
    f.anchor:SetShown(on)
    if on then
        f.tag = "anchor"
        f.text:SetText("|cff4fc3f7Border Watch notifications|r\nDrag me where you want notifications to appear.")
        f.btns[2]:Hide()
        LayoutChoices(f, nil)
        f.btns[1]:ClearAllPoints()
        f.btns[1]:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
        f.btns[1]:SetText("Lock position")
        f.btns[1]:SetShown(true)
        -- the button may still carry the recruitment "Post it" hover hook
        -- (and the macro button laid over it): drop both, or clicking
        -- "Lock position" would post an ad
        for _, b in ipairs(f.btns) do
            b:SetScript("OnEnter", nil)
            if BW.Recruit and BW.Recruit.DetachPost then BW.Recruit:DetachPost(b) end
            if BW.Secure then BW.Secure:Detach(b) end
        end
        f.btns[1]:SetScript("OnClick", function()
            N:SetUnlocked(false)
            BW:Fire("SETTINGS_CHANGED")
        end)
        f:SetHeight(80)
        f:EnableMouse(true)
        f:Show()
    else
        f:Hide()
    end
end

function N:SetScale(scale)
    local s = self:Settings()
    s.scale = math.max(N.MIN_SCALE, math.min(N.MAX_SCALE, math.floor(scale * 10 + 0.5) / 10))
    self:Frame():SetScale(s.scale)
end

function N:ResetPosition()
    local s = self:Settings()
    s.point, s.relPoint, s.x, s.y = nil, nil, nil, nil
    ApplyPosition(self:Frame())
end

function N:Test()
    local s = self:Settings()
    if s.unlocked then return end
    self:Show("test", "This is what Border Watch notifications look like.\nSize: " .. math.floor(s.scale * 100) .. "%",
        { { "Nice" } }, 10, nil)
end

function N:OnLogin()
    -- never come back stuck in "unlocked" after a reload
    self:Settings().unlocked = nil
end
