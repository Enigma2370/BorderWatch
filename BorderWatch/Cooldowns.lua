-- Border Watch: profession cooldown tracker.
-- Each player's client reads its own cooldowns (transmutes, Mooncloth, Salt
-- Shaker, ...) and shares them; everyone sees who's ready and who's waiting.
--   g.cds[who] = { t = updated, list = { [key] = readyAt (0 = ready) } }
--   CD: who~updated~key:ready,key:ready,...
local _, BW = ...
local CD = BW:NewModule("Cooldowns")

-- What we track. Edit this list if Forever adds more. Transmutes share one
-- cooldown in game, so they're tracked together as "transmute".
CD.TRACKED = {
    { key = "transmute", label = "Transmute", prof = "Alchemy", spells = {
        17187, -- Arcanite
        11479, -- Iron to Gold
        11480, -- Mithril to Truesilver
        17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, -- elementals
        25146, -- Elemental Fire
    } },
    { key = "mooncloth", label = "Mooncloth", prof = "Tailoring", spells = { 18560 } },
    { key = "saltshaker", label = "Salt Shaker", prof = "Leatherworking", item = 15846 },
    { key = "snowmaster", label = "Snowmaster 9000", prof = "Engineering", item = 17716 },
}
local BY_KEY = {}
for _, c in ipairs(CD.TRACKED) do BY_KEY[c.key] = c end
CD.BY_KEY = BY_KEY

function CD:Store()
    local g = BW:GuildDB()
    if not g then return nil end
    g.cds = g.cds or {}
    return g.cds
end

local function SpellCooldown(id)
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(id)
        if type(info) == "table" then return info.startTime, info.duration end
    end
    local fn = rawget(_G, "GetSpellCooldown")
    if fn then
        return fn(id)
    end
    return 0, 0
end

local function ItemCooldown(id)
    local fn = (C_Container and C_Container.GetItemCooldown) or rawget(_G, "GetItemCooldown")
    if not fn then return 0, 0 end
    return fn(id)
end

local function Knows(spellID)
    local fn = rawget(_G, "IsPlayerSpell") or rawget(_G, "IsSpellKnown")
    local known = fn and fn(spellID)
    if BW.IsSecret(known) then return nil end -- hidden: nil, not false
    return known and true or false
end

local function HasItem(itemID)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID)
    if BW.IsSecret(n) then return nil end
    if type(n) ~= "number" then return false end
    return n > 0
end

-- GetTime()-based cooldown -> wall-clock "ready at" (0 = ready now).
-- nil when the game hides the numbers (secret values, e.g. in combat or
-- inside an instance on Midnight): the scan then keeps what it had.
local function ReadyAt(start, duration)
    if BW.IsSecret(start) or BW.IsSecret(duration) then return nil end
    if type(start) ~= "number" or type(duration) ~= "number" or duration <= 1.5 or start <= 0 then return 0 end
    local left = start + duration - GetTime()
    return left > 0 and math.floor(time() + left) or 0
end

-- Read our own cooldowns. Any number the game hides (a secret value)
-- stops the scan and keeps the saved list as it was.
function CD:Scan()
    if BW:Restricted() then return end
    local store = self:Store()
    if not store then return end
    local list = {}
    for _, c in ipairs(self.TRACKED) do
        if c.spells then
            local known, ready = false, 0
            for _, id in ipairs(c.spells) do
                local k = Knows(id)
                if k == nil then return end -- hidden right now: try again later
                if k then
                    known = true
                    local r = ReadyAt(SpellCooldown(id))
                    if r == nil then return end -- hidden right now: try again later
                    ready = math.max(ready, r)
                end
            end
            if known then list[c.key] = ready end
        elseif c.item and HasItem(c.item) == nil then
            return
        elseif c.item and HasItem(c.item) then
            local r = ReadyAt(ItemCooldown(c.item))
            if r == nil then return end
            list[c.key] = r
        end
    end
    local me = BW:Me()
    if not me or not BW.roster[me] then return end -- roster not loaded yet: our name may still be just a first name
    local old = store[me]
    -- A cooldown that has run out reads as 0. Keep its old expiry time
    -- instead (it still counts as ready) so the "ready" heads-up can see it.
    local now = time()
    if old then
        for k, v in pairs(list) do
            local prev = old.list[k]
            if v == 0 and prev and prev > 0 and prev <= now then list[k] = prev end
        end
    end
    local changed = not old
    if old then
        for k, v in pairs(list) do if math.abs((old.list[k] or -999) - v) > 60 then changed = true end end
        for k in pairs(old.list) do if list[k] == nil then changed = true end end
    end
    if changed then
        store[me] = { t = time(), list = list }
        BW:Fire("COOLDOWNS_CHANGED")
        BW:Debounce("cdshare", 3, function() CD:ShareMine() end)
    end
end

