-- Border Watch: the Events tab (everyone).
--   Upcoming:   the schedule. Click an event for its details and to sign up
--               (Going / Maybe / Can't go). Officers schedule, edit, cancel,
--               and log attendance from the "Going" list. Guild calendar
--               events are listed too (read only).
--   Information: event templates: what each kind of event is (replaces the
--               old Events Info page). Officers keep them, set their order,
--               and schedule events from them.
--   Attendance: officers only: logged attendance (counts toward promotions).
-- Data and syncing live in Events.lua.
local _, BW = ...
local EU = BW:NewModule("EventsUI")

local GOLD, GREY, GREEN, RED, BLUE = "|cffffd100", "|cff888888", "|cff40ff40", "|cffff6060", "|cff4fc3f7"
local STATUS_COLOR = { yes = GREEN, maybe = GOLD, no = RED }

local function Lib() return BW.UI.lib end
local function Label(parent, text, font) return Lib().Label(parent, text, font) end
local function Esc(s) return (tostring(s or ""):gsub("|", "||")) end

local function When(t, tid)
    local tpl = BW.Events:Template(tid)
    local mins = BW.Events.Minutes(tpl) or 0
    local s = date("%a %b %d, %I:%M %p", t)
    if mins > 0 then s = s .. " - " .. date("%I:%M %p", t + mins * 60) end
    return s
end

local function Relative(t)
    local d = t - time()
    if d < -6 * 3600 then return "over" end
    if d <= 0 then return "now" end
    if d < 3600 then return string.format("in %d min", math.ceil(d / 60)) end
    if d < 86400 then return string.format("in %d h", math.floor(d / 3600)) end
    return string.format("in %d days", math.floor(d / 86400))
end

-- A boxed multi-line text input.
local function MultiBox(parent, maxLetters)
    return Lib().ScrollEdit(parent, maxLetters)
end

-- Formatting buttons above a description box.
local function Formatting(f, box, y)
    local bar = Lib().FormatBar(f, function() return box.eb end, 48)
    bar:SetPoint("TOPLEFT", 16, y)
    bar:SetPoint("RIGHT", -14, 0)
    return bar
end

local function Field(f, text, y, w, maxLetters)
    local l = Label(f, text, "GameFontHighlight")
    l:SetPoint("TOPLEFT", 18, y)
    local eb = BW.OfficerUI.Input(f, w, maxLetters)
    eb:SetPoint("TOPLEFT", 120, y + 3)
    return eb
end

---------------------------------------------------------------------------
-- Event editor
---------------------------------------------------------------------------
local evEditor
function EU:EditEvent(e, tid)
    local E = BW.Events
    if not evEditor then
        local f = BW.OfficerUI.Dialog("BorderWatchEventEditor", 560, 450, "")
        local tl = Label(f, "Template:", "GameFontHighlight")
        tl:SetPoint("TOPLEFT", 18, -48)
        f.tid = nil
        local function TplName(id)
            local t = id and E:Template(id)
            return t and t.name or "(none)"
        end
        f.tplDD = Lib().Dropdown(f, 260, function() return f.tid or "" end, function(id)
            f.tid = id ~= "" and id or nil
            local t = f.tid and E:Template(f.tid)
            if t then -- fill in the template's defaults
                f.titleBox:SetText(t.name)
                if t.location ~= "" then f.loc:SetText(t.location) end
            end
            f.tplDD:Refresh()
        end, function()
            local ids = { "" }
            for _, t in ipairs(E:Templates()) do ids[#ids + 1] = t.id end
            return ids
        end, TplName)
        f.tplDD:SetPoint("LEFT", tl, "RIGHT", 34, 0)
        f.titleBox = Field(f, "Name:", -84, 300, 60)
        f.dateBox = Field(f, "Date:", -112, 110, 10)
        local dh = Label(f, GREY .. "YYYY-MM-DD|r", "GameFontDisableSmall")
        dh:SetPoint("LEFT", f.dateBox, "RIGHT", 8, 0)
        f.timeBox = Field(f, "Time:", -140, 110, 8)
        local th = Label(f, GREY .. "19:30 or 7:30 PM (your local time)|r", "GameFontDisableSmall")
        th:SetPoint("LEFT", f.timeBox, "RIGHT", 8, 0)
        f.loc = Field(f, "Location:", -168, 300, 80)
        f.host = Field(f, "Host:", -196, 200, 60)
        local dl = Label(f, "Details for this event:", "GameFontHighlight")
        dl:SetPoint("TOPLEFT", 18, -226)
        f.details = MultiBox(f, E.MAX_TEXT)
        f.detailsBar = Formatting(f, f.details, -244)
        f.details:SetPoint("TOPLEFT", 14, -272)
        f.details:SetPoint("BOTTOMRIGHT", -14, 44)
        f.save = BW.Theme:Button(f, "Save", 90, 22)
        f.save:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
        f.close:SetText("Cancel")
        evEditor = f
    end
    local f = evEditor
    local tpl = E:Template(tid or (e and e.tid))
    f.editing = e
    f.tid = tpl and tpl.id or nil
    f.tplDD:Refresh()
    f.title:SetText(e and "Edit event" or "Schedule an event")
    local start = e and e.t or (time() + 86400)
    f.titleBox:SetText(e and e.title or (tpl and tpl.name) or "")
    f.dateBox:SetText(date("%Y-%m-%d", start))
    f.timeBox:SetText(e and date("%H:%M", e.t) or "19:00")
    f.loc:SetText(e and e.location or (tpl and tpl.location) or "")
    f.host:SetText(e and e.host or BW:Short(BW:Me() or ""))
    f.details.eb:SetText(e and e.details or "")
    f.save:SetScript("OnClick", function()
        local t, err = E.ParseWhen(f.dateBox:GetText(), f.timeBox:GetText())
        if not t then BW:Print(err) return end
        local rec = E:SaveEvent({ id = e and e.id, tid = f.tid, title = f.titleBox:GetText(), t = t,
            location = f.loc:GetText(), host = f.host:GetText(), details = f.details.eb:GetText(),
            cancelled = e and e.cancelled })
        if rec then
            f:Hide()
            EU:Show(rec.id)
        end
    end)
    f:Show()
    f.titleBox:SetFocus()
end

---------------------------------------------------------------------------
-- Template editor
---------------------------------------------------------------------------
local tplEditor
function EU:EditTemplate(t)
    local E = BW.Events
    if not tplEditor then
        local f = BW.OfficerUI.Dialog("BorderWatchTemplateEditor", 560, 450, "")
        f.name = Field(f, "Name:", -50, 300, 60)
        f.kind = Field(f, "Type:", -78, 160, 30)
        local kh = Label(f, GREY .. "e.g. Main event, Sub event|r", "GameFontDisableSmall")
        kh:SetPoint("LEFT", f.kind, "RIGHT", 8, 0)
        f.dur = Field(f, "Length:", -106, 90, 20)
        local dh = Label(f, GREY .. "minutes, e.g. 90 or ~90, or ~2 hours|r", "GameFontDisableSmall")
        dh:SetPoint("LEFT", f.dur, "RIGHT", 8, 0)
        f.loc = Field(f, "Location:", -134, 300, 80)
        f.notes = Field(f, "Requirements:", -162, 300, 120)
        local al = Label(f, "What it is (shown to everyone):", "GameFontHighlight")
        al:SetPoint("TOPLEFT", 18, -192)
        f.about = MultiBox(f, E.MAX_TEXT)
        f.aboutBar = Formatting(f, f.about, -210)
        f.about:SetPoint("TOPLEFT", 14, -238)
        f.about:SetPoint("BOTTOMRIGHT", -14, 44)
        f.save = BW.Theme:Button(f, "Save", 90, 22)
        f.save:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
        f.close:SetText("Cancel")
        tplEditor = f
    end
    local f = tplEditor
    f.title:SetText(t and "Edit event template" or "New event template")
    f.name:SetText(t and t.name or "")
    f.kind:SetText(t and t.kind or "Main event")
    f.dur:SetText(t and t.length or "60")
    f.loc:SetText(t and t.location or "")
    f.notes:SetText(t and t.notes or "")
    f.about.eb:SetText(t and t.about or "")
    f.save:SetScript("OnClick", function()
        local rec = E:SaveTemplate({ id = t and t.id, name = f.name:GetText(), kind = f.kind:GetText(),
            length = f.dur:GetText(), location = f.loc:GetText(), notes = f.notes:GetText(),
            about = f.about.eb:GetText() })
        if rec then f:Hide(); EU.selectedTemplate = rec.id; BW.UI:Refresh() end
    end)
    f:Show()
    f.name:SetFocus()
end

StaticPopupDialogs["BORDERWATCH_EVENT_DELETE"] = {
    text = "Delete \"%s\"? Sign-ups are lost.",
    button1 = "Delete",
    button2 = "Cancel",
    OnAccept = function(_, id) BW.Events:Delete(id) end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["BORDERWATCH_EVENT_CANCEL"] = {
    text = "Cancel \"%s\"? It stays on the schedule, marked cancelled.",
    button1 = "Cancel event",
    button2 = "Keep it",
    OnAccept = function(_, id) BW.Events:Cancel(id) end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["BORDERWATCH_TEMPLATE_DELETE"] = {
    text = "Delete the template \"%s\"? Events already scheduled from it stay.",
    button1 = "Delete",
    button2 = "Cancel",
    OnAccept = function(_, id) BW.Events:DeleteTemplate(id) end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

---------------------------------------------------------------------------
-- A list on the left, details on the right
---------------------------------------------------------------------------
local function Split(view, top)
    view.list = Lib().MakeList(view, 24)
    view.list.scroll:SetPoint("TOPLEFT", 0, top)
    view.list.scroll:SetPoint("BOTTOMLEFT", 0, 0)
    view.list.scroll:SetWidth(300)
    local d = CreateFrame("Frame", nil, view, "BackdropTemplate")
    BW.Theme:Panel(d, 0.4)
    d:SetPoint("TOPLEFT", view.list.scroll, "TOPRIGHT", 26, 0)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    d.empty = Label(d, "", "GameFontDisable")
    d.empty:SetPoint("CENTER")
    d.title = Label(d, "", "GameFontNormalLarge")
    d.title:SetPoint("TOPLEFT", 10, -10)
    d.title:SetPoint("RIGHT", -10, 0)
    d.title:SetWordWrap(false)
    d.line1 = Label(d, "", "GameFontHighlight")
    d.line1:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -6)
    d.line1:SetPoint("RIGHT", -10, 0)
    d.line2 = Label(d, "", "GameFontHighlightSmall")
    d.line2:SetPoint("TOPLEFT", d.line1, "BOTTOMLEFT", 0, -4)
    d.line2:SetPoint("RIGHT", -10, 0)
    -- the description: formatted (headings, colours...) and scrolls when long
    d.body = Lib().HtmlBox(d, { bare = true, font = "GameFontHighlightSmall", escape = true })
    d.body:SetPoint("TOPLEFT", d.line2, "BOTTOMLEFT", 0, -10)
    d.body:SetPoint("BOTTOMRIGHT", -8, 40) -- above the buttons
    d.btns = {}
    for i = 1, 6 do
        local b = BW.Theme:Button(d, "", 96, 22)
        if i == 1 then b:SetPoint("BOTTOMLEFT", 10, 10) else b:SetPoint("LEFT", d.btns[i - 1], "RIGHT", 6, 0) end
        d.btns[i] = b
    end
    view.d = d
    return d
end

local function SetButtons(d, specs)
    for i, b in ipairs(d.btns) do
        local s = specs and specs[i]
        b:SetShown(s ~= nil)
        if s then
            b:SetText(s[1])
            b:SetWidth(s.width or 96)
            b:SetScript("OnClick", s[2])
            b:SetEnabled(s.enabled ~= false)
        end
    end
end

local function ShowDetails(d, on)
    for _, w in ipairs({ d.title, d.line1, d.line2, d.body }) do w:SetShown(on) end
    for _, w in ipairs(rawget(d, "extra") or {}) do w:SetShown(on) end
    d.empty:SetShown(not on)
end

---------------------------------------------------------------------------
-- Upcoming
---------------------------------------------------------------------------
local function BuildUpcoming(view)
    local E, Cal = BW.Events, BW.Calendar
    local t = Label(view, "Upcoming events", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 4, -2)
    view.new = BW.Theme:Button(view, "+ Schedule event", 140, 22)
    view.new:SetPoint("TOPRIGHT", -4, 0)
    view.new:SetScript("OnClick", function() EU:EditEvent(nil, nil) end)
    local d = Split(view, -30)
    -- sign-ups
    -- sign-ups sit at the bottom, above the buttons; who's going grows
    -- upwards, and the description scrolls in the space left above
    d.going = Label(d, "", "GameFontHighlightSmall")
    d.going:SetPoint("BOTTOMLEFT", 10, 40)
    d.going:SetPoint("RIGHT", -10, 0)
    d.going:SetJustifyH("LEFT")
    d.going:SetWordWrap(true)
    d.signRow = CreateFrame("Frame", nil, d)
    d.signRow:SetPoint("BOTTOMLEFT", d.going, "TOPLEFT", 0, 6)
    d.signRow:SetSize(330, 24)
    d.body:ClearAllPoints()
    d.body:SetPoint("TOPLEFT", d.line2, "BOTTOMLEFT", 0, -10)
    d.body:SetPoint("RIGHT", -8, 0)
    d.body:SetPoint("BOTTOM", d.signRow, "TOP", 0, 8)
    d.sign = {}
    local order = { "yes", "maybe", "no" }
    for i, st in ipairs(order) do
        local b = BW.Theme:Button(d.signRow, E.STATUS[st], 96, 22)
        b:SetPoint("LEFT", (i - 1) * 102, 0)
        b.status = st
        d.sign[i] = b
    end
    d.extra = { d.signRow, d.going }

    function view:Refresh()
        local officer = BW:IsOfficer()
        self.new:SetShown(officer)
        if Cal:Available() and time() - (Cal.scanned or 0) > 60 then Cal:Request() end
        local rows, items = {}, {}
        for _, e in ipairs(E:Upcoming()) do
            local g = E:Groups(e.id)
            local mine = E:MyStatus(e.id)
            items[#items + 1] = { kind = "bw", e = e }
            rows[#rows + 1] = {
                text = string.format("%s%s|r  %s%s|r  %s%s", GOLD, date("%a %b %d  %I:%M %p", e.t),
                    e.cancelled and GREY or "", Esc(e.title), e.cancelled and (RED .. "cancelled|r") or (GREY .. #g.yes .. " going|r"),
                    mine and (" " .. STATUS_COLOR[mine] .. "(" .. E.STATUS[mine] .. ")|r") or ""),
                onClick = function() EU.selected = e.id; view:Refresh() end,
            }
        end
        for _, c in ipairs(Cal:Upcoming()) do
            items[#items + 1] = { kind = "cal", e = c }
            rows[#rows + 1] = {
                text = string.format("%s%s|r  %s  %s(calendar)|r", GOLD, date("%a %b %d  %I:%M %p", c.t), Esc(c.title), GREY),
                onClick = function() EU.selected = "cal:" .. c.key; view:Refresh() end,
            }
        end
        if #rows == 0 then
            rows[1] = { text = GREY .. (officer and "Nothing scheduled. Use + Schedule event, or Schedule under Information." or "Nothing scheduled yet.") .. "|r" }
        end
        -- mark the selected one
        local sel
        for i, it in ipairs(items) do
            local id = it.kind == "bw" and it.e.id or ("cal:" .. it.e.key)
            if id == EU.selected then sel = it; rows[i].text = BLUE .. "> |r" .. rows[i].text end
        end
        if not sel and items[1] then sel = items[1]; EU.selected = items[1].kind == "bw" and items[1].e.id or ("cal:" .. items[1].e.key) end
        self.list:SetData(rows)

        if not sel then
            d.empty:SetText("Pick an event on the left.")
            ShowDetails(d, false)
            SetButtons(d, nil)
            return
        end
        ShowDetails(d, true)
        if sel.kind == "cal" then
            local c = sel.e
            d.title:SetText(Esc(c.title))
            d.line1:SetText(date("%A %B %d, %I:%M %p", c.t) .. "  " .. GREY .. Relative(c.t) .. "|r")
            d.line2:SetText(GREY .. "From the guild calendar" .. (c.by and (", by " .. BW:Short(c.by)) or "") .. "|r")
            d.body:SetDoc("Sign up for this one in the in-game calendar.")
            d.signRow:Hide()
            d.going:SetText("")
            SetButtons(d, { { "Open calendar", function() Cal:OpenBlizzardCalendar() end, width = 120 } })
            return
        end
        local e = sel.e
        local tpl = E:Template(e.tid)
        d.title:SetText((e.cancelled and (RED .. "Cancelled:|r ") or "") .. Esc(e.title))
        d.line1:SetText(When(e.t, e.tid) .. "  " .. GREY .. Relative(e.t) .. "|r")
        local parts = {}
        if e.location ~= "" then parts[#parts + 1] = GOLD .. "Where|r " .. Esc(e.location) end
        if e.host ~= "" then parts[#parts + 1] = GOLD .. "Host|r " .. Esc(e.host) end
        if tpl and tpl.notes ~= "" then parts[#parts + 1] = GOLD .. "Requirements|r " .. Esc(tpl.notes) end
        d.line2:SetText(table.concat(parts, "    "))
        local body = {}
        if e.details ~= "" then body[#body + 1] = e.details end
        if tpl and tpl.about ~= "" then body[#body + 1] = tpl.about end
        d.body:SetDoc(#body > 0 and table.concat(body, "\n\n") or "[i]No details yet.[/i]")
        -- sign-ups
        local mine = E:MyStatus(e.id)
        d.signRow:SetShown(not e.cancelled)
        for _, b in ipairs(d.sign) do
            BW.Theme:SetSelected(b, mine == b.status)
            b:SetScript("OnClick", function() E:SignUp(e.id, mine == b.status and "none" or b.status) end)
        end
        local g = E:Groups(e.id)
        local function Names(list)
            local out = {}
            for _, n in ipairs(list) do out[#out + 1] = BW:ColorName(n):gsub("|T.-|t", "") end
            return #out > 0 and table.concat(out, ", ") or (GREY .. "nobody yet|r")
        end
        d.going:SetText(string.format("%sGoing (%d):|r %s\n%sMaybe (%d):|r %s\n%sCan't go (%d):|r %s",
            GREEN, #g.yes, Names(g.yes), GOLD, #g.maybe, Names(g.maybe), RED, #g.no, Names(g.no)))
        if officer then
            SetButtons(d, {
                { "Edit", function() EU:EditEvent(e) end, width = 70 },
                { e.cancelled and "Restore" or "Cancel event", function()
                    if e.cancelled then
                        E:SaveEvent({ id = e.id, tid = e.tid, title = e.title, t = e.t, location = e.location,
                            host = e.host, details = e.details, cancelled = nil })
                    else
                        StaticPopup_Show("BORDERWATCH_EVENT_CANCEL", e.title, nil, e.id)
                    end
                end, width = 100 },
                { "Delete", function() StaticPopup_Show("BORDERWATCH_EVENT_DELETE", e.title, nil, e.id) end, width = 70 },
                { "Log attendance", function()
                    local set = {}
                    for _, n in ipairs(g.yes) do set[n] = true end
                    BW.Promotions:LogEventWith(e.title, set, e.t)
                end, width = 120, enabled = #g.yes > 0 and e.t <= time() + 3600 },
            })
        else
            SetButtons(d, nil)
        end
    end
end

---------------------------------------------------------------------------
-- Templates
---------------------------------------------------------------------------
local function BuildTemplates(view)
    local E = BW.Events
    local t = Label(view, "Event information", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 4, -2)
    local hint = Label(view, "What each kind of guild event is.", "GameFontDisableSmall")
    hint:SetPoint("LEFT", t, "RIGHT", 10, 0)
    view.new = BW.Theme:Button(view, "+ New template", 130, 22)
    view.new:SetPoint("TOPRIGHT", -4, 0)
    view.new:SetScript("OnClick", function() EU:EditTemplate(nil) end)
    local d = Split(view, -30)

    function view:Refresh()
        local officer = BW:IsOfficer()
        self.new:SetShown(officer)
        local rows, lastKind, first = {}, nil, nil
        for _, tp in ipairs(E:Templates()) do
            if tp.kind ~= lastKind then
                lastKind = tp.kind
                rows[#rows + 1] = { text = GOLD .. (tp.kind ~= "" and Esc(tp.kind) or "Other") .. "|r" }
            end
            first = first or tp.id
            local sel = tp.id == EU.selectedTemplate
            rows[#rows + 1] = {
                text = (sel and (BLUE .. "> |r") or "   ") .. Esc(tp.name),
                onClick = function() EU.selectedTemplate = tp.id; view:Refresh() end,
            }
        end
        if #rows == 0 then rows[1] = { text = GREY .. "No templates yet.|r" } end
        if not E:Template(EU.selectedTemplate) then EU.selectedTemplate = first end
        self.list:SetData(rows)
        local tp = E:Template(EU.selectedTemplate)
        if not tp then
            d.empty:SetText("Pick a template on the left.")
            ShowDetails(d, false)
            SetButtons(d, nil)
            return
        end
        ShowDetails(d, true)
        d.title:SetText(Esc(tp.name))
        local l1 = { tp.kind ~= "" and Esc(tp.kind) or "Other" }
        local len = E.LengthText(tp)
        if len then l1[#l1 + 1] = Esc(len) end
        if tp.location ~= "" then l1[#l1 + 1] = Esc(tp.location) end
        d.line1:SetText(table.concat(l1, "  -  "))
        d.line2:SetText(tp.notes ~= "" and (GOLD .. "Requirements|r " .. Esc(tp.notes)) or "")
        d.body:SetDoc(tp.about ~= "" and tp.about or "[i]No description yet.[/i]")
        if officer then
            SetButtons(d, {
                { "Schedule", function() EU:EditEvent(nil, tp.id) end, width = 80 },
                { "Edit", function() EU:EditTemplate(tp) end, width = 56 },
                { "Delete", function() StaticPopup_Show("BORDERWATCH_TEMPLATE_DELETE", tp.name, nil, tp.id) end, width = 60 },
                { "Move up", function() E:MoveTemplate(tp.id, -1) end, width = 76 },
                { "Move down", function() E:MoveTemplate(tp.id, 1) end, width = 84 },
            })
        else
            SetButtons(d, nil)
        end
    end
end

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------
function EU:BuildPage(page)
    local L = Lib()
    local views, tabs, current = {}, {}, "upcoming"
    local defs = {
        { key = "templates", label = "Information", build = BuildTemplates },
        { key = "upcoming", label = "Upcoming", build = BuildUpcoming },
        { key = "attendance", label = "Attendance", build = function(v) L.BuildEventsView(v, v) end, officer = true },
    }
    for i, def in ipairs(defs) do
        local b = BW.Theme:Button(page, def.label, 140, 20)
        b:SetPoint("TOPLEFT", (i - 1) * 144, 0)
        b:SetScript("OnClick", function() current = def.key; page:Refresh() end)
        tabs[def.key] = b
        local v = CreateFrame("Frame", nil, page)
        v:SetPoint("TOPLEFT", 0, -28)
        v:SetPoint("BOTTOMRIGHT")
        v:Hide()
        def.build(v)
        views[def.key] = v
    end
    page.views, page.tabs = views, tabs
    function page:ShowView(key) if views[key] then current = key; page:Refresh() end end
    function page:Refresh()
        local officer = BW:IsOfficer()
        if current == "attendance" and not officer then current = "upcoming" end
        for _, def in ipairs(defs) do
            tabs[def.key]:SetShown(officer or not def.officer)
            BW.Theme:SetSelected(tabs[def.key], def.key == current)
            views[def.key]:SetShown(def.key == current)
        end
        views[current]:Refresh()
    end
end

-- Open the Events tab on one event.
function EU:Show(id)
    BW.UI:Build()
    if not BW.UI.frame:IsShown() then BW.UI.frame:Show() end
    EU.selected = id
    BW.UI:ShowPage("events", "upcoming")
end

BW:Listen("GEVENTS_CHANGED", function() BW:Debounce("uirefresh", 0.2, function() BW.UI:Refresh() end) end)
