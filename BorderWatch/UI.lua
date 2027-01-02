-- Border Watch: main window (Home / Roster / Professions / Guild Bank / Recruitment / Promotions)
local _, BW = ...
local UI = BW:NewModule("UI")
local P, B, R, Pr = BW.Professions, BW.Bank, BW.Recruit, BW.Promotions

local MAX_ROWS = 800

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------
local function SafeCreate(kind, parent, template, fallback)
    local ok, f = pcall(CreateFrame, kind, nil, parent, template)
    if ok and f then return f end
    return CreateFrame(kind, nil, parent, fallback)
end

local function Label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetText(text or "")
    fs:SetJustifyH("LEFT")
    return fs
end

local function SearchBox(parent, onChange)
    local eb = SafeCreate("EditBox", parent, "SearchBoxTemplate", "InputBoxTemplate")
    eb:SetSize(240, 20)
    eb:SetAutoFocus(false)
    eb:HookScript("OnTextChanged", function(self) onChange(self:GetText()) end)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    return eb
end

local function InsertLink(link)
    local fn = rawget(_G, "ChatEdit_InsertLink") or (ChatFrameUtil and ChatFrameUtil.InsertLink)
    if link and fn then fn(link) end
end

local function Whisper(name)
    local fn = ChatFrame_SendTell or (ChatFrameUtil and ChatFrameUtil.SendTell)
    if fn then fn(BW:Short(name)) end
end

-- Simple scrolling list of rows: icon + text + up to two buttons.
local function MakeList(parent, rowH)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    BW.Theme:AutoHideScrollBar(scroll)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(_, w) child:SetWidth(w) end)

    local list = { scroll = scroll, child = child, rows = {}, rowH = rowH or 22 }

    function list:Row(i)
        if self.rows[i] then return self.rows[i] end
        local r = CreateFrame("Button", nil, child)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetHeight(self.rowH)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowH)
        r:SetPoint("RIGHT", child, "RIGHT")
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        if i % 2 == 0 then
            local bg = r:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(1, 1, 1, 0.03)
        end
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(self.rowH - 4, self.rowH - 4)
        r.icon:SetPoint("LEFT", 2, 0)
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r.btns = {}
        for b = 1, 3 do
            local btn = BW.Theme:Button(r)
            btn:SetSize(70, self.rowH - 4)
            if b == 1 then btn:SetPoint("RIGHT", -2, 0) else btn:SetPoint("RIGHT", r.btns[b - 1], "LEFT", -4, 0) end
            r.btns[b] = btn
        end
        self.rows[i] = r
        return r
    end

    function list:SetData(data)
        local shown = math.min(#data, MAX_ROWS)
        for i = 1, shown do
            local d, r = data[i], self:Row(i)
            if d.icon then
                r.icon:SetTexture(d.icon)
                r.icon:SetPoint("LEFT", 2 + (d.indent or 0), 0)
                r.icon:Show()
                r.text:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
            else
                r.icon:Hide()
                r.text:SetPoint("LEFT", 4 + (d.indent or 0), 0)
            end
            local anchor, point = r, "RIGHT"
            for b = 1, 3 do
                local spec, btn = d.buttons and d.buttons[b], r.btns[b]
                if spec then
                    btn:SetWidth(spec.width or 70)
                    btn:SetText(spec.label)
                    btn:SetScript("OnClick", spec.onClick)
                    btn:Show()
                    anchor, point = btn, "LEFT"
                else
                    btn:Hide()
                end
            end
            r.text:SetPoint("RIGHT", anchor, point, -4, 0)
            r.text:SetText(d.text)
            -- left click = onClick, right click = onRightClick (both optional)
            r:SetScript("OnClick", function(self, button)
                if button == "RightButton" then
                    if d.onRightClick then d.onRightClick(self) end
                elseif d.onClick then
                    d.onClick(self, button)
                end
            end)
            if d.tooltip then
                r:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    d.tooltip(GameTooltip)
                    GameTooltip:Show()
                end)
                r:SetScript("OnLeave", GameTooltip_Hide)
            else
                r:SetScript("OnEnter", nil)
                r:SetScript("OnLeave", nil)
            end
            r:Show()
        end
        for i = shown + 1, #self.rows do self.rows[i]:Hide() end
        child:SetHeight(math.max(1, shown * self.rowH))
    end

    return list
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local pages = {}
UI._pages = pages -- (used by the test suite)

local PLUS = "Interface\\Buttons\\UI-PlusButton-Up"
local MINUS = "Interface\\Buttons\\UI-MinusButton-Up"

-- A stat tile like "12 / Crafters"
local function Tile(parent, label)
    local t = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    BW.Theme:Panel(t, 0.35)
    t:SetSize(112, 50)
    t.value = Label(t, "0", "GameFontHighlightLarge")
    t.value:SetPoint("TOP", 0, -8)
    t.value:SetJustifyH("CENTER")
    t.label = Label(t, label, "GameFontDisableSmall")
    t.label:SetPoint("BOTTOM", 0, 8)
    t.label:SetJustifyH("CENTER")
    return t
end

