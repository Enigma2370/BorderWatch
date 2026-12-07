-- Border Watch: guild bank tracking (bank alts + the real guild vault, if your
-- guild has one) and item requests.
local _, BW = ...
local B = BW:NewModule("Bank")
local VAULT = "#vault"

---------------------------------------------------------------------------
-- Encoding
--   Bank snapshot:  owner~time~gold~label~id:count,id:count     (gold "-" = removed)
--   Request:        id~itemID~qty~note~by~created~status~updated~handler
---------------------------------------------------------------------------
function B.EncodeSnapshot(owner, e)
    if not e then return owner .. "~" .. BW.ToB36(time()) .. "~-~~" end
    local ids = {}
    for id in pairs(e.items) do ids[#ids + 1] = id end
    table.sort(ids)
    local out = {}
    for i, id in ipairs(ids) do out[i] = BW.ToB36(id) .. ":" .. BW.ToB36(e.items[id]) end
    return table.concat({ owner, BW.ToB36(e.t), BW.ToB36(e.gold or 0), BW.Clean(e.label, 40), table.concat(out, ",") }, "~")
end

function B.DecodeSnapshot(data)
    local f = BW.Split(data, "~")
    local owner, t = f[1], BW.FromB36(f[2])
    if not owner or owner == "" or not t then return nil end
    if f[3] == "-" then return owner, t, nil end
    local items = {}
    for id, c in (f[5] or ""):gmatch("(%w+):(%w+)") do
        id, c = BW.FromB36(id), BW.FromB36(c)
        if id and c then items[id] = c end
    end
    return owner, t, { t = t, gold = BW.FromB36(f[3]) or 0, label = f[4] or owner, items = items }
end

local REQ_FIELDS = { "id", "item", "qty", "note", "by", "t", "status", "u", "handler" }
function B.EncodeRequest(r)
    return table.concat({ r.id, BW.ToB36(r.item), r.qty, BW.Clean(r.note, 80), r.by,
        BW.ToB36(r.t), r.status, BW.ToB36(r.u), r.handler or "" }, "~")
end

function B.DecodeRequest(data)
    local f = BW.Split(data, "~")
    local r = {}
    for i, k in ipairs(REQ_FIELDS) do r[k] = f[i] end
    r.item, r.t, r.u = BW.FromB36(r.item), BW.FromB36(r.t), BW.FromB36(r.u)
    r.qty = tonumber(r.qty)
    if not r.id or not r.item or not r.qty or not r.u then return nil end
    if r.handler == "" then r.handler = nil end
    return r
end

---------------------------------------------------------------------------
-- Bank alt setup
---------------------------------------------------------------------------
function B:IsBankAlt()
    return BW:CharDB().isBank == true
end

function B:SetBankAlt(on)
    BW:CharDB().isBank = on or nil
    local g = BW:GuildDB()
    if on then
        BW:Print("This character is now a guild bank alt. Open your bank once so its contents get recorded.")
        self:ScanCharacter()
    else
        BW:Print("This character is no longer a guild bank alt.")
        if g then g.bank[BW:Me()] = nil end
        BW.Comm:Send("B", B.EncodeSnapshot(BW:Me(), nil))
    end
    BW:Fire("BANK_CHANGED")
end

---------------------------------------------------------------------------
-- Scanning
---------------------------------------------------------------------------
local function BagIDs(bank)
    local ids, seen = {}, {}
    local function add(b)
        if type(b) == "number" and not seen[b] then
            seen[b] = true
            ids[#ids + 1] = b
        end
    end
    local E = Enum and Enum.BagIndex
    local numBags = NUM_BAG_SLOTS or 4
    if bank then
        add(BANK_CONTAINER or -1)
        if E then
            for k, v in pairs(E) do
                if k:find("^Bank") or k:find("^CharacterBank") or k == "Reagentbank" then add(v) end
            end
        end
        if #ids <= 1 then
            for b = numBags + 1, numBags + (NUM_BANKBAGSLOTS or 7) do add(b) end
        end
    else
        for b = 0, numBags do add(b) end
        if E and E.ReagentBag then add(E.ReagentBag) end
    end
    return ids
end

local function AddBags(items, bagList)
    local slots = 0
    for _, bag in ipairs(bagList) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        slots = slots + n
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                items[info.itemID] = (items[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    return slots
end

local bankOpen = false

function B:ScanCharacter()
    if not self:IsBankAlt() then return end
    local g = BW:GuildDB()
    if not g then return end
    local char = BW:CharDB()
    if bankOpen then
        local bank = {}
        -- if the bank already closed we'd read 0 slots; keep the last good scan
        if AddBags(bank, BagIDs(true)) > 0 then char.bankItems = bank end
    end
    local items = {}
    AddBags(items, BagIDs(false))
    for id, c in pairs(char.bankItems or {}) do items[id] = (items[id] or 0) + c end

    local me = BW:Me()
    local entry = { t = time(), gold = GetMoney(), items = items, label = BW:Short(me) }
    local old = g.bank[me]
    local sig = B.EncodeSnapshot(me, entry):gsub("^[^~]*~[^~]*~", "")
    local oldSig = old and B.EncodeSnapshot(me, old):gsub("^[^~]*~[^~]*~", "")
    if sig ~= oldSig then
        g.bank[me] = entry
        BW:Fire("BANK_CHANGED")
        BW:Debounce("bankshare", 5, function() BW.Comm:Send("B", B.EncodeSnapshot(me, g.bank[me])) end)
    end
end

---------------------------------------------------------------------------
-- The guild vault. Whoever opens it shares every tab they can see, tab by
-- tab, so between everyone in the guild the whole vault stays up to date.
--   g.vault = { tabs = { [n] = { t, name, items } }, gold = { t, value }, numTabs }
--   VT: tab~time~name~icon~slot:id:count,...   (slot layout, so we can draw the real grid)
--   VG: time~gold~numTabs
--   (v0.3-0.5 sent "V" with item totals only; we still read those)
---------------------------------------------------------------------------
function B:Vault()
    local g = BW:GuildDB()
    if not g then return nil end
    g.bank[VAULT] = nil -- old (v0.1/0.2) whole-vault snapshot
    g.vault = g.vault or { tabs = {}, gold = { t = 0, value = 0 } }
    return g.vault
end

local function ItemList(items)
    local ids = {}
    for id in pairs(items) do ids[#ids + 1] = id end
    table.sort(ids)
    local out = {}
    for i, id in ipairs(ids) do out[i] = BW.ToB36(id) .. ":" .. BW.ToB36(items[id]) end
    return table.concat(out, ",")
end

local function SlotList(slots)
    local out = {}
    for slot = 1, 98 do
        local s = slots and slots[slot]
        if s then out[#out + 1] = BW.ToB36(slot) .. ":" .. BW.ToB36(s[1]) .. ":" .. BW.ToB36(s[2]) end
    end
    return table.concat(out, ",")
end

-- Field 6 = "1" when an empty tab was really seen empty (the tab you were
-- looking at, after its contents loaded). Older versions ignore it.
function B.EncodeTab(n, tab)
    return table.concat({ n, BW.ToB36(tab.t), BW.Clean(tab.name, 40), tostring(tab.icon or ""), SlotList(tab.slots),
        tab.verifiedEmpty and "1" or "" }, "~")
end

function B.DecodeTabSlots(data)
    local f = BW.Split(data, "~")
    local n, t = tonumber(f[1]), BW.FromB36(f[2])
    if not n or not t then return nil end
    local slots, items = {}, {}
    for s, id, c in (f[5] or ""):gmatch("(%w+):(%w+):(%w+)") do
        s, id, c = BW.FromB36(s), BW.FromB36(id), BW.FromB36(c)
        if s and id and c then
            slots[s] = { id, c }
            items[id] = (items[id] or 0) + c
        end
    end
    return n, { t = t, name = f[3] or ("Tab " .. n), icon = tonumber(f[4]) or (f[4] ~= "" and f[4]) or nil,
        slots = slots, items = items, verifiedEmpty = f[6] == "1" or nil }
end

function B.DecodeTab(data)
    local f = BW.Split(data, "~")
    local n, t = tonumber(f[1]), BW.FromB36(f[2])
    if not n or not t then return nil end
    local items = {}
    for id, c in (f[4] or ""):gmatch("(%w+):(%w+)") do
        id, c = BW.FromB36(id), BW.FromB36(c)
        if id and c then items[id] = c end
    end
    return n, { t = t, name = f[3] or ("Tab " .. n), items = items }
end

local REFRESH = 600 -- re-share unchanged tabs at most every 10 minutes

-- What happened on the last scan, for Options > Troubleshooting > Last bank scan
B.vaultLog = { "You haven't opened the vault since your last login or /reload. That's fine: the Guild Bank tab still shows the last saved data." }
local function Log(fmt, ...)
    table.insert(B.vaultLog, string.format(fmt, ...))
end

function B:ScanVault(reason)
    B.vaultLog = {}
    Log("Scan triggered by %s at %s", tostring(reason or "?"), date("%H:%M:%S"))
    if not GetNumGuildBankTabs then Log("GetNumGuildBankTabs does not exist in this client."); return end
    local v = self:Vault()
    if not v then Log("Not in a guild (or guild info not loaded)."); return end
    local numTabs = GetNumGuildBankTabs() or 0
    Log("Tabs: %d", numTabs)
    if numTabs == 0 then return end
    v.lastLocalScan = time()
    local now = time()
    local current = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
    local changed = false

    for n = 1, numTabs do
        local name, icon, isViewable = GetGuildBankTabInfo(n)
        if not isViewable then Log("  tab %d: you can't view it", n) end
        if isViewable then
            local items, slots, count = {}, {}, 0
            for slot = 1, (MAX_GUILDBANK_SLOTS_PER_TAB or 98) do
                local link = GetGuildBankItemLink(n, slot)
                if link then
                    local id = C_Item.GetItemInfoInstant(link)
                    local _, stack = GetGuildBankItemInfo(n, slot)
                    if id then
                        items[id] = (items[id] or 0) + (stack or 1)
                        slots[slot] = { id, stack or 1 }
                        count = count + 1
                    end
                end
            end
            local old = v.tabs[n]
            -- An empty read usually just means the tab hasn't loaded yet (the
            -- server only sends tabs as you look at them). Only believe it
            -- for the tab you're looking at, once its contents have arrived.
            -- Saving or sharing a not-yet-loaded tab as empty is what blanked
            -- the Guild Bank page for everyone.
            local verifiedEmpty = count == 0 and n == current and B.slotsLoaded
            local trustworthy = count > 0 or verifiedEmpty
            Log("  tab %d \"%s\": %d stacks%s", n, tostring(name), count,
                trustworthy and "" or (old and " (not loaded yet, kept previous data)" or " (not loaded yet, skipped)"))
            if trustworthy then
                local sig = SlotList(slots)
                local same = old and old.name == name and old.slots and SlotList(old.slots) == sig
                local stale = not old or now - (old.t or 0) > REFRESH
                v.tabs[n] = { t = now, name = name or ("Tab " .. n), icon = icon, items = items, slots = slots,
                    verifiedEmpty = verifiedEmpty or nil }
                if not same or stale then BW.Comm:Send("VT", B.EncodeTab(n, v.tabs[n])) end
            elseif old and (old.name ~= name or old.icon ~= icon) then
                old.name, old.icon = name or old.name, icon or old.icon
            end
        end
    end
    for n in pairs(v.tabs) do -- tabs that no longer exist
        if n > numTabs then v.tabs[n] = nil; changed = true end
    end
    v.numTabs = numTabs

    local gold = GetGuildBankMoney and GetGuildBankMoney() or 0
    if gold ~= v.gold.value or now - v.gold.t > REFRESH then
        v.gold = { t = now, value = gold }
        changed = true
        BW.Comm:Send("VG", table.concat({ BW.ToB36(now), BW.ToB36(gold), numTabs }, "~"))
    end
    Log("Gold: %s", BW.Money(gold))
    BW:Fire("BANK_CHANGED") -- always refresh the window (shows "scanned just now")
end

local vaultOpen = false
local function QueueVaultScan(reason, delay)
    BW:Debounce("vaultscan", delay or 1.5, function() B:ScanVault(reason) end)
end

local function OnVaultOpen(reason)
    if not GetNumGuildBankTabs then return end
    if not vaultOpen then B.slotsLoaded = false end
    vaultOpen = true
    for tab = 1, (GetNumGuildBankTabs() or 0) do
        if QueryGuildBankTab then QueryGuildBankTab(tab) end
    end
    QueueVaultScan(reason or "vault opened", 2)
    -- several signals fire for one visit; only announce it once
    if not B.vaultOpenedAt or GetTime() - B.vaultOpenedAt > 5 then
        B.vaultOpenedAt = GetTime()
        BW:Fire("VAULT_OPENED")
    end
end

local function OnVaultClose()
    vaultOpen = false
end

local function OnBankOpen()
    bankOpen = true
    BW:Debounce("bankscan", 1, function() B:ScanCharacter() end)
end

local function OnBankClose()
    bankOpen = false
end

local PIT = Enum and Enum.PlayerInteractionType
BW:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
    if not PIT then return end
    if kind == PIT.Banker then OnBankOpen() elseif kind == PIT.GuildBanker then OnVaultOpen("vault opened") end
end)
BW:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
    if not PIT then return end
    if kind == PIT.Banker then OnBankClose() elseif kind == PIT.GuildBanker then OnVaultClose() end
end)
BW:On("BANKFRAME_OPENED", OnBankOpen)
BW:On("BANKFRAME_CLOSED", OnBankClose)
BW:On("GUILDBANKFRAME_OPENED", function() OnVaultOpen("vault opened (old event)") end)
BW:On("GUILDBANKFRAME_CLOSED", OnVaultClose)
-- These only fire when vault data arrives from the server, i.e. while someone
-- has it open, so they're safe triggers even if we missed the "opened" event.
BW:On("GUILDBANKBAGSLOTS_CHANGED", function()
    B.slotsLoaded = true
    QueueVaultScan("vault contents loaded")
end)
BW:On("GUILDBANK_UPDATE_TABS", function() QueueVaultScan("vault tabs loaded") end)
BW:On("GUILDBANK_UPDATE_MONEY", function() QueueVaultScan("vault gold changed") end)

-- Belt and braces: also hook Blizzard's guild bank window when it loads.
local function HookVaultFrame()
    local f = _G.GuildBankFrame
    if f and not f.borderWatchHooked then
        f.borderWatchHooked = true
        f:HookScript("OnShow", function() OnVaultOpen("guild bank window shown") end)
        f:HookScript("OnHide", OnVaultClose)
    end
end
BW:On("ADDON_LOADED", function(name)
    if name == "Blizzard_GuildBankUI" then HookVaultFrame() end
end)
HookVaultFrame()

function B:PrintVaultLog()
    for _, line in ipairs(self.vaultLog) do BW:Print(line) end
end
BW:On("BAG_UPDATE_DELAYED", function()
    if bankOpen then -- scan quickly so we catch deposits before the bank closes
        BW:Debounce("bankscanfast", 0.5, function() B:ScanCharacter() end)
    else
        BW:Debounce("bankscan", 3, function() B:ScanCharacter() end)
    end
end)
BW:On("PLAYER_MONEY", function()
    BW:Debounce("bankscan", 3, function() B:ScanCharacter() end)
end)
BW:On("GET_ITEM_INFO_RECEIVED", function()
    BW:Debounce("iteminfo", 0.5, function() BW:Fire("BANK_CHANGED") end)
end)

---------------------------------------------------------------------------
-- Receiving snapshots
---------------------------------------------------------------------------
BW.Comm:Register("B", function(sender, data)
    local owner, t, entry = B.DecodeSnapshot(data)
    owner = BW:NormalizeName(owner)
    if not owner or owner == BW:Me() then return end
    BW:SawData("B", owner, t)
    local g = BW:GuildDB()
    if not g then return end
    local old = g.bank[owner]
    if old and t <= (old.t or 0) then return end
    if entry then
        g.bank[owner] = entry
    elseif sender == owner then -- only the bank alt itself can retire itself
        g.bank[owner] = nil
    end
    BW:Fire("BANK_CHANGED")
end)

local function OnTab(n, tab)
    if not n then return end
    BW:SawData("V", tostring(n), tab.t)
    local v = B:Vault()
    if not v then return end
    local old = v.tabs[n]
    local oldHas = old and old.items and next(old.items) ~= nil
    local newHas = tab.items and next(tab.items) ~= nil
    local newer = not old or tab.t > (old.t or 0)
    if newer and not newHas and oldHas and not tab.verifiedEmpty then
        return -- an unloaded tab someone shared as empty; keep the items we have
    end
    if not newer and not (newHas and not oldHas) then return end -- fill a blank tab even from older data
    v.tabs[n] = tab
    BW:Fire("BANK_CHANGED")
end
BW.Comm:Register("VT", function(sender, data) OnTab(B.DecodeTabSlots(data)) end)
BW.Comm:Register("V", function(sender, data) OnTab(B.DecodeTab(data)) end) -- older versions

BW.Comm:Register("VG", function(sender, data)
    local f = BW.Split(data, "~")
    local t, gold, numTabs = BW.FromB36(f[1]), BW.FromB36(f[2]), tonumber(f[3])
    if not t or not gold then return end
    BW:SawData("VG", "", t)
    local v = B:Vault()
    if not v or t <= (v.gold.t or 0) then return end
    v.gold = { t = t, value = gold }
    if numTabs then
        v.numTabs = numTabs
        for n in pairs(v.tabs) do if n > numTabs then v.tabs[n] = nil end end
    end
    BW:Fire("BANK_CHANGED")
end)

---------------------------------------------------------------------------
-- Requests
---------------------------------------------------------------------------
-- Only officers (see Ranks.lua) can approve or deny requests.
function B:CanHandle(name)
    return BW:IsOfficer(name or BW:Me())
end

function B:CreateRequest(itemID, qty, note)
    local g = BW:GuildDB()
    if not g then return end
    local me = BW:Me()
    local now = time()
    local r = {
        id = BW.Clean(BW:Short(me), 20) .. "-" .. BW.ToB36(now) .. BW.ToB36(math.random(0, 1295)),
        item = itemID, qty = qty, note = BW.Clean(note, 80), by = me,
        t = now, status = "open", u = now,
    }
    g.requests[r.id] = r
    BW.Comm:Send("R", B.EncodeRequest(r))
    BW:Fire("REQUESTS_CHANGED")
    BW:Print("Request sent: " .. (B.ItemLink(itemID)) .. " x" .. qty)
end

function B:UpdateRequest(id, status)
    local g = BW:GuildDB()
    local r = g and g.requests[id]
    if not r then return end
    local me = BW:Me()
    if status == "cancelled" and r.by ~= me then return end
    if (status == "done" or status == "denied") and not self:CanHandle(me) then return end
    r.status, r.u, r.handler = status, time(), me
    BW.Comm:Send("R", B.EncodeRequest(r))
    BW:Fire("REQUESTS_CHANGED")
end

BW.Comm:Register("R", function(sender, data)
    local r = B.DecodeRequest(data)
    if not r then return end
    r.by = BW:NormalizeName(r.by)
    r.handler = r.handler and BW:NormalizeName(r.handler)
    BW:SawData("R", r.id, r.u)
    local g = BW:GuildDB()
    if not g then return end
    local old = g.requests[r.id]
    if old and r.u <= (old.u or 0) then return end
    -- sanity checks on who is allowed to close a request
    if r.status == "cancelled" and r.handler ~= r.by then return end
    if (r.status == "done" or r.status == "denied") and not (r.handler and B:CanHandle(r.handler)) then return end
    g.requests[r.id] = r
    BW:Fire("REQUESTS_CHANGED")
    if not old and r.status == "open" and B:CanHandle() then
        local line = string.format("%s wants %s x%d%s", BW:Short(r.by), B.ItemLink(r.item), r.qty,
            r.note ~= "" and (' "' .. r.note .. '"') or "")
        BW:Print("New bank request: " .. line)
        BW.Notify:Show("request", "|cffffd100New bank request|r\n" .. line, {
            { "Open requests", function() BW.UI:OpenRequests() end },
            { "Later" },
        }, 30)
    end
end)

function B:OnShare(requester, force)
    local g = BW:GuildDB()
    if not g then return end
    local me = BW:Me()
    for owner, e in pairs(g.bank) do
        if owner == me then
            BW.Comm:Send("B", B.EncodeSnapshot(owner, e))
        elseif requester and not BW:IsOnline(owner) then
            BW:ScheduleRelay("B", owner, e.t, function() BW.Comm:Send("B", B.EncodeSnapshot(owner, e)) end)
        end
    end
    local v = self:Vault()
    if requester and v then
        for n, tab in pairs(v.tabs) do
            if (tab.items and next(tab.items)) or tab.verifiedEmpty then
                BW:ScheduleRelay("V", tostring(n), tab.t, function() BW.Comm:Send("VT", B.EncodeTab(n, tab)) end, force)
            end
        end
        if v.gold.t > 0 then
            BW:ScheduleRelay("VG", "", v.gold.t, function()
                BW.Comm:Send("VG", table.concat({ BW.ToB36(v.gold.t), BW.ToB36(v.gold.value), v.numTabs or "" }, "~"))
            end, force)
        end
    end
    if force then return end -- a vault request only wants the vault
    if requester then
        for id, r in pairs(g.requests) do
            BW:ScheduleRelay("R", id, r.u, function() BW.Comm:Send("R", B.EncodeRequest(r)) end)
        end
    end
end

---------------------------------------------------------------------------
-- Asking for the vault. Opening the Guild Bank page with no (or blank)
-- vault data asks whoever has it to send it, without a full sync. At most
-- once a minute.
---------------------------------------------------------------------------
function B:VaultIsBlank()
    local v = self:Vault()
    if not v then return false end
    for _, tab in pairs(v.tabs) do
        if tab.items and next(tab.items) then return false end
    end
    return true
end

function B:RequestVault()
    if B.vaultAskedAt and GetTime() - B.vaultAskedAt < 60 then return false end
    B.vaultAskedAt = GetTime()
    BW.Comm:Send("VQ", "", nil, true)
    return true
end

BW.Comm:Register("VQ", function(sender)
    B:OnShare(sender, true)
end)

function B:OnLogin()
    local g = BW:GuildDB()
    if g then -- tidy old requests
        local now = time()
        for id, r in pairs(g.requests) do
            local age = now - (r.u or 0)
            if (r.status ~= "open" and age > 14 * 86400) or age > 30 * 86400 then g.requests[id] = nil end
        end
    end
    C_Timer.After(8, function() B:ScanCharacter() end)
end

---------------------------------------------------------------------------
-- Helpers for the UI
---------------------------------------------------------------------------
function B.ItemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not name then
        C_Item.RequestLoadItemDataByID(id)
        return nil
    end
    return name
end

function B.ItemLink(id)
    local _, link = C_Item.GetItemInfo(id)
    return link or B.ItemName(id) or ("item #" .. id)
end

function B:Search(query)
    local g = BW:GuildDB()
    local rows, gold = {}, {}
    if not g then return rows, gold end
    query = (query or ""):lower()
    local byItem = {}
    local sources = {}
    local v = self:Vault()
    if v then
        local tabNums = {}
        for n in pairs(v.tabs) do tabNums[#tabNums + 1] = n end
        table.sort(tabNums)
        for _, n in ipairs(tabNums) do
            local tab = v.tabs[n]
            sources[#sources + 1] = { label = tab.name, items = tab.items }
        end
        if v.gold.t > 0 then gold[#gold + 1] = { label = "Guild Vault", gold = v.gold.value, t = v.gold.t } end
    end
    for owner, e in pairs(g.bank) do
        gold[#gold + 1] = { label = e.label or BW:Short(owner), gold = e.gold or 0, t = e.t }
        sources[#sources + 1] = { label = e.label or BW:Short(owner), items = e.items }
    end
    for _, e in ipairs(sources) do
        local owner = e.label
        for id, count in pairs(e.items) do
            local name = B.ItemName(id)
            if query == "" or (name and name:lower():find(query, 1, true)) then
                local row = byItem[id]
                if not row then
                    row = { id = id, name = name or ("Loading item #" .. id .. "..."), total = 0, holders = {} }
                    byItem[id] = row
                    rows[#rows + 1] = row
                end
                row.total = row.total + count
                row.holders[#row.holders + 1] = owner .. " x" .. count
            end
        end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    return rows, gold
end

function B:OpenCount()
    local n = 0
    for _, r in ipairs(self:Requests(false)) do n = n + 1 end
    return n
end

function B:Requests(showClosed)
    local g = BW:GuildDB()
    local list = {}
    if not g then return list end
    for _, r in pairs(g.requests) do
        if showClosed or r.status == "open" then list[#list + 1] = r end
    end
    table.sort(list, function(a, b)
        if (a.status == "open") ~= (b.status == "open") then return a.status == "open" end
        return a.t > b.t
    end)
    return list
end
