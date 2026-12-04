-- Border Watch: Total RP 3 bridge (optional).
-- Everything here is feature-checked and wrapped in pcall, so a missing or
-- different version of Total RP 3 just means "no RP buttons", never an error.
-- Only TRP3 data that your own client already has is used: nothing is sent
-- to the guild, and we never write to TRP3's saved data.
--
--   T:Available()        is Total RP 3 loaded?
--   T:UnitID(name)       TRP3's id for a guild member, if you've seen their profile
--   T:Info(name)         a small table of display fields (see below), or nil
--   T:Open(name)         open their profile in TRP3's own window
--   T:Request(name)      ask them for their profile (they need TRP3 and be online)
local _, BW = ...
local T = BW:NewModule("TRP3")

local TTL = 15 -- seconds the lookup cache lives

local function API() return rawget(_G, "TRP3_API") end

-- pipes in text written by other players could be turned into links or
-- colours, so they're doubled before we show anything
local function Esc(s)
    if s == nil then return nil end
    s = tostring(s):gsub("|", "||")
    return s
end

local function Loose(s)
    return (tostring(s):lower():gsub("[%s%-]", ""))
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

function T:Available()
    local api = API()
    return api ~= nil and type(api.register) == "table"
end

---------------------------------------------------------------------------
-- Finding the TRP3 id for a guild member.
-- TRP3 files characters as "Name-Realm". Forever has no (or odd) realm
-- names, so besides the obvious spellings we build a loose index of
-- everything TRP3 knows and match on the name part.
---------------------------------------------------------------------------
local index, indexAt, memo = nil, 0, {}

local function Add(map, key, id)
    if key == "" then return end
    if map[key] == nil then map[key] = id elseif map[key] ~= id then map[key] = false end
end

local function BuildIndex()
    index, memo, indexAt = {}, {}, GetTime()
    local api = API()
    local list = api and api.register and Call(api.register.getCharacterList)
    if type(list) ~= "table" then return end
    for id in pairs(list) do
        if type(id) == "string" then
            Add(index, Loose(id), id)
            local base = id:match("^(.*)%-[^%-]*$")
            if base and base ~= "" then Add(index, Loose(base), id) end
        end
    end
end

function T:Invalidate()
    indexAt = 0
end

