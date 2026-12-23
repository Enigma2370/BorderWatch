-- Border Watch: guildmates on the world map.
--
-- Speaks OpenMap's own location messages (prefix "OpenMapLoc", MIT-licensed
-- OpenMap, github.com/openmap-world/openmap), so Border Watch and OpenMap
-- users see each other with no extra setup:
--   "L1\t<uiMapID>\t<x>\t<y>\t<CLASS>\t<level>"  where I am (x, y 0..1 on that zone's map)
--   "L0"                                       I stopped sharing
-- sent to GUILD only, every 10 s while moving and once a minute standing
-- still, never from inside a dungeon, raid or battleground.
--
-- OpenMap takes precedence: when it's loaded, it does the sharing (its own
-- "Share where you are" setting) and draws everyone on its map, Border Watch
-- users included, so Border Watch does neither. Without OpenMap, Border Watch
-- shares your place and draws guildmates on Blizzard's world map, which other
-- map addons that reuse Blizzard's map show too.
local _, BW = ...
local M = BW:NewModule("Map")

M.PREFIX = "OpenMapLoc"
local TICK = 2              -- seconds between looks at where you are
local SEND_EVERY = 10       -- seconds between places sent while moving
local STILL_EVERY = 60      -- ... and while standing still
M.GONE_AFTER = 150          -- seconds without word before a dot goes
local MOVED = 0.002         -- a move this small on a zone's map isn't one
local DRAW_EVERY = 0.25     -- seconds between redraws while the map is open
local PIN_SIZE = 12         -- the coloured dot
local RING = 1.5            -- dark outline around it, so it shows on any map
-- Blizzard's round portrait mask: a smooth white disc. Used as a mask over
-- flat colour, so the dot has no shading or texture, just a clean circle.
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

M.live = {}                 -- [name] = { map, x, y, class, level, at }
local last = { at = -math.huge }
local sharing = false

local function Secret(v) return BW.IsSecret and BW.IsSecret(v) end

function M:ShareOn() return BW.db.mapShare ~= false end
function M:ShowOn() return BW.db.mapShow ~= false end

-- OpenMap may load after us (O comes after B), so this is asked each time.
function M.OpenMapLoaded()
    if rawget(_G, "OpenMapAPI") then return true end
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
    if f then
        local ok, loaded = pcall(f, "OpenMap")
        if ok and loaded and not Secret(loaded) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Sharing your place
---------------------------------------------------------------------------
-- your zone's uiMapID and x, y on it; nil in an instance or when the game won't say
function M.Here()
    local inst = IsInInstance()
    if Secret(inst) or inst then return end
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, best = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or Secret(best) or type(best) ~= "number" then return end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, best, "player")
    if not ok2 or not pos or Secret(pos) then return end
    local x, y
    if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
    if Secret(x) or Secret(y) or type(x) ~= "number" or type(y) ~= "number" then return end
    if x <= 0 and y <= 0 then return end -- the game doesn't know
    return best, x, y
end

local function Send(text)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) or not IsInGuild() then return end
    pcall(C_ChatInfo.SendAddonMessage, M.PREFIX, text, "GUILD")
end

local function Stop()
    if not sharing then return end
    sharing = false
    last.at, last.map = -math.huge, nil
    Send("L0")
end

function M:Tick()
    if M.OpenMapLoaded() then
        -- OpenMap shares (or not) by its own setting; just stop ours if it was on
        Stop()
        return
    end
    if not self:ShareOn() or not IsInGuild() then return Stop() end
    local m, x, y = M.Here()
    if not m then return Stop() end
    local moved = m ~= last.map or math.abs(x - last.x) > MOVED or math.abs(y - last.y) > MOVED
    local now = GetTime()
    if now - last.at < (moved and SEND_EVERY or STILL_EVERY) then return end
    local _, class = UnitClass("player")
    local level = UnitLevel("player")
    if Secret(class) then class = nil end
    if Secret(level) then level = nil end
    last.map, last.x, last.y, last.at = m, x, y, now
    sharing = true
    Send(table.concat({ "L1", tostring(m), string.format("%.4f", x), string.format("%.4f", y),
        type(class) == "string" and class or "", tostring(math.floor(tonumber(level) or 0)) }, "\t"))
end

---------------------------------------------------------------------------
-- Hearing guildmates (from Border Watch or OpenMap, same messages)
---------------------------------------------------------------------------
function M:Heard(sender, text)
    local who = BW:NormalizeName(sender)
    if not who or who == BW:Me() then return end
    local kind, m, x, y, class, level = strsplit("\t", text, 6)
    if kind == "L0" then
        self.live[who] = nil
    elseif kind == "L1" then
        m, x, y = tonumber(m), tonumber(x), tonumber(y)
        if not (m and x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return end
        self.live[who] = { map = m, x = x, y = y, class = class and class:match("^%u+$"),
            level = tonumber(level), at = GetTime() }
    end
end

BW:On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    if prefix ~= M.PREFIX or channel ~= "GUILD" then return end
    if Secret(text) or Secret(sender) or type(text) ~= "string" or type(sender) ~= "string" then return end
    M:Heard(sender, text)
end)

