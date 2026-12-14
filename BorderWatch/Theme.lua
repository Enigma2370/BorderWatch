-- Border Watch: visual themes.
--   "blizzard" - standard Blizzard panels and red buttons
--   "dark"     - flat dark panels with thin borders (ElvUI / Ellesmere style)
-- Switch on the Options page (needs a /reload).
local _, BW = ...
local T = {}
BW.Theme = T

local FLAT = "Interface\\Buttons\\WHITE8x8"
T.accent = { 0.31, 0.76, 0.97 }
T.list = { "blizzard", "dark" }
T.labels = { blizzard = "Blizzard", dark = "Dark (flat)" }

function T:Name()
    return (BW.db and BW.db.theme) or "blizzard"
end

function T:IsDark()
    return self:Name() == "dark"
end

-- Background + border for any frame created with "BackdropTemplate".
function T:Panel(f, alpha, strong)
    if not f.SetBackdrop then return end
    if self:IsDark() then
        f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
        f:SetBackdropColor(0.07, 0.07, 0.08, alpha or 0.92)
        f:SetBackdropBorderColor(0, 0, 0, 1)
    elseif strong then
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
    else
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        f:SetBackdropColor(0, 0, 0, alpha or 0.5)
        f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    end
end

-- Show a scroll frame's scroll bar only when there's something to scroll.
local function FindScrollBar(sf)
    local bar = rawget(sf, "ScrollBar")
    if not bar and sf.GetName and sf:GetName() then bar = _G[sf:GetName() .. "ScrollBar"] end
    if not bar and sf.GetChildren then
        for _, c in ipairs({ sf:GetChildren() }) do
            if c.GetObjectType and c:GetObjectType() == "Slider" then bar = c break end
        end
    end
    return bar
end

function T:AutoHideScrollBar(sf)
    local bar = FindScrollBar(sf)
    if not bar then return end
    local function Update()
        if (sf:GetVerticalScrollRange() or 0) > 0.5 then
            bar:Show()
        else
            bar:Hide()
            if (sf:GetVerticalScroll() or 0) > 0 then sf:SetVerticalScroll(0) end
        end
    end
    -- runs after the template's own handler, so it has the last word
    sf:HookScript("OnScrollRangeChanged", Update)
    sf:HookScript("OnShow", Update)
    sf.UpdateScrollBar = Update
    Update()
end

function T:Button(parent, text, w, h)
    local b
    if self:IsDark() then
        b = CreateFrame("Button", nil, parent, "BackdropTemplate")
        b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
        b:SetBackdropColor(0.16, 0.16, 0.18, 1)
        b:SetBackdropBorderColor(0, 0, 0, 1)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("CENTER")
        b:SetFontString(fs)
        b:SetNormalFontObject(GameFontHighlightSmall)
        b:SetDisabledFontObject(GameFontDisableSmall)
        b:SetPushedTextOffset(0, -1)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 0.25)
    else
        b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    end
    b:SetSize(w or 80, h or 22)
    if text then b:SetText(text) end
    return b
end

-- Highlight the active tab.
function T:SetSelected(b, selected)
    if self:IsDark() then
        if selected then
            b:SetBackdropColor(T.accent[1] * 0.35, T.accent[2] * 0.35, T.accent[3] * 0.35, 1)
            b:SetBackdropBorderColor(T.accent[1], T.accent[2], T.accent[3], 1)
        else
            b:SetBackdropColor(0.16, 0.16, 0.18, 1)
            b:SetBackdropBorderColor(0, 0, 0, 1)
        end
    elseif selected then
        b:LockHighlight()
    else
        b:UnlockHighlight()
    end
end

-- Main window. Returns the frame and its title fontstring.
function T:Window(name, w, h, titleText)
    local f
    if not self:IsDark() then
        local ok, frame = pcall(CreateFrame, "Frame", name, UIParent, "BasicFrameTemplateWithInset")
        if ok and frame then f = frame end
    end
    if not f then
        f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        self:Panel(f, 0.95, true)
        if self:IsDark() then
            local bar = f:CreateTexture(nil, "ARTWORK")
            bar:SetColorTexture(0.11, 0.11, 0.13, 1)
            bar:SetPoint("TOPLEFT", 1, -1)
            bar:SetPoint("TOPRIGHT", -1, -1)
            bar:SetHeight(24)
            local line = f:CreateTexture(nil, "ARTWORK")
            line:SetColorTexture(T.accent[1], T.accent[2], T.accent[3], 0.8)
            line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
            line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
            line:SetHeight(1)
            local close = self:Button(f, "x", 24, 24)
            close:SetPoint("TOPRIGHT", -1, -1)
            close:SetScript("OnClick", function() f:Hide() end)
            f.closeBtn = close
        else
            local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -2, -2)
            f.closeBtn = close
        end
    end
    f:SetSize(w, h)
    -- Header: copied from Blizzard's own frame templates (the same ones the
    -- Guild window is built on). The template's title bar (TitleBg) is 17px
    -- tall at y=-3, its title text sits at y=-5, and its close button is the
    -- stock 32px one at +4,+5. We use those as they are. The Dark theme draws
    -- its own 24px bar instead.
    local dark = self:IsDark()
    local closeBtn = rawget(f, "closeBtn")
    if type(closeBtn) ~= "table" and type(f.CloseButton) == "table" then closeBtn = f.CloseButton; f.closeBtn = closeBtn end
    local H = 24
    if not dark then
        H = 17
        local bg = f.TitleBg
        if type(bg) == "table" and type(bg.GetHeight) == "function" then H = bg:GetHeight() or 17 end
        if H < 12 or H > 30 then H = 17 end
    end
    f.headerHeight = H
    local title = f:CreateFontString(nil, "OVERLAY", self:IsDark() and "GameFontNormal" or "GameFontHighlight")
    -- Left-aligned in both themes: the Sync/Dock/Theme controls sit on the
    -- right of the title bar and used to cover a centered title.
    title:SetPoint("TOPLEFT", 10, dark and -7 or -5)
    title:SetDrawLayer("OVERLAY", 7)
    if self:IsDark() then
        title:SetTextColor(T.accent[1], T.accent[2], T.accent[3])
    end
    title:SetText(titleText or "")
    return f, title
end

StaticPopupDialogs["BORDERWATCH_RELOAD"] = {
    text = "Border Watch theme changed. Reload your UI now to apply it?",
    button1 = "Reload",
    button2 = "Later",
    OnAccept = function() ReloadUI() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

function T:Set(name)
    if not self.labels[name] then
        BW:Print("Themes: blizzard, dark")
        return
    end
    BW.db.theme = name
    BW:Print("Theme set to " .. self.labels[name] .. ".")
    StaticPopup_Show("BORDERWATCH_RELOAD")
end

function T:Cycle()
    local cur = self:Name()
    for i, n in ipairs(self.list) do
        if n == cur then return self:Set(self.list[i % #self.list + 1]) end
    end
    self:Set("blizzard")
end