local function Realms()
    local out, seen = {}, {}
    local function Push(r)
        if type(r) == "string" and r ~= "" then
            r = r:gsub("[%s%-]", "")
            if not seen[r] then seen[r] = true; out[#out + 1] = r end
        end
    end
    Push(GetNormalizedRealmName and GetNormalizedRealmName())
    Push(GetRealmName and GetRealmName())
    return out
end

-- Spellings TRP3 might use for this character.
local function Candidates(name)
    local out = { name }
    for _, realm in ipairs(Realms()) do out[#out + 1] = name .. "-" .. realm end
    return out
end

function T:UnitID(name)
    if not name or not self:Available() then return nil end
    if GetTime() - indexAt > TTL or not index then BuildIndex() end
    local hit = memo[name]
    if hit ~= nil then return hit or nil end
    local api, id = API(), nil
    if name == BW:Me() and api.globals and type(api.globals.player_id) == "string" then
        id = api.globals.player_id
    end
    if not id then
        for _, cand in ipairs(Candidates(name)) do
            if Call(api.register.isUnitIDKnown, cand) then id = cand; break end
        end
    end
    if not id then id = index[Loose(name)] or nil end
    memo[name] = id or false
    return id
end

-- The id to use when asking someone for their profile (they may not be
-- known yet, so there's nothing to look up).
function T:GuessID(name)
    return self:UnitID(name) or Candidates(name)[#Candidates(name)]
end

---------------------------------------------------------------------------
-- Profile summary
--   known   we have a profile for them
--   name    "First Last" (plain), color = hex or nil, title, icon (texture path)
--   status  "IC" / "OOC" / nil,  xp = "Experienced" / "Beginner" / nil
--   race, class, age, residence, currently, ooc, about  (plain text, pipes escaped)
-- All text is safe to put straight into a FontString.
---------------------------------------------------------------------------
local function Plain(s, max)
    if type(s) ~= "string" then return nil end
    s = s:gsub("%b{}", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
    s = s:gsub("^ ", ""):gsub(" $", "")
    if s == "" then return nil end
    if max and #s > max then s = s:sub(1, max - 1) .. "..." end
    return Esc(s)
end

local function Text(v, max)
    if type(v) == "string" or type(v) == "number" then return Plain(tostring(v), max) end
end

function T:Info(name)
    local id = self:UnitID(name)
    if not id then return nil end
    local info = { known = true, unitID = id }
    local api = API()
    local profile = Call(api.register.getUnitIDProfile, id)
    if type(profile) ~= "table" then return info end

    local c = type(profile.characteristics) == "table" and profile.characteristics or {}
    local ch = type(profile.character) == "table" and profile.character or {}
    local fn, ln = Text(c.FN), Text(c.LN)
    local full = table.concat({ fn or "", ln or "" }, " "):gsub("^ ", ""):gsub(" $", "")
    info.name = full ~= "" and full or nil
    info.title = Text(c.TI, 60)
    info.race, info.class, info.age = Text(c.RA, 40), Text(c.CL, 40), Text(c.AG, 20)
    info.residence = Text(c.RE, 60)
    if type(c.CH) == "string" and c.CH:match("^%x%x%x%x%x%x$") then info.color = c.CH end
    if type(c.IC) == "string" and c.IC ~= "" then
        info.icon = "Interface\\Icons\\" .. c.IC:gsub("[^%w_%-]", "")
    end
    info.status = ch.RP == 1 and "IC" or ch.RP == 2 and "OOC" or nil
    info.xp = ch.XP == 2 and "Experienced roleplayer" or ch.XP == 1 and "Beginner roleplayer" or nil
    info.currently, info.ooc = Text(ch.CU, 160), Text(ch.CO, 160)

    -- the first bit of the About page (template 1 = one text box, 2 = pages, 3 = three parts)
    local about = type(profile.about) == "table" and profile.about or nil
    if about then
        local te, text = about.TE, nil
        if te == 1 and type(about.T1) == "table" then text = about.T1.TX
        elseif te == 2 and type(about.T2) == "table" and type(about.T2[1]) == "table" then text = about.T2[1].TX
        elseif te == 3 and type(about.T3) == "table" and type(about.T3.PH) == "table" then text = about.T3.PH.TX end
        info.about = Plain(text, 320)
    end
    return info
end

-- "Name" in their RP colour, for lists. nil when we know nothing.
function T.ColoredName(info)
    if not info or not info.name then return nil end
    if info.color then return "|cff" .. info.color .. info.name .. "|r" end
    return info.name
end

-- Add the profile summary to a tooltip.
function T:AddTooltip(tt, name)
    local info = self:Info(name)
    if not info then return end
    tt:AddLine(" ")
    tt:AddLine("Total RP 3", 0.3, 0.76, 0.97)
    if not info.name then
        tt:AddLine("Profile known (nothing filled in)", 0.7, 0.7, 0.7)
    else
        tt:AddLine(T.ColoredName(info), 1, 1, 1)
        if info.title then tt:AddLine(info.title, 0.8, 0.8, 0.8) end
        local bits = {}
        if info.status then bits[#bits + 1] = info.status == "IC" and "In character" or "Out of character" end
        if info.race then bits[#bits + 1] = info.race end
        if info.class then bits[#bits + 1] = info.class end
        if #bits > 0 then tt:AddLine(table.concat(bits, "  -  "), 0.7, 0.7, 0.7) end
    end
    tt:AddLine("Click RP to open their profile", 0.5, 0.8, 1)
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
-- Can we open or request profiles at all?
function T:CanOpen()
    local api = API()
    return api ~= nil and type(api.register) == "table"
        and (type(api.register.openPageByUnitID) == "function" or type(api.register.openPageByProfileID) == "function")
end

function T:Open(name)
    if not self:Available() then
        BW:Print("Total RP 3 isn't installed or isn't loaded.")
        return false
    end
    local id = self:UnitID(name)
    if not id then
        BW:Print("You haven't seen a Total RP 3 profile for " .. BW:Short(name)
            .. " yet. Get near them (or use Request) and try again.")
        return false
    end
    local api = API()
    local reg = api.register
    if type(reg.openPageByUnitID) == "function" and pcall(reg.openPageByUnitID, id) then return true end
    if type(reg.openPageByProfileID) == "function" then
        local _, profileID = Call(reg.getUnitIDProfile, id)
        if profileID and pcall(reg.openPageByProfileID, profileID) then return true end
    end
    BW:Print("Couldn't open that profile from here. Open Total RP 3's directory and search for " .. BW:Short(name) .. ".")
    return false
end

-- Ask someone for their profile (the same query TRP3 sends when you target them).
function T:CanRequest()
    local api = API()
    return api ~= nil and type(api.r) == "table" and type(api.r.sendQuery) == "function"
end

function T:Request(name)
    if not self:CanRequest() then
        BW:Print("This version of Total RP 3 doesn't let other addons request profiles. Target them in game instead.")
        return false
    end
    local ok = pcall(API().r.sendQuery, self:GuessID(name))
    BW:Print(ok and ("Asked " .. BW:Short(name) .. " for their Total RP 3 profile. It appears here if they have one and are online.")
        or "Total RP 3 wouldn't send that request.")
    return ok
end

---------------------------------------------------------------------------
-- Keep the UI fresh when TRP3 learns something new.
---------------------------------------------------------------------------
local function Changed()
    T:Invalidate()
    BW:Debounce("trp3changed", 1, function() BW:Fire("TRP3_CHANGED") end)
end

function T:Hook()
    if self.hooked or not self:Available() then return end
    local api = API()
    local event = (type(api.events) == "table" and api.events.REGISTER_DATA_UPDATED) or "REGISTER_DATA_UPDATED"
    local ok = false
    if type(api.Events) == "table" and type(api.Events.registerCallback) == "function" then
        ok = pcall(api.Events.registerCallback, event, Changed)
    end
    if not ok and type(api.events) == "table" and type(api.events.listenToEvent) == "function" then
        ok = pcall(api.events.listenToEvent, event, Changed)
    end
    self.hooked = true
end

function T:OnLogin()
    -- by PLAYER_LOGIN every addon has loaded, but give TRP3 a moment to finish its own setup
    C_Timer.After(3, function() T:Hook(); BW:Fire("TRP3_CHANGED") end)
end
