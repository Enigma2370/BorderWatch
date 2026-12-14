-- Border Watch: one hidden secure macro button for "do it as if I typed it".
-- Some things an addon may only do from a real click: post in guild chat on
-- Forever, remove someone from the guild (/gremove). Like the recruitment
-- Post button, this secure button is laid over one of our own buttons when
-- the mouse moves onto it, so the click runs the macro as if you'd typed it.
-- It belongs to UIParent, never to our windows, so they can't get locked.
--   BW.Secure:Attach(visual, macroText or fn, onDone, tooltipFn)
--   BW.Secure:Detach(visual)   (when a button is reused for something else)
local _, BW = ...
local S = BW:NewModule("Secure")

local overlay

local function Overlay()
    if overlay then return overlay end
    local o = CreateFrame("Button", "BorderWatchSecureMacro", UIParent, "SecureActionButtonTemplate")
    o:RegisterForClicks("AnyUp", "AnyDown")
    o:SetAttribute("type", "macro")
    o:SetAttribute("macrotext", "")
    o:Hide()
    o:SetScript("OnEnter", function(self)
        if self.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            self.tooltip(GameTooltip)
            GameTooltip:Show()
        end
    end)
    o:SetScript("OnLeave", function(self)
        if self.visual then self.visual:UnlockHighlight() end
        if not InCombatLockdown() then self:Hide() end
        GameTooltip_Hide()
    end)
    -- runs after the macro, once per click (the button reacts on key down or
    -- key up depending on a game setting)
    o:SetScript("PostClick", function(self, _, down)
        local getBool = (C_CVar and C_CVar.GetCVarBool) or rawget(_G, "GetCVarBool")
        local useDown = getBool and getBool("ActionButtonUseKeyDown")
        if (down and true or false) ~= (useDown and true or false) then return end
        local done, text = self.onDone, self.macro
        if self.visual then self.visual:UnlockHighlight() end
        self.visual, self.onDone, self.macro, self.tooltip = nil, nil, nil, nil
        if not InCombatLockdown() then
            self:SetAttribute("macrotext", "")
            self:Hide()
        end
        GameTooltip_Hide()
        if done and text and text ~= "" then done() end
    end)
    overlay = o
    return o
end

-- Call from a visual button's OnEnter.
function S:Attach(visual, macro, onDone, tooltip)
    if not visual or InCombatLockdown() or not visual:IsVisible() then return end
    local text = type(macro) == "function" and macro() or macro
    local o = Overlay()
    o.visual, o.macro, o.onDone, o.tooltip = visual, text, onDone, tooltip
    o:SetAttribute("macrotext", text or "")
    o:ClearAllPoints()
    o:SetAllPoints(visual)
    o:SetFrameStrata(visual:GetFrameStrata())
    o:SetFrameLevel((visual:GetFrameLevel() or 1) + 10)
    o:Show()
    visual:LockHighlight()
    if tooltip and o:IsMouseOver() then o:GetScript("OnEnter")(o) end
end

function S:Detach(visual)
    local o = overlay
    if not o or (visual and o.visual ~= visual) then return end
    if o.visual then o.visual:UnlockHighlight() end
    o.visual, o.onDone, o.macro, o.tooltip = nil, nil, nil, nil
    if not InCombatLockdown() then
        o:SetAttribute("macrotext", "")
        o:Hide()
    end
end

-- Chat-safe: no pipes or line breaks in typed text.
function S.Clean(text)
    return (tostring(text or ""):gsub("[|\r\n]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end