local function BuildProfessions(page)
    local query = ""
    local expandedProf, expanded = {}, {}

    local title = Label(page, "Who can make it?", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 4, -2)
    local hint = Label(page, "Search a recipe or profession, or pick an icon below.", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 4, -24)

    -- "Online now" (crafters online right now)
    page.online = Tile(page, "Online now")
    page.online:SetPoint("TOPLEFT", 0, -42)

    -- top crafter in each profession, top right
    local top = CreateFrame("Frame", nil, page, "BackdropTemplate")
    BW.Theme:Panel(top, 0.35)
    -- sits right of the title/hint/Online tile instead of across them
    top:SetPoint("TOPLEFT", 372, -2)
    top:SetPoint("TOPRIGHT", 0, -2)
    top:SetHeight(94)
    local topHead = Label(top, "|cff40ff40Top crafters|r  |cff888888highest skill per crafting profession|r", "GameFontHighlightSmall")
    topHead:SetPoint("TOPLEFT", 8, -6)
    top.lines = {}
    for i = 1, 8 do -- two columns of four
        local col, row = (i - 1) >= 4 and 1 or 0, (i - 1) % 4
        local l = Label(top, "", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", top, "TOPLEFT", 8 + col * 250, -22 - row * 14)
        l:SetWordWrap(false)
        l.col, l.row = col, row
        top.lines[i] = l
    end
    top:SetScript("OnSizeChanged", function(self, w)
        local half = math.floor(((w or 500) - 16) / 2)
        for _, l in ipairs(self.lines) do
            l:SetWidth(half - 6)
            l:ClearAllPoints()
            l:SetPoint("TOPLEFT", self, "TOPLEFT", 8 + l.col * half, -22 - l.row * 14)
        end
    end)

    page.search = SearchBox(page, function(t) query = t; page:Refresh() end)
    page.search:SetPoint("TOPLEFT", 6, -104)
    page.search:SetWidth(300)
    page.info = Label(page, "", "GameFontDisableSmall")
    page.info:SetPoint("LEFT", page.search, "RIGHT", 12, 0)
    page.info:SetPoint("RIGHT", -6, 0)

    page.list = MakeList(page, 22)
    page.list.scroll:SetPoint("TOPLEFT", 0, -130)
    page.list.scroll:SetPoint("BOTTOMRIGHT", -26, 0)

    -- Icons / List toggle (remembered)
    local drill -- profession opened from the icon view
    page.viewBtn = BW.Theme:Button(page, "", 90, 22)
    page.viewBtn:SetPoint("TOPRIGHT", -4, -104)
    page.viewBtn:SetScript("OnClick", function()
        BW.db.profView = (BW.db.profView == "icons") and "list" or "icons"
        drill = nil
        page:Refresh()
    end)
    page.cdBtn = BW.Theme:Button(page, "Cooldowns", 120, 22)
    page.cdBtn:SetPoint("RIGHT", page.viewBtn, "LEFT", -6, 0)
    page.cdBtn:SetScript("OnClick", function() UI:OpenCooldowns() end)
    page.info:ClearAllPoints()
    page.info:SetPoint("LEFT", page.search, "RIGHT", 12, 0)
    page.info:SetPoint("RIGHT", page.cdBtn, "LEFT", -10, 0)

    -- icon row: Crafting and Gathering side by side, all lined up
    local GRID_H = 92
    local grid = CreateFrame("Frame", nil, page)
    grid:SetPoint("TOPLEFT", 0, -130)
    grid:SetPoint("RIGHT", 0, 0)
    grid:SetHeight(GRID_H)
    grid.tiles = {}
    page.grid = grid
    grid.craftHead = Label(grid, "Crafting", "GameFontNormal")
    grid.gatherHead = Label(grid, "Gathering", "GameFontNormal")
    local GAPX, GROUP_GAP, TILE_H = 6, 18, 66
    local function ProfTile(i)
        if grid.tiles[i] then return grid.tiles[i] end
        local t = CreateFrame("Button", nil, grid, "BackdropTemplate")
        t:SetHeight(TILE_H)
        BW.Theme:Panel(t, 0.35)
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetSize(30, 30)
        t.icon:SetPoint("TOP", 0, -6)
        t.name = Label(t, "", "GameFontNormalSmall")
        t.name:SetPoint("TOP", t.icon, "BOTTOM", 0, -3)
        t.name:SetJustifyH("CENTER")
        t.name:SetWordWrap(false)
        t.count = Label(t, "", "GameFontDisableSmall")
        t.count:SetPoint("TOP", t.name, "BOTTOM", 0, -1)
        t.count:SetJustifyH("CENTER")
        t.count:SetWordWrap(false)
        t.sel = t:CreateTexture(nil, "OVERLAY")
        t.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        t.sel:SetBlendMode("ADD")
        t.sel:SetAllPoints()
        t.sel:Hide()
        local hl = t:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        t:SetScript("OnLeave", GameTooltip_Hide)
        grid.tiles[i] = t
        return t
    end
    function grid:Layout(groups, selected, onPick)
        local byName = {}
        for _, grp in ipairs(groups) do byName[grp.prof] = grp end
        local craft, gather = P.IconLists(groups)
        local count = #craft + #gather
        local width = (self:GetWidth() or 740) - 4
        local w = math.floor((width - GROUP_GAP - GAPX * (count - 2)) / math.max(1, count))
        local x, n = 0, 0
        local function Place(list)
            for _, prof in ipairs(list) do
                n = n + 1
                local grp = byName[prof]
                local t = ProfTile(n)
                t:SetWidth(w)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", x, -20)
                t.name:SetWidth(w - 4)
                t.count:SetWidth(w - 4)
                t.icon:SetTexture(P.ProfIcon(prof))
                t.icon:SetDesaturated(grp == nil)
                t.name:SetText(P.ShortName(prof))
                local members, online = grp and #grp.entries or 0, 0
                for _, e in ipairs(grp and grp.entries or {}) do if BW:IsOnline(e.who) then online = online + 1 end end
                t.count:SetText(members == 0 and "-" or (members .. (online > 0 and (" |cff40ff40(" .. online .. ")|r") or "")))
                t:SetAlpha(grp and 1 or 0.45)
                t.sel:SetShown(prof == selected)
                t:SetScript("OnClick", grp and function() onPick(prof) end or nil)
                t:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                    GameTooltip:AddLine(prof)
                    GameTooltip:AddLine(members == 0 and "Nobody in the guild has shared this yet"
                        or string.format("%d member%s, %d online", members, members == 1 and "" or "s", online), 0.8, 0.8, 0.8)
                    if grp then GameTooltip:AddLine("Click to list them below", 0.5, 0.8, 1) end
                    GameTooltip:Show()
                end)
                t:Show()
                x = x + w + GAPX
            end
        end
        self.craftHead:ClearAllPoints()
        self.craftHead:SetPoint("TOPLEFT", 2, 0)
        Place(craft)
        x = x - GAPX + GROUP_GAP
        self.gatherHead:ClearAllPoints()
        self.gatherHead:SetPoint("TOPLEFT", x + 2, 0)
        Place(gather)
        for i = n + 1, #self.tiles do self.tiles[i]:Hide() end
    end

    local function MemberRows(data, grp, e)
        local maxed = e.max > 0 and e.skill >= e.max
        local key = e.who .. "|" .. grp.prof
        local isOpen = expanded[key]
        local buttons = {}
        if e.recipes > 0 then
            buttons[#buttons + 1] = {
                label = isOpen and "Hide" or "Recipes",
                onClick = function() expanded[key] = not expanded[key] or nil; page:Refresh() end,
            }
        end
        -- their profession window can only be opened while they're online
        if e.link and BW:IsOnline(e.who) then
            buttons[#buttons + 1] = { label = "Open", onClick = function() P.OpenLink(e.who, grp.prof, e.link) end }
        end
        data[#data + 1] = {
            indent = 28,
            text = string.format("%s   %s%d|r/%d   |cff888888%s|r",
                BW:ColorName(e.who), maxed and "|cff40ff40" or "|cffffffff", e.skill, e.max,
                e.recipes > 0 and (e.recipes .. " recipes") or "recipes not shared yet"),
            buttons = buttons,
            onClick = function() Whisper(e.who) end,
            tooltip = function(tt)
                tt:AddLine(BW:Short(e.who) .. " - " .. grp.prof)
                tt:AddLine("Updated " .. BW.Ago(e.t), 0.7, 0.7, 0.7)
                tt:AddLine("Click to whisper", 0.5, 0.8, 1)
                if e.link and BW:IsOnline(e.who) then
                    tt:AddLine("Open shows their real profession window", 0.5, 0.8, 1)
                elseif e.link then
                    tt:AddLine("Offline: Open appears when they log in", 0.6, 0.6, 0.6)
                end
                if e.recipes == 0 then
                    tt:AddLine("They need to open this profession once with the addon installed.", 1, 0.5, 0.5, true)
                end
            end,
        }
        if not isOpen then return end
        local list = {}
        for _, id in ipairs(e.recipeIDs) do list[#list + 1] = { id = id, name = P.RecipeName(id) } end
        table.sort(list, function(a, b) return a.name < b.name end)
        for _, r in ipairs(list) do
            data[#data + 1] = {
                icon = P.RecipeIcon(r.id) or 134400,
                indent = 52,
                text = "|cffdddddd" .. r.name .. "|r",
                onClick = function()
                    if IsShiftKeyDown() and C_Spell and C_Spell.GetSpellLink then InsertLink(C_Spell.GetSpellLink(r.id)) end
                end,
                tooltip = function(tt)
                    if not pcall(tt.SetSpellByID, tt, r.id) then tt:AddLine(r.name) end
                    tt:AddLine("Shift-click to link in chat", 0.5, 0.8, 1)
                end,
            }
        end
    end

    local function RecipeRow(data, e)
        local who = {}
        for i, c in ipairs(e.crafters) do
            if i > 4 then who[#who + 1] = "|cff888888+" .. (#e.crafters - 4) .. "|r"; break end
            who[#who + 1] = BW:ColorName(c)
        end
        data[#data + 1] = {
            icon = P.RecipeIcon(e.id) or 134400,
            indent = 28,
            text = e.name .. "   " .. table.concat(who, ", "),
            buttons = { { label = "Whisper", onClick = function() Whisper(e.crafters[1]) end } },
            onClick = function()
                if IsShiftKeyDown() and C_Spell and C_Spell.GetSpellLink then InsertLink(C_Spell.GetSpellLink(e.id)) end
            end,
            tooltip = function(tt)
                if not pcall(tt.SetSpellByID, tt, e.id) then tt:AddLine(e.name) end
                tt:AddLine("Crafters:", 0.7, 0.7, 0.7)
                for _, c in ipairs(e.crafters) do tt:AddLine(BW:ColorName(c), 1, 1, 1) end
            end,
        }
    end

    function page:Refresh()
        -- online crafters + top crafter per profession
        self.online.value:SetText(P:Stats().online)
        local ready = BW.Cooldowns:ReadyCount()
        self.cdBtn:SetText(ready > 0 and ("Cooldowns |cff40ff40(" .. ready .. ")|r") or "Cooldowns")
        local tops = P:TopCrafters()
        for i, l in ipairs(top.lines) do
            local t = tops[i]
            if t then
                local maxed = t.max > 0 and t.skill >= t.max
                l:SetText(string.format("|cffffd100%s|r  %s  %s%d|r", P.ShortName(t.prof), BW:ColorName(t.who),
                    maxed and "|cff40ff40" or "|cffffffff", t.skill))
            else
                l:SetText(i == 1 and "|cff888888Nobody has shared professions yet.|r" or "")
            end
        end

        local groups, mode = P:Search(query)
        local searching = mode == "recipes"
        local icons = BW.db.profView == "icons"
        self.viewBtn:SetText(icons and "List view" or "Icon view")
        -- icon view: the icon row stays on top; the list underneath shows the
        -- picked profession (searching uses the whole space for results)
        local showGrid = icons and not searching
        self.grid:SetShown(showGrid)
        self.list.scroll:ClearAllPoints()
        self.list.scroll:SetPoint("TOPLEFT", 0, showGrid and -(130 + GRID_H + 6) or -130)
        self.list.scroll:SetPoint("BOTTOMRIGHT", -26, 0)
        local data, recipes = {}, 0
        if showGrid then
            if drill and not P.IsHidden(drill) then
                local found
                for _, grp in ipairs(groups) do if grp.prof == drill then found = grp end end
                if not found then drill = nil end
            end
            self.grid:Layout(groups, drill, function(prof)
                drill = (drill ~= prof) and prof or nil
                page:Refresh()
            end)
            if not drill then
                data[1] = { text = "|cff888888" .. (#groups == 0 and "Nobody has shared yet. Open a profession window to start."
                    or "Click a profession above to see who has it.") .. "|r" }
            else
                for _, grp in ipairs(groups) do
                    if grp.prof == drill then
                        data[#data + 1] = {
                            icon = P.ProfIcon(grp.prof), indent = 4,
                            text = "|cffffd100" .. grp.prof .. "|r  |cff888888(" .. #grp.entries .. ")|r",
                        }
                        for _, e in ipairs(grp.entries) do MemberRows(data, grp, e) end
                    end
                end
            end
            self.info:SetText("Online count in green. Click a name to whisper.")
            self.list:SetData(data)
            return
        end
        for _, cat in ipairs({ "crafting", "gathering" }) do
            local first = true
            for _, grp in ipairs(groups) do
                local gc = P.Category(grp.prof)
                if gc == "hidden" and searching then gc = "crafting" end -- search still finds bandages etc.
                if gc == cat then
                    if first then
                        first = false
                        data[#data + 1] = { text = "|cff999999" .. (cat == "crafting" and "Crafting" or "Gathering") .. "|r" }
                    end
                    local open = searching or expandedProf[grp.prof]
                    data[#data + 1] = {
                        icon = open and MINUS or PLUS,
                        indent = 8,
                        text = "|cffffd100" .. grp.prof .. "|r  |cff888888(" .. #grp.entries .. ")|r",
                        onClick = not searching and function()
                            expandedProf[grp.prof] = not expandedProf[grp.prof] or nil
                            page:Refresh()
                        end or nil,
                    }
                    if open then
                        for _, e in ipairs(grp.entries) do
                            if searching then
                                recipes = recipes + 1
                                RecipeRow(data, e)
                            else
                                MemberRows(data, grp, e)
                            end
                        end
                    end
                end
            end
        end
        if searching then
            self.info:SetText(recipes .. " matching recipes" .. (#data > MAX_ROWS and " (refine your search)" or ""))
        else
            self.info:SetText(#groups == 0 and "Nobody has shared yet. Open a profession window to start." or "Click a profession to see who has it.")
        end
        self.list:SetData(data)
    end
end

---------------------------------------------------------------------------
-- Request window (from a vault slot, a list row, or "New request")
---------------------------------------------------------------------------
-- Work out an item from a pasted link, an item ID, or (part of) a name.
local function FindItem(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local id = tonumber(text:match("item:(%d+)") or text:match("^(%d+)$"))
    if id then return id end
    local lower = text:lower()
    local v = B:Vault()
    local partial
    for _, tab in pairs(v and v.tabs or {}) do
        for itemID in pairs(tab.items) do
            local name = B.ItemName(itemID)
            if name then
                if name:lower() == lower then return itemID end
                if not partial and name:lower():find(lower, 1, true) then partial = itemID end
            end
        end
    end
    if partial then return partial end
    return (C_Item.GetItemInfoInstant(text)) -- works for items your client has seen
end

local OpenRequestsWindow -- defined after the requests list, further down

local reqFrame
local function OpenRequest(itemID)
    if not reqFrame then
        local f = CreateFrame("Frame", "BorderWatchRequestFrame", UIParent, "BackdropTemplate")
        BW.Theme:Panel(f, 0.97, true)
        f:SetSize(420, 196)
        f:SetPoint("CENTER", 0, 120)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        tinsert(UISpecialFrames, "BorderWatchRequestFrame")
        UI:Scaled(f)

        local title = Label(f, "Request from the guild bank", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -14)

        local itemLabel = Label(f, "Item:", "GameFontHighlight")
        itemLabel:SetPoint("TOPLEFT", 18, -48)
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetSize(22, 22)
        f.icon:SetPoint("LEFT", itemLabel, "RIGHT", 40, 0)
        f.item = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        f.item:SetSize(290, 20)
        f.item:SetAutoFocus(false)
        f.item:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
        f.found = Label(f, "", "GameFontDisableSmall")
        f.found:SetPoint("TOPLEFT", f.item, "BOTTOMLEFT", -4, -2)
        f.item:SetScript("OnTextChanged", function(self)
            local id = FindItem(self:GetText())
            f.itemID = id
            f.icon:SetTexture(id and C_Item.GetItemIconByID(id) or 134400)
            f.found:SetText(id and ("= " .. B.ItemLink(id)) or "Shift-click an item, or type its name")
        end)
        f.item:SetScript("OnEscapePressed", function() f:Hide() end)

        local qtyLabel = Label(f, "Amount:", "GameFontHighlight")
        qtyLabel:SetPoint("TOPLEFT", 18, -94)
        f.qty = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        f.qty:SetSize(50, 20)
        f.qty:SetAutoFocus(false)
        f.qty:SetNumeric(true)
        f.qty:SetPoint("LEFT", qtyLabel, "RIGHT", 22, 0)
        f.qty:SetScript("OnEscapePressed", function() f:Hide() end)

        local noteLabel = Label(f, "Note:", "GameFontHighlight")
        noteLabel:SetPoint("TOPLEFT", 18, -124)
        f.note = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        f.note:SetSize(320, 20)
        f.note:SetAutoFocus(false)
        f.note:SetMaxLetters(80)
        f.note:SetPoint("LEFT", noteLabel, "RIGHT", 38, 0)
        f.note:SetScript("OnEscapePressed", function() f:Hide() end)

        local send = BW.Theme:Button(f, "Send request", 120, 24)
        send:SetPoint("BOTTOMRIGHT", -14, 12)
        local function Send()
            if not f.itemID then BW:Print("Pick an item first.") return end
            B:CreateRequest(f.itemID, math.max(1, tonumber(f.qty:GetText()) or 1), f.note:GetText())
            f:Hide()
            OpenRequestsWindow()
        end
        send:SetScript("OnClick", Send)
        f.note:SetScript("OnEnterPressed", Send)
        f.qty:SetScript("OnEnterPressed", Send)
        local cancel = BW.Theme:Button(f, "Cancel", 90, 24)
        cancel:SetPoint("RIGHT", send, "LEFT", -6, 0)
        cancel:SetScript("OnClick", function() f:Hide() end)
        reqFrame = f

        -- shift-clicking an item while the item box is focused drops its link in
        local function OnInsert(link)
            if reqFrame:IsShown() and reqFrame.item:HasFocus() and type(link) == "string" then
                reqFrame.item:SetText(link)
            end
        end
        if rawget(_G, "ChatEdit_InsertLink") then hooksecurefunc("ChatEdit_InsertLink", OnInsert) end
        if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsert) end
    end
    local f = reqFrame
    f.item:SetText(itemID and B.ItemLink(itemID) or "")
    f.itemID = itemID
    f.icon:SetTexture(itemID and C_Item.GetItemIconByID(itemID) or 134400)
    f.qty:SetText("1")
    f.note:SetText("")
    f:Show()
    if itemID then f.qty:SetFocus() f.qty:HighlightText() else f.item:SetFocus() end
end

---------------------------------------------------------------------------
-- Bank page: a copy of the real guild vault, laid out like Blizzard's guild
-- bank: square tab buttons (kept along the top), the tab's name in a
-- banner above the grid, and the 98-slot grid in 7 columns of 2.
---------------------------------------------------------------------------
local SLOT, GAP, GROUP_GAP = 44, 3, 8 -- SLOT is the starting size; LayoutGrid fits it to the window

-- The real guild bank is 7 groups of 2 columns x 7 rows; slots number down
-- each column. c = visual column 1..14, r = row 1..7.
local function SlotIndex(c, r)
    return (math.ceil(c / 2) - 1) * 14 + ((c - 1) % 2) * 7 + r
end

local function QualityColor(id)
    local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if q and q >= 2 and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(q)
        return r, g, b
    end
end

local function SlotButton(parent)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(SLOT, SLOT)
    if BW.Theme:IsDark() then
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        b:SetBackdropColor(0.1, 0.1, 0.11, 1)
        b:SetBackdropBorderColor(0, 0, 0, 1)
    else
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
        bg:SetAllPoints()
    end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    b.border:SetAllPoints()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints()
    b:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:AddLine("Click to request  -  Shift-click to link", 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnClick", function(self)
        if not self.itemID then return end
        if IsShiftKeyDown() then InsertLink(B.ItemLink(self.itemID)) else OpenRequest(self.itemID) end
    end)
    return b
end

local TAB_SIZE = 36
local function TabButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(TAB_SIZE, TAB_SIZE - 2)
    b.icon = b:CreateTexture(nil, "BORDER")
    b.icon:SetAllPoints()
    if BW.Theme:IsDark() then
        local bd = CreateFrame("Frame", nil, b, "BackdropTemplate")
        bd:SetPoint("TOPLEFT", -1, 1)
        bd:SetPoint("BOTTOMRIGHT", 1, -1)
        bd:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        bd:SetBackdropBorderColor(0, 0, 0, 1)
    else
        -- Blizzard's guild bank tab: the icon in a quick-slot frame
        local frame = b:CreateTexture(nil, "ARTWORK")
        frame:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        frame:SetSize(TAB_SIZE * 60 / 36, TAB_SIZE * 60 / 36)
        frame:SetPoint("CENTER", 0, -1)
    end
    b.sel = b:CreateTexture(nil, "OVERLAY")
    b.sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.sel:SetBlendMode("ADD")
    b.sel:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints()
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(self.tabName or "")
        if self.updated then GameTooltip:AddLine("Updated " .. BW.Ago(self.updated), 0.7, 0.7, 0.7) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

-- The tab name banner (Blizzard's UI-TabNameBorder: left cap, middle, right cap).
local function TitleBanner(parent)
    local t = CreateFrame("Frame", nil, parent)
    t:SetHeight(18)
    local tex = "Interface\\GuildBankFrame\\UI-TabNameBorder"
    t.mid = t:CreateTexture(nil, "BACKGROUND")
    t.mid:SetTexture(tex)
    t.mid:SetTexCoord(0.0625, 0.546875, 0, 0.5625)
    t.mid:SetPoint("TOPLEFT", 8, 0)
    t.mid:SetPoint("BOTTOMRIGHT", -8, 0)
    t.left = t:CreateTexture(nil, "BACKGROUND")
    t.left:SetTexture(tex)
    t.left:SetTexCoord(0, 0.0625, 0, 0.5625)
    t.left:SetSize(8, 18)
    t.left:SetPoint("RIGHT", t.mid, "LEFT")
    t.right = t:CreateTexture(nil, "BACKGROUND")
    t.right:SetTexture(tex)
    t.right:SetTexCoord(0.546875, 0.609375, 0, 0.5625)
    t.right:SetSize(8, 18)
    t.right:SetPoint("LEFT", t.mid, "RIGHT")
    t.text = Label(t, "", "GameFontNormal")
    t.text:SetPoint("CENTER", 0, 1)
    function t:SetTitle(s)
        self.text:SetText(s or "")
        self:SetWidth(math.max(60, (self.text:GetStringWidth() or 60) + 30))
    end
    if BW.Theme:IsDark() then
        for _, x in ipairs({ t.mid, t.left, t.right }) do x:Hide() end
    end
    return t
end

local function BuildBank(page)
    local query, current = "", nil

    page.search = SearchBox(page, function(t) query = t:lower(); page:Refresh() end)
    page.search:SetPoint("TOPLEFT", 6, -2)
    page.search:SetWidth(220)
    page.info = Label(page, "", "GameFontDisableSmall")
    page.reqBtn = BW.Theme:Button(page, "Requests", 150, 22)
    page.reqBtn:SetPoint("TOPRIGHT", -4, -2)
    page.reqBtn:SetScript("OnClick", function() OpenRequestsWindow() end)
    page.info:SetPoint("LEFT", page.search, "RIGHT", 12, 0)
    page.info:SetPoint("RIGHT", page.reqBtn, "LEFT", -10, 0)

    -- vault view
    local vault = CreateFrame("Frame", nil, page)
    vault:SetPoint("TOPLEFT", 0, -30)
    vault:SetPoint("BOTTOMRIGHT")
    page.vault = vault
    vault.title = TitleBanner(vault)
    vault.title:SetPoint("TOP", vault, "TOP", 0, -44)
    vault.age = Label(vault, "", "GameFontDisableSmall")
    vault.age:SetPoint("TOPRIGHT", -4, -46)
    vault.age:SetJustifyH("RIGHT")

    local grid = CreateFrame("Frame", nil, vault, "BackdropTemplate")
    BW.Theme:Panel(grid, 0.5)
    grid:SetPoint("TOP", vault, "TOP", 0, -66)
    -- Blizzard's slot-column backgrounds, one per pair of columns
    grid.cols = {}
    if not BW.Theme:IsDark() then
        for i = 1, 7 do
            local bg = grid:CreateTexture(nil, "BORDER")
            bg:SetTexture("Interface\\GuildBankFrame\\UI-GuildBankFrame-Slots")
            bg:SetTexCoord(0, 0.78125, 0, 0.607421875)
            grid.cols[i] = bg
        end
    end
    grid.slots, grid.pos = {}, {}
    for c = 1, 14 do
        for r = 1, 7 do
            local b = SlotButton(grid)
            grid.slots[SlotIndex(c, r)] = b
            grid.pos[b] = { c, r }
        end
    end
    vault.empty = Label(grid, "", "GameFontDisable")
    vault.empty:SetPoint("CENTER")
    vault.empty:SetJustifyH("CENTER")

    -- Fit the grid to the space we have (the window is resizable).
    local lastSlot
    local function LayoutGrid()
        local w, h = vault:GetWidth() or 0, vault:GetHeight() or 0
        local byW = (w - 14 - 6 * GROUP_GAP) / 14 - GAP
        local byH = (h - 66 - 40 - 14) / 7 - GAP -- room for tabs and the title above, gold below
        local slot = math.floor(math.max(30, math.min(64, byW, byH)))
        if slot == lastSlot then return end
        lastSlot = slot
        local gw = 14 * (slot + GAP) + 6 * GROUP_GAP + 14
        grid:SetSize(gw, 7 * (slot + GAP) + 14)
        vault.empty:SetWidth(gw - 60)
        for b, p in pairs(grid.pos) do
            local c, r = p[1], p[2]
            b:SetSize(slot, slot)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 8 + (c - 1) * (slot + GAP) + math.floor((c - 1) / 2) * GROUP_GAP, -8 - (r - 1) * (slot + GAP))
        end
        for i, bg in ipairs(grid.cols) do
            local x = 8 + (i - 1) * 2 * (slot + GAP) + (i - 1) * GROUP_GAP
            bg:ClearAllPoints()
            bg:SetPoint("TOPLEFT", x - 4, -4)
            bg:SetSize(2 * slot + GAP + 8, 7 * (slot + GAP) + 4)
        end
    end
    vault:SetScript("OnSizeChanged", LayoutGrid)

    -- tab buttons, in a row along the top (centred over the grid)
    vault.tabRow = CreateFrame("Frame", nil, vault)
    vault.tabRow:SetSize(1, TAB_SIZE)
    vault.tabRow:SetPoint("TOP", vault, "TOP", 0, -2)
    vault.tabs = {}
    for i = 1, 8 do
        local t = TabButton(vault.tabRow)
        t:SetScript("OnClick", function() current = i; page:Refresh() end)
        vault.tabs[i] = t
    end

    vault.gold = Label(vault, "", "GameFontHighlight")
    vault.gold:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", 4, -10)
    vault.hint = Label(vault, "Click an item to request it. Shift-click to link it in chat.", "GameFontDisableSmall")
    vault.hint:SetPoint("TOPRIGHT", grid, "BOTTOMRIGHT", -4, -12)

    local function RefreshVault(v)
        local numTabs = math.max(v and v.numTabs or 0, 0)
        for n in pairs(v and v.tabs or {}) do numTabs = math.max(numTabs, n) end
        if not current or current > numTabs then
            current = nil
            for n = 1, numTabs do if v.tabs[n] then current = n; break end end
        end
        LayoutGrid()
        local step = TAB_SIZE + 10
        vault.tabRow:SetWidth(math.max(1, numTabs * step - 10))
        for i, t in ipairs(vault.tabs) do
            local tab = v and v.tabs[i]
            t:SetShown(i <= numTabs)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", vault.tabRow, "TOPLEFT", (i - 1) * step, 0)
            t.icon:SetTexture(tab and tab.icon or 134400)
            t.icon:SetDesaturated(tab == nil)
            t.tabName = tab and tab.name or ("Tab " .. i .. " |cff888888(nobody can see it)|r")
            t.updated = tab and tab.t
            t.sel:SetShown(i == current)
        end

        local tab = current and v.tabs[current]
        vault.title:SetTitle(tab and tab.name or "")
        vault.title:SetShown(tab ~= nil)
        vault.age:SetText(tab and ("updated " .. BW.Ago(tab.t)) or "")
        -- older versions only sent totals, so lay those out in order
        local slots = tab and tab.slots
        if tab and not slots then
            slots = {}
            local i = 0
            for id, c in pairs(tab.items) do i = i + 1; if i <= 98 then slots[i] = { id, c } end end
        end
        for idx, b in pairs(grid.slots) do
            local s = slots and slots[idx]
            if s then
                b.itemID = s[1]
                b.icon:SetTexture(C_Item.GetItemIconByID(s[1]))
                b.count:SetText(s[2] > 1 and s[2] or "")
                local r, g, bl = QualityColor(s[1])
                b.border:SetShown(r ~= nil)
                if r then b.border:SetVertexColor(r, g, bl) end
                local name = B.ItemName(s[1])
                local match = query == "" or (name and name:lower():find(query, 1, true))
                b:SetAlpha(match and 1 or 0.2)
            else
                b.itemID = nil
                b.icon:SetTexture(nil)
                b.count:SetText("")
                b.border:Hide()
                b:SetAlpha(1)
            end
        end
        local blank = B:VaultIsBlank()
        vault.empty:SetText((numTabs == 0 or blank)
            and "No vault data yet. Asking the guild for it...\nIt also fills in whenever someone with Border Watch opens the guild bank."
            or "")
        vault.gold:SetText("Guild gold: " .. BW.Money(v and v.gold.value or 0) ..
            "  |cff888888(" .. BW.Ago(v and v.gold.t) .. ")|r")
    end

    function page:Refresh()
        local v = B:Vault()
        -- officers see every open request; members see their own
        local officer, me, open = B:CanHandle(), BW:Me(), 0
        for _, r in ipairs(B:Requests(false)) do
            if officer or r.by == me then open = open + 1 end
        end
        local label = officer and "Requests" or "My requests"
        self.reqBtn:SetText(open > 0 and string.format("%s |cffffd100(%d open)|r", label, open) or label)
        self.info:SetText("You last scanned the vault " .. BW.Ago(v and v.lastLocalScan) ..
            ". Not updating? Options > Troubleshooting > Last bank scan.")
        RefreshVault(v)
        -- nothing to show yet: ask the guild for the vault (once a minute at most)
        if self:IsVisible() and B:VaultIsBlank() then B:RequestVault() end
    end
end

local STATUS_COLOR = { open = "|cff40ff40", done = "|cff4fc3f7", denied = "|cffff6060", cancelled = "|cff888888" }

local function BuildRequests(page)
    local showClosed = false
    page.check = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    page.check:SetSize(24, 24)
    page.check:SetPoint("TOPLEFT", 2, 0)
    page.check:SetScript("OnClick", function(self) showClosed = self:GetChecked(); page:Refresh() end)
    local lbl = Label(page, "Show finished requests", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", page.check, "RIGHT", 2, 0)
    page.new = BW.Theme:Button(page, "+ New request", 130, 22)
    page.new:SetPoint("TOPRIGHT", -4, 0)
    page.new:SetScript("OnClick", function() OpenRequest(nil) end)
    page.info = Label(page, "", "GameFontDisableSmall")
    page.info:SetPoint("RIGHT", page.new, "LEFT", -12, 0)
    page.list = MakeList(page, 24)
    page.list.scroll:SetPoint("TOPLEFT", 0, -30)
    page.list.scroll:SetPoint("BOTTOMRIGHT", -26, 0)

    function page:Refresh()
        local me = BW:Me()
        local canHandle = B:CanHandle()
        self.info:SetText(canHandle and "Mark requests Done once you've mailed the items"
            or "Your requests. Officers mark them Done when they mail the items")
        local data = {}
        for _, r in ipairs(B:Requests(showClosed)) do
          if canHandle or r.by == me then
            local buttons
            if r.status == "open" then
                if canHandle then
                    buttons = {
                        { label = "Done", onClick = function() B:UpdateRequest(r.id, "done") end },
                        { label = "Deny", onClick = function() B:UpdateRequest(r.id, "denied") end },
                    }
                elseif r.by == me then
                    buttons = { { label = "Cancel", onClick = function() B:UpdateRequest(r.id, "cancelled") end } }
                end
            end
            data[#data + 1] = {
                icon = C_Item.GetItemIconByID(r.item),
                text = string.format("%s%s|r  %s wants %s x%d%s  |cff888888%s|r",
                    STATUS_COLOR[r.status] or "", r.status, BW:ColorName(r.by), B.ItemLink(r.item), r.qty,
                    (r.note and r.note ~= "") and (' "' .. r.note .. '"') or "", BW.Ago(r.t)),
                buttons = buttons,
                onClick = function() Whisper(r.by) end,
                tooltip = function(tt)
                    tt:SetItemByID(r.item)
                    if r.handler and r.status ~= "open" then
                        tt:AddLine(r.status .. " by " .. BW:Short(r.handler) .. " " .. BW.Ago(r.u), 0.7, 0.7, 0.7)
                    end
                end,
            }
          end
        end
        if #data == 0 then
            data[1] = { text = "|cff888888No open requests. Use + New request, or click an item in the vault.|r" }
        end
        self.list:SetData(data)
    end
end

-- Requests pop-out (opened from the Bank tab, like the notes window)
local requestsFrame
OpenRequestsWindow = function()
    if not requestsFrame then
        local f = CreateFrame("Frame", "BorderWatchRequestsFrame", UIParent, "BackdropTemplate")
        BW.Theme:Panel(f, 0.97, true)
        f:SetSize(680, 440)
        f:SetPoint("CENTER", 120, 40)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        tinsert(UISpecialFrames, "BorderWatchRequestsFrame")
        UI:Scaled(f)
        f.title = Label(f, "", "GameFontNormalLarge")
        f.title:SetPoint("TOPLEFT", 16, -14)
        local close = BW.Theme:Button(f, "Close", 70, 22)
        close:SetPoint("TOPRIGHT", -12, -12)
        close:SetScript("OnClick", function() f:Hide() end)
        local content = CreateFrame("Frame", nil, f)
        content:SetPoint("TOPLEFT", 14, -44)
        content:SetPoint("BOTTOMRIGHT", -14, 14)
        BuildRequests(content)
        f.content = content
        f:SetScript("OnShow", function() f:Refresh() end)
        function f:Refresh()
            if not self:IsShown() then return end
            local officer = B:CanHandle()
            self.title:SetText(officer and "Guild bank requests" or "My guild bank requests")
            self.content:Refresh()
        end
        BW:Listen("REQUESTS_CHANGED", function() f:Refresh() end)
        BW:Listen("ROSTER_CHANGED", function() f:Refresh() end)
        requestsFrame = f
    end
    requestsFrame:Show()
    requestsFrame:Refresh()
end

-- Officers: pop the requests window open when there's something to handle.
-- anchor = a frame to sit beside (e.g. Blizzard's guild bank window).
local function AutoOpenRequests(anchor)
    if BW.db.autoRequests == false or not B:CanHandle() or B:OpenCount() == 0 then return end
    local wasShown = requestsFrame and requestsFrame:IsShown()
    OpenRequestsWindow()
    if anchor and anchor:IsShown() and not wasShown then
        requestsFrame:ClearAllPoints()
        requestsFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    end
end

BW:Listen("VAULT_OPENED", function()
    -- give Blizzard's window a moment to appear so we can sit beside it
    C_Timer.After(0.3, function() AutoOpenRequests(_G.GuildBankFrame) end)
end)

-- Dropdown. Uses the modern Blizzard dropdown when the client has it,
-- otherwise a button that cycles through the choices.
--   choices() returns a list of values, labelOf(value) how to show one.
local function Dropdown(parent, width, getter, setter, choices, labelOf)
    labelOf = labelOf or tostring
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
        dd:SetWidth(width)
        dd:SetupMenu(function(_, root)
            for _, v in ipairs(choices()) do
                root:CreateRadio(labelOf(v), function() return getter() == v end, function() setter(v) end)
            end
        end)
        function dd:Refresh()
            if self.SetDefaultText then self:SetDefaultText(labelOf(getter())) end
            if self.GenerateMenu then self:GenerateMenu() end
        end
        dd:Refresh()
        return dd
    end
    local b = BW.Theme:Button(parent, labelOf(getter()), width, 22)
    b:SetScript("OnClick", function()
        local list, cur, idx = choices(), getter(), 0
        for i, c in ipairs(list) do if c == cur then idx = i end end
        if #list > 0 then setter(list[idx % #list + 1]) end
        b:Refresh()
    end)
    function b:Refresh() self:SetText(labelOf(getter()) .. "  |cff888888(click)|r") end
    return b
end

-- Popup for writing or editing one recruitment message.
local editor
local function OpenEditor(msg)
    if not editor then
        local f = CreateFrame("Frame", "BorderWatchRecruitEditor", UIParent, "BackdropTemplate")
        BW.Theme:Panel(f, 0.97, true)
        f:SetSize(540, 230)
        f:SetPoint("CENTER", 0, 80)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        tinsert(UISpecialFrames, "BorderWatchRecruitEditor")
        UI:Scaled(f)
        f.title = Label(f, "", "GameFontNormalLarge")
        f.title:SetPoint("TOPLEFT", 16, -14)
        local hint = Label(f, "{guild} becomes your guild name. Max 255 characters.", "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)

        local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
        BW.Theme:Panel(box, 0.6)
        box:SetPoint("TOPLEFT", 14, -54)
        box:SetPoint("BOTTOMRIGHT", -14, 44)
        local eb = CreateFrame("EditBox", nil, box)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetMaxLetters(R.MAX_LEN)
        eb:SetPoint("TOPLEFT", 8, -8)
        eb:SetPoint("BOTTOMRIGHT", -8, 8)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        box:EnableMouse(true)
        box:SetScript("OnMouseDown", function() eb:SetFocus() end)
        f.eb = eb

        f.count = Label(f, "", "GameFontHighlightSmall")
        f.count:SetPoint("BOTTOMLEFT", 18, 18)
        eb:SetScript("OnTextChanged", function(self)
            local n = #self:GetText()
            f.count:SetText((n > 240 and "|cffff8040" or "") .. n .. " / " .. R.MAX_LEN .. " characters|r")
        end)

        f.save = BW.Theme:Button(f, "Save", 90, 22)
        f.save:SetPoint("BOTTOMRIGHT", -14, 12)
        f.cancel = BW.Theme:Button(f, "Cancel", 90, 22)
        f.cancel:SetPoint("RIGHT", f.save, "LEFT", -6, 0)
        f.cancel:SetScript("OnClick", function() f:Hide() end)
        f.delete = BW.Theme:Button(f, "Delete", 90, 22)
        f.delete:SetPoint("RIGHT", f.cancel, "LEFT", -18, 0)
        editor = f
    end
    editor.title:SetText(msg and "Edit recruitment message" or "New recruitment message")
    editor.eb:SetText(msg and msg.text or "")
    editor.delete:SetShown(msg ~= nil)
    editor.save:SetScript("OnClick", function()
        local text = editor.eb:GetText()
        if not text:match("%S") then BW:Print("The message is empty.") return end
        R:Save(msg and msg.id, text)
        editor:Hide()
    end)
    editor.delete:SetScript("OnClick", function()
        if msg then R:Delete(msg.id) end
        editor:Hide()
    end)
    editor:Show()
    editor.eb:SetFocus()
end

local CARD_H = 100

local function BuildRecruit(page)
    local s = R:Settings()

    local title = Label(page, "Shouts", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 4, -2)
    page.status = Label(page, "", "GameFontHighlightSmall")
    page.status:SetPoint("TOPLEFT", 4, -24)

    local chanLabel = Label(page, "Channel:", "GameFontHighlight")
    chanLabel:SetPoint("TOPLEFT", 4, -52)
    page.channel = Dropdown(page, 200,
        function() return s.channel end,
        function(ch) s.channel = ch; page:Refresh() end,
        R.ChannelChoices)
    page.channel:SetPoint("LEFT", chanLabel, "RIGHT", 12, 0)

    -- tick the cooldown display down while this tab is open
    local elapsed = 0
    page:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed >= 1 then
            elapsed = 0
            local cooling = R:CooldownLeft() > 0
            if cooling or self.wasCooling then
                self.wasCooling = cooling
                self:Refresh()
            end
        end
    end)

    page.postNext = BW.Theme:Button(page, "Post next message", 200, 26)
    page.postNext:SetPoint("TOPRIGHT", -4, -46)
    -- the actual posting happens through a macro button laid over this one
    page.postNext:SetScript("OnEnter", function(self) R:AttachPost(self) end)

    -- message cards
    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    BW.Theme:AutoHideScrollBar(scroll)
    scroll:SetPoint("TOPLEFT", 0, -82)
    scroll:SetPoint("BOTTOMRIGHT", -26, 36)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(_, w) child:SetWidth(w) end)
    local cards = {}

    local function Card(i)
        if cards[i] then return cards[i] end
        local c = CreateFrame("Frame", nil, child, "BackdropTemplate")
        BW.Theme:Panel(c, 0.35)
        c:SetHeight(CARD_H - 6)
        c:SetPoint("TOPLEFT", 0, -(i - 1) * CARD_H)
        c:SetPoint("RIGHT", child, "RIGHT")
        c.num = Label(c, i, "GameFontNormalLarge")
        c.num:SetPoint("TOPLEFT", 10, -10)
        c.post = BW.Theme:Button(c, "Post", 80, 22)
        c.post:SetPoint("TOPRIGHT", -10, -10)
        c.edit = BW.Theme:Button(c, "Edit", 80, 22)
        c.edit:SetPoint("TOP", c.post, "BOTTOM", 0, -6)
        c.text = Label(c, "", "GameFontHighlight")
        c.text:SetPoint("TOPLEFT", 36, -10)
        c.text:SetPoint("RIGHT", c.post, "LEFT", -12, 0)
        c.text:SetWordWrap(true)
        if c.text.SetMaxLines then c.text:SetMaxLines(4) end
        c.meta = Label(c, "", "GameFontDisableSmall")
        c.meta:SetPoint("BOTTOMLEFT", 36, 8)
        cards[i] = c
        return c
    end

    page.add = BW.Theme:Button(page, "+ New message", 130, 22)
    page.add:SetPoint("BOTTOMRIGHT", -4, 6)
    page.add:SetScript("OnClick", function() OpenEditor(nil) end)

    page.last = Label(page, "", "GameFontDisableSmall")
    page.last:SetPoint("BOTTOMLEFT", 4, 10)

    function page:Refresh()
        local ok, msg = R:ChannelStatus()
        self.status:SetText((ok and "|cff40ff40" or "|cffff6060") .. msg .. "|r")
        self.channel:Refresh()
        local officer = BW:IsOfficer()
        local msgs = R:Messages()
        local nextIdx = R:NextIndex()
        local wait = R:CooldownLeft()
        local cd = wait > 0 and string.format("%d:%02d", wait / 60, wait % 60) or nil
        self.postNext:SetText(cd and ("Cooldown " .. cd) or nextIdx and ("Post next message (" .. nextIdx .. ")") or "Post next message")
        self.postNext:SetEnabled(nextIdx ~= nil and not cd)
        self.add:SetShown(officer)
        self.last:SetText("Last guild post: " .. BW.Ago(s.lastPost) .. (s.lastBy and (" by " .. BW:Short(s.lastBy)) or "")
            .. (s.lastChannel and (" in |cffffd100" .. s.lastChannel .. "|r") or "")
            .. "  |cff888888(5 min cooldown per channel)|r")

        for i, m in ipairs(msgs) do
            local c = Card(i)
            c.num:SetText(i)
            c.num:SetTextColor(i == nextIdx and 0.31 or 1, i == nextIdx and 0.76 or 0.82, i == nextIdx and 0.97 or 0)
            c.text:SetText(R.Format(m.text))
            local len = #R.Format(m.text)
            local meta = string.format("%s%d / %d characters|r", len > R.MAX_LEN and "|cffff6060" or "", len, R.MAX_LEN)
            if m.by and (m.u or 0) > 0 then
                meta = meta .. "    |cffff9933Edited by " .. BW:Short(m.by) .. " on " .. date("%m/%d/%Y %I:%M %p", m.u) .. "|r"
            end
            c.meta:SetText(meta)
            c.post:SetScript("OnEnter", function(self) R:AttachPost(self, m.id) end)
            c.post:SetEnabled(not cd)
            c.post:SetText(cd or "Post")
            c.edit:SetShown(officer)
            c.edit:SetScript("OnClick", function() OpenEditor(m) end)
            c:Show()
        end
        for i = #msgs + 1, #cards do cards[i]:Hide() end
        child:SetHeight(math.max(1, #msgs * CARD_H))
    end
end

StaticPopupDialogs["BORDERWATCH_EVENT"] = {
    text = "Log a guild event.\nEveryone in your group (or online guildies in your zone if you're not grouped) is marked as attending.\n\nEvent name:",
    button1 = ACCEPT or "Accept",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    maxLetters = 50,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnAccept = function(self)
        local eb = (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox
        local txt = eb and eb:GetText() or ""
        Pr:LogEvent(txt:match("%S") and txt or "Guild event")
    end,
    EditBoxOnEnterPressed = function(self)
        local popup = self:GetParent()
        StaticPopupDialogs.BORDERWATCH_EVENT.OnAccept(popup)
        popup:Hide()
    end,
}

-- Player notes are one note per member, edited in a popup like Blizzard's
-- notes (Notes.lua). Kept under the old name for anything still calling it.
local function OpenNotes(member) BW.Notes:Edit(member) end
UI.OpenNotes = OpenNotes -- (the Roster pop-out has a button for it)
-- shared building blocks for pages built in other files (Officers.lua)
UI.lib = { SearchBox = SearchBox, Label = Label, MakeList = MakeList, Dropdown = Dropdown, BuildRecruit = BuildRecruit }
-- (HtmlBox, FormatBar and ScrollEdit are added to UI.lib further down)

---------------------------------------------------------------------------
-- Promotions page: Members / Events / Player notes
---------------------------------------------------------------------------
local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
local NOT_READY = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t"

local function ParseDate(s)
    local y, m, d = (s or ""):match("^%s*(%d%d%d%d)%-(%d%d?)%-(%d%d?)%s*$")
    if not y then return nil end
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
end

local function BuildMembersView(page, view)
    local query, readyOnly, selected = "", false, nil

    view.search = SearchBox(view, function(t) query = t:lower(); view:Refresh() end)
    view.search:SetPoint("TOPLEFT", 6, -2)
    view.search:SetWidth(170)
    view.readyCheck = CreateFrame("CheckButton", nil, view, "UICheckButtonTemplate")
    view.readyCheck:SetSize(22, 22)
    view.readyCheck:SetPoint("LEFT", view.search, "RIGHT", 6, 0)
    view.readyCheck:SetScript("OnClick", function(self) readyOnly = self:GetChecked(); view:Refresh() end)
    local readyLabel = Label(view, "Ready only", "GameFontHighlightSmall")
    readyLabel:SetPoint("LEFT", view.readyCheck, "RIGHT", 0, 0)

    view.list = MakeList(view, 22)
    view.list.scroll:SetPoint("TOPLEFT", 0, -28)
    view.list.scroll:SetPoint("BOTTOMLEFT", 0, 0)
    view.list.scroll:SetWidth(280)

    local d = CreateFrame("Frame", nil, view, "BackdropTemplate")
    d:SetPoint("TOPLEFT", view.list.scroll, "TOPRIGHT", 26, 28)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    BW.Theme:Panel(d, 0.4)

    d.empty = Label(d, "Pick a member on the left.", "GameFontDisable")
    d.empty:SetPoint("CENTER")

    d.name = Label(d, "", "GameFontNormalLarge")
    d.name:SetPoint("TOPLEFT", 10, -10)
    d.rank = Label(d, "", "GameFontHighlightSmall")
    d.rank:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
    d.goal = Label(d, "", "GameFontHighlightSmall")
    d.goal:SetPoint("TOPLEFT", d.rank, "BOTTOMLEFT", 0, -6)
    -- the path picker: one button per rank you can go for next
    d.goalRow = CreateFrame("Frame", nil, d)
    d.goalRow:SetPoint("TOPLEFT", d.goal, "BOTTOMLEFT", 0, -6)
    d.goalRow:SetPoint("RIGHT", d, "RIGHT", -10, 0)
    d.goalRow:SetHeight(46)
    d.goalBtns = {}
    d.goalHelp = Label(d.goalRow, "", "GameFontDisableSmall")
    d.goalHelp:SetPoint("TOPLEFT", 0, -26)
    d.goalHelp:SetPoint("RIGHT", d.goalRow, "RIGHT", 0, 0)
    d.goalHelp:SetWordWrap(false)

    d.sinceLabel = Label(d, "Rank since:", "GameFontHighlightSmall")
    d.sinceLabel:SetPoint("TOPLEFT", d.goalRow, "BOTTOMLEFT", 0, -6)
    d.since = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    d.since:SetSize(90, 18)
    d.since:SetAutoFocus(false)
    d.since:SetPoint("LEFT", d.sinceLabel, "RIGHT", 10, 0)
    d.since:SetScript("OnEscapePressed", d.since.ClearFocus)
    d.since:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        local t = ParseDate(self:GetText())
        if t and selected then Pr:SetSince(selected, t) else BW:Print("Use the format YYYY-MM-DD, like 2026-11-28.") end
    end)
    d.sinceText = Label(d, "", "GameFontHighlightSmall") -- read-only version for non-officers
    d.sinceText:SetPoint("LEFT", d.sinceLabel, "RIGHT", 10, 0)
    d.sinceHint = Label(d, "", "GameFontDisableSmall")
    d.sinceHint:SetPoint("LEFT", d.since, "RIGHT", 8, 0)

    d.joinedLabel = Label(d, "Joined on:", "GameFontHighlightSmall")
    d.joinedLabel:SetPoint("LEFT", d.sinceLabel, "LEFT", 230, 0)
    d.joined = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    d.joined:SetSize(90, 18)
    d.joined:SetAutoFocus(false)
    d.joined:SetPoint("LEFT", d.joinedLabel, "RIGHT", 10, 0)
    d.joined:SetScript("OnEscapePressed", d.joined.ClearFocus)
    d.joined:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        local t = ParseDate(self:GetText())
        if t and selected then Pr:SetJoined(selected, t) else BW:Print("Use the format YYYY-MM-DD, like 2026-11-28.") end
    end)
    d.joinedText = Label(d, "", "GameFontHighlightSmall")
    d.joinedText:SetPoint("LEFT", d.joinedLabel, "RIGHT", 10, 0)
    d.joinedHint = Label(d, "", "GameFontDisableSmall")

    -- section: requirements
    d.reqHeader = Label(d, "Requirements", "GameFontNormal")
    d.reqHeader:SetPoint("TOPLEFT", d.sinceLabel, "BOTTOMLEFT", 0, -14)
    d.reqs = {}
    for i = 1, 6 do
        local cb = CreateFrame("CheckButton", nil, d, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        cb:SetPoint("TOPLEFT", d.reqHeader, "BOTTOMLEFT", -4, -2 - (i - 1) * 21)
        cb.label = Label(cb, "", "GameFontHighlightSmall")
        cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.label:SetWordWrap(false)
        -- +/- for counted requirements; parented to the panel so they're
        -- only ever visible when we explicitly show them (officers)
        cb.plus = BW.Theme:Button(d, "+", 22, 18)
        cb.plus:SetPoint("RIGHT", d, "RIGHT", -10, 0)
        cb.plus:SetPoint("TOP", cb, "TOP", 0, -2)
        cb.plus:Hide()
        cb.minus = BW.Theme:Button(d, "-", 22, 18)
        cb.minus:SetPoint("RIGHT", cb.plus, "LEFT", -2, 0)
        cb.minus:Hide()
        d.reqs[i] = cb
    end

    -- section: event attendance
    d.evHeader = Label(d, "Guild events", "GameFontNormal")
    d.evHeader:SetPoint("TOPLEFT", d.reqHeader, "BOTTOMLEFT", 0, -138)
    d.events = {}
    for i = 1, 4 do
        local cb = CreateFrame("CheckButton", nil, d, "UICheckButtonTemplate")
        cb:SetSize(20, 20)
        cb:SetPoint("TOPLEFT", d.evHeader, "BOTTOMLEFT", -4, -2 - (i - 1) * 19)
        cb.label = Label(cb, "", "GameFontHighlightSmall")
        cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.label:SetPoint("RIGHT", d, "RIGHT", -10, 0)
        cb.label:SetWordWrap(false)
        d.events[i] = cb
    end

    -- section: player note (officers only; the same note as the Roster panel)
    d.notesHeader = Label(d, "Player note", "GameFontNormal")
    d.notesHeader:SetPoint("BOTTOMLEFT", 10, 34)
    d.notesPreview = Label(d, "", "GameFontHighlightSmall")
    d.notesPreview:SetPoint("BOTTOMLEFT", 10, 14)
    d.notesPreview:SetPoint("RIGHT", d, "RIGHT", -130, 0)
    d.notesPreview:SetWordWrap(false)
    d.notesBtn = BW.Theme:Button(d, "Edit note", 110, 22)
    d.notesBtn:SetPoint("BOTTOMRIGHT", -10, 10)
    d.notesBtn:SetScript("OnClick", function() if selected then OpenNotes(selected) end end)

    -- members viewing themselves: how close they are, and who to talk to
    d.banner = Label(d, "", "GameFontHighlight")
    d.banner:SetPoint("BOTTOMLEFT", 10, 16)
    d.banner:SetPoint("RIGHT", d, "RIGHT", -160, 0)
    d.banner:SetWordWrap(true)
    d.whisperBtn = BW.Theme:Button(d, "Whisper an officer", 140, 24)
    d.whisperBtn:SetPoint("BOTTOMRIGHT", -10, 10)
    d.whisperBtn:SetScript("OnClick", function() Pr:WhisperOfficer() end)

    local always = { d.name, d.rank, d.goal, d.sinceLabel, d.sinceHint, d.joinedLabel, d.joinedHint, d.reqHeader, d.evHeader }
    local officerOnly = { d.notesHeader, d.notesPreview, d.notesBtn }

    function view:RefreshDetail()
        local show = selected ~= nil and BW.roster[selected] ~= nil
        local officer = BW:IsOfficer()
        d.empty:SetShown(not show)
        for _, w in ipairs(always) do w:SetShown(show) end
        for _, w in ipairs(officerOnly) do w:SetShown(show and officer) end
        for _, cb in ipairs(d.reqs) do cb:Hide(); cb.plus:Hide(); cb.minus:Hide() end
        for _, cb in ipairs(d.events) do cb:Hide() end
        for _, b in ipairs(d.goalBtns) do b:Hide() end
        d.goalRow:Hide()
        d.since:SetShown(show and officer)
        d.sinceText:SetShown(show and not officer)
        d.joined:SetShown(show and officer)
        d.joinedText:SetShown(show and not officer)
        local own = show and not officer and selected == BW:Me()
        d.banner:SetShown(own)
        d.whisperBtn:SetShown(own)
        if not show then return end

        local me = BW:Me()
        local p = Pr:Progress(selected)
        local rec = p.rec
        d.name:SetText(BW:ColorName(selected))
        d.rank:SetText("Rank: |cffffd100" .. tostring(p.rank) .. "|r" ..
            (p.cfg and string.format("   %s %d/%d done", p.ready and READY or NOT_READY, p.done, p.total) or ""))

        local options = p.cfg and p.cfg.next or {}
        local goalText = rec.target or (#options == 1 and options[1]) or nil
        local canPick = #options > 1 and (officer or selected == me)
        local fits = #options > 1 and Pr:SuggestedPath(selected, options) or nil
        if #options > 1 then
            d.goal:SetText("Promotion path: " .. (goalText and ("|cff4fc3f7" .. goalText .. "|r")
                or "|cffff9933not chosen yet|r") ..
                (fits and ("   |cff888888this class fits " .. fits .. "|r") or ""))
            d.goalRow:Show()
            for i, option in ipairs(options) do
                local b = d.goalBtns[i]
                if not b then
                    b = BW.Theme:Button(d.goalRow, "", 100, 22)
                    b:SetPoint("TOPLEFT", (i - 1) * 104, 0)
                    d.goalBtns[i] = b
                end
                b:SetText(option)
                BW.Theme:SetSelected(b, option == goalText)
                b:SetEnabled(canPick and true or false)
                b:SetScript("OnClick", function() Pr:SetTarget(selected, option) end)
                b:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                    GameTooltip:AddLine(option)
                    local classes = Pr:ClassesFor(option)
                    if #classes > 0 then
                        GameTooltip:AddLine("Fits: " .. table.concat(classes, ", "), 0.8, 0.8, 0.8, true)
                    end
                    local after = BW.RankConfig.ladder[option] and BW.RankConfig.ladder[option].next
                    if after and #after > 0 then
                        GameTooltip:AddLine("Leads on to: " .. table.concat(after, ", "), 0.8, 0.8, 0.8, true)
                    end
                    if canPick then
                        GameTooltip:AddLine(option == goalText and "Your current path" or "Click to choose this path", 0.5, 0.8, 1)
                    end
                    GameTooltip:Show()
                end)
                b:SetScript("OnLeave", GameTooltip_Hide)
                b:Show()
            end
            d.goalHelp:SetText(canPick
                and (goalText and "Changed your mind? Click another path. Hover one to see which classes fit."
                    or "Choose the path that suits how you play. Hover one to see which classes fit.")
                or "")
        else
            d.goal:SetText("Next rank: |cff4fc3f7" .. (goalText or "none") .. "|r")
        end

        local sinceStr = date("%Y-%m-%d", rec.since or time())
        if not d.since:HasFocus() then d.since:SetText(sinceStr) end
        d.sinceText:SetText(sinceStr)
        d.sinceHint:SetText(rec.guessed and "*est." or "")
        d.sinceHint:ClearAllPoints()
        d.sinceHint:SetPoint("LEFT", officer and d.since or d.sinceText, "RIGHT", 6, 0)
        local joinedStr = rec.joined and date("%Y-%m-%d", rec.joined) or ""
        if not d.joined:HasFocus() then d.joined:SetText(joinedStr) end
        d.joinedText:SetText(rec.joined and joinedStr or "|cff888888unknown|r")
        d.joinedHint:SetText(rec.joined and rec.joinedGuess and "*est." or (not rec.joined and officer and "|cff888888type it in|r") or "")
        d.joinedHint:ClearAllPoints()
        d.joinedHint:SetPoint("LEFT", officer and d.joined or d.joinedText, "RIGHT", 6, 0)

        if own then
            if not p.cfg then
                d.banner:SetText("|cff888888There's no promotion path set for your rank.|r")
            elseif p.ready then
                d.banner:SetText("|cff40ff40You're ready for promotion" .. (goalText and (" to " .. goalText) or "")
                    .. "!|r Contact an officer to get promoted.")
            else
                d.banner:SetText(string.format("|cffffd100%d of %d done.|r Keep going! When everything is ticked, contact an officer.",
                    p.done, p.total))
            end
        end

        if not p.cfg then
            d.reqHeader:SetText("Requirements: none set for this rank (see Ranks.lua)")
        else
            d.reqHeader:SetText("Requirements for " .. (goalText or "the next rank"))
            for i, item in ipairs(p.items) do
                local cb = d.reqs[i]
                if not cb then break end
                cb:Show()
                cb:SetChecked(item.ok)
                cb:SetEnabled(officer and item.manual or false)
                local counter = officer and not item.manual
                cb.plus:SetShown(counter)
                cb.minus:SetShown(counter)
                cb.label:SetPoint("RIGHT", counter and cb.minus or d, counter and "LEFT" or "RIGHT", -6, 0)
                if counter then
                    local kind = item.req.type
                    cb.plus:SetScript("OnClick", function() Pr:Adjust(selected, kind, 1) end)
                    cb.minus:SetScript("OnClick", function() Pr:Adjust(selected, kind, -1) end)
                end
                local color = item.ok and "|cff40ff40" or "|cffffffff"
                cb.label:SetText(color .. item.label .. "|r" .. (item.progress and ("  |cff888888" .. item.progress .. "|r") or ""))
                cb:SetScript("OnClick", (officer and item.manual) and function(self)
                    Pr:SetCheck(selected, item.req.key, self:GetChecked() and true or false)
                end or nil)
            end
        end

        local evs = Pr:SortedEvents()
        d.evHeader:SetText(#evs > 0 and "Guild events  |cff888888(white = counts for this rank)|r" or "Guild events: none logged yet")
        for i, cb in ipairs(d.events) do
            local e = evs[i]
            if e then
                cb:Show()
                cb:SetChecked(e.attendees[selected] == true)
                cb:SetEnabled(officer)
                local counted = e.t >= (rec.since or 0)
                cb.label:SetText((counted and "|cffffffff" or "|cff888888") .. date("%b %d", e.t) .. "  " .. e.name .. "|r")
                cb:SetScript("OnClick", officer and function(self) Pr:SetAttendance(e.id, selected, self:GetChecked()) end or nil)
            end
        end

        if officer then
            local n = BW.Notes:Get(selected)
            d.notesHeader:SetText("Player note")
            d.notesPreview:SetText(n and n.text:gsub("|", "||") or "|cff888888(none)|r")
            d.notesBtn:SetText(n and "Edit note" or "Add a note")
        end
    end

    local function SetLayout(officer)
        view.search:SetShown(officer)
        view.readyCheck:SetShown(officer)
        readyLabel:SetShown(officer)
        view.list.scroll:SetShown(officer)
        d:ClearAllPoints()
        if officer then
            d:SetPoint("TOPLEFT", view.list.scroll, "TOPRIGHT", 26, 28)
        else
            d:SetPoint("TOPLEFT", view, "TOPLEFT", 0, 0)
        end
        d:SetPoint("BOTTOMRIGHT", 0, 0)
    end

    function view:Refresh()
        local officer = BW:IsOfficer()
        SetLayout(officer)
        if not officer then
            -- members: their own rank, next rank and checklist
            selected = BW:Me()
            self:RefreshDetail()
            return
        end
        local names = {}
        for name, r in pairs(BW.roster) do
            local p = Pr:Progress(name)
            if (query == "" or BW:Short(name):lower():find(query, 1, true) or tostring(r.rankName):lower():find(query, 1, true))
                and (not readyOnly or (p and p.ready)) then
                names[#names + 1] = { name = name, r = r, p = p }
            end
        end
        table.sort(names, function(a, b)
            if a.r.rankIndex ~= b.r.rankIndex then return (a.r.rankIndex or 99) < (b.r.rankIndex or 99) end
            return a.name < b.name
        end)
        local data = {}
        for _, n in ipairs(names) do
            local p = n.p
            local goal = p and (p.rec.target or (p.cfg and #p.cfg.next == 1 and p.cfg.next[1]))
            local progress = (p and p.cfg) and string.format("  %s %d/%d", p.ready and READY or "", p.done, p.total) or ""
            data[#data + 1] = {
                text = (n.name == selected and "|cffffd100>|r " or "") .. BW:ColorName(n.name) ..
                    "  |cff888888" .. tostring(n.r.rankName) .. (goal and (" > " .. goal) or "") .. "|r" .. progress,
                onClick = function() selected = n.name; view:Refresh() end,
            }
        end
        self.list:SetData(data)
        self:RefreshDetail()
    end
end

local function BuildEventsView(page, view)
    local Cal = BW.Calendar
    -- upcoming (top half): straight from the guild calendar
    local upTitle = Label(view, "Upcoming guild events", "GameFontNormalLarge")
    upTitle:SetPoint("TOPLEFT", 4, -2)
    view.upHint = Label(view, "", "GameFontDisableSmall")
    view.upHint:SetPoint("LEFT", upTitle, "RIGHT", 10, 0)
    view.calendar = BW.Theme:Button(view, "Open calendar", 120, 22)
    view.calendar:SetPoint("TOPRIGHT", -4, -2)
    view.calendar:SetScript("OnClick", function() Cal:OpenBlizzardCalendar() end)
    view.upHint:SetPoint("RIGHT", view.calendar, "LEFT", -10, 0)
    local up = CreateFrame("Frame", nil, view)
    up:SetPoint("TOPLEFT", 0, -28)
    up:SetPoint("RIGHT")
    view.upList = MakeList(up, 24)
    view.upList.scroll:SetPoint("TOPLEFT", 0, 0)
    view.upList.scroll:SetPoint("BOTTOMRIGHT", -26, 0)

    -- logged attendance (bottom half)
    local logTitle = Label(view, "Logged attendance", "GameFontNormal")
    view.log = BW.Theme:Button(view, "+ Log event now", 140, 22)
    view.hint = Label(view, "", "GameFontDisableSmall")
    local low = CreateFrame("Frame", nil, view)
    low:SetPoint("BOTTOMLEFT")
    low:SetPoint("BOTTOMRIGHT")
    view.list = MakeList(low, 22)
    view.list.scroll:SetPoint("TOPLEFT", 0, 0)
    view.list.scroll:SetPoint("BOTTOMRIGHT", -26, 0)
    view.log:SetScript("OnClick", function() StaticPopup_Show("BORDERWATCH_EVENT") end)

    local function Place()
        logTitle:ClearAllPoints()
        logTitle:SetPoint("BOTTOMLEFT", low, "TOPLEFT", 4, 8)
        view.log:ClearAllPoints()
        view.log:SetPoint("BOTTOMRIGHT", low, "TOPRIGHT", -4, 4)
        view.hint:ClearAllPoints()
        view.hint:SetPoint("LEFT", logTitle, "RIGHT", 10, 0)
        view.hint:SetPoint("RIGHT", view.log, "LEFT", -10, 0)
    end
    -- split the space between the two lists, whatever the window size
    view:SetScript("OnSizeChanged", function(_, _, h)
        local half = math.floor(((h or 400) - 28 - 30) / 2)
        up:SetHeight(half)
        low:SetHeight(half)
        Place()
    end)
    up:SetHeight(170)
    low:SetHeight(170)
    Place()

    function view:Refresh()
        local officer = BW:IsOfficer()
        local available = Cal:Available()
        self.calendar:SetShown(available)
        self.log:SetShown(officer)
        self.upHint:SetText(officer and "|cff888888Log event records who's in your party or raid right now.|r"
            or "|cff888888Sign up in the calendar.|r")
        self.hint:SetText("|cff888888Counts toward promotions. Hover one to see who attended.|r")
        -- keep the calendar fresh while this is open (at most once a minute)
        if available and time() - (Cal.scanned or 0) > 60 then Cal:Request() end

        local up = {}
        local now = time()
        for _, e in ipairs(Cal:Upcoming()) do
            local logged = Cal:IsLogged(e)
            local started = e.t <= now
            up[#up + 1] = {
                text = string.format("|cffffd100%s|r  %s   |cff888888%s%s|r",
                    date("%a %b %d %I:%M %p", e.t), e.title,
                    e.by and ("by " .. BW:Short(e.by)) or "",
                    started and "  (started)" or ""),
                buttons = officer and { {
                    label = logged and "Logged" or "Log event",
                    onClick = function()
                        if not logged then Cal:LogNow(e) end
                    end,
                } } or nil,
                onClick = function() Cal:OpenBlizzardCalendar() end,
                tooltip = function(tt)
                    tt:AddLine(e.title)
                    tt:AddLine(date("%A %B %d, %I:%M %p", e.t), 0.7, 0.7, 0.7)
                    if officer then
                        tt:AddLine(logged and "Already logged" or "Log event: records your party or raid as attendance", 0.5, 0.8, 1, true)
                    end
                    tt:AddLine("Click to open the calendar and sign up", 0.5, 0.8, 1)
                end,
            }
        end
        if #up == 0 then
            up[1] = { text = available and "|cff888888No upcoming guild events on the calendar.|r"
                or "|cff888888The guild calendar isn't available to addons here.|r" }
        end
        self.upList:SetData(up)

        -- logged
        local data = {}
        for _, e in ipairs(Pr:SortedEvents()) do
            local names = {}
            for n in pairs(e.attendees) do names[#names + 1] = n end
            table.sort(names)
            data[#data + 1] = {
                text = string.format("|cffffd100%s|r   %s   |cff888888%d attended  -  logged by %s|r",
                    date("%a %b %d", e.t), e.name, #names, BW:Short(e.editor or "?")),
                buttons = officer and { { label = "Delete", onClick = function() Pr:DeleteEvent(e.id) end } } or nil,
                tooltip = function(tt)
                    tt:AddLine(e.name)
                    tt:AddLine(date("%A %B %d, %I:%M %p", e.t), 0.7, 0.7, 0.7)
                    for _, n in ipairs(names) do tt:AddLine(BW:ColorName(n), 1, 1, 1) end
                end,
            }
        end
        if #data == 0 then data[1] = { text = "|cff888888No events logged yet.|r" } end
        self.list:SetData(data)
    end
end

BW:Listen("NOTES_CHANGED", function() BW:Debounce("uirefresh", 0.2, function() BW.UI:Refresh() end) end)

-- Promotions (Members) is a view on the Officers tab; members see their own
-- checklist in the My Rank window (Roster tab, next to the search box).
UI.lib.BuildMembersView = BuildMembersView
UI.lib.BuildEventsView = BuildEventsView

local myRank
function UI:OpenMyRank()
    if not myRank then
        local f = CreateFrame("Frame", "BorderWatchMyRankFrame", UIParent, "BackdropTemplate")
        BW.Theme:Panel(f, 0.97, true)
        f:SetSize(760, 450)
        f:SetPoint("CENTER", 0, 40)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:Hide()
        tinsert(UISpecialFrames, "BorderWatchMyRankFrame")
        UI:Scaled(f)
        local title = Label(f, "My Rank", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -14)
        local close = BW.Theme:Button(f, "Close", 70, 22)
        close:SetPoint("TOPRIGHT", -12, -10)
        close:SetScript("OnClick", function() f:Hide() end)
        local v = CreateFrame("Frame", nil, f)
        v:SetPoint("TOPLEFT", 14, -42)
        v:SetPoint("BOTTOMRIGHT", -14, 14)
        BuildMembersView(v, v)
        f.view = v
        f:SetScript("OnShow", function() v:Refresh() end)
        BW:Listen("PROMOS_CHANGED", function() if f:IsShown() then v:Refresh() end end)
        myRank = f
    end
    myRank:Show()
    myRank.view:Refresh()
end

---------------------------------------------------------------------------
-- Home: Overview (MOTD, guild info, online roster, upcoming events) and
-- Guild Rules / Ranks Info / Events Info pages (officers can edit)
---------------------------------------------------------------------------
-- A boxed, scrollable block of text.
local function TextBox(parent, font)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    BW.Theme:Panel(box, 0.35)
    local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    BW.Theme:AutoHideScrollBar(sf)
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -28, 8)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(1, 1)
    sf:SetScrollChild(child)
    local fs = child:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetPoint("TOPLEFT")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    sf:SetScript("OnSizeChanged", function(_, w)
        child:SetWidth(w)
        fs:SetWidth(w)
    end)
    function box:SetText(text)
        fs:SetText(text)
        child:SetHeight(math.max(1, (fs:GetStringHeight() or 14) + 4))
    end
    box.scroll, box.fs = sf, fs
    return box
end

-- Scrollable formatted text (headings, colours) using WoW's SimpleHTML.
-- opts.bare: no panel behind it (for use inside another panel);
-- opts.font: body text font (default GameFontHighlight);
-- opts.escape: show "|" typed by players as "|" (not as a colour code).
local function HtmlBox(parent, opts)
    opts = opts or {}
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    if not opts.bare then BW.Theme:Panel(box, 0.35) end
    local inset = opts.bare and 0 or 10
    local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    BW.Theme:AutoHideScrollBar(sf)
    sf:SetPoint("TOPLEFT", inset, -inset)
    sf:SetPoint("BOTTOMRIGHT", -(inset + 18), inset)
    local function Prep(text)
        text = text or ""
        if opts.escape then text = text:gsub("|", "||") end
        return text
    end
    local ok, html = pcall(CreateFrame, "SimpleHTML", nil, sf)
    if not ok or not html or not html.SetFontObject then
        -- no SimpleHTML: plain text with colours
        local plain = TextBox(parent, opts.font or "GameFontHighlight")
        function plain:SetDoc(text) self:SetText(BW.Docs.ToPlain(Prep(text))) end
        box:Hide()
        return plain
    end
    html:SetSize(600, 10)
    html:SetFontObject("p", opts.font and _G[opts.font] or GameFontHighlight)
    html:SetFontObject("h1", GameFontNormalHuge or GameFontNormalLarge)
    html:SetFontObject("h2", GameFontNormalLarge)
    html:SetFontObject("h3", GameFontNormal)
    html:SetSpacing("p", 2)
    html:SetSpacing("h1", 6)
    html:SetSpacing("h2", 4)
    sf:SetScrollChild(html)
    local current = ""
    local function Render()
        html:SetText(BW.Docs.ToHTML(current))
        local h = html.GetContentHeight and html:GetContentHeight()
        html:SetHeight(math.max(10, (h and h > 0) and (h + 10) or 2000))
    end
    sf:SetScript("OnSizeChanged", function(_, w)
        html:SetWidth(math.max(50, w or 600))
        Render() -- re-wrap at the new width
    end)
    function box:SetDoc(text)
        current = Prep(text)
        sf:SetVerticalScroll(0)
        Render()
    end
    box.scroll, box.html = sf, html
    return box
end

-- Formatting buttons that put tags into an edit box (Home pages, events).
-- getEditBox() returns the box to type into. Returns the bar (24 high).
local FORMAT_TOOLS = {
    { "H1", "# ", "" }, { "H2", "## ", "" }, { "Gold", "[b]", "[/b]" }, { "Grey", "[i]", "[/i]" },
    { "Red", "[color=red]", "[/color]" }, { "Green", "[color=green]", "[/color]" },
    { "Blue", "[color=cyan]", "[/color]" }, { "Center", "[center]", "[/center]" }, { "Bullet", "- ", "" },
}
local function FormatBar(parent, getEditBox, buttonWidth)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(24)
    local w = buttonWidth or 52
    local x = 0
    bar.buttons = {}
    for _, t in ipairs(FORMAT_TOOLS) do
        local b = BW.Theme:Button(bar, t[1], w, 20)
        b:SetPoint("LEFT", x, 0)
        x = x + w + 4
        b:SetScript("OnClick", function()
            local eb = getEditBox()
            if not eb then return end
            eb:SetFocus()
            eb:Insert(t[2] .. t[3])
            -- put the cursor between the tags
            if t[3] ~= "" and eb.GetCursorPosition then
                eb:SetCursorPosition(eb:GetCursorPosition() - #t[3])
            end
        end)
        bar.buttons[#bar.buttons + 1] = b
    end
    local help = Label(bar, "?", "GameFontNormal")
    help:SetPoint("LEFT", x + 4, 0)
    bar.width = x + 20
    local helpHit = CreateFrame("Frame", nil, bar)
    helpHit:SetPoint("TOPLEFT", help, "TOPLEFT", -4, 4)
    helpHit:SetPoint("BOTTOMRIGHT", help, "BOTTOMRIGHT", 4, -4)
    helpHit:EnableMouse(true)
    helpHit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Formatting")
        for _, l in ipairs({
            "# Heading     ## Subheading     ### Small heading",
            "[b]gold text[/b]     [i]grey text[/i]",
            "[color=red]text[/color]  (red, green, blue, cyan, gold, orange,",
            "   purple, grey, class names, or #rrggbb)",
            "[center]a centred line[/center]",
            "- bullet point", }) do
            GameTooltip:AddLine(l, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    helpHit:SetScript("OnLeave", GameTooltip_Hide)
    bar.help = helpHit
    return bar
end

-- A multi-line edit box that scrolls (with a scroll bar only when needed).
local function ScrollEdit(parent, maxLetters)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    BW.Theme:Panel(box, 0.6)
    local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    BW.Theme:AutoHideScrollBar(sf)
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -26, 6)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject(ChatFontNormal)
    eb:SetMaxLetters(maxLetters or 1000)
    eb:SetWidth(400)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    -- keep the cursor in view while typing
    eb:SetScript("OnCursorChanged", function(self, _, y, _, h)
        local top, height = sf:GetVerticalScroll(), sf:GetHeight()
        y = -(y or 0)
        if y < top then sf:SetVerticalScroll(y)
        elseif y + (h or 14) > top + height then sf:SetVerticalScroll(y + (h or 14) - height) end
    end)
    sf:SetScrollChild(eb)
    sf:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(math.max(50, w or 400)) end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() eb:SetFocus() end)
    box.eb, box.scroll = eb, sf
    return box
end
UI.lib.HtmlBox, UI.lib.FormatBar, UI.lib.ScrollEdit = HtmlBox, FormatBar, ScrollEdit

local function SectionTitle(parent, text)
    return Label(parent, text, "GameFontNormal")
end

local function BuildOverview(page, view)
    local D, Cal = BW.Docs, BW.Calendar
    -- left column
    local left = CreateFrame("Frame", nil, view)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -300, 0)

    local motdTitle = SectionTitle(left, "Message of the Day")
    motdTitle:SetPoint("TOPLEFT", 2, -2)
    view.motd = TextBox(left, "GameFontHighlight")
    view.motd:SetPoint("TOPLEFT", 0, -20)
    view.motd:SetPoint("RIGHT")
    view.motd:SetHeight(96)
    -- officers: edit these in Blizzard's guild window
    view.editMotd = BW.Theme:Button(left, "Edit MotD", 90, 18)
    view.editMotd:SetPoint("TOPRIGHT", 0, 0)
    view.editMotd:SetScript("OnClick", function()
        BW.Docs.OpenGuildWindow("motd")
    end)
    view.editMotd:HookScript("OnEnter", function(self) BW.Docs.AttachEdit(self, "motd") end)

    local infoTitle = SectionTitle(left, "Guild Information")
    infoTitle:SetPoint("TOPLEFT", view.motd, "BOTTOMLEFT", 2, -8)
    view.info = TextBox(left, "GameFontHighlightSmall")
    view.info:SetPoint("TOPLEFT", view.motd, "BOTTOMLEFT", 0, -26)
    view.info:SetPoint("RIGHT")
    view.info:SetHeight(140)
    view.editInfo = BW.Theme:Button(left, "Edit Information", 120, 18)
    view.editInfo:SetPoint("BOTTOMRIGHT", view.info, "TOPRIGHT", 0, 4)
    view.editInfo:SetScript("OnClick", function()
        BW.Docs.OpenGuildWindow("info")
    end)
    view.editInfo:HookScript("OnEnter", function(self) BW.Docs.AttachEdit(self, "info") end)

    local evTitle = SectionTitle(left, "Upcoming events")
    evTitle:SetPoint("TOPLEFT", view.info, "BOTTOMLEFT", 2, -8)
    local ev = CreateFrame("Frame", nil, left)
    ev:SetPoint("TOPLEFT", view.info, "BOTTOMLEFT", 0, -26)
    ev:SetPoint("BOTTOMRIGHT")
    view.events = MakeList(ev, 20)
    view.events.scroll:SetPoint("TOPLEFT")
    view.events.scroll:SetPoint("BOTTOMRIGHT", -26, 0)

    -- right column: who's online (like the guild window's roster)
    local right = CreateFrame("Frame", nil, view, "BackdropTemplate")
    BW.Theme:Panel(right, 0.35)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0)
    right:SetPoint("BOTTOMRIGHT")
    view.onlineTitle = SectionTitle(right, "")
    view.onlineTitle:SetPoint("TOPLEFT", 8, -8)
    local rl = CreateFrame("Frame", nil, right)
    rl:SetPoint("TOPLEFT", 4, -26)
    rl:SetPoint("BOTTOMRIGHT", -4, 4)
    view.roster = MakeList(rl, 18)
    view.roster.scroll:SetPoint("TOPLEFT")
    view.roster.scroll:SetPoint("BOTTOMRIGHT", -24, 0)

    function view:Refresh()
        local officer = BW:IsOfficer()
        self.editMotd:SetShown(officer)
        self.editInfo:SetShown(officer)
        local motd = D.MOTD()
        self.motd:SetText(motd ~= "" and motd or "|cff888888No message of the day.|r")
        local info = D.GuildInfoText()
        self.info:SetText(info ~= "" and info or "|cff888888No guild information set.|r")

        -- upcoming events: Border Watch's schedule first, then the guild calendar
        local rows = {}
        for _, e in ipairs(BW.Events:Upcoming()) do
            if #rows >= 8 then break end
            if not e.cancelled then
                local mine = BW.Events:MyStatus(e.id)
                rows[#rows + 1] = {
                    text = string.format("|cffffd100%s|r  %s%s", date("%a %b %d  %I:%M %p", e.t), e.title:gsub("|", "||"),
                        mine and ("  |cff888888(" .. BW.Events.STATUS[mine] .. ")|r") or ""),
                    onClick = function() BW.EventsUI:Show(e.id) end,
                    tooltip = function(tt)
                        tt:AddLine(e.title)
                        tt:AddLine(date("%A %B %d, %I:%M %p", e.t), 0.7, 0.7, 0.7)
                        if e.location ~= "" then tt:AddLine(e.location, 0.7, 0.7, 0.7) end
                        tt:AddLine("Click for details and to sign up", 0.5, 0.8, 1)
                    end,
                }
            end
        end
        if Cal:Available() then
            if time() - (Cal.scanned or 0) > 60 then Cal:Request() end
            for _, e in ipairs(Cal:Upcoming()) do
                if #rows >= 8 then break end
                rows[#rows + 1] = {
                    text = string.format("|cffffd100%s|r  %s", date("%a %b %d  %I:%M %p", e.t), e.title),
                    onClick = function() Cal:OpenBlizzardCalendar() end,
                    tooltip = function(tt)
                        tt:AddLine(e.title)
                        tt:AddLine(date("%A %B %d, %I:%M %p", e.t), 0.7, 0.7, 0.7)
                        tt:AddLine("Click to open the calendar", 0.5, 0.8, 1)
                    end,
                }
            end
        end
        if #rows == 0 then rows[1] = { text = "|cff888888No upcoming guild events.|r" } end
        self.events:SetData(rows)

        -- online roster
        local online, total = {}, 0
        for name, r in pairs(BW.roster) do
            total = total + 1
            if r.online then online[#online + 1] = { name = name, r = r } end
        end
        table.sort(online, function(a, b)
            if a.r.rankIndex ~= b.r.rankIndex then return (a.r.rankIndex or 99) < (b.r.rankIndex or 99) end
            return a.name < b.name
        end)
        self.onlineTitle:SetText("Online  |cff888888" .. #online .. " / " .. total .. "|r")
        local list = {}
        for _, o in ipairs(online) do
            list[#list + 1] = {
                text = BW:ColorName(o.name):gsub("|T.-|t", "") .. "  |cff888888" .. tostring(o.r.rankName or "") .. "|r",
                onClick = function() BW.Roster:OpenMember(o.name) end,
                onRightClick = function() Whisper(o.name) end,
                tooltip = function(tt)
                    tt:AddLine(BW:ColorName(o.name))
                    tt:AddLine(string.format("%s  -  level %s", tostring(o.r.rankName or "?"), tostring(o.r.level or "?")), 1, 1, 1)
                    if o.r.zone then tt:AddLine(o.r.zone, 0.7, 0.7, 0.7) end
                    tt:AddLine("Click for details, right-click to whisper", 0.5, 0.8, 1)
                end,
            }
        end
        if #list == 0 then list[1] = { text = "|cff888888Nobody online.|r" } end
        self.roster:SetData(list)
    end
end

-- One editable info page (Guild Rules, Ranks Info, Events Info).
local function BuildDocView(key, title)
    return function(page, view)
        local D = BW.Docs
        local head = Label(view, title, "GameFontNormalLarge")
        head:SetPoint("TOPLEFT", 4, -2)
        view.meta = Label(view, "", "GameFontDisableSmall")
        view.meta:SetPoint("LEFT", head, "RIGHT", 12, -1)
        view.edit = BW.Theme:Button(view, "Edit", 80, 22)
        view.edit:SetPoint("TOPRIGHT", -4, -2)
        view.save = BW.Theme:Button(view, "Save", 80, 22)
        view.save:SetPoint("TOPRIGHT", -4, -2)
        view.cancel = BW.Theme:Button(view, "Cancel", 80, 22)
        view.cancel:SetPoint("RIGHT", view.save, "LEFT", -6, 0)
        view.count = Label(view, "", "GameFontDisableSmall")
        view.count:SetPoint("RIGHT", view.cancel, "LEFT", -10, 0)

        -- reading
        view.text = HtmlBox(view)
        view.text:SetPoint("TOPLEFT", 0, -30)
        view.text:SetPoint("BOTTOMRIGHT")

        -- editing (officers)
        -- formatting toolbar (while editing)
        local bar = CreateFrame("Frame", nil, view)
        bar:SetPoint("TOPLEFT", 0, -30)
        bar:SetPoint("RIGHT")
        bar:SetHeight(24)
        bar:Hide()
        local editBox -- set below
        local fbar = FormatBar(bar, function() return editBox end)
        fbar:SetPoint("TOPLEFT")
        fbar:SetPoint("RIGHT")

        local box = CreateFrame("Frame", nil, view, "BackdropTemplate")
        BW.Theme:Panel(box, 0.6)
        box:SetPoint("TOPLEFT", 0, -58)
        box:SetPoint("BOTTOMRIGHT")
        local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
        BW.Theme:AutoHideScrollBar(sf)
        sf:SetPoint("TOPLEFT", 8, -8)
        sf:SetPoint("BOTTOMRIGHT", -28, 8)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetMaxLetters(D.MAX_LEN)
        eb:SetWidth(600)
        eb:SetScript("OnEscapePressed", eb.ClearFocus)
        eb:SetScript("OnTextChanged", function(self) view.count:SetText(#self:GetText() .. " / " .. D.MAX_LEN) end)
        editBox = eb
        sf:SetScrollChild(eb)
        sf:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(w) end)
        box:EnableMouse(true)
        box:SetScript("OnMouseDown", function() eb:SetFocus() end)
        box:Hide()

        local editing = false
        local function SetEditing(on)
            editing = on
            box:SetShown(on)
            bar:SetShown(on)
            view.text:SetShown(not on)
            view.edit:SetShown(not on and BW:IsOfficer())
            view.save:SetShown(on)
            view.cancel:SetShown(on)
            view.count:SetShown(on)
            if on then
                eb:SetText((D:Get(key)))
                eb:SetFocus()
            end
        end
        view.edit:SetScript("OnClick", function() SetEditing(true) end)
        view.cancel:SetScript("OnClick", function() SetEditing(false); view:Refresh() end)
        view.save:SetScript("OnClick", function()
            D:Save(key, eb:GetText())
            SetEditing(false)
            view:Refresh()
        end)
        view.save:Hide()
        view.cancel:Hide()
        view.count:Hide()

        function view:Refresh()
            if editing and not BW:IsOfficer() then SetEditing(false) end
            if editing then return end -- don't overwrite what's being typed
            local text, by, u = D:Get(key)
            self.text:SetDoc(text)
            self.meta:SetText((u and u > 0 and by) and ("Last edited by " .. BW:Short(by) .. " on " .. date("%m/%d/%Y", u)) or "")
            self.edit:SetShown(BW:IsOfficer())
        end
    end
end

local function BuildHome(page)
    local views, tabs, current = {}, {}, "overview"
    local defs = {
        { key = "overview", label = "Overview", build = BuildOverview },
        { key = "rules", label = "Guild Rules", build = BuildDocView("rules", "Guild Rules") },
        { key = "ranks", label = "Ranks Info", build = BuildDocView("ranks", "Ranks Info") },
    }
    for i, def in ipairs(defs) do
        local b = BW.Theme:Button(page, def.label, 120, 20)
        b:SetPoint("TOPLEFT", (i - 1) * 124, 0)
        b:SetScript("OnClick", function() current = def.key; page:Refresh() end)
        tabs[def.key] = b
        local v = CreateFrame("Frame", nil, page)
        v:SetPoint("TOPLEFT", 0, -28)
        v:SetPoint("BOTTOMRIGHT")
        v:Hide()
        def.build(page, v)
        views[def.key] = v
    end
    page.views = views -- (used by the test suite)
    page.tabs = tabs
    function page:ShowView(key) -- (used by the welcome tour)
        if views[key] then current = key; page:Refresh() end
    end

    function page:Refresh()
        for _, def in ipairs(defs) do
            BW.Theme:SetSelected(tabs[def.key], def.key == current)
            views[def.key]:SetShown(def.key == current)
        end
        views[current]:Refresh()
    end
end

---------------------------------------------------------------------------
-- Settings page (opened with the gear icon in the title bar)
---------------------------------------------------------------------------
StaticPopupDialogs["BORDERWATCH_RESETPROFS"] = {
    text = "Wipe the saved profession data and re-sync it from the guild?",
    button1 = "Reset",
    button2 = "Cancel",
    OnAccept = function() BW:ResetProfessions() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function Section(parent, text, x, y)
    local l = Label(parent, text, "GameFontNormal")
    l:SetPoint("TOPLEFT", x, y)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.12)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
    line:SetWidth(350)
    l.line = line
    return l
end

local function Tick(parent, text, x, y, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x - 4, y)
    cb.label = Label(parent, text, "GameFontHighlightSmall")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); BW:Fire("SETTINGS_CHANGED") end)
    cb.get = get
    return cb
end

-- "-  100%  +" like the notification size control
local function Stepper(parent, label, x, y, onStep)
    local l = Label(parent, label, "GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", x, y)
    local minus = BW.Theme:Button(parent, "-", 24, 20)
    minus:SetPoint("LEFT", l, "RIGHT", 10, 0)
    local value = Label(parent, "", "GameFontHighlight")
    value:SetPoint("LEFT", minus, "RIGHT", 8, 0)
    value:SetWidth(44)
    value:SetJustifyH("CENTER")
    local plus = BW.Theme:Button(parent, "+", 24, 20)
    plus:SetPoint("LEFT", value, "RIGHT", 8, 0)
    minus:SetScript("OnClick", function() onStep(-0.1) end)
    plus:SetScript("OnClick", function() onStep(0.1) end)
    return value
end

function UI.GuildWindowMinimized()
    local v = GetCVar and GetCVar("miniCommunitiesFrame")
    return v == "1"
end

local function BuildSettings(page)
    local T = BW.Theme
    local L, R2 = 4, 392 -- column x positions
    local ticks = {}

    ---------------- left column
    Section(page, "Appearance", L, -4)
    local themeLabel = Label(page, "Theme:", "GameFontHighlightSmall")
    themeLabel:SetPoint("TOPLEFT", L, -32)
    page.theme = Dropdown(page, 170, function() return T:Name() end, function(name)
        if name ~= T:Name() then T:Set(name) end
    end, function() return T.list end, function(name) return T.labels[name] or name end)
    page.theme:SetPoint("LEFT", themeLabel, "RIGHT", 10, 0)
    page.scaleValue = Stepper(page, "Window scale:", L, -64, function(d) UI:SetScale(UI:Scale() + d) end)
    ticks[#ticks + 1] = Tick(page, "Open beside the guild window (J) and close with it", L, -90,
        function() return BW.db.dock end, function(v) UI:SetDock(v) end)
    -- Blizzard's guild window remembers minimized / maximized in a setting
    -- (miniCommunitiesFrame) and applies it whenever it opens. Changing the
    -- setting is all this does, so it can't upset the guild window itself.
    local gwLabel = Label(page, "Guild window size:", "GameFontHighlightSmall")
    gwLabel:SetPoint("TOPLEFT", L, -122)
    page.gwSize = T:Button(page, "", 100, 22)
    page.gwSize:SetPoint("LEFT", gwLabel, "RIGHT", 10, 0)
    page.gwSize:SetScript("OnClick", function()
        SetCVar("miniCommunitiesFrame", UI.GuildWindowMinimized() and "0" or "1")
        page:Refresh()
    end)
    page.gwHint = Label(page, "", "GameFontDisableSmall")
    page.gwHint:SetPoint("LEFT", page.gwSize, "RIGHT", 8, 0)

    Section(page, "Sync", L, -156)
    page.syncBtn = T:Button(page, "Sync now", 130, 22)
    page.syncBtn:SetPoint("TOPLEFT", L, -178)
    page.syncBtn:SetScript("OnClick", function() BW:ManualSync(); page:Refresh() end)
    local ping = T:Button(page, "Ping guild", 100, 22)
    ping:SetPoint("LEFT", page.syncBtn, "RIGHT", 6, 0)
    ping:SetScript("OnClick", function()
        BW.Comm:Ping()
    end)
    page.syncInfo = Label(page, "", "GameFontDisableSmall")
    page.syncInfo:SetPoint("TOPLEFT", page.syncBtn, "BOTTOMLEFT", 2, -6)
    page.syncInfo:SetWidth(350)

    Section(page, "Notifications", L, -240)
    page.sizeValue = Stepper(page, "Size:", L, -268, function(d)
        BW.Notify:SetScale(BW.Notify:Settings().scale + d)
        page:Refresh()
    end)
    -- Unlock shows the anchor so you can drag notifications into place
    page.unlock = T:Button(page, "Unlock position", 116, 22)
    page.unlock:SetPoint("TOPLEFT", L, -296)
    page.unlock:SetScript("OnClick", function()
        BW.Notify:SetUnlocked(not BW.Notify:Settings().unlocked)
        page:Refresh()
    end)
    local test = T:Button(page, "Test", 70, 22)
    test:SetPoint("LEFT", page.unlock, "RIGHT", 6, 0)
    test:SetScript("OnClick", function() BW.Notify:Test() end)
    local reset = T:Button(page, "Reset position", 116, 22)
    reset:SetPoint("LEFT", test, "RIGHT", 6, 0)
    reset:SetScript("OnClick", function() BW.Notify:ResetPosition() end)
    ticks[#ticks + 1] = Tick(page, "Tell me in chat when a newer version is out", L, -326,
        function() return BW:UpdateNoticeOn() end, function(v)
            BW.db.updateNotice = v
            if v then BW:AnnounceUpdate(true) end
        end)

    ---------------- right column
    page.officerHead = Section(page, "Officers", R2, -4)
    page.officerTicks = {}
    page.officerTicks[1] = Tick(page, "Open bank requests automatically at the bank", R2, -26,
        function() return BW.db.autoRequests ~= false end, function(v) BW.db.autoRequests = v end)
    local rs = BW.db.recruit
    page.officerTicks[2] = Tick(page, "Recruitment reminders every", R2, -52,
        function() return rs.remind end, function(v) rs.remind = v end)
    page.interval = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    page.interval:SetSize(34, 18)
    page.interval:SetAutoFocus(false)
    page.interval:SetNumeric(true)
    page.interval:SetPoint("LEFT", page.officerTicks[2].label, "RIGHT", 10, 0)
    page.interval:SetScript("OnTextChanged", function(self, userInput)
        if userInput then rs.interval = math.max(5, tonumber(self:GetText()) or 20) end
    end)
    page.interval:SetScript("OnEnterPressed", page.interval.ClearFocus)
    page.interval:SetScript("OnEscapePressed", page.interval.ClearFocus)
    page.intervalMin = Label(page, "min", "GameFontHighlightSmall")
    page.intervalMin:SetPoint("LEFT", page.interval, "RIGHT", 6, 0)
    -- backup for guilds whose rank names don't match Ranks.lua
    page.rankLabel = Label(page, "Also count ranks 0 to", "GameFontHighlightSmall")
    page.rankLabel:SetPoint("TOPLEFT", R2 + 2, -84)
    page.rankBox = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    page.rankBox:SetSize(26, 18)
    page.rankBox:SetAutoFocus(false)
    page.rankBox:SetNumeric(true)
    page.rankBox:SetMaxLetters(2)
    page.rankBox:SetPoint("LEFT", page.rankLabel, "RIGHT", 10, 0)
    page.rankBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self:GetText() ~= "" then BW.db.officerRank = math.min(9, tonumber(self:GetText()) or 2) end
    end)
    page.rankBox:SetScript("OnEnterPressed", page.rankBox.ClearFocus)
    page.rankBox:SetScript("OnEscapePressed", page.rankBox.ClearFocus)
    page.rankTail = Label(page, "as officers (0 = Guild Master)", "GameFontHighlightSmall")
    page.rankTail:SetPoint("LEFT", page.rankBox, "RIGHT", 6, 0)
    for _, cb in ipairs(page.officerTicks) do ticks[#ticks + 1] = cb end
    page.officerParts = { page.officerHead, page.officerHead.line, page.interval, page.intervalMin,
        page.rankLabel, page.rankBox, page.rankTail }

    -- Help and Troubleshooting move up when the Officers section is hidden
    page.helpHead = Section(page, "Help", R2, -116)
    local tour = T:Button(page, "Take the tour", 130, 22)
    tour:SetPoint("TOPLEFT", R2, -138)
    page.tour = tour
    tour:SetScript("OnClick", function() BW.Onboarding:Start() end)
    local cmds = Label(page, "|cffffd100/bbw|r  open or close Border Watch\n|cffffd100/bbw options|r  open this page\n|cffffd100/bbw help|r  list all commands", "GameFontHighlightSmall")
    cmds:SetPoint("TOPLEFT", tour, "BOTTOMLEFT", 2, -6)
    cmds:SetJustifyH("LEFT")
    cmds:SetSpacing(2)

    page.troubleHead = Section(page, "Troubleshooting", R2, -220)
    local function Small(text, w, onClick, anchor, dx, y)
        local b = T:Button(page, text, w, 22)
        if anchor then b:SetPoint("LEFT", anchor, "RIGHT", dx or 6, 0) else b:SetPoint("TOPLEFT", R2, y) end
        b:SetScript("OnClick", onClick)
        return b
    end
    local status = Small("Sync status", 110, function() BW:PrintStatus() end, nil, nil, -244)
    local cal = Small("Check calendar", 116, function() BW.Calendar:PrintStatus() end, status)
    Small("Last bank scan", 110, function() BW.Bank:PrintVaultLog() end, cal)
    local resetProfs = Small("Reset profession data", 170, function() StaticPopup_Show("BORDERWATCH_RESETPROFS") end, nil, nil, -274)
    -- Guild map: share your position / show guildmates (Map.lua)
    page.mapHead = Section(page, "Guild map", R2, -310)
    page.mapShare = Tick(page, "Share my position with the guild", R2, -332,
        function() return BW.Map:ShareOn() end, function(v) BW.db.mapShare = v end)
    page.mapShow = Tick(page, "Show guildmates on the world map", R2, -356,
        function() return BW.Map:ShowOn() end, function(v) BW.db.mapShow = v end)
    ticks[#ticks + 1] = page.mapShare
    ticks[#ticks + 1] = page.mapShow
    page.mapInfo = Label(page, "", "GameFontDisableSmall")
    page.mapInfo:SetPoint("TOPLEFT", R2 + 2, -384)
    page.mapInfo:SetWidth(350)
    page.mapInfo:SetJustifyH("LEFT")

    function page:PlaceLower(up)
        local function At(w, y, dx) w:ClearAllPoints(); w:SetPoint("TOPLEFT", R2 + (dx or 0), y + up) end
        At(self.helpHead, -116); At(self.tour, -138)
        At(self.troubleHead, -220); At(status, -244); At(resetProfs, -274)
        At(self.mapHead, -310); At(self.mapShare, -332, -4); At(self.mapShow, -356, -4); At(self.mapInfo, -384, 2)
    end

    function page:Refresh()
        for _, cb in ipairs(ticks) do cb:SetChecked(cb.get() and true or false) end
        if self.theme.Refresh then self.theme:Refresh() end
        self.scaleValue:SetText(math.floor(UI:Scale() * 100 + 0.5) .. "%")
        self.sizeValue:SetText(math.floor(BW.Notify:Settings().scale * 100 + 0.5) .. "%")

        local officer = BW:IsOfficer()
        for _, cb in ipairs(self.officerTicks) do cb:SetShown(officer); cb.label:SetShown(officer) end
        for _, w in ipairs(self.officerParts) do w:SetShown(officer) end
        self:PlaceLower(officer and 0 or 112)
        local openMap = BW.Map.OpenMapLoaded()
        self.mapShare:SetEnabled(not openMap)
        self.mapShow:SetEnabled(not openMap)
        self.mapInfo:SetText(BW.Map:StatusText())
        self.unlock:SetText(BW.Notify:Settings().unlocked and "Lock position" or "Unlock position")
        local known = GetCVar and GetCVar("miniCommunitiesFrame") ~= nil
        self.gwSize:SetEnabled(known)
        self.gwSize:SetText(UI.GuildWindowMinimized() and "Minimized" or "Maximized")
        local gw = _G.CommunitiesFrame
        self.gwHint:SetText(not known and "not available in this client"
            or (gw and gw:IsShown() and "applies next time it opens") or "")
        if not self.interval:HasFocus() then self.interval:SetText(tostring(rs.interval or 20)) end
        if not self.rankBox:HasFocus() then self.rankBox:SetText(tostring(BW.db.officerRank or 2)) end

        local st = BW.Comm.stats
        local ok, why = BW.Comm.CanSend()
        self.syncInfo:SetText(string.format("Sent %d, received %d. %s", st.sent, st.received,
            ok and "Sync is working." or ("Sync paused: " .. tostring(why))))
        self:UpdateSyncButton()
    end

    -- Sync now can be used every 2 minutes; the countdown shows on the button.
    function page:UpdateSyncButton()
        local left = BW:SyncCooldownLeft()
        if left > 0 then
            self.syncBtn:SetText(string.format("Sync in %d:%02d", left / 60, left % 60))
            self.syncBtn:SetEnabled(false)
        else
            self.syncBtn:SetText("Sync now")
            self.syncBtn:SetEnabled(true)
        end
    end
    local tick = 0
    page:SetScript("OnUpdate", function(self, dt)
        tick = tick + dt
        if tick >= 1 then tick = 0; if self:IsVisible() then self:UpdateSyncButton() end end
    end)
end

---------------------------------------------------------------------------
-- Main frame
---------------------------------------------------------------------------
local TABS = {
    { key = "home",     label = "Home",        build = BuildHome },
    { key = "roster",   label = "Roster",      build = function(page) BW.Roster:BuildPage(page) end },
    { key = "events",   label = "Events",      build = function(page) BW.EventsUI:BuildPage(page) end },
    { key = "raiding",  label = "Raiding",     build = function(page) BW.ReservesUI:BuildPage(page) end },
    { key = "prof",     label = "Crafting",    build = BuildProfessions },
    { key = "bank",     label = "Bank",        build = BuildBank },
    { key = "officers", label = "Officers",    build = function(page) BW.OfficerUI:BuildPage(page) end, officer = true },
}

-- Window scale: 70% to 150% in steps of 10%. Pop-out windows follow it.
UI.MIN_SCALE, UI.MAX_SCALE = 0.7, 1.5
function UI.ClampScale(v)
    v = tonumber(v) or 1
    return math.max(UI.MIN_SCALE, math.min(UI.MAX_SCALE, math.floor(v * 10 + 0.5) / 10))
end

local scaled = {}
function UI:Scale()
    return UI.ClampScale(BW.db and BW.db.ui and BW.db.ui.scale)
end

-- Register a pop-out so it follows the window scale.
function UI:Scaled(frame)
    scaled[#scaled + 1] = frame
    frame:SetScale(self:Scale())
    return frame
end

function UI:SetScale(v)
    BW.db.ui = BW.db.ui or {}
    v = UI.ClampScale(v)
    BW.db.ui.scale = v
    if self.frame then self.frame:SetScale(v) end
    for _, f in ipairs(scaled) do f:SetScale(v) end
    if self.docked and self.frame and self.frame:IsShown() then self:Dock() end
    BW:Fire("SETTINGS_CHANGED")
end

function UI:Build()
    if self.frame then return end
    local T = BW.Theme
    BW.db.ui = BW.db.ui or {}
    local saved = BW.db.ui
    -- Fixed size; the Options page has Window scale - / + buttons to make it bigger or smaller.
    local f = T:Window("BorderWatchFrame", 780, 560, "Border Watch  |cff888888v" .. BW.version .. "|r")
    saved.w, saved.h = nil, nil -- sizes saved by older versions (drag-resize is gone)
    f:SetScale(UI.ClampScale(saved.scale))
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "BorderWatchFrame")

    -- Options button: opens the Options page (and back again)
    local options = T:Button(f, "Options", 70, math.min(f.headerHeight or 20, 20))
    local closeBtn = rawget(f, "closeBtn")
    if type(closeBtn) == "table" then
        options:SetPoint("RIGHT", closeBtn, "LEFT", T:IsDark() and -2 or 0, 0) -- level with the close button
    else
        options:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -4)
    end
    options:SetScript("OnClick", function()
        if UI.current == "settings" then UI:ShowPage(UI.prevPage or "home") else UI:ShowPage("settings") end
    end)
    f:HookScript("OnDragStart", function() UI.docked = false end)

    options:Show()
    f.tabs = { settings = options } -- (so the Options button lights up while its page is open)
    for i, tab in ipairs(TABS) do
        local btn = T:Button(f, tab.label, 146, 24)
        btn:SetPoint("TOPLEFT", 12 + (i - 1) * 151, -32)
        btn:SetScript("OnClick", function() UI:ShowPage(tab.key) end)
        f.tabs[tab.key] = btn

        local page = CreateFrame("Frame", nil, f)
        page:SetPoint("TOPLEFT", 12, -66)
        page:SetPoint("BOTTOMRIGHT", -12, 12)
        page:Hide()
        tab.build(page)
        pages[tab.key] = page
    end

    local sp = CreateFrame("Frame", nil, f)
    sp:SetPoint("TOPLEFT", 12, -66)
    sp:SetPoint("BOTTOMRIGHT", -12, 12)
    sp:Hide()
    BuildSettings(sp)
    pages.settings = sp

    f:SetScript("OnShow", function()
        UI:Refresh()
        if UI.current == "bank" then AutoOpenRequests() end
        if BW.Onboarding then BW.Onboarding:MaybeStart() end -- first time only
    end)
    f:HookScript("OnHide", function()
        if BW.Onboarding then BW.Onboarding:Stop() end
    end)
    self.frame = f
    self:ShowPage("home")
end

-- Lay out the tab buttons, skipping officer-only tabs for non-officers.
function UI:LayoutTabs()
    local officer = BW:IsOfficer()
    local visible = {}
    for _, tab in ipairs(TABS) do
        local show = officer or not tab.officer
        self.frame.tabs[tab.key]:SetShown(show)
        if show then visible[#visible + 1] = self.frame.tabs[tab.key] end
    end
    -- stretch the visible tabs across the window
    local gap, width = 5, (self.frame:GetWidth() or 780) - 24
    local w = math.floor((width - gap * (#visible - 1)) / math.max(1, #visible))
    for i, btn in ipairs(visible) do
        btn:ClearAllPoints()
        btn:SetWidth(w)
        btn:SetPoint("TOPLEFT", 12 + (i - 1) * (w + gap), -32)
    end
end

local function CanSee(key)
    if key == "settings" then return true end
    for _, tab in ipairs(TABS) do
        if tab.key == key then return not tab.officer or BW:IsOfficer() end
    end
    return false
end

-- Old page names: Recruitment and Promotions are views on the Officers tab
-- now (members see their own checklist in the My Rank window).
local MOVED = { recruit = { "officers", "recruit" }, promos = { "officers", "promos" } }
function UI:ShowPage(key, view)
    if MOVED[key] then
        key, view = MOVED[key][1], view or MOVED[key][2]
        if not BW:IsOfficer() then
            if key == "officers" and view == "promos" then return UI:OpenMyRank() end
            key, view = "home", nil
        end
    end
    if not CanSee(key) then key = "home" end
    if key == "settings" and self.current ~= "settings" then self.prevPage = self.current end
    if key == "bank" and self.current ~= "bank" then AutoOpenRequests() end
    self.current = key
    for k, page in pairs(pages) do
        page:SetShown(k == key)
        if self.frame.tabs[k] then BW.Theme:SetSelected(self.frame.tabs[k], k == key) end
    end
    if view and pages[key] and pages[key].ShowView then pages[key]:ShowView(view) end
    self:Refresh()
end

function UI:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    self:LayoutTabs()
    if not CanSee(self.current) then return self:ShowPage("home") end
    local page = pages[self.current]
    if page and page.Refresh then page:Refresh() end
end

---------------------------------------------------------------------------
-- Profession cooldowns pop-out
---------------------------------------------------------------------------
local cdFrame
function UI:OpenCooldowns()
    local CD = BW.Cooldowns
    if not cdFrame then
        local f = CreateFrame("Frame", "BorderWatchCooldownsFrame", UIParent, "BackdropTemplate")
        BW.Theme:Panel(f, 0.97, true)
        f:SetSize(460, 420)
        f:SetPoint("CENTER", 160, 20)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        tinsert(UISpecialFrames, "BorderWatchCooldownsFrame")
        UI:Scaled(f)
        local title = Label(f, "Profession cooldowns", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -14)
        local hint = Label(f, "Each member's own client reports these. Click a name to whisper.", "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        local close = BW.Theme:Button(f, "Close", 70, 22)
        close:SetPoint("TOPRIGHT", -12, -12)
        close:SetScript("OnClick", function() f:Hide() end)
        f.list = MakeList(f, 20)
        f.list.scroll:SetPoint("TOPLEFT", 12, -56)
        f.list.scroll:SetPoint("BOTTOMRIGHT", -34, 14)
        function f:Refresh()
            if not self:IsShown() then return end
            local data = {}
            for _, grp in ipairs(CD:Board()) do
                data[#data + 1] = {
                    icon = BW.Professions.ProfIcon(grp.def.prof), indent = 2,
                    text = "|cffffd100" .. grp.def.label .. "|r  |cff888888" .. grp.def.prof .. "|r",
                }
                for _, r in ipairs(grp.rows) do
                    data[#data + 1] = {
                        indent = 24,
                        text = string.format("%s   %s", BW:ColorName(r.who),
                            r.isReady and "|cff40ff40Ready|r" or ("|cffaaaaaa" .. CD.Left(r.ready) .. "|r")),
                        onClick = function() Whisper(r.who) end,
                        tooltip = function(tt)
                            tt:AddLine(BW:Short(r.who) .. ": " .. grp.def.label)
                            tt:AddLine(r.isReady and "Ready now" or ("Ready " .. date("%a %I:%M %p", r.ready)), 1, 1, 1)
                            tt:AddLine("Reported " .. BW.Ago(r.t), 0.6, 0.6, 0.6)
                        end,
                    }
                end
            end
            if #data == 0 then
                data[1] = { text = "|cff888888Nobody has a tracked cooldown yet (transmutes, Mooncloth, Salt Shaker, Snowmaster 9000).|r" }
            end
            self.list:SetData(data)
        end
        f:SetScript("OnShow", function() f:Refresh() end)
        BW:Listen("COOLDOWNS_CHANGED", function() f:Refresh() end)
        BW:Listen("ROSTER_CHANGED", function() f:Refresh() end)
        -- count down while it's open
        local elapsed = 0
        f:SetScript("OnUpdate", function(self, dt)
            elapsed = elapsed + dt
            if elapsed > 30 then elapsed = 0; self:Refresh() end
        end)
        cdFrame = f
    end
    CD:Scan()
    cdFrame:Show()
    cdFrame:Refresh()
end

function UI:OpenReserves()
    self:Build()
    if not self.frame:IsShown() then self.frame:Show() end
    self:ShowPage("raiding", "reserves")
end

function UI:OpenRequests()
    OpenRequestsWindow()
end

function UI:Toggle()
    local ok, err = pcall(self.Build, self)
    if not ok then
        BW:Print("Border Watch couldn't build its window: " .. tostring(err))
        return
    end
    self.frame:SetShown(not self.frame:IsShown())
end

---------------------------------------------------------------------------
-- Guild window integration: a Border Watch button on Blizzard's guild
-- window, and (optionally) open docked beside it whenever it opens.
---------------------------------------------------------------------------
local function GuildWindow()
    return _G.CommunitiesFrame or _G.GuildFrame
end

-- Blizzard hangs its side tabs off the right edge of the guild window, so
-- find the rightmost thing attached to it and sit beside that instead.
local function RightEdge(gw)
    local edge = gw:GetRight() or 0
    local widest = edge
    local function Walk(frame, depth)
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() and child ~= BW.UI.frame and not child.borderWatchButton then
                local r = child:GetRight()
                if r and r > widest and r < edge + 200 then widest = r end
                if depth < 2 then Walk(child, depth + 1) end
            end
        end
    end
    Walk(gw, 1)
    return edge, widest
end

-- Position beside the guild window. Our frame is anchored to UIParent at
-- the guild window's screen position, never to the guild window itself:
-- Blizzard's guild window is a protected frame, and anchoring to it made
-- our window protected too, so moving it while the guild window opened
-- (ShowUIPanel) was blocked (ADDON_ACTION_BLOCKED ClearAllPoints).
function UI:Dock(fromFollower)
    local gw = GuildWindow()
    if not gw then return end
    self:Build()
    local f = self.frame
    if f:IsProtected() and InCombatLockdown() then return end
    local _, widest = RightEdge(gw)
    local gwScale = gw:GetEffectiveScale() or 1
    local scale = f:GetEffectiveScale() or 1
    local top = gw:GetTop()
    if not (widest and top) then return end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", widest * gwScale / scale + 8, top * gwScale / scale)
    f:Show()
    self.docked = true
    if not fromFollower then self:StartFollowing() end
end

-- Follow the guild window while docked. We can't attach to it (see Dock),
-- so a small watcher checks its position and size a few times a second
-- and moves Border Watch along when it changes: dragged, resized
-- (minimise / maximise), rescaled, or shifted by Blizzard's panel layout
-- when other windows open. It only runs while docked and both are shown.
local follower
local function GuildWindowKey(gw)
    local l, t, r = gw:GetLeft(), gw:GetTop(), gw:GetRight()
    if not (l and t and r) then return nil end
    local _, widest = RightEdge(gw)
    return string.format("%.1f:%.1f:%.1f:%.1f:%.3f:%.3f", l, t, r, widest or r,
        gw:GetEffectiveScale() or 1, UI.frame and UI.frame:GetEffectiveScale() or 1)
end

function UI:StartFollowing()
    if not follower then
        follower = CreateFrame("Frame")
        local elapsed = 0
        follower:SetScript("OnUpdate", function(self, dt)
            elapsed = elapsed + dt
            if elapsed < 0.1 then return end
            elapsed = 0
            local gw = GuildWindow()
            if not (UI.docked and gw and gw:IsShown() and UI.frame and UI.frame:IsShown()) then
                self:Hide()
                return
            end
            local key = GuildWindowKey(gw)
            if key and key ~= self.key then
                self.key = key
                UI:Dock(true)
            end
        end)
    end
    follower.key = nil
    follower:Show()
end

function UI:SetDock(on)
    BW.db.dock = on or nil
    BW:Print(on and "Border Watch will open beside the guild window." or "Border Watch won't open with the guild window.")
    local gw = GuildWindow()
    if on and gw and gw:IsShown() then self:Dock() end
    self:Refresh()
end

local function HookGuildWindow(gw)
    if not gw or gw.borderWatchButton then return end
    local b = BW.Theme:Button(gw, "Border Watch", 110, 22)
    b:SetPoint("BOTTOMRIGHT", gw, "TOPRIGHT", 0, 2)
    b:SetScript("OnClick", function()
        if UI.frame and UI.frame:IsShown() then UI.frame:Hide() else UI:Dock() end
    end)
    gw.borderWatchButton = b
    -- Deferred a frame: these run inside Blizzard's secure ShowUIPanel /
    -- HideUIPanel, and the guild window has its final position only after.
    gw:HookScript("OnShow", function()
        if BW.db.dock then C_Timer.After(0, function() if gw:IsShown() then UI:Dock() end end) end
    end)
    gw:HookScript("OnHide", function()
        C_Timer.After(0, function()
            if UI.docked and UI.frame and UI.frame:IsShown() then UI.frame:Hide() end
        end)
    end)
end

BW:On("ADDON_LOADED", function(name)
    if name == "Blizzard_Communities" then HookGuildWindow(_G.CommunitiesFrame) end
    if name == "Blizzard_GuildUI" then HookGuildWindow(_G.GuildFrame) end
end)
function UI:OnLogin()
    HookGuildWindow(_G.CommunitiesFrame)
    HookGuildWindow(_G.GuildFrame)
end

local function QueueRefresh()
    BW:Debounce("uirefresh", 0.2, function() UI:Refresh() end)
end
for _, msg in ipairs({ "DOCS_CHANGED", "COOLDOWNS_CHANGED", "SCHEDULE_CHANGED", "SETTINGS_CHANGED", "PROFS_CHANGED", "BANK_CHANGED", "REQUESTS_CHANGED", "RECRUIT_CHANGED", "ROSTER_CHANGED", "PROMOS_CHANGED" }) do
    BW:Listen(msg, QueueRefresh)
end
