-- Border Watch: guild info pages (Guild Rules, Ranks Info, Events Info).
-- Everyone can read them; only officers can edit. Synced guild-wide.
--   g.docs[key] = { text, u, by }        (u = 0 for the built-in starting text)
--   DOC: key~updated~by~text             (newlines sent as \n)
local _, BW = ...
local D = BW:NewModule("Docs")

D.MAX_LEN = 4000
D.PAGES = {
    { key = "rules", title = "Guild Rules" },
    { key = "ranks", title = "Ranks Info" },
    { key = "events", title = "Events Info" },
}

-- Starting text until an officer writes their own.
D.DEFAULTS = {
    rules = "No guild rules written yet.\n\nOfficers: click Edit to write them here. Everyone in the guild will see them.",
    events = "No events info written yet.\n\nOfficers: click Edit to describe your regular events, RP events, sign-up etiquette and so on.",
    ranks = [[# Leadership Roles
[b]Warlord (Guild Leader)[/b] - Commander of the Barrens Border Watch
[b]High Centurion (Co-Leader)[/b] - Second in Command of the Barrens Border Watch
[b]Centurion (Officer Rank)[/b] - The tactical backbone who keep order during guild events and enforce guild rules.

# Specialist Roles
[b]Pathfinder (High "Scout" Rank)[/b] - Specialized trackers, scouts and guerrilla fighters.
[b]Champion (High "Mystic" Rank)[/b] - Spiritual leaders, defenders of nature, and masters of magic.
[b]Legionnaire (High "Raider" Rank)[/b] - Experienced fighters capable of holding strategic positions independently.

# Core Ranks
[b]Scout[/b] - Hunters, Rogues, Enhance Shamans, and Feral (Cat) Druids.
[b]Mystic[/b] - Mages, Priests, Warlocks, Holy Paladins, Ele/Resto Shamans, and Balance/Resto Druids.
[b]Raider[/b] - Warriors, Prot/Ret Paladins, and Feral (Bear) Druids.

# New Bloods
[b]Grunt[/b] - New recruit / Inactive member

# Ranking Up
Ask your Centurions (Officers) about seeking a promotion when you think you are ready. Your progress is under My Rank on the Roster tab.

## Grunt -> Scout | Mystic | Raider
- 1 week of guild membership
- Joined the guild Discord
- Attend any guild event
- RP Event: Oath of the Frontier

## Scout -> Pathfinder
- 3 weeks active as Scout
- Attended at least 4 guild events
- RP Event: The Hidden Path

## Mystic -> Champion
- 3 weeks active as Mystic
- Attended at least 4 guild events
- RP Event: Trial of the Ancestors

## Raider -> Legionnaire
- 3 weeks active as Raider
- Attended at least 4 guild events
- RP Event: The Unbroken Line

## Pathfinder | Champion | Legionnaire -> Centurion
- 1 month active as a Pathfinder, Champion, or Legionnaire
- Attended 4 consecutive guild events
- Pass a unanimous Centurion council vote
- Show willingness to moderate in-game & in Discord, enforce rules fairly, and help organize events
- RP Trial: Trial of Command & Oath of Command

See events-and-schedule on Discord for more information about rank promotion RP Events.]],
}

function D:Store()
    local g = BW:GuildDB()
    if not g then return nil end
    g.docs = g.docs or {}
    return g.docs
end

function D:Get(key)
    local d = (self:Store() or {})[key]
    if d then return d.text, d.by, d.u end
    return self.DEFAULTS[key] or "", nil, 0
end

local function Escape(text)
    return (text:gsub("\\", "\\\\"):gsub("\r?\n", "\\n"):gsub("|", "\\p"))
end

local function Unescape(text)
    return (text:gsub("\\(.)", function(c)
        if c == "n" then return "\n" elseif c == "p" then return "|" end
        return c
    end))
end

function D.Encode(key, d)
    return table.concat({ key, BW.ToB36(d.u or 0), d.by or "" }, "~") .. "~" .. Escape(d.text or "")
end

function D.Decode(data)
    local key, u, by, text = data:match("^([^~]*)~([^~]*)~([^~]*)~(.*)$")
    if not key or key == "" then return nil end
    return key, { u = BW.FromB36(u) or 0, by = by ~= "" and by or nil, text = Unescape(text) }
end

function D:Save(key, text)
    if not BW:IsOfficer() then BW:Print("Only officers can edit this page.") return end
    local store = self:Store()
    if not store then return end
    local d = { text = tostring(text or ""):sub(1, self.MAX_LEN), u = time(), by = BW:Me() }
    store[key] = d
    BW.Comm:Send("DOC", D.Encode(key, d))
    BW:Fire("DOCS_CHANGED")
end

BW.Comm:Register("DOC", function(sender, data)
    local key, d = D.Decode(data)
    if not key then return end
    BW:SawData("DOC", key, d.u)
    d.by = d.by and BW:NormalizeName(d.by)
    if not d.by or not BW:IsOfficer(d.by) then return end
    local store = D:Store()
    if not store then return end
    local old = store[key]
    if old and d.u <= (old.u or 0) then return end
    store[key] = d
    BW:Fire("DOCS_CHANGED")
end)

