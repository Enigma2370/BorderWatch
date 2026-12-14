-- Border Watch: the guild's rank setup (ranks, officer ranks, who can be
-- promoted to what, which classes suit a rank, and the requirements).
-- Officers edit it in game (Officers > Promotions > Edit ranks); saving
-- shares it with the whole guild. It can be exported as text and imported,
-- so guilds can share setups.
--   g.rankcfg = { order = {names, highest first}, officers = {names},
--                 ranks = { [name] = { next = {names}, classes = {CLASS}, reqs = {...} } },
--                 u, by }          (u = 0: a starting setup nobody has saved yet)
--   RC: updated~by~<export text>   (GUILD; only officers' setups count)
local _, BW = ...
local RS = BW:NewModule("RankSetup")

RS.TYPES = { "joined", "days", "events", "streak", "check" }
RS.TYPE_LABEL = {
    joined = "Days in the guild", days = "Days at this rank", events = "Events attended",
    streak = "Events in a row", check = "Officer ticks it off",
}
RS.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
RS.HEADER = "BorderWatch ranks v1"

local function Has(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end
RS.Has = Has

local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end
RS.Copy = Copy

-- Names and labels: no line breaks or separators.
function RS.CleanText(s, max)
    s = tostring(s or ""):gsub("[|\r\n~]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    return s:sub(1, max or 80)
end

-- A tick-off requirement needs a stable key (progress is saved under it).
function RS.KeyFor(label)
    local k = tostring(label or ""):lower():gsub("[^%w]+", "_"):gsub("^_+", ""):gsub("_+$", "")
    return (k ~= "" and k or "check"):sub(1, 30)
end

-- The guild's ranks from the game, highest first.
-- Also returns each name's rank index (0 = guild master).
function RS:GameRanks()
    local out, index = {}, {}
    local n = rawget(_G, "GuildControlGetNumRanks") and GuildControlGetNumRanks()
    if n and n > 0 and rawget(_G, "GuildControlGetRankName") then
        for i = 1, n do
            local name = GuildControlGetRankName(i)
            if type(name) == "string" and name ~= "" then out[#out + 1] = name; index[name] = i - 1 end
        end
    end
    if #out == 0 then
        local byIndex = {}
        for _, r in pairs(BW.roster) do
            if r.rankIndex and r.rankName then byIndex[r.rankIndex] = r.rankName end
        end
        for i = 0, 15 do if byIndex[i] then out[#out + 1] = byIndex[i]; index[byIndex[i]] = i end end
    end
    return out, index
end

---------------------------------------------------------------------------
-- Applying a setup to the live tables the Promotions code reads
---------------------------------------------------------------------------
function RS:Apply(cfg)
    local C = BW.RankConfig
    C.officerRanks = Copy(cfg.officers or {})
    C.ladder, C.classPaths = {}, {}
    for name, r in pairs(cfg.ranks or {}) do
        C.ladder[name] = { next = Copy(r.next or {}), reqs = Copy(r.reqs or {}) }
    end
    -- class -> "Scout / Mystic" (in rank order), for path suggestions
    local fits = {}
    for _, name in ipairs(cfg.order or {}) do
        local r = cfg.ranks and cfg.ranks[name]
        for _, class in ipairs(r and r.classes or {}) do
            fits[class] = fits[class] or {}
            table.insert(fits[class], name)
        end
    end
    for class, list in pairs(fits) do C.classPaths[class] = table.concat(list, " / ") end
    self.current = cfg
    BW:Fire("RANKS_CHANGED")
    BW:Fire("PROMOS_CHANGED")
end

-- A setup from the example (when the guild's ranks match it) or a blank one
-- built from the guild's own ranks.
function RS:Starting(kind)
    local game, index = self:GameRanks()
    local preset = BW.RankPreset
    local matches = 0
    for _, name in ipairs(game) do if preset.ranks[name] or Has(preset.order, name) then matches = matches + 1 end end
    if kind == "example" or (kind == nil and (#game == 0 or matches >= 2)) then
        local cfg = { order = Copy(preset.order), officers = Copy(preset.officers), ranks = Copy(preset.ranks), u = 0 }
        if #game > 0 then cfg.order = self:MergeOrder(cfg.order, game) end
        return cfg
    end
    local cfg = { order = Copy(game), officers = {}, ranks = {}, u = 0 }
    local top = BW.db and BW.db.officerRank or 2
    for _, name in ipairs(game) do
        if index[name] <= top and #cfg.officers < #game - 1 then cfg.officers[#cfg.officers + 1] = name end
    end
    return cfg
end

-- The guild's ranks in game order, then any configured ones that aren't in the game.
function RS:MergeOrder(order, game)
    game = game or self:GameRanks()
    if #game == 0 then return order end
    local out, seen = {}, {}
    for _, n in ipairs(game) do out[#out + 1] = n; seen[n] = true end
    for _, n in ipairs(order or {}) do if not seen[n] then out[#out + 1] = n; seen[n] = true end end
    return out
end

function RS:Setup()
    local g = BW:GuildDB()
    if g and g.rankcfg then return g.rankcfg end
    return self.current
end

-- Pick the starting setup once the guild's ranks are known (not shared;
-- the first officer to save makes it the guild's).
local function Init()
    local g = BW:GuildDB()
    if not g then return end
    if not g.rankcfg then
        if #RS:GameRanks() == 0 then return end
        g.rankcfg = RS:Starting()
    end
    RS.ready = true
    RS:Apply(g.rankcfg)
end

---------------------------------------------------------------------------
-- Saving and sharing
---------------------------------------------------------------------------
-- Addon messages can't carry line breaks or "|" safely.
local function Pack(text)
    return (tostring(text or ""):gsub("\\", "\\\\"):gsub("\n", "\\n"):gsub("|", "\\p"):gsub("~", "\\-"))
end
local function Unpack(s)
    return (s:gsub("\\(.)", function(c)
        if c == "n" then return "\n" elseif c == "p" then return "|" elseif c == "-" then return "~" end
        return c
    end))
end
RS.Pack, RS.Unpack = Pack, Unpack

local function Message(cfg)
    return table.concat({ BW.ToB36(cfg.u), cfg.by or "", Pack(RS:Export(cfg)) }, "~")
end

function RS:Save(cfg)
    if not BW:IsOfficer() then BW:Print("Only officers can change the ranks.") return end
    local g = BW:GuildDB()
    if not g then return end
    if #(cfg.officers or {}) == 0 then BW:Print("Mark at least one rank as an officer rank.") return end
    local _, myRank, myIndex = GetGuildInfo("player")
    if myRank and myIndex and myIndex > (BW.db.officerRank or 2) and not Has(cfg.officers, myRank) then
        BW:Print("Your own rank (" .. myRank .. ") isn't an officer rank in this setup, so you'd lose access to it. Tick \"Officer rank\" for it first.")
        return
    end
    cfg = Copy(cfg)
    cfg.u, cfg.by = time(), BW:Me()
    g.rankcfg = cfg
    self:Apply(cfg)
    BW.Comm:Send("RC", Message(cfg))
    BW:Print("Ranks saved and shared with the guild.")
    return cfg
end

BW.Comm:Register("RC", function(sender, data)
    local u, by, text = data:match("^([^~]*)~([^~]*)~(.*)$")
    u = u and BW.FromB36(u)
    if not u then return end
    BW:SawData("RC", "", u)
    by = BW:NormalizeName(by) or by
    if not BW:IsOfficer(sender) and not (by ~= "" and BW:IsOfficer(by)) then return end
    local g = BW:GuildDB()
    if not g then return end
    if g.rankcfg and u <= (g.rankcfg.u or 0) then return end
    local cfg = RS:Import(Unpack(text))
    if not cfg then return end
    cfg.u, cfg.by = u, by
    g.rankcfg = cfg
    RS:Apply(cfg)
end)

function RS:OnShare(requester)
    if not requester then return end
    local g = BW:GuildDB()
    local cfg = g and g.rankcfg
    if cfg and (cfg.u or 0) > 0 then
        BW:ScheduleRelay("RC", "", cfg.u, function()
            BW.Comm:Send("RC", Message(cfg))
        end)
    end
end

---------------------------------------------------------------------------
-- Export / import (plain text, easy to read and edit)
--   BorderWatch ranks v1
--   rank: Grunt | next: Scout, Mystic, Raider
--   rank: Scout | classes: HUNTER, ROGUE
--   rank: Warlord | officer
--   req: joined 7 | 1 week of guild membership
--   req: check discord | Joined the guild Discord
-- "req:" lines belong to the "rank:" line above them.
---------------------------------------------------------------------------
local function Amount(req)
    if req.type == "check" then return req.key or RS.KeyFor(req.label) end
    return tostring(req.days or req.count or 0)
end

function RS:Export(cfg)
    local lines = { RS.HEADER }
    local listed = {}
    local function Rank(name)
        if listed[name] then return end
        listed[name] = true
        local r = cfg.ranks and cfg.ranks[name] or {}
        local parts = { "rank: " .. name }
        if Has(cfg.officers or {}, name) then parts[#parts + 1] = "officer" end
        if r.next and #r.next > 0 then parts[#parts + 1] = "next: " .. table.concat(r.next, ", ") end
        if r.classes and #r.classes > 0 then parts[#parts + 1] = "classes: " .. table.concat(r.classes, ", ") end
        lines[#lines + 1] = table.concat(parts, " | ")
        for _, req in ipairs(r.reqs or {}) do
            lines[#lines + 1] = "req: " .. req.type .. " " .. Amount(req) .. " | " .. (req.label or "")
        end
    end
    for _, name in ipairs(cfg.order or {}) do Rank(name) end
    local rest = {}
    for name in pairs(cfg.ranks or {}) do if not listed[name] then rest[#rest + 1] = name end end
    table.sort(rest)
    for _, name in ipairs(rest) do Rank(name) end
    return table.concat(lines, "\n")
end

local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function List(s)
    local out = {}
    for part in tostring(s or ""):gmatch("[^,]+") do
        part = Trim(part)
        if part ~= "" then out[#out + 1] = part end
    end
    return out
end

-- Returns a setup, or nil and what's wrong.
function RS:Import(text)
    text = tostring(text or ""):gsub("\r", "")
    local cfg = { order = {}, officers = {}, ranks = {}, u = 0 }
    local current, n, sawHeader = nil, 0, false
    for raw in (text .. "\n"):gmatch("(.-)\n") do
        n = n + 1
        local line = Trim(raw)
        if line == RS.HEADER then
            sawHeader = true
        elseif line ~= "" and not line:match("^#") then
            local kind, rest = line:match("^(%a+):%s*(.*)$")
            kind = kind and kind:lower()
            if kind == "rank" then
                local fields = {}
                for part in (rest .. "|"):gmatch("(.-)|") do fields[#fields + 1] = Trim(part) end
                local name = RS.CleanText(fields[1], 40)
                if name == "" then return nil, "Line " .. n .. ": a rank needs a name." end
                if cfg.ranks[name] then return nil, "Line " .. n .. ": " .. name .. " is listed twice." end
                local r = { next = {}, classes = {}, reqs = {} }
                for i = 2, #fields do
                    local f = fields[i]
                    local key, val = f:match("^(%a+):%s*(.*)$")
                    key = key and key:lower()
                    if f:lower() == "officer" then
                        cfg.officers[#cfg.officers + 1] = name
                    elseif key == "next" then
                        for _, x in ipairs(List(val)) do r.next[#r.next + 1] = RS.CleanText(x, 40) end
                    elseif key == "classes" then
                        for _, x in ipairs(List(val)) do
                            x = x:upper()
                            if Has(RS.CLASSES, x) then r.classes[#r.classes + 1] = x end
                        end
                    end
                end
                cfg.ranks[name] = r
                cfg.order[#cfg.order + 1] = name
                current = r
            elseif kind == "req" then
                if not current then return nil, "Line " .. n .. ": a requirement before any rank." end
                local head, label = rest:match("^(.-)|(.*)$")
                head, label = Trim(head or rest), RS.CleanText(label or "", 80)
                local typ, amount = head:match("^(%a+)%s*(%S*)$")
                typ = typ and typ:lower()
                if not typ or not Has(RS.TYPES, typ) then
                    return nil, "Line " .. n .. ": unknown requirement type \"" .. tostring(typ or head) .. "\"."
                end
                local req = { type = typ, label = label }
                if typ == "check" then
                    req.key = amount ~= "" and RS.KeyFor(amount) or RS.KeyFor(label)
                else
                    local v = tonumber(amount)
                    if not v or v < 0 then return nil, "Line " .. n .. ": " .. typ .. " needs a number." end
                    if typ == "joined" or typ == "days" then req.days = math.floor(v) else req.count = math.floor(v) end
                end
                if req.label == "" then
                    local amt = req.days or req.count
                    req.label = RS.TYPE_LABEL[typ] .. (amt and (": " .. amt) or "")
                end
                table.insert(current.reqs, req)
            else
                return nil, "Line " .. n .. ": expected \"rank:\" or \"req:\"."
            end
        end
    end
    if not sawHeader then return nil, "This doesn't look like a Border Watch rank setup (missing \"" .. RS.HEADER .. "\")." end
    if #cfg.order == 0 then return nil, "No ranks found." end
    return cfg
end

---------------------------------------------------------------------------
-- Startup: use the example until the guild's ranks are known, then the
-- guild's saved setup (or a starting one).
---------------------------------------------------------------------------
RS:Apply({ order = BW.RankPreset.order, officers = BW.RankPreset.officers, ranks = BW.RankPreset.ranks })
BW:Listen("ROSTER_CHANGED", function() if not RS.ready then Init() end end)
function RS:OnLogin()
    C_Timer.After(5, function() if not RS.ready then Init() end end)
end
