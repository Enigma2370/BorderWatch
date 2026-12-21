-- Border Watch: guild events (the Events tab).
-- Officers keep event templates (what an event is, where it usually happens,
-- how long it runs, what to bring) and schedule events from them, filling
-- in the details for that one night. Everyone sees the schedule and signs
-- up (Going / Maybe / Can't). Signed-up players get a reminder shortly
-- before the start. Synced guild-wide.
--   g.etemplates[id] = { id, name, kind, length, order, location, notes, about, u, by, deleted }
--     kind and length are free text ("Main event", "~90", "2 hours")
--   g.gevents[id]    = { id, tid, title, t, location, host, details, u, by, cancelled, deleted }
--   g.esignups[eventId][name] = { s = "yes" | "maybe" | "no", t }
--   ET: id~kind~length~updated~by~deleted~name~location~notes~about~order
--   EE: id~tid~start~updated~by~flags~title~location~host~details
--   EY: eventId~name~status~time
local _, BW = ...
local E = BW:NewModule("Events")

E.STATUS = { yes = "Going", maybe = "Maybe", no = "Can't go" }
E.REMIND = 15 * 60 -- reminder this long before the start
E.KEEP = 30 * 86400 -- forget events this long after they happened

-- Starting templates, from the guild's Events & Schedule sheet. Officers can
-- edit or delete them; every client starts with the same set.
local PRESETS = {
    { name = "Patrol Night", kind = "Main event", length = "120", location = "The Barrens",
        about = "Group open-world PvP skirmishes and conquest." },
    { name = "Raid Night", kind = "Main event", length = "180",
        about = "Guild raid night. Bosses, loot, and shenanigans." },
    { name = "Ring of Honor", kind = "Main event", length = "90",
        about = "Dueling tournaments, for fun, and sometimes prizes." },
    { name = "Camp Social", kind = "Main event", length = "90",
        about = "Community building, profession support, casual roleplay." },
    { name = "Oath of the Frontier", kind = "Sub event", length = "30", notes = "Grunt promotion",
        about = "Grunts recite the oath and state their intended path (Scout, Mystic, or Raider) before a witness and a Centurion." },
    { name = "The Hidden Path", kind = "Sub event", length = "60", notes = "Scout promotion",
        about = "Scouts slip alone into hostile Alliance towns and report back everything they find." },
    { name = "Trial of the Ancestors", kind = "Sub event", length = "60", notes = "Mystic promotion",
        about = "Mystics walk a spiritual path, answering questions about their respective school of magic at each stop." },
    { name = "The Unbroken Line", kind = "Sub event", length = "60", notes = "Raider promotion",
        about = "Raiders lead a group into an Alliance holdout and hold it for the Horde." },
    { name = "Trial of Command", kind = "Sub event", length = "120", notes = "Centurion promotion",
        about = "Pathfinders, Champions and Legionnaires opt in to lead a weekly (Main) event." },
    { name = "Oath of Command", kind = "Sub event", length = "30", notes = "Centurion promotion",
        about = "An oath ceremony, taken in front of an assembled roster." },
}

---------------------------------------------------------------------------
-- Text fields: ~ separates fields on the wire, so escape it (and line
-- breaks and pipes) inside text.
---------------------------------------------------------------------------
local function Esc(s)
    return (tostring(s or ""):gsub("\\", "\\\\"):gsub("~", "\\-"):gsub("\r?\n", "\\n"):gsub("|", "\\p"))
end
local function Unesc(s)
    return (tostring(s or ""):gsub("\\(.)", function(c)
        if c == "n" then return "\n" elseif c == "-" then return "~" elseif c == "p" then return "|" end
        return c
    end))
end
-- What people type: no colour codes or links; trimmed; capped.
E.MAX_TEXT = 2000 -- longest template description / event details

function E.CleanText(s, max, multiline)
    s = tostring(s or ""):gsub("|", "/")
    if not multiline then s = s:gsub("[\r\n]", " ") end
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s:sub(1, max or 200)
end

local function Store(key)
    local g = BW:GuildDB()
    if not g then return nil end
    g[key] = g[key] or {}
    return g[key]
end

local function NewID()
    return BW.ToB36(time()) .. BW.ToB36(math.random(0, 46655))
end

---------------------------------------------------------------------------
-- Templates
---------------------------------------------------------------------------
function E:Templates()
    local g = BW:GuildDB()
    if not g then return {} end
    if not g.etemplates then
        g.etemplates = {}
        for i, p in ipairs(PRESETS) do
            local id = "t" .. i
            g.etemplates[id] = { id = id, name = p.name, kind = p.kind, length = p.length or "", order = i,
                location = p.location or "", notes = p.notes or "", about = p.about or "", u = 0 }
        end
        -- keep whatever officers wrote on the old Events Info page
        local old = g.docs and g.docs.events
        if old and (old.u or 0) > 0 and (old.text or ""):match("%S") then
            g.etemplates.t0 = { id = "t0", name = "Events info (old page)", kind = "Other", length = "", order = #PRESETS + 1,
                location = "", notes = "", about = old.text, u = 0 }
        end
    end
    local list = {}
    for _, t in pairs(g.etemplates) do
        if not t.deleted then list[#list + 1] = t end
    end
    -- officers set the order by hand (Move up / Move down)
    table.sort(list, function(a, b)
        local oa, ob = a.order or 999, b.order or 999
        if oa ~= ob then return oa < ob end
        return a.name:lower() < b.name:lower()
    end)
    return list
end

-- Length is free text: "90", "~90", "~2 hours". As minutes, for end times.
function E.Minutes(t)
    local s = tostring(t and t.length or ""):lower()
    local n = tonumber(s:match("(%d+%.?%d*)"))
    if not n then return nil end
    if s:find("h", 1, true) then n = n * 60 end
    return math.floor(n)
end

-- "90" shows as "90 min"; anything else as typed.
function E.LengthText(t)
    local s = tostring(t and t.length or "")
    if s == "" or s == "0" then return nil end
    if s:match("^~?%s*%d+$") then return s .. " min" end
    return s
end

-- Move a template up (-1) or down (+1) in the list. Every template whose
-- number changes is saved and shared.
function E:MoveTemplate(id, dir)
    if not BW:IsOfficer() then return end
    local list = self:Templates()
    local i
    for k, t in ipairs(list) do if t.id == id then i = k end end
    local j = i and i + dir
    if not j or j < 1 or j > #list then return end
    list[i], list[j] = list[j], list[i]
    local now = time()
    for k, t in ipairs(list) do
        if t.order ~= k then
            t.order, t.u, t.by = k, now, BW:Me()
            BW.Comm:Send("ET", E.EncodeTemplate(t))
        end
    end
    BW:Fire("GEVENTS_CHANGED")
end

function E:Template(id)
    self:Templates()
    local t = (Store("etemplates") or {})[id or ""]
    return t and not t.deleted and t or nil
end

function E.EncodeTemplate(t)
    return table.concat({ t.id, Esc(t.kind), Esc(t.length), BW.ToB36(t.u or 0), t.by or "",
        t.deleted and "1" or "0", Esc(t.name), Esc(t.location), Esc(t.notes), Esc(t.about), tostring(t.order or "") }, "~")
end

function E.DecodeTemplate(data)
    local f = BW.Split(data, "~")
    if #f < 10 or f[1] == "" then return nil end
    return { id = f[1], kind = Unesc(f[2]), length = Unesc(f[3]), u = BW.FromB36(f[4]) or 0,
        by = f[5] ~= "" and f[5] or nil, deleted = f[6] == "1" or nil, name = Unesc(f[7]),
        location = Unesc(f[8]), notes = Unesc(f[9]), about = Unesc(f[10]), order = tonumber(f[11] or "") }
end

function E:SaveTemplate(t)
    if not BW:IsOfficer() then BW:Print("Only officers can edit event templates.") return end
    self:Templates()
    local store = Store("etemplates")
    local now = time()
    local old = t.id and store[t.id]
    local order = old and old.order
    if not order then
        order = 0
        for _, x in pairs(store) do order = math.max(order, x.order or 0) end
        order = order + 1
    end
    local rec = {
        id = t.id or NewID(), name = E.CleanText(t.name, 60), kind = E.CleanText(t.kind, 30),
        length = E.CleanText(t.length, 20), order = order,
        location = E.CleanText(t.location, 80), notes = E.CleanText(t.notes, 120),
        about = E.CleanText(t.about, E.MAX_TEXT, true), u = now, by = BW:Me(),
    }
    if rec.name == "" then BW:Print("Give the template a name.") return end
    store[rec.id] = rec
    BW.Comm:Send("ET", E.EncodeTemplate(rec))
    BW:Fire("GEVENTS_CHANGED")
    return rec
end

function E:DeleteTemplate(id)
    local t = self:Template(id)
    if not t or not BW:IsOfficer() then return end
    t.deleted, t.u, t.by = true, time(), BW:Me()
    BW.Comm:Send("ET", E.EncodeTemplate(t))
    BW:Fire("GEVENTS_CHANGED")
end

BW.Comm:Register("ET", function(sender, data)
    local t = E.DecodeTemplate(data)
    if not t then return end
    BW:SawData("ET", t.id, t.u)
    t.by = t.by and BW:NormalizeName(t.by)
    if not BW:IsOfficer(sender) and not (t.by and BW:IsOfficer(t.by)) then return end
    E:Templates()
    local store = Store("etemplates")
    local old = store[t.id]
    if old and t.u <= (old.u or 0) then return end
    t.order = t.order or (old and old.order)
    store[t.id] = t
    BW:Fire("GEVENTS_CHANGED")
end)

---------------------------------------------------------------------------
-- Scheduled events
---------------------------------------------------------------------------
function E:Get(id)
    local e = (Store("gevents") or {})[id or ""]
    return e and not e.deleted and e or nil
end

-- Upcoming (and in the last few hours), soonest first.
function E:Upcoming(includePast)
    local out, now = {}, time()
    for _, e in pairs(Store("gevents") or {}) do
        if not e.deleted and (includePast or e.t + 6 * 3600 > now) then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.t < b.t end)
    return out
end

function E:EndTime(e)
    local t = self:Template(e.tid)
    local m = E.Minutes(t)
    return e.t + ((m and m > 0) and m or 60) * 60
end

function E.EncodeEvent(e)
    local flags = (e.cancelled and "c" or "") .. (e.deleted and "d" or "")
    return table.concat({ e.id, e.tid or "", BW.ToB36(e.t), BW.ToB36(e.u or 0), e.by or "", flags,
        Esc(e.title), Esc(e.location), Esc(e.host), Esc(e.details) }, "~")
end

function E.DecodeEvent(data)
    local f = BW.Split(data, "~")
    if #f < 10 or f[1] == "" then return nil end
    local t = BW.FromB36(f[3])
    if not t then return nil end
    return { id = f[1], tid = f[2] ~= "" and f[2] or nil, t = t, u = BW.FromB36(f[4]) or 0,
        by = f[5] ~= "" and f[5] or nil, cancelled = f[6]:find("c", 1, true) and true or nil,
        deleted = f[6]:find("d", 1, true) and true or nil, title = Unesc(f[7]), location = Unesc(f[8]),
        host = Unesc(f[9]), details = Unesc(f[10]) }
end

function E:CanEdit(e)
    return BW:IsOfficer()
end

function E:SaveEvent(e)
    if not BW:IsOfficer() then
        BW:Print("Only officers can schedule events.")
        return
    end
    local store = Store("gevents")
    if not store then return end
    local old = e.id and store[e.id]
    local tpl = self:Template(e.tid)
    local rec = {
        id = e.id or NewID(), tid = tpl and tpl.id or nil,
        title = E.CleanText(e.title ~= "" and e.title or (tpl and tpl.name) or "", 60),
        t = tonumber(e.t), location = E.CleanText(e.location, 80), host = E.CleanText(e.host, 60),
        details = E.CleanText(e.details, E.MAX_TEXT, true), u = time(), by = (old and old.by) or BW:Me(),
        cancelled = e.cancelled or nil,
    }
    if rec.title == "" then BW:Print("Give the event a name.") return end
    if not rec.t then BW:Print("Set a date and time.") return end
    store[rec.id] = rec
    BW.Comm:Send("EE", E.EncodeEvent(rec))
    BW:Fire("GEVENTS_CHANGED")
    return rec
end

local function Touch(e, field)
    e[field], e.u = true, time()
    BW.Comm:Send("EE", E.EncodeEvent(e))
    BW:Fire("GEVENTS_CHANGED")
end
function E:Cancel(id) local e = self:Get(id); if e and self:CanEdit(e) then Touch(e, "cancelled") end end
function E:Delete(id) local e = self:Get(id); if e and self:CanEdit(e) then Touch(e, "deleted") end end

BW.Comm:Register("EE", function(sender, data)
    local e = E.DecodeEvent(data)
    if not e then return end
    BW:SawData("EE", e.id, e.u)
    local store = Store("gevents")
    if not store then return end
    local old = store[e.id]
    if old and e.u <= (old.u or 0) then return end
    e.by = e.by and BW:NormalizeName(e.by)
    -- made by an officer (anyone may relay it), or changed by an officer
    if not BW:IsOfficer(sender) and not (e.by and BW:IsOfficer(e.by)) then return end
    store[e.id] = e
    BW:Fire("GEVENTS_CHANGED")
end)

---------------------------------------------------------------------------
-- Sign-ups: everyone owns their own.
---------------------------------------------------------------------------
function E:Signups(id)
    local all = Store("esignups") or {}
    return all[id] or {}
end

function E:MyStatus(id)
    local s = self:Signups(id)[BW:Me() or ""]
    return s and s.s or nil
end

-- { yes = { names... }, maybe = {...}, no = {...} }, names sorted
function E:Groups(id)
    local out = { yes = {}, maybe = {}, no = {} }
    for name, s in pairs(self:Signups(id)) do
        if out[s.s] then table.insert(out[s.s], name) end
    end
    for _, l in pairs(out) do table.sort(l) end
    return out
end

local function PutSignup(id, name, status, t)
    local all = Store("esignups")
    if not all then return false end
    all[id] = all[id] or {}
    local old = all[id][name]
    if old and t <= (old.t or 0) then return false end
    all[id][name] = { s = status, t = t }
    return true
end

function E:SignUp(id, status)
    local e = self:Get(id)
    if not e or not BW:Me() then return end
    if status ~= "yes" and status ~= "maybe" and status ~= "no" then status = "none" end
    PutSignup(id, BW:Me(), status, time())
    BW.Comm:Send("EY", table.concat({ id, BW:Me(), status, BW.ToB36(time()) }, "~"))
    BW:Fire("GEVENTS_CHANGED")
end

BW.Comm:Register("EY", function(sender, data)
    local id, name, status, t = data:match("^([^~]+)~([^~]+)~([^~]+)~([^~]+)$")
    if not id then return end
    name = BW:NormalizeName(name) or name
    -- only your own sign-up, unless it's being relayed for someone offline
    if name ~= sender and BW:IsOnline(name) then return end
    t = BW.FromB36(t)
    BW:SawData("EY", id .. name, t)
    if t and PutSignup(id, name, status, t) then BW:Fire("GEVENTS_CHANGED") end
end)

---------------------------------------------------------------------------
-- Sharing, tidying, reminders
---------------------------------------------------------------------------
function E:OnShare(requester)
    if not requester then return end
    self:Templates() -- (makes sure the starting templates exist first)
    for id, t in pairs(Store("etemplates") or {}) do
        if (t.u or 0) > 0 then
            BW:ScheduleRelay("ET", id, t.u, function() BW.Comm:Send("ET", E.EncodeTemplate(t)) end)
        end
    end
    for id, e in pairs(Store("gevents") or {}) do
        BW:ScheduleRelay("EE", id, e.u, function() BW.Comm:Send("EE", E.EncodeEvent(e)) end)
    end
    for id, list in pairs(Store("esignups") or {}) do
        for name, s in pairs(list) do
            BW:ScheduleRelay("EY", id .. name, s.t, function()
                BW.Comm:Send("EY", table.concat({ id, name, s.s, BW.ToB36(s.t) }, "~"))
            end)
        end
    end
end

function E:Tidy()
    local now = time()
    local events, signups = Store("gevents"), Store("esignups")
    if not events then return end
    for id, e in pairs(events) do
        if e.t < now - E.KEEP then
            events[id] = nil
            if signups then signups[id] = nil end
        end
    end
    if signups then
        for id in pairs(signups) do if not events[id] then signups[id] = nil end end
    end
end

E.reminded = {}
function E:CheckReminders()
    local now = time()
    for _, e in ipairs(self:Upcoming()) do
        local st = self:MyStatus(e.id)
        if not e.cancelled and (st == "yes" or st == "maybe") and not self.reminded[e.id]
            and e.t > now and e.t - now <= E.REMIND then
            self.reminded[e.id] = true
            local mins = math.max(1, math.floor((e.t - now) / 60 + 0.5))
            BW.Notify:Show("event", string.format("|cffffd100%s|r starts in %d minute%s%s.", e.title, mins,
                mins == 1 and "" or "s", e.location ~= "" and (" at " .. e.location) or ""), {
                { "Show event", function() BW.EventsUI:Show(e.id) end },
                { "OK" },
            }, 120)
        end
    end
end

function E:OnLogin()
    C_Timer.After(15, function() E:Tidy() end)
    C_Timer.NewTicker(60, function() E:CheckReminders() end)
end

---------------------------------------------------------------------------
-- Dates typed by officers: "2026-12-18" and "7:30 PM" / "19:30".
---------------------------------------------------------------------------
function E.ParseWhen(dateText, timeText)
    local y, m, d = tostring(dateText or ""):match("^%s*(%d%d%d%d)%-(%d%d?)%-(%d%d?)%s*$")
    if not y then return nil, "Date: use YYYY-MM-DD, like 2026-12-18." end
    local s = tostring(timeText or ""):lower():gsub("%s", "")
    local h, mi, ap = s:match("^(%d%d?):?(%d%d)([ap]?)m?$")
    if not h then h, ap = s:match("^(%d%d?)([ap])m?$"); mi = "0" end
    if not h then return nil, "Time: use 19:30 or 7:30 PM." end
    h, mi = tonumber(h), tonumber(mi)
    if ap == "p" and h < 12 then h = h + 12 elseif ap == "a" and h == 12 then h = 0 end
    if h > 23 or mi > 59 then return nil, "Time: use 19:30 or 7:30 PM." end
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = h, min = mi, sec = 0 })
end
