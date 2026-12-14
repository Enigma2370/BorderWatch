-- Border Watch: the rank editor (Officers > Promotions > Edit ranks).
-- Left: the guild's ranks. Right: the selected rank's settings (officer
-- rank, which ranks it can be promoted to, which classes suit it) and its
-- requirements. Changes are made on a working copy; Save shares them with
-- the guild. Export / Import move a whole setup as text between guilds.
local _, BW = ...
local RU = BW:NewModule("RanksUI")

local GOLD, GREY = "|cffffd100", "|cff888888"
local CLASS_NAMES = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}
local MAX_NEXT = 12

local function Lib() return BW.UI.lib end
local function Label(parent, text, font) return Lib().Label(parent, text, font) end

local function Tick(parent, text)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb.label = Label(parent, text, "GameFontHighlightSmall")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 1, 0)
    cb.label:SetWidth(96)
    cb.label:SetWordWrap(false)
    return cb
end

local function ReqText(req)
    local RS = BW.RankSetup
    local amount = ""
    if req.type == "joined" or req.type == "days" then amount = req.days .. " days"
    elseif req.type == "events" then amount = req.count .. " events"
    elseif req.type == "streak" then amount = req.count .. " in a row" end
    return string.format("%s%s|r%s  %s", GREY, RS.TYPE_LABEL[req.type] or req.type,
        amount ~= "" and (" " .. GOLD .. amount .. "|r") or "", (req.label or ""):gsub("|", "||"))
end

---------------------------------------------------------------------------
-- Text window for export / import
---------------------------------------------------------------------------
local textWin
local function TextWindow(title, hint, text, onImport)
    if not textWin then
        local f = BW.OfficerUI.Dialog("BorderWatchRanksText", 560, 420, "")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f.hint = Label(f, "", "GameFontDisableSmall")
        f.hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
        f.hint:SetWidth(520)
        local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
        BW.Theme:Panel(box, 0.6)
        box:SetPoint("TOPLEFT", 14, -56)
        box:SetPoint("BOTTOMRIGHT", -14, 44)
        local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", -26, 6)
        local eb = CreateFrame("EditBox", nil, scroll)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(490)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(eb)
        box:EnableMouse(true)
        box:SetScript("OnMouseDown", function() eb:SetFocus() end)
        f.eb = eb
        f.import = BW.Theme:Button(f, "Import", 90, 22)
        f.import:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
        textWin = f
    end
    local f = textWin
    f.title:SetText(title)
    f.hint:SetText(hint)
    f.eb:SetText(text or "")
    f.import:SetShown(onImport ~= nil)
    f.import:SetScript("OnClick", function() onImport(f.eb:GetText()) end)
    f:Show()
    f.eb:SetFocus()
    if text and text ~= "" then f.eb:HighlightText() end
end

---------------------------------------------------------------------------
-- The editor
---------------------------------------------------------------------------
local win
function RU:Open()
    if not BW:IsOfficer() then BW:Print("Only officers can change the ranks.") return end
    local RS = BW.RankSetup
    if not win then self:Build() end
    win.cfg = RS.Copy(RS:Setup() or RS:Starting())
    win.cfg.order = RS:MergeOrder(win.cfg.order)
    win.dirty = false
    win.selected = win.cfg.order[1]
    win:Show()
    win:Refresh()
end