function CD.Encode(who, e)
    local parts = {}
    for k, v in pairs(e.list) do parts[#parts + 1] = k .. ":" .. BW.ToB36(v) end
    table.sort(parts)
    return table.concat({ who, BW.ToB36(e.t), table.concat(parts, ",") }, "~")
end

function CD.Decode(data)
    local f = BW.Split(data, "~")
    local who, t = f[1], BW.FromB36(f[2])
    if not who or who == "" or not t then return nil end
    local list = {}
    for k, v in (f[3] or ""):gmatch("([%w]+):(%w+)") do
        if BY_KEY[k] then list[k] = BW.FromB36(v) or 0 end
    end
    return who, { t = t, list = list }
end

function CD:ShareMine()
    local store = self:Store()
    local e = store and store[BW:Me()]
    if e then BW.Comm:Send("CD", CD.Encode(BW:Me(), e)) end
end

BW.Comm:Register("CD", function(sender, data)
    local who, e = CD.Decode(data)
    if not who then return end
    who = BW:NormalizeName(who)
    if not who or who == BW:Me() then return end
    BW:SawData("CD", who, e.t)
    local store = CD:Store()
    if not store then return end
    local old = store[who]
    if old and e.t <= (old.t or 0) then return end
    store[who] = e
    BW:Fire("COOLDOWNS_CHANGED")
end)

function CD:OnShare(requester)
    local store = self:Store()
    if not store then return end
    local me = BW:Me()
    for who, e in pairs(store) do
        if who == me then
            self:ShareMine()
        elseif requester and who ~= requester and not BW:IsOnline(who) then
            BW:ScheduleRelay("CD", who, e.t, function() BW.Comm:Send("CD", CD.Encode(who, e)) end)
        end
    end
end

-- For the UI: one entry per tracked cooldown, each with everyone who has it.
function CD:Board()
    local out = {}
    local now = time()
    for _, c in ipairs(self.TRACKED) do
        local rows, byWho = {}, {}
        for rawWho, e in pairs(self:Store() or {}) do
            local who = BW:NormalizeName(rawWho) or rawWho -- "Moist" and "Moist Fleeb" are one person
            local ready = e.list[c.key]
            if ready ~= nil then
                local row = byWho[who]
                if not row then
                    row = { who = who, ready = ready, isReady = ready <= now, t = e.t }
                    byWho[who] = row
                    rows[#rows + 1] = row
                elseif (e.t or 0) > (row.t or 0) then -- keep the newest report
                    row.ready, row.isReady, row.t = ready, ready <= now, e.t
                end
            end
        end
        table.sort(rows, function(a, b)
            if a.isReady ~= b.isReady then return a.isReady end
            if a.ready ~= b.ready then return a.ready < b.ready end
            return a.who < b.who
        end)
        if #rows > 0 then out[#out + 1] = { def = c, rows = rows } end
    end
    return out
end

function CD:ReadyCount()
    local n = 0
    for _, grp in ipairs(self:Board()) do
        for _, row in ipairs(grp.rows) do if row.isReady then n = n + 1 end end
    end
    return n
end

function CD.Left(ready)
    local s = ready - time()
    if s <= 0 then return "ready" end
    local d, h, m = math.floor(s / 86400), math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60)
    if d > 0 then return string.format("%dd %dh", d, h) end
    if h > 0 then return string.format("%dh %dm", h, m) end
    return string.format("%dm", math.max(1, m))
end

-- Rescan after using something on the list, and now and then.
local watched = {}
for _, c in ipairs(CD.TRACKED) do for _, id in ipairs(c.spells or {}) do watched[id] = true end end
BW:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if BW.IsSecret(unit) or BW.IsSecret(spellID) then return end
    if unit == "player" and spellID and watched[spellID] then
        C_Timer.After(1, function() CD:Scan() end)
    end
end)
BW:On("BAG_UPDATE_COOLDOWN", function() BW:Debounce("cdscan", 2, function() CD:Scan() end) end)
BW:On("TRADE_SKILL_SHOW", function() BW:Debounce("cdscan", 2, function() CD:Scan() end) end)

-- A heads-up when one of your own cooldowns comes off.
local announced = {}
local function CheckMine()
    local store = CD:Store()
    local e = store and store[BW:Me()]
    if not e then return end
    local now = time()
    for key, ready in pairs(e.list) do
        if ready > 0 and ready <= now and announced[key] ~= ready then
            announced[key] = ready
            local def = BY_KEY[key]
            BW.Notify:Show("cooldown", "|cff40ff40Cooldown ready|r\nYour " .. (def and def.label or key) .. " is ready.", { { "OK" } }, 20)
            BW:Fire("COOLDOWNS_CHANGED")
        end
    end
end

function CD:OnLogin()
    C_Timer.After(12, function() CD:Scan() end)
    C_Timer.NewTicker(300, function() CD:Scan() end)
    C_Timer.NewTicker(30, CheckMine)
end