function D:OnShare(requester)
    if not requester then return end
    for key, d in pairs(self:Store() or {}) do
        if (d.u or 0) > 0 then
            BW:ScheduleRelay("DOC", key, d.u, function() BW.Comm:Send("DOC", D.Encode(key, d)) end)
        end
    end
end

---------------------------------------------------------------------------
-- Formatting for the info pages (a small BBCode / Markdown mix):
--   # Heading   ## Subheading   ### Small heading     (start of a line)
--   [b]text[/b]              highlighted (gold); WoW text has no real bold
--   [i]text[/i]              soft grey
--   [color=red]text[/color]  a colour name, class name, or #rrggbb
--   [center]line[/center]    centre a line (also works around a heading)
--   - item  or  * item       bullet
-- Turned into the SimpleHTML WoW can display (headings really are bigger).
---------------------------------------------------------------------------
D.COLORS = {
    red = "ff4040", green = "40ff40", blue = "4fa3ff", yellow = "ffff40", orange = "ff9933",
    purple = "b070ff", white = "ffffff", grey = "aaaaaa", gray = "aaaaaa", gold = "ffd100",
    cyan = "4fc3f7", pink = "ff80c0",
    warrior = "c69b6d", paladin = "f48cba", hunter = "aad372", rogue = "fff468", priest = "ffffff",
    shaman = "0070dd", mage = "3fc7eb", warlock = "8788ee", druid = "ff7c0a",
}
D.HELP = "# Heading  ## Subheading  [b]gold[/b]  [i]grey[/i]  [color=red]text[/color]  [center]line[/center]  - bullet"

local function Inline(line)
    line = line:gsub("%[b%](.-)%[/b%]", "|cffffd100%1|r")
    line = line:gsub("%[i%](.-)%[/i%]", "|cffaaaaaa%1|r")
    line = line:gsub("%[color=#?([%w]+)%](.-)%[/color%]", function(c, body)
        local hex = D.COLORS[c:lower()] or (c:match("^%x%x%x%x%x%x$") and c)
        return hex and ("|cff" .. hex .. body .. "|r") or body
    end)
    return line
end