-- Guildmates sharing right now: { name, info } sorted by name.
function M:Sharing()
    local now, out = GetTime(), {}
    for who, p in pairs(self.live) do
        if now - p.at > M.GONE_AFTER then
            self.live[who] = nil
        else
            out[#out + 1] = { name = who, info = p }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------
-- Dots on Blizzard's world map. Our own frames on the map's canvas, placed
-- from our own timer: no Blizzard function is hooked or called that could
-- spread taint into the map.
---------------------------------------------------------------------------
-- a point on zone map m, on the map being shown; nil when it isn't on it
function M.Project(m, x, y, shown)
    if m == shown then return x, y end
    if not (C_Map and C_Map.GetMapRectOnMap) then return end
    local ok, l, r, t, b = pcall(C_Map.GetMapRectOnMap, m, shown)
    if not ok or type(l) ~= "number" or type(t) ~= "number" or r == l or b == t then return end
    local sx, sy = l + x * (r - l), t + y * (b - t)
    if sx < 0 or sx > 1 or sy < 0 or sy > 1 then return end
    return sx, sy
end

local function InMyGroup(who)
    if not IsInGroup() then return false end
    local name = BW:Short(who)
    local ok, party = pcall(UnitInParty, name)
    local ok2, raid = pcall(UnitInRaid, name)
    return (ok and not Secret(party) and party) or (ok2 and not Secret(raid) and raid) and true or false
end

local pins = {}

local function PinEnter(self)
    local p = self.who and M.live[self.who]
    if not p then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(BW:ColorName(self.who))
    local r = BW.roster[self.who]
    local lvl = p.level and p.level > 0 and ("Level " .. p.level) or nil
    local class = r and r.classLocal or (p.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[p.class])
    if lvl or class then GameTooltip:AddLine(table.concat({ lvl, class }, " "), 1, 1, 1) end
    if r and r.rankName then GameTooltip:AddLine(r.rankName, 0.8, 0.8, 0.8) end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(p.map)
    if info and info.name then GameTooltip:AddLine(info.name, 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

local function Pin(i, canvas)
    local pin = pins[i]
    if pin and pin:GetParent() ~= canvas then pin:SetParent(canvas) end
    if not pin then
        pin = CreateFrame("Frame", nil, canvas)
        pin:SetSize(PIN_SIZE + RING * 2, PIN_SIZE + RING * 2)
        local function Disc(layer, sub, inset)
            local t = pin:CreateTexture(nil, layer, nil, sub)
            t:SetPoint("TOPLEFT", inset, -inset)
            t:SetPoint("BOTTOMRIGHT", -inset, inset)
            local mask = pin:CreateMaskTexture()
            mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(t)
            t:AddMaskTexture(mask)
            return t
        end
        pin.ring = Disc("ARTWORK", 0, 0)
        pin.ring:SetColorTexture(0, 0, 0, 0.85)
        pin.icon = Disc("ARTWORK", 1, RING)
        pin:EnableMouse(true)
        pin:SetScript("OnEnter", PinEnter)
        pin:SetScript("OnLeave", GameTooltip_Hide)
        pins[i] = pin
    end
    return pin
end

local function ClassRGB(class)
    local c = class and ((C_ClassColor and C_ClassColor.GetClassColor(class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- Returns how many dots were placed.
function M:Redraw()
    local wm = _G.WorldMapFrame
    local used = 0
    local ok = wm and wm:IsShown() and self:ShowOn() and not M.OpenMapLoaded()
        and wm.GetCanvas and wm.GetMapID
    local canvas = ok and wm:GetCanvas()
    local shown = ok and wm:GetMapID()
    if canvas and type(shown) == "number" then
        local sc = wm.ScrollContainer
        local cs = type(sc) == "table" and sc.GetCanvasScale and sc:GetCanvasScale() or 1
        if type(cs) ~= "number" or cs <= 0 then cs = 1 end
        local scale = 1 / cs
        local w, h = canvas:GetWidth(), canvas:GetHeight()
        local level = (canvas:GetFrameLevel() or 1) + 2000
        for _, e in ipairs(self:Sharing()) do
            local p = e.info
            local sx, sy = M.Project(p.map, p.x, p.y, shown)
            if sx and not InMyGroup(e.name) then
                used = used + 1
                local pin = Pin(used, canvas)
                local r = BW.roster[e.name]
                pin.who = e.name
                local cr, cg, cb = ClassRGB(p.class or (r and r.classFile))
                pin.icon:SetColorTexture(cr, cg, cb, 1)
                pin:SetScale(scale)
                pin:SetFrameLevel(level)
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", canvas, "TOPLEFT", sx * w / scale, -sy * h / scale)
                pin:Show()
            end
        end
    end
    for i = used + 1, #pins do pins[i]:Hide(); pins[i].who = nil end
    return used
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
function M:OnInit()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, M.PREFIX)
    end
end

function M:OnLogin()
    C_Timer.NewTicker(TICK, function() M:Tick() end)
    local driver = CreateFrame("Frame")
    local wait = 0
    driver:SetScript("OnUpdate", function(_, dt)
        wait = wait - dt
        if wait > 0 then return end
        wait = DRAW_EVERY
        local wm = _G.WorldMapFrame
        if (wm and wm:IsShown()) or #pins > 0 then M:Redraw() end
    end)
    -- say once, so nobody is surprised their dot shows for the guild
    if not BW.db.mapShareTold and self:ShareOn() and not M.OpenMapLoaded() then
        BW.db.mapShareTold = true
        C_Timer.After(15, function()
            BW:Print("Your position is shared with your guild on the world map (not in dungeons). Turn it off in /bbw options.")
        end)
    end
end

-- One line for the Options page.
function M:StatusText()
    if M.OpenMapLoaded() then
        return "OpenMap is installed, so it shares your position (its \"Share where you are\" setting) and shows guildmates. Border Watch users show on it too."
    end
    local n = #self:Sharing()
    return n == 1 and "1 guildmate is sharing right now." or (n .. " guildmates are sharing right now.")
end