function RU:Build()
    local RS = BW.RankSetup
    local T = BW.Theme
    local f = BW.OfficerUI.Dialog("BorderWatchRanksEditor", 760, 520, "Ranks and promotion requirements")
    win = f

    local function Rank()
        local name = f.selected
        if not name then return nil end
        f.cfg.ranks[name] = f.cfg.ranks[name] or { next = {}, classes = {}, reqs = {} }
        local r = f.cfg.ranks[name]
        r.next, r.classes, r.reqs = r.next or {}, r.classes or {}, r.reqs or {}
        return r
    end
    local function Changed() f.dirty = true; f:Refresh() end

    -- left: ranks
    local rl = Label(f, "Ranks " .. GREY .. "(highest first, from the game)|r", "GameFontNormal")
    rl:SetPoint("TOPLEFT", 16, -44)
    f.ranks = Lib().MakeList(f, 22)
    f.ranks.scroll:SetPoint("TOPLEFT", 14, -64)
    f.ranks.scroll:SetSize(200, 360)

    -- right: the selected rank
    local d = CreateFrame("Frame", nil, f, "BackdropTemplate")
    T:Panel(d, 0.4)
    d:SetPoint("TOPLEFT", f.ranks.scroll, "TOPRIGHT", 30, 20)
    d:SetPoint("BOTTOMRIGHT", -14, 44)
    f.d = d
    d.name = Label(d, "", "GameFontNormalLarge")
    d.name:SetPoint("TOPLEFT", 10, -10)
    d.officer = Tick(d, "Officer rank (sees the Officers tab and edits promotions)")
    d.officer.label:SetWidth(380)
    d.officer:SetPoint("TOPLEFT", 6, -34)
    d.officer:SetScript("OnClick", function(self)
        local name = f.selected
        local list = f.cfg.officers
        for i = #list, 1, -1 do if list[i] == name then table.remove(list, i) end end
        if self:GetChecked() then list[#list + 1] = name end
        Changed()
    end)

    local nl = Label(d, "Can be promoted to:", "GameFontNormalSmall")
    nl:SetPoint("TOPLEFT", 10, -64)
    d.next = {}
    for i = 1, MAX_NEXT do
        local cb = Tick(d, "")
        cb:SetPoint("TOPLEFT", 6 + ((i - 1) % 4) * 122, -80 - math.floor((i - 1) / 4) * 22)
        cb:SetScript("OnClick", function(self)
            local r = Rank()
            for k = #r.next, 1, -1 do if r.next[k] == self.rank then table.remove(r.next, k) end end
            if self:GetChecked() then r.next[#r.next + 1] = self.rank end
            Changed()
        end)
        d.next[i] = cb
    end

    local cl = Label(d, "Suits these classes " .. GREY .. "(used to suggest a path; optional)|r", "GameFontNormalSmall")
    cl:SetPoint("TOPLEFT", 10, -152)
    d.classes = {}
    for i, class in ipairs(RS.CLASSES) do
        local cb = Tick(d, CLASS_NAMES[class])
        cb:SetPoint("TOPLEFT", 6 + ((i - 1) % 5) * 98, -168 - math.floor((i - 1) / 5) * 22)
        cb.class = class
        cb:SetScript("OnClick", function(self)
            local r = Rank()
            for k = #r.classes, 1, -1 do if r.classes[k] == class then table.remove(r.classes, k) end end
            if self:GetChecked() then r.classes[#r.classes + 1] = class end
            Changed()
        end)
        d.classes[i] = cb
    end

    local ql = Label(d, "Requirements for the next rank", "GameFontNormalSmall")
    ql:SetPoint("TOPLEFT", 10, -220)
    d.reqs = Lib().MakeList(d, 22)
    d.reqs.scroll:SetPoint("TOPLEFT", 6, -236)
    d.reqs.scroll:SetPoint("RIGHT", -28, 0)
    d.reqs.scroll:SetHeight(132)

    -- add a requirement
    d.newType = "days"
    d.typeDD = Lib().Dropdown(d, 150, function() return d.newType end, function(v) d.newType = v; d.typeDD:Refresh(); f:Refresh() end,
        function() return RS.TYPES end, function(v) return RS.TYPE_LABEL[v] end)
    d.typeDD:SetPoint("TOPLEFT", 8, -378)
    d.amount = BW.OfficerUI.Input(d, 40, 4)
    d.amount:SetNumeric(true)
    d.amount:SetPoint("LEFT", d.typeDD, "RIGHT", 10, 0)
    d.label = BW.OfficerUI.Input(d, 200, 80)
    d.label:SetPoint("LEFT", d.amount, "RIGHT", 10, 0)
    d.add = T:Button(d, "Add", 50, 22)
    d.add:SetPoint("LEFT", d.label, "RIGHT", 6, 0)
    d.addHint = Label(d, "", "GameFontDisableSmall")
    d.addHint:SetPoint("TOPLEFT", d.typeDD, "BOTTOMLEFT", 2, -4)
    d.add:SetScript("OnClick", function()
        local r = Rank()
        if not r then return end
        local typ = d.newType
        local req = { type = typ, label = RS.CleanText(d.label:GetText(), 80) }
        if typ == "check" then
            if req.label == "" then BW:Print("Describe what an officer ticks off, e.g. \"Joined the Discord\".") return end
            req.key = RS.KeyFor(req.label)
        else
            local n = tonumber(d.amount:GetText())
            if not n then BW:Print("Type a number for " .. RS.TYPE_LABEL[typ]:lower() .. ".") return end
            if typ == "joined" or typ == "days" then req.days = n else req.count = n end
            if req.label == "" then req.label = RS.TYPE_LABEL[typ] .. ": " .. n end
        end
        table.insert(r.reqs, req)
        d.amount:SetText("")
        d.label:SetText("")
        Changed()
    end)

    -- bottom bar
    local export = T:Button(f, "Export", 80, 22)
    export:SetPoint("BOTTOMLEFT", 14, 12)
    export:SetScript("OnClick", function()
        TextWindow("Export ranks", "Copy this (Ctrl+A, Ctrl+C) and share it. Another guild can paste it into Import.",
            RS:Export(f.cfg))
    end)
    local import = T:Button(f, "Import", 80, 22)
    import:SetPoint("LEFT", export, "RIGHT", 6, 0)
    import:SetScript("OnClick", function()
        TextWindow("Import ranks", "Paste a setup exported from Border Watch, then press Import. Nothing is saved until you press Save.",
            "", function(text)
                local cfg, err = RS:Import(text)
                if not cfg then BW:Print("Import failed: " .. tostring(err)) return end
                cfg.order = RS:MergeOrder(cfg.order)
                f.cfg = cfg
                f.selected = cfg.order[1]
                textWin:Hide()
                Changed()
                BW:Print("Imported " .. #cfg.order .. " ranks. Check them, then press Save.")
            end)
    end)
    local reset = T:Button(f, "Start over...", 100, 22)
    reset:SetPoint("LEFT", import, "RIGHT", 6, 0)
    reset:SetScript("OnClick", function() StaticPopup_Show("BORDERWATCH_RANKS_RESET") end)
    f.close:SetText("Close")
    f.save = T:Button(f, "Save", 90, 22)
    f.save:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
    f.save:SetScript("OnClick", function()
        if RS:Save(f.cfg) then f.dirty = false; f:Refresh() end
    end)
    f.status = Label(f, "", "GameFontDisableSmall")
    f.status:SetPoint("RIGHT", f.save, "LEFT", -10, 0)

    function f:Refresh()
        local cfg = self.cfg
        local game = {}
        for _, n in ipairs(RS:GameRanks()) do game[n] = true end
        -- rank list
        local rows = {}
        for _, name in ipairs(cfg.order) do
            local r = cfg.ranks[name]
            local nreq = r and r.reqs and #r.reqs or 0
            local tags = {}
            if RS.Has(cfg.officers, name) then tags[#tags + 1] = GOLD .. "officer|r" end
            if nreq > 0 then tags[#tags + 1] = GREY .. nreq .. " req|r" end
            if next(game) and not game[name] then tags[#tags + 1] = "|cffff6060not in game|r" end
            rows[#rows + 1] = {
                text = (name == self.selected and "|cff4fc3f7> |r" or "  ") .. name .. "  " .. table.concat(tags, " "),
                onClick = function() self.selected = name; self:Refresh() end,
            }
        end
        self.ranks:SetData(rows)

        local name = self.selected
        local r = name and Rank()
        d.name:SetText(name or "")
        d.officer:SetChecked(name and RS.Has(cfg.officers, name) or false)
        -- promotion targets: every other rank
        local others = {}
        for _, n in ipairs(cfg.order) do if n ~= name then others[#others + 1] = n end end
        for i, cb in ipairs(d.next) do
            local n = others[i]
            cb:SetShown(n ~= nil)
            cb.label:SetShown(n ~= nil)
            if n then
                cb.rank = n
                cb.label:SetText(n)
                cb:SetChecked(r and RS.Has(r.next, n) or false)
            end
        end
        for _, cb in ipairs(d.classes) do cb:SetChecked(r and RS.Has(r.classes, cb.class) or false) end
        -- requirements
        local data = {}
        for i, req in ipairs(r and r.reqs or {}) do
            data[#data + 1] = {
                text = i .. ". " .. ReqText(req),
                buttons = {
                    { label = "Remove", width = 60, onClick = function() table.remove(r.reqs, i); Changed() end },
                    { label = "Down", width = 44, onClick = function()
                        if i < #r.reqs then r.reqs[i], r.reqs[i + 1] = r.reqs[i + 1], r.reqs[i]; Changed() end
                    end },
                    { label = "Up", width = 36, onClick = function()
                        if i > 1 then r.reqs[i], r.reqs[i - 1] = r.reqs[i - 1], r.reqs[i]; Changed() end
                    end },
                },
            }
        end
        if #data == 0 then data[1] = { text = GREY .. "No requirements yet: add one below.|r" } end
        d.reqs:SetData(data)
        local check = d.newType == "check"
        d.amount:SetShown(not check)
        d.addHint:SetText(check and "Officers tick this off by hand, e.g. \"Joined the Discord\"."
            or ("Number of " .. (d.newType == "joined" and "days in the guild" or d.newType == "days" and "days at this rank"
                or d.newType == "events" and "guild events attended" or "events attended in a row") .. ", then a description."))
        self.status:SetText(self.dirty and "|cffff9933Unsaved changes|r"
            or ((RS:Setup() and (RS:Setup().u or 0) > 0) and ("Saved by " .. BW:Short(RS:Setup().by or "?") .. ", " .. BW.Ago(RS:Setup().u))
                or "Not saved yet: this is a starting setup."))
    end
end

StaticPopupDialogs["BORDERWATCH_RANKS_RESET"] = {
    text = "Start over with which setup?\n\n|cff888888Nothing is saved until you press Save.|r",
    button1 = "Our guild's ranks",
    button2 = "Cancel",
    button3 = "Barrens Border Watch example",
    OnAccept = function()
        if not win then return end
        win.cfg = BW.RankSetup:Starting("blank")
        win.selected = win.cfg.order[1]
        win.dirty = true
        win:Refresh()
    end,
    OnAlt = function()
        if not win then return end
        win.cfg = BW.RankSetup:Starting("example")
        win.selected = win.cfg.order[1]
        win.dirty = true
        win:Refresh()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