-- text -> SimpleHTML markup
function D.ToHTML(text)
    local out = { "<html><body>" }
    text = (text or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        local align = ""
        local inner = line:match("^%s*%[center%](.-)%[/center%]%s*$")
        if inner then line, align = inner, ' align="center"' end
        local tag, body = "p", line
        local h = line:match("^(#+)%s")
        if h and #h <= 3 then
            tag, body = "h" .. #h, line:sub(#h + 2)
        else
            local bullet = line:match("^%s*[%-%*]%s+(.*)$")
            if bullet then body = "|cffffd100-|r  " .. bullet end
        end
        if body:match("^%s*$") and tag == "p" then
            out[#out + 1] = "<br/>"
        else
            out[#out + 1] = "<" .. tag .. align .. ">" .. Inline(body) .. "</" .. tag .. ">"
        end
    end
    out[#out + 1] = "</body></html>"
    return table.concat(out)
end

-- The same, flattened for a plain text line (fallback if SimpleHTML is missing).
function D.ToPlain(text)
    local out = {}
    for line in ((text or "") .. "\n"):gmatch("(.-)\r?\n") do
        line = line:gsub("^%s*%[center%](.-)%[/center%]%s*$", "%1")
        local h = line:match("^(#+)%s")
        if h and #h <= 3 then
            line = "|cffffd100" .. line:sub(#h + 2) .. "|r"
        else
            line = line:gsub("^%s*[%-%*]%s+", "|cffffd100-|r  ")
        end
        out[#out + 1] = Inline(line)
    end
    return table.concat(out, "\n")
end

-- Open Blizzard's guild window (Roster's "Guild window" button, and the
-- fallback for the Edit buttons when they can't be armed, e.g. in combat).
function D.OpenGuildWindow(page)
    local gw = _G.CommunitiesFrame or _G.GuildFrame
    if not (gw and gw:IsShown()) then
        local fn = rawget(_G, "ToggleGuildFrame") or rawget(_G, "ToggleCommunitiesFrame")
        if not fn or not pcall(fn) then
            BW:Print("Press J to open the guild window.")
            return
        end
    end
    if page then
        BW:Print("Open the Guild Info tab (scroll icon on the right of the guild window) to edit it.")
    end
end

---------------------------------------------------------------------------
-- Edit MotD / Edit Information: jump to Blizzard's Guild Info page and open
-- its edit box. Addon code can't click Blizzard's guild tabs itself: the
-- page switch redraws the communities list, which calls a protected function
-- and gets blocked (ADDON_ACTION_BLOCKED SetAvatarTexture). So, like the
-- recruitment Post button, a hidden secure macro button is laid over our
-- Edit button and the click runs as if you'd done it yourself:
--   /click GuildMicroButton           (only if the guild window is closed)
--   /click BorderWatchGuildInfoTab    -> Blizzard's Guild Info tab
--   /click BorderWatchGuildEditMOTD   -> Blizzard's Edit button (or ...Info)
-- The two BorderWatch* buttons are secure "click" proxies pointing at
-- Blizzard's buttons, which have no global names of their own.
---------------------------------------------------------------------------
local proxies, editOverlay

local function Proxy(name)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "click")
    -- /click sends a key-up click; without this the button would ignore it
    -- for anyone with "cast on key down" turned on (the default)
    b:SetAttribute("useOnKeyDown", false)
    b:Hide()
    return b
end

-- Point the proxies at Blizzard's buttons. Returns true when all are set.
local function ArmProxies()
    if InCombatLockdown() then return false end
    local cf = _G.CommunitiesFrame
    local info = cf and cf.GuildDetailsFrame and cf.GuildDetailsFrame.Info
    if not (cf and cf.GuildInfoTab and info and info.EditMOTDButton and info.EditDetailsButton) then return false end
    if not proxies then
        proxies = { tab = Proxy("BorderWatchGuildInfoTab"), motd = Proxy("BorderWatchGuildEditMOTD"), info = Proxy("BorderWatchGuildEditInfo") }
    end
    proxies.tab:SetAttribute("clickbutton", cf.GuildInfoTab)
    proxies.motd:SetAttribute("clickbutton", info.EditMOTDButton)
    proxies.info:SetAttribute("clickbutton", info.EditDetailsButton)
    return true
end

BW:On("ADDON_LOADED", function(name)
    if name == "Blizzard_Communities" then ArmProxies() end
end)

-- The macro for one click, given the window's state right now.
function D.EditMacro(editType)
    local lines = {}
    local cf = _G.CommunitiesFrame
    if not (cf and cf:IsShown()) then lines[#lines + 1] = "/click GuildMicroButton" end
    lines[#lines + 1] = "/click BorderWatchGuildInfoTab"
    local editor = _G.CommunitiesGuildTextEditFrame
    if not (editor and editor:IsShown() and editor.type == editType) then
        lines[#lines + 1] = editType == "motd" and "/click BorderWatchGuildEditMOTD" or "/click BorderWatchGuildEditInfo"
    end
    return table.concat(lines, "\n")
end

local function EditOverlay()
    if editOverlay then return editOverlay end
    local o = CreateFrame("Button", "BorderWatchGuildEditButton", UIParent, "SecureActionButtonTemplate")
    o:RegisterForClicks("AnyUp", "AnyDown")
    o:SetAttribute("type", "macro")
    o:SetAttribute("macrotext", "")
    o:Hide()
    o:SetScript("OnLeave", function(self)
        if self.visual then self.visual:UnlockHighlight() end
        if not InCombatLockdown() then self:Hide() end
    end)
    -- re-arm after each click: the window may now be open (so no more
    -- GuildMicroButton line, which would close it again)
    o:SetScript("PostClick", function(self)
        if InCombatLockdown() then return end
        if self.visual and self.visual:IsVisible() and self.visual:IsMouseOver() then
            self:SetAttribute("macrotext", D.EditMacro(self.editType))
        end
    end)
    editOverlay = o
    return o
end

-- Call from the visual Edit button's OnEnter ("motd" or "info"). If it
-- can't be armed (combat, or the guild UI missing) the visual button's own
-- OnClick still runs and opens the window with a hint.
function D.AttachEdit(visual, editType)
    if not visual or InCombatLockdown() or not visual:IsVisible() then return end
    local loader = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
    if not _G.CommunitiesFrame and loader then pcall(loader, "Blizzard_Communities") end
    if not (_G.GuildMicroButton and ArmProxies()) then return end
    local o = EditOverlay()
    o.visual, o.editType = visual, editType
    o:SetAttribute("macrotext", D.EditMacro(editType))
    o:ClearAllPoints()
    o:SetAllPoints(visual)
    o:SetFrameStrata(visual:GetFrameStrata())
    o:SetFrameLevel((visual:GetFrameLevel() or 1) + 10)
    o:Show()
    visual:LockHighlight()
end

-- Blizzard's guild MOTD and info text
function D.MOTD()
    local fn = rawget(_G, "GetGuildRosterMOTD") or (C_GuildInfo and C_GuildInfo.GetMOTD)
    local ok, text = pcall(fn or function() return "" end)
    return ok and text or ""
end

function D.GuildInfoText()
    local fn = rawget(_G, "GetGuildInfoText") or (C_GuildInfo and C_GuildInfo.GetGuildInfoText)
    local ok, text = pcall(fn or function() return "" end)
    return ok and text or ""
end

for _, ev in ipairs({ "GUILD_MOTD", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE" }) do
    BW:On(ev, function() BW:Debounce("homeinfo", 1, function() BW:Fire("DOCS_CHANGED") end) end)
end
