-- Border Watch: profession sharing ("who can craft X?")
local _, BW = ...
local P = BW:NewModule("Professions")

---------------------------------------------------------------------------
-- Recipe names (recipe IDs are spell IDs on the modern client)
---------------------------------------------------------------------------
local names, lowerNames = {}, {}
function P.RecipeName(id)
    local n = names[id]
    if n == nil then
        n = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id))
            or (GetSpellInfo and GetSpellInfo(id)) or false
        names[id] = n
        if n then lowerNames[id] = n:lower() end
    end
    return n or ("Recipe #" .. id)
end

local function LowerName(id)
    P.RecipeName(id)
    return lowerNames[id] or ""
end

---------------------------------------------------------------------------
-- Encoding:  owner;time;Prof~skill~max~id,id,id~tradelink;Prof~...
-- tradelink is the inside of the profession's chat link (trade:...), so
-- guildmates can open your profession window like a link in chat.
---------------------------------------------------------------------------
function P.Encode(owner, e)
    local out = { owner, BW.ToB36(e.t) }
    for name, p in pairs(e.list) do
        local ids = {}
        for i, id in ipairs(p.recipes or {}) do ids[i] = BW.ToB36(id) end
        local link = (p.link or ""):gsub("[~;,|]", "")
        out[#out + 1] = BW.Clean(name) .. "~" .. (p.skill or 0) .. "~" .. (p.max or 0) .. "~" .. table.concat(ids, ",") .. "~" .. link
    end
    return table.concat(out, ";")
end

function P.Decode(data)
    local parts = BW.Split(data, ";")
    local owner = parts[1]
    if not owner or owner == "" then return nil end
    local e = { t = BW.FromB36(parts[2]) or 0, list = {} }
    for i = 3, #parts do
        local f = BW.Split(parts[i], "~")
        local name = f[1]
        if name and name ~= "" then
            local rec = {}
            for s in (f[4] or ""):gmatch("[^,]+") do
                local n = BW.FromB36(s)
                if n then rec[#rec + 1] = n end
            end
            e.list[name] = { skill = tonumber(f[2]) or 0, max = tonumber(f[3]) or 0, recipes = rec,
                link = (f[5] or "") ~= "" and f[5] or nil }
        end
    end
    return owner, e
end

---------------------------------------------------------------------------
-- Scanning your own professions
---------------------------------------------------------------------------
function P:MyEntry()
    local g = BW:GuildDB()
    if not g then return nil end
    local me = BW:Me()
    g.profs[me] = g.profs[me] or { t = 0, list = {} }
    return g.profs[me]
end

function P:Changed(e)
    e.t = time()
    BW:Fire("PROFS_CHANGED")
    BW:Debounce("profshare", 5, function() P:ShareMine() end)
end

-- Skill levels for every profession (works without opening anything).
function P:ScanSkills()
    local e = self:MyEntry()
    if not e or not GetProfessions then return end
    local seen, any, changed = {}, false, false
    local p1, p2, arch, fish, cook = GetProfessions()
    for _, idx in pairs({ p1, p2, arch, fish, cook }) do
        local name, _, skill, max = GetProfessionInfo(idx)
        if name then
            any = true
            seen[name] = true
            local p = e.list[name]
            if not p then
                p = { recipes = {} }
                e.list[name] = p
                changed = true
            end
            if p.skill ~= skill or p.max ~= max then
                p.skill, p.max = skill, max
                changed = true
            end
        end
    end
    if any then -- forget professions you've dropped
        for name in pairs(e.list) do
            if not seen[name] then
                e.list[name] = nil
                changed = true
            end
        end
    end
    if changed then self:Changed(e) end
end

-- Full recipe list for whichever profession window you have open.
function P:ScanTradeSkill()
    local T = C_TradeSkillUI
    if not T or not T.GetAllRecipeIDs then return end
    if (T.IsTradeSkillLinked and T.IsTradeSkillLinked())
        or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
        or (T.IsNPCCrafting and T.IsNPCCrafting()) then
        return -- someone else's profession, not ours
    end
    local info = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
    local name = info and info.professionName
    if not name or name == "" then return end
    local e = self:MyEntry()
    if not e then return end

    local ids = {}
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local r = T.GetRecipeInfo(id)
        if r and r.learned then ids[#ids + 1] = id end
    end
    if #ids == 0 then return end -- list hasn't loaded yet
    table.sort(ids)

    local p = e.list[name] or { recipes = {} }
    e.list[name] = p
    local child = T.GetChildProfessionInfo and T.GetChildProfessionInfo()
    if child and (child.skillLevel or 0) > 0 then
        p.skill, p.max = child.skillLevel, child.maxSkillLevel
    elseif (info.skillLevel or 0) > 0 then
        p.skill, p.max = info.skillLevel, info.maxSkillLevel
    end
    local link = T.GetTradeSkillListLink and T.GetTradeSkillListLink()
    link = link and link:match("|H(trade:[^|]+)|h")
    if table.concat(ids, ",") ~= table.concat(p.recipes or {}, ",") or (link and link ~= p.link) then
        p.recipes = ids
        p.link = link or p.link
        self:Changed(e)
    end
end

function P:ShareMine()
    local e = self:MyEntry()
    if e and next(e.list) then
        BW.Comm:Send("P", P.Encode(BW:Me(), e))
    end
end

-- Answer a hello: our own data right away, offline members' data as relays.
function P:OnShare(requester)
    local g = BW:GuildDB()
    if not g then return end
    local me = BW:Me()
    for owner, e in pairs(g.profs) do
        if owner == me then
            self:ShareMine()
        elseif requester and owner ~= requester and not BW:IsOnline(owner) and next(e.list) then
            BW:ScheduleRelay("P", owner, e.t, function()
                BW.Comm:Send("P", P.Encode(owner, e))
            end)
        end
    end
end

BW.Comm:Register("P", function(sender, data)
    local owner, e = P.Decode(data)
    owner = BW:NormalizeName(owner)
    if not owner or owner == BW:Me() then return end
    BW:SawData("P", owner, e.t)
    local g = BW:GuildDB()
    if not g then return end
    local old = g.profs[owner]
    if not old or e.t > (old.t or 0) then
        g.profs[owner] = e
        BW:Fire("PROFS_CHANGED")
    end
end)

---------------------------------------------------------------------------
-- Search (used by the UI)
---------------------------------------------------------------------------
-- Returns a list of profession groups, sorted by name:
--   { prof = "Alchemy", entries = { ... } }
-- With no query, entries are members ({ who, skill, max, recipes, t }), best skill first.
-- With a query, entries are matching recipes ({ id, name, crafters = {...} }).
function P:Search(query)
    local g = BW:GuildDB()
    local groups, byProf = {}, {}
    if not g then return groups, "members" end
    query = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local function Group(prof)
        local grp = byProf[prof]
        if not grp then
            grp = { prof = prof, entries = {}, byId = {} }
            byProf[prof] = grp
            groups[#groups + 1] = grp
        end
        return grp
    end

    if query == "" then
        for who, e in pairs(g.profs) do
            for prof, p in pairs(e.list) do
                table.insert(Group(prof).entries, {
                    who = who, skill = p.skill or 0, max = p.max or 0, recipes = #(p.recipes or {}), t = e.t,
                    recipeIDs = p.recipes or {}, link = p.link,
                })
            end
        end
        for _, grp in ipairs(groups) do
            table.sort(grp.entries, function(a, b)
                if a.skill ~= b.skill then return a.skill > b.skill end
                return a.who < b.who
            end)
        end
    else
        for who, e in pairs(g.profs) do
            for prof, p in pairs(e.list) do
                local profMatch = prof:lower():find(query, 1, true)
                for _, id in ipairs(p.recipes or {}) do
                    if profMatch or LowerName(id):find(query, 1, true) then
                        local grp = Group(prof)
                        local r = grp.byId[id]
                        if not r then
                            r = { id = id, name = P.RecipeName(id), crafters = {} }
                            grp.byId[id] = r
                            grp.entries[#grp.entries + 1] = r
                        end
                        table.insert(r.crafters, who)
                    end
                end
            end
        end
        for _, grp in ipairs(groups) do
            for _, r in ipairs(grp.entries) do
                table.sort(r.crafters, function(a, b) -- online people first
                    local ao, bo = BW:IsOnline(a) and 1 or 0, BW:IsOnline(b) and 1 or 0
                    if ao ~= bo then return ao > bo end
                    return a < b
                end)
            end
            table.sort(grp.entries, function(a, b) return a.name < b.name end)
        end
    end
    table.sort(groups, function(a, b) return a.prof < b.prof end)
    return groups, query == "" and "members" or "recipes"
end

local SECONDARY = { ["Cooking"] = true, ["First Aid"] = true, ["Fishing"] = true, ["Archaeology"] = true }

local ICONS = {
    ["Alchemy"] = "Interface\\Icons\\Trade_Alchemy",
    ["Blacksmithing"] = "Interface\\Icons\\Trade_BlackSmithing",
    ["Enchanting"] = "Interface\\Icons\\Trade_Engraving",
    ["Engineering"] = "Interface\\Icons\\Trade_Engineering",
    ["Herbalism"] = "Interface\\Icons\\Spell_Nature_NatureTouchGrow",
    ["Leatherworking"] = "Interface\\Icons\\Trade_LeatherWorking",
    ["Mining"] = "Interface\\Icons\\Trade_Mining",
    ["Skinning"] = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
    ["Tailoring"] = "Interface\\Icons\\Trade_Tailoring",
    ["Jewelcrafting"] = "Interface\\Icons\\INV_Misc_Gem_01",
    ["Inscription"] = "Interface\\Icons\\INV_Inscription_Tradeskill01",
    ["Cooking"] = "Interface\\Icons\\INV_Misc_Food_15",
    ["First Aid"] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
    ["Fishing"] = "Interface\\Icons\\Trade_Fishing",
    ["Archaeology"] = "Interface\\Icons\\Trade_Archaeology",
}
function P.ProfIcon(prof)
    return ICONS[prof] or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- Crafting vs gathering. Fishing and First Aid are left out of the
-- profession views to save space (recipe search still finds them).
local GATHERING = { ["Herbalism"] = true, ["Mining"] = true, ["Skinning"] = true, ["Archaeology"] = true }
local HIDDEN = { ["Fishing"] = true, ["First Aid"] = true }
function P.Category(prof)
    if HIDDEN[prof] then return "hidden" end
    return GATHERING[prof] and "gathering" or "crafting"
end
function P.IsHidden(prof) return HIDDEN[prof] == true end

local SHORT = {
    ["Blacksmithing"] = "Blacksmith", ["Leatherworking"] = "Leather", ["Engineering"] = "Engineer",
    ["Enchanting"] = "Enchant", ["Tailoring"] = "Tailor", ["Jewelcrafting"] = "Jewelcraft",
    ["Inscription"] = "Scribe", ["Herbalism"] = "Herbalism", ["Archaeology"] = "Archaeo",
}
function P.ShortName(prof) return SHORT[prof] or prof end

-- Tiles for the icon view: the classic set (empty ones show greyed out)
-- plus anything else someone in the guild has, crafting first.
local CLASSIC_CRAFT = { "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "Leatherworking", "Tailoring" }
local CLASSIC_GATHER = { "Herbalism", "Mining", "Skinning" }
function P.IconLists(groups)
    local craft, gather, seen = {}, {}, {}
    for _, p in ipairs(CLASSIC_CRAFT) do craft[#craft + 1] = p; seen[p] = true end
    for _, p in ipairs(CLASSIC_GATHER) do gather[#gather + 1] = p; seen[p] = true end
    for _, grp in ipairs(groups or {}) do
        local cat = P.Category(grp.prof)
        if not seen[grp.prof] and cat ~= "hidden" then
            seen[grp.prof] = true
            if cat == "gathering" then gather[#gather + 1] = grp.prof else craft[#craft + 1] = grp.prof end
        end
    end
    table.sort(craft)
    table.sort(gather)
    return craft, gather
end
function P.IsSecondary(prof)
    return SECONDARY[prof] == true
end

-- Numbers for the tiles at the top of the Professions tab.
function P:Stats()
    local st = { crafters = 0, online = 0, professions = 0, recipes = 0, mine = {} }
    local g = BW:GuildDB()
    if not g then return st end
    local profs, recipes = {}, {}
    for who, e in pairs(g.profs) do
        if next(e.list) then
            st.crafters = st.crafters + 1
            if BW:IsOnline(who) or who == BW:Me() then st.online = st.online + 1 end
        end
        for name, p in pairs(e.list) do
            profs[name] = true
            for _, id in ipairs(p.recipes or {}) do recipes[id] = true end
        end
    end
    for _ in pairs(profs) do st.professions = st.professions + 1 end
    for _ in pairs(recipes) do st.recipes = st.recipes + 1 end
    local me = g.profs[BW:Me()]
    for name, p in pairs(me and me.list or {}) do
        st.mine[#st.mine + 1] = { name = name, recipes = #(p.recipes or {}), skill = p.skill or 0 }
    end
    table.sort(st.mine, function(a, b) return a.name < b.name end)
    return st
end

-- The best member of each crafting profession (highest skill, then most
-- recipes). Gathering and the hidden ones are left out. Sorted by profession.
function P:TopCrafters()
    local g = BW:GuildDB()
    local best = {}
    for who, e in pairs(g and g.profs or {}) do
        for prof, p in pairs(e.list) do
            if P.Category(prof) == "crafting" then -- gathering doesn't make anything to ask for
                local skill, n = p.skill or 0, #(p.recipes or {})
                local b = best[prof]
                if not b or skill > b.skill or (skill == b.skill and n > b.recipes) then
                    best[prof] = { prof = prof, who = who, skill = skill, max = p.max or 0, recipes = n }
                end
            end
        end
    end
    local list = {}
    for _, b in pairs(best) do list[#list + 1] = b end
    table.sort(list, function(a, b) return a.prof < b.prof end)
    return list
end

-- Open someone's profession window the same way clicking their link in chat would.
function P.OpenLink(who, prof, payload)
    if not payload then return false end
    local text = "[" .. BW:Short(who) .. ": " .. prof .. "]"
    local full = "|cffffd000|H" .. payload .. "|h" .. text .. "|h|r"
    local ok = pcall(SetItemRef, payload, full, "LeftButton")
    if not ok then BW:Print("Couldn't open that profession. Ask " .. BW:Short(who) .. " to link it in chat.") end
    return ok
end

function P.RecipeIcon(id)
    return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function QueueTradeScan()
    BW:Debounce("tradescan", 1.5, function() P:ScanTradeSkill() end)
end
BW:On("TRADE_SKILL_SHOW", QueueTradeScan)
BW:On("TRADE_SKILL_LIST_UPDATE", QueueTradeScan)
BW:On("NEW_RECIPE_LEARNED", QueueTradeScan)
BW:On("SKILL_LINES_CHANGED", function()
    BW:Debounce("skillscan", 2, function() P:ScanSkills() end)
end)

function P:OnLogin()
    C_Timer.After(6, function() P:ScanSkills() end)
end
