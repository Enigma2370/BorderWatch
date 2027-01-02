-- Border Watch: the Raiding tab > Reserves, and the loot window.
--   By raider: everyone's reserves and who's missing (Remind / Set)
--   By item:   every reserved item and who rolls for it
--   My picks:  the raid's loot by boss, with who already reserved each item
--   Loot log:  who won what, and how
-- The data, the !sr whisper commands and the rolls are in Reserves.lua.
local _, BW = ...
local RU = BW:NewModule("ReservesUI")
local R, RL = BW.Reserves, BW.RaidLoot

local GOLD, GREY, GREEN, RED, ORANGE, EPIC = "|cffffd100", "|cff888888", "|cff40ff40", "|cffff6060", "|cffffb25e", "|cffb975ff"

local function Lib() return BW.UI.lib end
local function Label(parent, text, font) return Lib().Label(parent, text, font) end
local function Esc(s) return (tostring(s or ""):gsub("|", "||")) end

local function ColorNames(names)
    local out = {}
    for i, n in ipairs(names) do out[i] = R:Color(n) end
    return table.concat(out, ", ")
end

local function ItemTooltip(item, names)
    return function(tt)
        if item.id then pcall(tt.SetHyperlink, tt, "item:" .. item.id) else tt:AddLine(item.name, 0.73, 0.46, 1) end
        if names and #names > 0 and not (TooltipDataProcessor and item.id) then
            tt:AddLine("Soft reserved by " .. #names, 1, 0.82, 0)
            tt:AddLine(ColorNames(names), 1, 1, 1, true)
        end
    end
end

-- Fill a list whose rows have columns. cols = { x1, x2, ... }; each row has
-- text (the first column) and cells = { second, third, ... }.
local function SetColumns(list, rows, cols)
    list:SetData(rows)
    for i, d in ipairs(rows) do
        local r = list:Row(i)
        r.cells = rawget(r, "cells") or {}
        for c = 1, math.max(#cols, #r.cells) do
            local fs = r.cells[c]
            if not fs then
                fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(false)
                r.cells[c] = fs
            end
            local text = d.cells and d.cells[c]
            fs:SetShown(text ~= nil)
            if text then
                fs:ClearAllPoints()
                fs:SetPoint("LEFT", cols[c], 0)
                fs:SetWidth((cols[c + 1] or d.right or 724) - cols[c] - 6)
                fs:SetText(text)
            end
        end
        if d.cells then r.text:SetPoint("RIGHT", r, "LEFT", cols[1] - 6, 0) end
    end
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
StaticPopupDialogs["BORDERWATCH_RESERVES_END"] = {
    text = "End this raid's reserves? Everyone's reserves and +1s are cleared. The loot log is kept.",
    button1 = "End raid",
    button2 = "Cancel",
    OnAccept = function() R:Finish() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

local setup = { raid = "barrow" } -- what the raid leader is about to open

local function BuildReserves(view)
    local current, query, target = "raiders", "", nil
    local boss = 1

    -- top row
    view.raid = Lib().Dropdown(view, 190, function() return setup.raid end,
        function(k) setup.raid = k; setup.need = nil; view:Refresh() end,
        function() return RL.order end,
        function(k) local r = RL:Raid(k) return r and (r.name .. " (" .. r.size .. ")") or "?" end)
    view.raid:SetPoint("TOPLEFT", 4, -2)
    view.need = BW.Theme:Button(view, "", 110, 22)
    view.need:SetPoint("LEFT", view.raid, "RIGHT", 8, 0)
    view.need:SetScript("OnClick", function()
        setup.need = (setup.need or R.DefaultNeed(RL:Raid(setup.raid))) % 3 + 1
        view:Refresh()
    end)
    view.title = Label(view, "", "GameFontNormalLarge")
    view.title:SetPoint("TOPLEFT", 4, -2)
    view.sub = Label(view, "", "GameFontHighlightSmall")
    view.sub:SetPoint("TOPLEFT", 4, -20)
    view.sub:SetWidth(380)
    view.sub:SetWordWrap(false)
    view.top = {}
    for i = 1, 4 do
        local b = BW.Theme:Button(view, "", 84, 22)
        if i == 1 then b:SetPoint("TOPRIGHT", -4, -4) else b:SetPoint("RIGHT", view.top[i - 1], "LEFT", -5, 0) end
        view.top[i] = b
    end
    local function TopButtons(specs)
        for i, b in ipairs(view.top) do
            local s = specs[i]
            b:SetShown(s ~= nil)
            if s then b:SetText(s[1]); b:SetWidth(s[3] or 84); b:SetScript("OnClick", s[2]) end
        end
    end

    -- which view
    local defs = { { "raiders", "By raider" }, { "items", "By item" }, { "picks", "My picks" }, { "log", "Loot log" } }
    view.btns = {}
    for i, def in ipairs(defs) do
        local b = BW.Theme:Button(view, def[2], 90, 20)
        b:SetPoint("TOPLEFT", 2 + (i - 1) * 94, -38)
        b:SetScript("OnClick", function() current = def[1]; target = nil; view:Refresh() end)
        view.btns[def[1]] = b
    end
    view.rules = Label(view, "", "GameFontDisableSmall")
    view.rules:SetPoint("TOPRIGHT", -6, -42)
    view.rules:SetJustifyH("RIGHT")

    -- column titles (By raider, By item, Loot log)
    view.heads = {}
    for i = 1, 5 do view.heads[i] = Label(view, "", "GameFontNormalSmall") end
    local function Heads(texts, xs)
        for i, h in ipairs(view.heads) do
            h:SetShown(texts[i] ~= nil)
            if texts[i] then h:ClearAllPoints(); h:SetPoint("TOPLEFT", xs[i], -64); h:SetText(texts[i]) end
        end
    end

    view.list = Lib().MakeList(view, 22)
    view.list.scroll:SetPoint("TOPLEFT", 0, -80)
    view.list.scroll:SetPoint("BOTTOMRIGHT", -26, 22)

    -- My picks: bosses on the left, loot on the right
    local p = CreateFrame("Frame", nil, view)
    p:SetPoint("TOPLEFT", 0, -62)
    p:SetPoint("BOTTOMRIGHT", 0, 22)
    view.picks = p
    p.mine = Label(p, "", "GameFontHighlightSmall")
    p.mine:SetPoint("TOPLEFT", 4, -2)
    p.mine:SetPoint("RIGHT", -210, 0)
    p.mine:SetHeight(50)
    p.mine:SetJustifyV("TOP")
    p.mine:SetWordWrap(true)
    p.search = Lib().SearchBox(p, function(t) query = t or ""; view:Refresh() end)
    p.search:SetWidth(180)
    p.search:SetPoint("TOPRIGHT", -8, -2)
    p.bosses = Lib().MakeList(p, 20)
    p.bosses.scroll:SetPoint("TOPLEFT", 0, -56)
    p.bosses.scroll:SetPoint("BOTTOMLEFT", 0, 0)
    p.bosses.scroll:SetWidth(170)
    p.loot = Lib().MakeList(p, 22)
    p.loot.scroll:SetPoint("TOPLEFT", p.bosses.scroll, "TOPRIGHT", 28, 0)
    p.loot.scroll:SetPoint("BOTTOMRIGHT", -26, 0)

    -- bottom line
    view.status = Label(view, "", "GameFontHighlightSmall")
    view.status:SetPoint("BOTTOMLEFT", 4, 3)
    view.status:SetPoint("RIGHT", -120, 0)
    view.status:SetWordWrap(false)
    view.send = BW.Theme:Button(view, "", 110, 20)
    view.send:SetPoint("BOTTOMRIGHT", -2, 0)
    view.send:SetScript("OnClick", function() R:SendByClick() end)

    function view:ShowPicksFor(name) target = name; current = "picks"; self:Refresh() end
    function view:ShowPart(key) current = key; target = nil; self:Refresh() end

    -----------------------------------------------------------------------
    local function Raiders(v, keeper)
        local manage = R:IsManager() and not v.guess
        local w = math.floor(400 / v.need)
        local cols = {}
        for i = 1, v.need do cols[i] = 160 + (i - 1) * w end
        cols[v.need + 1] = 556
        local texts, xs = { "Raider" }, { 6 }
        for i = 1, v.need do texts[i + 1] = v.need > 1 and ("Reserve " .. i) or "Reserve"; xs[i + 1] = cols[i] + 2 end
        texts[#texts + 1], xs[#xs + 1] = "Status", 558
        Heads(texts, xs)

        local rows, listed = {}, {}
        local function Row(name, gone)
            listed[name] = true
            local picks = v.picks[name] or {}
            local cells = {}
            for i = 1, v.need do
                local n = picks[i]
                local won = n and v.won and v.won[n] and v.won[n][name]
                cells[i] = n and (EPIC .. n .. "|r" .. (won and (GREEN .. " won|r") or "")) or (GREY .. "Empty|r")
            end
            local left = v.need - #picks
            cells[v.need + 1] = gone and (GREY .. "left the raid|r") or left <= 0 and (GREEN .. "Ready|r")
                or (RED .. (manage and "Missing" or ("Missing " .. left)) .. "|r")
            local plus = v.plus and v.plus[name]
            local row = { text = R:Color(name) .. (plus and (GOLD .. "  +" .. plus .. "|r") or ""), cells = cells, right = manage and not gone and 620 or nil }
            if manage and not gone then
                row.buttons = { { label = "Set", width = 44, onClick = function() view:ShowPicksFor(name) end } }
                if keeper and left > 0 and name ~= R:Me() then
                    row.buttons[2] = { label = "Remind", width = 58, onClick = function() R:Remind(name); R:Say("Reminded " .. name .. ".") end }
                end
            end
            rows[#rows + 1] = row
        end
        for _, m in ipairs(R:Group()) do Row(m.name) end
        for name in pairs(v.picks) do if not listed[name] then Row(name, true) end end
        SetColumns(view.list, rows, cols)
    end

    local function Items(v, keeper)
        Heads({ "Item", "Reserved by" }, { 6, 262 })
        local rows = {}
        for _, b in ipairs(RL:Raid(v.raid).bosses) do
            local first = true
            for _, item in ipairs(b.items) do
                local who = R:Reservers(item.name)
                if #who > 0 then
                    if first then rows[#rows + 1] = { text = GOLD .. b.name .. "|r" }; first = false end
                    rows[#rows + 1] = {
                        text = "   " .. EPIC .. item.name .. "|r", cells = { GREY .. #who .. "|r  " .. ColorNames(who) }, right = keeper and 650 or nil,
                        tooltip = ItemTooltip(item, who),
                        buttons = keeper and { { label = "Dropped", width = 70, onClick = function() RU:OpenLoot(R:AddDrop(item)) end } } or nil,
                    }
                end
            end
        end
        if #rows == 0 then rows[1] = { text = GREY .. "Nothing is reserved yet.|r" } end
        SetColumns(view.list, rows, { 260 })
    end

    local function Picks(v, keeper)
        local raid = RL:Raid(v.raid)
        local me = R:Me()
        local who = target or me
        local mine, lines = v.picks[who] or {}, {}
        local has = {}
        for i, n in ipairs(mine) do
            has[n] = true
            local o = R:Reservers(n, who)
            lines[i] = EPIC .. n .. "|r  " .. (#o == 0 and (GREEN .. "nobody else|r")
                or (ORANGE .. "against|r " .. ColorNames(o) .. GREY .. "  (1 in " .. (#o + 1) .. ")|r"))
        end
        local head = (target and target ~= me) and (R:Color(target) .. "'s reserves") or "Your reserves"
        p.mine:SetText(GOLD .. head .. "|r " .. #mine .. " of " .. v.need .. (#lines > 0 and ("\n" .. table.concat(lines, "\n")) or ""))

        if not raid.bosses[boss] then boss = 1 end
        local q = RL.Plain(query)
        local bosses, loot = {}, {}
        for i, b in ipairs(raid.bosses) do
            local n = 0
            for _, item in ipairs(b.items) do
                local names = R:Reservers(item.name)
                n = n + #names
                if (q == "" and i == boss) or (q ~= "" and (item.plain .. "~" .. RL.Plain(item.slot)):find(q, 1, true)) then
                    local others = R:Reservers(item.name, who)
                    local on = has[item.name]
                    local can = (not v.locked or target) and (on or #mine < v.need)
                    loot[#loot + 1] = {
                        text = (on and (GOLD .. "> |r") or "") .. EPIC .. item.name .. "|r  " .. GREY .. item.slot .. (q ~= "" and (", " .. b.name) or "") .. "|r",
                        cells = { #others > 0 and ColorNames(others) or "" }, right = 444,
                        tooltip = ItemTooltip(item, names),
                        buttons = can and { { label = on and "Remove" or "Reserve", width = 70, onClick = function()
                            if target and target ~= me then R:SetFor(target, item, not on)
                            elseif target then R:SetFor(me, item, not on)
                            elseif on then R:Unreserve(item) else R:Reserve(item) end
                        end } } or nil,
                    }
                end
            end
            bosses[i] = {
                text = ((q == "" and i == boss) and GOLD or "|cffffffff") .. b.name .. "|r" .. (n > 0 and (GREY .. "  " .. n .. "|r") or ""),
                onClick = function() boss = i; query = ""; p.search:SetText(""); view:Refresh() end,
            }
        end
        if #loot == 0 then loot[1] = { text = GREY .. "No loot matches that search.|r" } end
        p.bosses:SetData(bosses)
        SetColumns(p.loot, loot, { 290 })
    end

    local function Log(v)
        local log, title = v and v.log, nil
        if not log or #log == 0 then
            local last = R:DB().history[1]
            log = last and last.log or {}
            if last then title = (RL:Raid(last.raid) or {}).name .. ", " .. date("%b %d", last.t) end
        end
        Heads({ "Item" .. (title and (GREY .. "  (" .. title .. ")|r") or ""), "Boss", "Winner", "Won by", "+1" }, { 6, 232, 368, 482, 692 })
        local rows = {}
        for i, l in ipairs(log) do
            rows[i] = { text = EPIC .. Esc(l.item) .. "|r", cells = { Esc(l.boss or ""), R:Color(l.who), Esc(l.how), l.plus and (GOLD .. "+1|r") or "" } }
        end
        if #rows == 0 then rows[1] = { text = GREY .. "No loot has been given out yet.|r" } end
        SetColumns(view.list, rows, { 230, 366, 480, 690 })
    end

    local function Status(v, keeper)
        local n = #R.queue
        view.send:SetShown(n > 0 and R.clickOnly == true and not R:Locked())
        view.send:SetText("Send (" .. n .. ")")
        if n > 0 and R:Locked() then
            return ORANGE .. "The game is blocking chat right now. " .. n .. (n == 1 and " message goes" or " messages go") .. " out when it stops.|r"
        elseif n > 0 and R.clickOnly then
            return ORANGE .. "The game wants a click for each message. Press Send.|r"
        elseif R.lastReply then
            return Esc(R.lastReply)
        elseif keeper then
            return GREY .. "Raiders whisper you !sr and an item. Your game keeps the list, so stay in the raid.|r"
        elseif v then
            return GREY .. "Kept by " .. R:Color(v.host) .. GREY .. ". " .. (v.t and ("Updated " .. BW.Ago(v.t) .. ".") or "Press Refresh to get the list.") .. "|r"
        end
        return ""
    end

    function view:Refresh()
        self = view
        local s, v = R:Session(), R:View()
        local keeper = s ~= nil
        local manager = R:IsManager()
        local open = v ~= nil and not v.guess

        view.raid:SetShown(not v and manager)
        view.need:SetShown(not v and manager)
        view.title:SetShown(v ~= nil or not manager)
        view.sub:SetShown(v ~= nil or not manager)
        if not v then
            if manager then
                view.raid:Refresh()
                view.need:SetText((setup.need or R.DefaultNeed(RL:Raid(setup.raid))) .. " each")
                TopButtons({ { "Open reserves", function() R.lastReply = nil; R:Open(setup.raid, setup.need) end, 110 } })
            else
                view.title:SetText("Reserves")
                view.sub:SetText("The raid leader or an assistant opens reserves.")
                TopButtons({ { "Ask leader", function() R:Ask() end } })
            end
        else
            local filled, total = R:Progress()
            view.title:SetText(open and RL:Raid(v.raid).name .. (v.locked and (RED .. "  locked|r") or "") or "Reserves")
            view.sub:SetText(open and (filled .. " of " .. total .. " reserves in") or ("Asking " .. v.host .. "..."))
            local lock = { v.locked and "Unlock" or "Lock", function() R:SetLocked(not v.locked) end, 70 }
            if keeper then
                TopButtons({ lock, { "Loot", function() RU:OpenLoot() end, 60 }, { "Post", function() view.menu:SetShown(not view.menu:IsShown()) end, 60 },
                    { "End raid", function() StaticPopup_Show("BORDERWATCH_RESERVES_END") end, 76 } })
            else
                local refresh = { "Refresh", function() R:Ask() end, 74 }
                TopButtons(manager and open and { lock, refresh } or { refresh })
            end
        end
        if not keeper then view.menu:Hide() end
        view.rules:SetText(open and (v.need .. " each. Reserve > MS (+1) > OS") or "")

        for k, b in pairs(view.btns) do BW.Theme:SetSelected(b, k == current) end
        local picks = current == "picks" and open
        p:SetShown(picks and true or false)
        view.list.scroll:SetShown(not picks)
        if picks then
            Heads({}, {})
            Picks(v, keeper)
        elseif current == "log" then
            Log(s)
        elseif not open then
            Heads({}, {})
            SetColumns(view.list, { { text = GREY .. "Reserves aren't open." .. (manager and " Pick the raid above and press Open reserves." or "") .. "|r" } }, {})
        elseif current == "items" then
            Items(v, keeper)
        else
            Raiders(v, keeper)
        end
        view.status:SetText(Status(v, keeper))
    end

    -- Post menu
    local m = CreateFrame("Frame", nil, view, "BackdropTemplate")
    BW.Theme:Panel(m, 0.97)
    m:SetSize(150, 62)
    m:SetPoint("TOPRIGHT", view.top[3], "BOTTOMRIGHT", 0, -2)
    m:SetFrameStrata("DIALOG")
    m:EnableMouse(true)
    m:Hide()
    local how = BW.Theme:Button(m, "How to reserve", 136, 22)
    how:SetPoint("TOP", 0, -7)
    how:SetScript("OnClick", function() m:Hide(); R:Announce() end)
    local miss = BW.Theme:Button(m, "Who's missing", 136, 22)
    miss:SetPoint("TOP", how, "BOTTOM", 0, -4)
    miss:SetScript("OnClick", function() m:Hide(); R:PostMissing() end)
    view.menu = m
end

function RU:BuildPage(page)
    local tab = BW.Theme:Button(page, "Reserves", 140, 20)
    tab:SetPoint("TOPLEFT", 0, 0)
    local v = CreateFrame("Frame", nil, page)
    v:SetPoint("TOPLEFT", 0, -28)
    v:SetPoint("BOTTOMRIGHT")
    BuildReserves(v)
    page.views, page.tabs = { reserves = v }, { reserves = tab }
    function page:ShowView() end -- (one view so far)
    function page:Refresh()
        BW.Theme:SetSelected(tab, true)
        v:Show()
        v:Refresh()
    end
end

---------------------------------------------------------------------------
-- The loot window (whoever keeps the list): drops on the left, rolls on the right
---------------------------------------------------------------------------
local loot
local function BuildLoot()
    local f = BW.OfficerUI.Dialog("BorderWatchLootWindow", 620, 380, "Raid loot")
    f.list = Lib().MakeList(f, 24)
    f.list.scroll:SetPoint("TOPLEFT", 14, -42)
    f.list.scroll:SetPoint("BOTTOMLEFT", 14, 44)
    f.list.scroll:SetWidth(190)
    f.name = Label(f, "", "GameFontNormalLarge")
    f.name:SetPoint("TOPLEFT", 240, -42)
    f.name:SetPoint("RIGHT", -14, 0)
    f.name:SetWordWrap(false)
    f.rule = Label(f, "", "GameFontHighlightSmall")
    f.rule:SetPoint("TOPLEFT", 240, -62)
    f.rule:SetPoint("RIGHT", -14, 0)
    f.rule:SetHeight(28)
    f.rule:SetJustifyV("TOP")
    f.rule:SetWordWrap(true)
    f.rolls = Lib().MakeList(f, 24)
    f.rolls.scroll:SetPoint("TOPLEFT", 236, -94)
    f.rolls.scroll:SetPoint("BOTTOMRIGHT", -36, 44)
    f.b1 = BW.Theme:Button(f, "", 170, 22)
    f.b1:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
    f.b2 = BW.Theme:Button(f, "", 110, 22)
    f.b2:SetPoint("RIGHT", f.b1, "LEFT", -6, 0)
    f.b3 = BW.Theme:Button(f, "", 84, 22)
    f.b3:SetPoint("RIGHT", f.b2, "LEFT", -6, 0)

    local function Btn(b, text, fn)
        b:SetShown(text ~= nil)
        if text then b:SetText(text); b:SetScript("OnClick", fn) end
    end

    function f:Refresh()
        if not self:IsShown() then return end
        local s = R:Session()
        local drops = s and s.drops or {}
        local d
        for _, x in ipairs(drops) do if x == RU.drop then d = x end end
        d = d or drops[1]
        if d ~= RU.drop then RU.everyone = nil end
        RU.drop = d
        local rows = {}
        for i, x in ipairs(drops) do
            local n = #R:Reservers(x.item)
            rows[i] = {
                text = (x == d and (GOLD .. "> |r") or "") .. (x.state == "done" and GREY or EPIC) .. x.item .. "|r" .. (x.state == "done" and "" or n > 0 and (GOLD .. "  " .. n .. "|r") or ""),
                onClick = function() RU.drop = x; RU.everyone = nil; self:Refresh() end,
            }
        end
        if #rows == 0 then rows[1] = { text = GREY .. "No loot yet.|r" } end
        self.list:SetData(rows)
        if not d then
            self.name:SetText("")
            self.rule:SetText("Open a boss's loot and it appears here. You can also press Dropped beside an item under By item.")
            self.rolls:SetData({})
            Btn(self.b1); Btn(self.b2); Btn(self.b3)
            return
        end
        self.name:SetText(EPIC .. d.item .. "|r")
        local who = R:Reservers(d.item)
        local kind = R:DropKind(d)
        local ranking, tie = R:Ranking(d)
        local out = {}

        if d.state == "done" then
            self.rule:SetText(GREEN .. "Given to " .. d.winner .. ".|r Hand it over from the game's own loot window or by trade.")
        elseif kind == "reserve" then
            self.rule:SetText(#who == 1 and "One reserve, so no roll is needed." or #who .. " reserves. Only they can roll, and +1s don't count.")
        else
            self.rule:SetText("No reserves. Main spec (/roll), then off spec (/roll 99). Fewest +1s wins main spec.")
        end

        local function Give(name, how) return function() RU.everyone = nil; R:Award(d, name, how) end end
        if RU.everyone and d.state ~= "done" then
            -- hand-pick, for when rolls couldn't be read or the raid decided otherwise
            for _, m in ipairs(R:Group()) do
                out[#out + 1] = { text = R:Color(m.name), cells = { "+" .. (s.plus[m.name] or 0) }, right = 190, buttons = {
                    { label = "OS", width = 40, onClick = Give(m.name, "os") }, { label = "MS", width = 40, onClick = Give(m.name, "ms") },
                    kind == "reserve" and { label = "Reserve", width = 64, onClick = Give(m.name, "reserve") } or nil } }
            end
        else
            for i, r in ipairs(ranking) do
                local how = kind == "reserve" and "reserve" or r.os and "os" or "ms"
                out[#out + 1] = {
                    text = R:Color(r.name) .. ((i == 1 and not tie) and (GOLD .. "  <|r") or ""),
                    cells = { kind == "reserve" and "Reserve" or r.os and "Off spec" or ("Main spec" .. (r.plus > 0 and (GOLD .. "  +" .. r.plus .. "|r") or "")), tostring(r.v) },
                    right = 280,
                    buttons = d.state ~= "done" and { { label = "Give", width = 50, onClick = Give(r.name, how) } } or nil,
                }
            end
            if kind == "reserve" and d.state ~= "done" then
                for _, n in ipairs(who) do
                    if not d.rolls[n] then out[#out + 1] = { text = R:Color(n), cells = { #who == 1 and "Only reserve" or (GREY .. (d.state == "rolling" and "hasn't rolled" or "Reserve") .. "|r"), "" }, right = 280 } end
                end
            end
            if #out == 0 then out[1] = { text = GREY .. (d.state == "rolling" and "Waiting for rolls..." or d.state == "done" and "No rolls." or "Nobody has rolled.") .. "|r" } end
        end
        SetColumns(self.rolls, out, { 140, 240 })

        if d.state == "done" then
            Btn(self.b1, "Undo", function() R:Undo(d) end)
            Btn(self.b2); Btn(self.b3, "Hide", function() R:Forget(d) end)
            return
        end
        if kind == "reserve" and #who == 1 then
            Btn(self.b1, "Give to " .. who[1], Give(who[1], "reserve"))
        elseif tie then
            Btn(self.b1, "Roll off the tie", function()
                d.onlyOS = ranking[1].os
                R:StartRoll(d, tie)
            end)
        elseif #ranking > 0 then
            local r = ranking[1]
            Btn(self.b1, "Give to " .. r.name, Give(r.name, kind == "reserve" and "reserve" or r.os and "os" or "ms"))
        else
            Btn(self.b1, d.state == "rolling" and "Call it again" or "Start roll", function() R:StartRoll(d) end)
        end
        Btn(self.b2, RU.everyone and "Back" or "Someone else", function() RU.everyone = not RU.everyone; self:Refresh() end)
        if #ranking > 0 then Btn(self.b3, "Roll again", function() R:StartRoll(d) end) else Btn(self.b3, "Hide", function() R:Forget(d) end) end
    end
    f:SetScript("OnShow", function() f:Refresh() end)
    return f
end

function RU:OpenLoot(drop)
    if not R:Session() then return end
    BW.UI:Build()
    loot = loot or BuildLoot()
    self.loot = loot
    if drop then RU.drop = drop; RU.everyone = nil end
    loot:Show()
    loot:Refresh()
end

BW:Listen("RESERVES_LOOT", function()
    local s = R:Session()
    RU:OpenLoot(s and s.drops[1])
end)
local function Update()
    BW:Debounce("srui", 0.1, function()
        if BW.UI.current == "raiding" then BW.UI:Refresh() end
        if loot then loot:Refresh() end
    end)
end
BW:Listen("RESERVES_CHANGED", Update)
