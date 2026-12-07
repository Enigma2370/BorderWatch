-- Border Watch: the in-game guild calendar (C_Calendar), read-only.
-- Lists upcoming guild events so officers can log attendance for them.
-- Sign-ups happen in the calendar itself.
local _, BW = ...
local C = BW:NewModule("Calendar")

C.events = {}   -- last scan: upcoming guild events

local GUILD_TYPES = { GUILD_EVENT = true, GUILD_ANNOUNCEMENT = true, COMMUNITY_EVENT = true }

function C:Available()
    return C_Calendar ~= nil and C_Calendar.GetNumDayEvents ~= nil and C_Calendar.GetDayEvent ~= nil
        and C_DateAndTime ~= nil and C_DateAndTime.GetCurrentCalendarTime ~= nil
end

local function ToEpoch(ct)
    if type(ct) ~= "table" or not ct.year then return nil end
    return time({ year = ct.year, month = ct.month, day = ct.monthDay, hour = ct.hour or 0, min = ct.minute or 0 })
end

local function BlizzardCalendarOpen()
    return _G.CalendarFrame and _G.CalendarFrame:IsShown()
end


---------------------------------------------------------------------------
-- Reading the calendar
---------------------------------------------------------------------------
function C:Request()
    if not self:Available() then return end
    if C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end
    BW:Debounce("calscan", 1, function() C:Scan() end)
end

function C:Scan()
    if not self:Available() then return end
    -- hidden in combat inside instances: scan once combat is over
    if BW:Restricted() then
        return BW:WhenSafe("calscan", function() C:Scan() end)
    end
    local ok, err = pcall(C.DoScan, C)
    if not ok and not tostring(err):find("secret") then
        geterrorhandler()(err)
    end
end

function C:DoScan()
    local now = C_DateAndTime.GetCurrentCalendarTime()
    -- Month offsets are relative to the month the calendar is showing. Don't
    -- move Blizzard's calendar if someone is looking at it; work around it.
    local shown = C_Calendar.GetMonthInfo and C_Calendar.GetMonthInfo(0)
    -- (only when it's on the wrong month: moving it fires calendar events,
    -- which would make us scan again)
    if shown and shown.year and (shown.month ~= now.month or shown.year ~= now.year)
        and not BlizzardCalendarOpen() and C_Calendar.SetAbsMonth then
        pcall(C_Calendar.SetAbsMonth, now.month, now.year)
        shown = C_Calendar.GetMonthInfo(0)
    end
    local base = 0
    if shown and shown.year then base = (now.year - shown.year) * 12 + (now.month - shown.month) end

    local list, seen = {}, {}
    for k = 0, 1 do -- this month and next
        local off = base + k
        local info = C_Calendar.GetMonthInfo and C_Calendar.GetMonthInfo(off)
        for day = (k == 0 and now.monthDay or 1), (info and info.numDays or 31) do
            for i = 1, (C_Calendar.GetNumDayEvents(off, day) or 0) do
                local ev = C_Calendar.GetDayEvent(off, day, i)
                local ctype = ev and ev.calendarType
                if ev and not BW.IsSecret(ctype) and not BW.IsSecret(ev.title) and ctype and GUILD_TYPES[ctype] then
                    local t = ToEpoch(ev.startTime)
                    local key = ev.eventID and ("cal" .. tostring(ev.eventID)) or ("cal" .. tostring(ev.title) .. "@" .. tostring(t))
                    if t and not seen[key] then
                        seen[key] = true
                        list[#list + 1] = {
                            key = key, id = key, calendar = true, title = ev.title or "?", t = t,
                            type = ev.calendarType, offset = off, day = day, index = i,
                            inviteStatus = ev.inviteStatus, inviteType = ev.inviteType,
                            by = ev.invitedBy,
                        }
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.t < b.t end)
    self.events = list
    self.scanned = time()
    BW:Fire("SCHEDULE_CHANGED")
end

function C:Upcoming()
    local out, now = {}, time()
    for _, e in ipairs(self.events) do
        if e.t > now - 12 * 3600 then out[#out + 1] = e end
    end
    return out
end



-- Find the event's current position again (the calendar can shift).
local function Locate(e)
    C:Scan()
    for _, x in ipairs(C.events) do
        if x.key == e.key then return x end
    end
end

-- Officers: log this event now, with whoever is in your party/raid (or
-- online guildies in your zone if you're not grouped).
function C:LogNow(e)
    if not BW:IsOfficer() then return end
    BW.Promotions:LogEvent(e.title)
    local g = BW:GuildDB()
    if g then
        g.calLogged = g.calLogged or {}
        g.calLogged[e.key] = time()
    end
    BW:Fire("SCHEDULE_CHANGED")
end

function C:IsLogged(e)
    local g = BW:GuildDB()
    return g and g.calLogged and g.calLogged[e.key] ~= nil
end

function C:OpenBlizzardCalendar()
    if not _G.CalendarFrame and C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_Calendar") end
    local toggle = rawget(_G, "ToggleCalendar") or rawget(_G, "Calendar_Toggle")
    if toggle then pcall(toggle) else BW:Print("Type /calendar to open the calendar.") end
end

-- Options > Troubleshooting > Check calendar: what the calendar API is giving us.
function C:PrintStatus()
    if not self:Available() then
        BW:Print("Calendar: this client doesn't expose the calendar API to addons.")
        return
    end
    self:Request()
    C_Timer.After(1.5, function()
        BW:Print("Calendar: " .. #C.events .. " upcoming guild event(s) in the next month or so.")
        for i, e in ipairs(C.events) do
            if i > 8 then break end
            BW:Print(string.format("  %s  %s  (%s)", date("%a %b %d %I:%M %p", e.t), e.title, tostring(e.type)))
        end
        if #C.events == 0 then
            BW:Print("  None found. If the calendar shows guild events, it may come from another addon"
                .. " rather than Blizzard's calendar, and Border Watch can't read it.")
        end
    end)
end

for _, ev in ipairs({ "CALENDAR_UPDATE_EVENT_LIST", "CALENDAR_UPDATE_GUILD_EVENTS", "CALENDAR_NEW_EVENT",
    "CALENDAR_UPDATE_EVENT" }) do
    BW:On(ev, function() BW:Debounce("calscan", 1, function() C:Scan() end) end)
end

function C:OnLogin()
    C_Timer.After(15, function() C:Request() end)
end
