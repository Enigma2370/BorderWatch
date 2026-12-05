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
Ask your Centurions (Officers) about seeking a promotion when you think you are ready. Your progress is on the Promotions tab.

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

-- Open Blizzard's guild window (to edit the MOTD / Guild Information there).
-- Switch Blizzard's guild window to its Guild Info page and, if asked, open
-- its own MOTD / Guild Information editor ("motd" or "info"). Uses the same
-- buttons a player would click; returns true if it got there.
local function ShowGuildInfo(editType)
    local cf = _G.CommunitiesFrame
    if cf and cf:IsShown() then
        local tab = cf.GuildInfoTab
        if tab and tab:IsShown() then
            tab:Click()
        elseif cf.SetDisplayMode and _G.COMMUNITIES_FRAME_DISPLAY_MODES then
            cf:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_INFO)
        else
            return false
        end
        local info = cf.GuildDetailsFrame and cf.GuildDetailsFrame.Info
        local btn = info and (editType == "motd" and info.EditMOTDButton or editType == "info" and info.EditDetailsButton)
        local editor = _G.CommunitiesGuildTextEditFrame
        if btn and btn:IsShown() and not (editor and editor:IsShown() and editor.type == editType) then
            btn:Click()
        end
        return true
    end
    -- older guild window (Blizzard_GuildUI): Info is the last tab
    local gf = _G.GuildFrame
    if gf and gf:IsShown() then
        local tab = _G.GuildFrameTab5
        if tab and tab:IsShown() then tab:Click() end
        if editType and _G.GuildTextEditFrame_Show then GuildTextEditFrame_Show(editType) end
        return true
    end
    return false
end

-- Open Blizzard's guild window. With a page ("motd", "info", or true for
-- just the Guild Info page) it also switches there; if that fails for any
-- reason the window is still open and a hint is printed.
function D.OpenGuildWindow(page)
    local gw = _G.CommunitiesFrame or _G.GuildFrame
    if not (gw and gw:IsShown()) then
        local fn = rawget(_G, "ToggleGuildFrame") or rawget(_G, "ToggleCommunitiesFrame")
        if not fn or not pcall(fn) then
            BW:Print("Press J to open the guild window.")
            return
        end
    end
    if not page then return end
    -- give the window a moment to pick its own page first, then switch
    C_Timer.After(0.1, function()
        local ok, done = pcall(ShowGuildInfo, page ~= true and page or nil)
        if not (ok and done) then
            BW:Print("Open the Guild Info tab (scroll icon on the right of the guild window) to edit it.")
        end
    end)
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
