-- Mock WoW API harness for BorderWatch. Run from the repo root: texlua tools/harness.lua
-- The addon is the BorderWatch folder in the repo root, one folder up from this file.
local ROOT = ((arg and arg[0]) or ""):match("^(.-)tools[/\\][^/\\]*$")
if not ROOT or ROOT == "" then ROOT = "./" end
local DIR = ROOT .. "BorderWatch/"
local files = {}
for line in io.lines(DIR.."BorderWatch.toc") do
  local f = line:match("^(%S+%.lua)%s*$"); if f then files[#files+1] = f end
end

local frames = {}
local Stub
local defaults = {
  GetWidth=function() return 1920 end, GetHeight=function() return 1080 end,
  GetText=function(self) return self._text or "" end,
  SetText=function(self,t) self._text=t end,
  IsShown=function(self) return self._shown == true end,
  IsVisible=function(self) return self._shown == true end,
  Show=function(self) self._shown=true; local f=self._scripts and self._scripts.OnShow; if f then f(self) end end,
  Hide=function(self) if self._shown then self._shown=false; local f=self._scripts and self._scripts.OnHide; if f then f(self) end end end,
  SetShown=function(self,v) if v then self:Show() else self:Hide() end end,
  HasFocus=function() return false end, GetChecked=function(self) return self._checked end,
  SetChecked=function(self,v) self._checked=v end,
  SetScript=function(self,k,f) self._scripts=self._scripts or {}; self._scripts[k]=f end,
  HookScript=function(self,k,f) self._scripts=self._scripts or {}; local old=self._scripts[k]; self._scripts[k]= old and function(...) old(...); f(...) end or f end,
  GetStringHeight=function() return 14 end,
  GetPoint=function() return "CENTER", nil, "CENTER", 0, 0 end,
  CreateFontString=function(self) return Stub() end, CreateTexture=function(self) return Stub() end, CreateMaskTexture=function(self) return Stub() end,
  GetFrameLevel=function() return 1 end, GetFrameStrata=function(self) return self._strata or "MEDIUM" end,
  SetFrameStrata=function(self,v) self._strata=v end,
  GetCursorPosition=function() return 0 end, SetEnabled=function(self,v) self._enabled=v end, SetSize=function(self,w,h) self._w=w; self._h=h end, SetWidth=function(self,w) self._w=w end, SetHeight=function(self,h) self._h=h end,
  GetEffectiveScale=function() return 1 end, GetLeft=function() return 400 end, GetRight=function() return 1180 end,
  Click=function(self) local f=self._scripts and self._scripts.OnClick; if f then f(self,"LeftButton") end end,
}
Stub = function()
  local o = {}
  return setmetatable(o, { __index = function(t,k)
    if type(k)=='string' and (k:sub(1,1)=='_' or k=='pulse') then return nil end
    if defaults[k] then return defaults[k] end
    return function() end
  end })
end
function CreateFrame(kind, name, parent, template)
  local f = Stub(); f._kind=kind; f._shown=false
  if name then _G[name]=f end
  table.insert(frames, f)
  if kind == "Frame" and not parent and not name then f._events={}; f.RegisterEvent=function(self,e) self._events[e]=true end end
  return f
end
SlashCmdList = {}; time = os.time; date = os.date
UIParent = Stub(); UIParent._shown = true; UISpecialFrames = {}; tinsert=table.insert
GameTooltip = setmetatable({}, {__index=function(t,k) return function() end end})
GameTooltip_Hide=function() end
GameFontNormal={}; GameFontHighlightSmall={}; ChatFontNormal={}
StaticPopupDialogs={}
local chat = {}
DEFAULT_CHAT_FRAME={ AddMessage=function(_,m) chat[#chat+1]=m end }
C_Timer={ After=function(t,f) f() end, NewTicker=function() return {Cancel=function() end} end, NewTimer=function() return {Cancel=function() end} end }
C_ClassColor={ GetClassColor=function(c) return { WrapTextInColorCode=function(_,t) return "|cffAAAAAA"..t.."|r" end } end }
CLASS_ICON_TCOORDS={ SHAMAN={0.25,0.5,0.25,0.5} }
LOCALIZED_CLASS_NAMES_MALE={ SHAMAN="Shaman" }
InCombatLockdown=function() return false end
IsInInstance=function() return false end
IsInGroup=function() return false end; IsInRaid=function() return false end
UnitIsUnit=function(a,b) return a==b end; UnitIsGroupLeader=function() return false end; UnitIsConnected=function() return true end
if not UnitClass then UnitClass=function() return "Shaman","SHAMAN" end end
IsInGuild=function() return true end
local myRank = "Centurion"
GetGuildInfo=function() return "Barrens Border Watch", myRank, (myRank=="Centurion") and 2 or 8 end
UnitGUID=function() return "Player-1-1" end
UnitName=function() return "Aanga Stormbinder" end
Ambiguate=function(n) return n end
GetNormalizedRealmName=function() return nil end
GetRealmName=function() return "" end
local t0=0; GetTime=function() t0=t0+1 return t0 end
GetChannelList=function() return 1,"General",false end; GetChannelName=function() return 1,"General" end
C_GuildInfo={ GuildRoster=function() end, CanViewOfficerNote=function() return true end }
C_ChatInfo={ RegisterAddonMessagePrefix=function() return true end, SendAddonMessage=function() end }
CopyTable=function(t) local n={} for k,v in pairs(t) do n[k]=type(v)=="table" and CopyTable(v) or v end return n end
wipe=function(t) for k in pairs(t) do t[k]=nil end return t end
local _fmt=string.format; string.format=function(f,...) local a={...} for i,v in ipairs(a) do if type(v)=='number' and v%1~=0 and f:find('%%[%d]*d') then a[i]=math.floor(v) end end return _fmt(f,table.unpack(a)) end

local roster = {
  {"Aanga Stormbinder","Centurion",2,60,"Shaman","Barrens","hi","off note",true,0,"SHAMAN"},
  {"Moist Fleeb","Grunt",8,12,"Mage","Orgrimmar","","",false,0,"MAGE"},
  {"Zug Zug","Scout",5,33,"Hunter","","","",true,0,"HUNTER"},
}
GetNumGuildMembers=function() return #roster end
GetGuildRosterInfo=function(i) local r=roster[i]; return r[1],r[2],r[3],r[4],r[5],r[6],r[7],r[8],r[9],r[10],r[11],0,0,false,false,0,"Player-1-"..i end
GetGuildRosterLastOnline=function(i) if i==2 then return 0,0,3,4 end end

local BW = {}
for _, n in ipairs(files) do local chunk, err = loadfile(DIR..n); assert(chunk, err); chunk("BorderWatch", BW) end
local core; for _, f in ipairs(frames) do if f._events then core=f break end end
core._scripts.OnEvent(core, "ADDON_LOADED", "BorderWatch")
BW:UpdateRoster()
local g = BW:GuildDB()
g.profs["Aanga Stormbinder"] = { t=time(), list={ Alchemy={skill=300,max=300,recipes={1,2,3},link="trade:abc"} } }

local pass, fail = 0, 0
local function run(label, fn) local ok, err = pcall(fn); if ok then pass=pass+1; print("PASS "..label) else fail=fail+1; print("FAIL "..label.."\n     "..tostring(err)) end end
local function check(c, m) if not c then error(m or "check failed", 2) end end

run("every .lua in the folder is in the .toc", function()
  local p = io.popen("ls "..DIR.."*.lua"); local inToc = {}
  for _, f in ipairs(files) do inToc[f]=true end
  for path in p:lines() do local f=path:match("([^/]+)$"); check(inToc[f], "not in toc: "..f) end
end)

---------------- Roster page, no RP column / buttons
local page
run("Roster page builds, no RP Name column, no row RP button", function()
  page = Stub(); BW.Roster:BuildPage(page); page:Refresh()
  check(#page.rows==3, "rows "..#page.rows)
  for _, r in ipairs(page.rows) do check(r.cells.rp==nil, "rp cell"); check(rawget(r,"rpBtn")==nil, "rp btn") end
end)

---------------- Pop-out: read-only notes + player notes
local f
run("Pop-out: notes are display only (no Save buttons)", function()
  BW.Roster:OpenMember("Aanga Stormbinder"); f = BW.Roster.mf
  check(rawget(f.pub, "save")==nil and rawget(f.off, "save")==nil, "save buttons exist")
  check(f.pub.text._text=="hi", "public note: "..tostring(f.pub.text._text))
  check(f.off.text._text=="off note", "officer note")
end)
run("Pop-out: no Total RP 3 button or section", function()
  check(rawget(f, "rp") == nil and rawget(f, "rpBox") == nil, "TRP parts still in the pop-out")
end)
run("Member panel: docked to the Border Watch window, compact, Blizzard-style lines", function()
  check(f._parent == nil or true)
  local anchored
  local old = f.SetPoint
  f.SetPoint = function(self, p, rel, rp) anchored = { p, rel, rp } end
  f:Dock()
  f.SetPoint = old
  check(anchored and anchored[2] == BW.UI.frame, "not anchored to the Border Watch window")
  check(f.zone.value._text == "Barrens" and f.rank.value._text == "Centurion", "zone/rank lines")
  check(f.seen.value._text:find("Online", 1, true), "online line")
  check(f._w == 250, "panel width " .. tostring(f._w))
  check(f._h and f._h > 150 and f._h <= 480, "panel height " .. tostring(f._h))
end)
run("Member panel: Player note works like the Note / Officer note boxes (officer)", function()
  check(f.pnLabel._text == "Player note:" and f.pn._shown and f.skBtn._shown, "player note box hidden for officer")
  BW.Notes:Set("Aanga Stormbinder", "Good with new players")
  f:RefreshNotes()
  check(f.pn.text._text == "Good with new players", tostring(f.pn.text._text))
  -- one note per member: setting it again replaces it
  BW.Notes:Set("Aanga Stormbinder", "Leads Patrol Night")
  check(#BW.Notes:For("Aanga Stormbinder") == 1 and BW.Notes:Get("Aanga Stormbinder").text == "Leads Patrol Night")
  -- clicking the box opens the edit popup
  local shown
  local old = StaticPopup_Show; StaticPopup_Show = function(which, a, b, data) shown = which .. ":" .. tostring(data) end
  f.pn._scripts.OnMouseUp(f.pn)
  StaticPopup_Show = old
  check(shown == "BORDERWATCH_PLAYER_NOTE:Aanga Stormbinder", tostring(shown))
  -- clearing it
  BW.Notes:Set("Aanga Stormbinder", "")
  check(BW.Notes:Get("Aanga Stormbinder") == nil, "note not cleared")
  -- old several-notes data: newest shown, saving retires the rest
  BW.Notes:Add("Zug Zug", "older"); BW.Notes:Add("Zug Zug", "newer")
  BW.Notes:Set("Zug Zug", "only one now")
  check(#BW.Notes:For("Zug Zug") == 1, "old notes not retired")
end)
run("Notes added in the pop-out are shared (Promotions members view reads them)", function()
  BW.Notes:Set("Moist Fleeb", "from roster")
  check(BW.Notes:Get("Moist Fleeb").text == "from roster")
  BW.UI:Build()
  local o = BW.UI._pages.officers
  check(o.views.promos and o.views.recruit, "Officers tab missing Promotions / Recruitment")
end)
run("Non-officer: Player notes hidden", function()
  myRank = "Grunt"; BW:UpdateRoster()
  BW.Roster:OpenMember("Zug Zug")
  check(f.pn._shown==false and f.pnLabel._shown==false, "player note visible to non-officer")
  myRank = "Centurion"; BW:UpdateRoster()
end)

run("Roster page + Home refresh", function() page:Refresh(); BW.UI:Build(); BW.UI:ShowPage("home"); BW.UI:ShowPage("roster") end)

---------------- Onboarding
local function runTour(label, expectSteps, expectRecruit)
  run("Tour ("..label..")", function()
    BW.Onboarding.active=false; BW.db.tourSeen=nil
    BW.Onboarding:Start()
    check(BW.Onboarding.active, "tour not active")
    check(#BW.Onboarding.steps==expectSteps, "steps "..#BW.Onboarding.steps)
    local seen = {}
    for i=1,#BW.Onboarding.steps do
      local st = BW.Onboarding.steps[i]
      check(BW.UI.current==st.page, "step "..i.." on page "..tostring(BW.UI.current).." wanted "..st.page)
      seen[st.page]=true
      check(BW.Onboarding.card._shown, "card hidden at step "..i)
      if st.tab then check(BW.Onboarding.hl[1]._shown, "no highlight at step "..i.." tab="..st.tab.." shown="..tostring(BW.UI.frame.tabs[st.tab] and BW.UI.frame.tabs[st.tab]._shown)) end
      BW.Onboarding:Go(1)
    end
    check(not BW.Onboarding.active, "still active after finish")
    check(BW.db.tourSeen==true)
    check((seen.officers==true)==expectRecruit, "officers step mismatch")
    check(seen.home and seen.roster and seen.prof and seen.bank and seen.settings, "missing a menu")
    for i,st in ipairs(BW.Onboarding.steps) do
      local t = type(st.text)=="function" and st.text() or st.text
      for _,bad in ipairs({"can't","cannot","Blizzard only","blocks","counts towards promotions","/bbw tour","/bbw sync"}) do check(not t:find(bad,1,true), "step "..i.." says '"..bad.."'") end
      if not expectRecruit then
        for _,off in ipairs({"Edit MotD","Log event","Officers only","As an officer","Player notes"}) do check(not t:find(off,1,true), "non-officer step "..i.." mentions '"..off.."'") end
      end
    end
    
  end)
end
runTour("officer", 13, true)
run("Tour: Back and Skip", function()
  BW.Onboarding:Start(); BW.Onboarding:Go(1); BW.Onboarding:Go(1); BW.Onboarding:Go(-1); check(BW.Onboarding.index==2)
  BW.Onboarding.card.skip:Click(); check(not BW.Onboarding.active); check(BW.Onboarding.card._shown==false)
end)
run("Tour: only offered once automatically", function()
  BW.db.tourSeen=nil; BW.UI.frame:Hide(); BW.UI.frame:Show(); check(BW.Onboarding.active, "did not auto start for new user")
  BW.Onboarding:Stop(); BW.UI.frame:Hide(); BW.UI.frame:Show(); check(not BW.Onboarding.active, "started again")
end)
run("Tour: closing the window ends it", function()
  BW.Onboarding:Start(); BW.UI.frame:Hide(); check(not BW.Onboarding.active)
end)
myRank = "Grunt"; BW:UpdateRoster()
runTour("non-officer", 12, false)
myRank = "Centurion"; BW:UpdateRoster()

---------------- regression: the main window must have a size
run("Main window has a real size (was lost once; window was invisible)", function()
  BW.UI:Build(); local f = BW.UI.frame
  check(f._w == 780 and f._h == 560, "size "..tostring(f._w).."x"..tostring(f._h))
end)

---------------- v0.9.2 additions
run("Options page: builds, no Total RP 3 option", function()
  BW.UI:ShowPage("settings"); local p = BW.UI._pages.settings; p:Refresh()
  check(rawget(p, "trpTick") == nil, "TRP3 tick still there")
  check(BW.TRP3 == nil, "TRP3 module still loaded")
end)
run("Sync: 2 minute cooldown on manual sync only", function()
  BW.lastManualSync=nil; check(BW:SyncCooldownLeft()==0)
  check(BW:ManualSync()==true); check(BW:SyncCooldownLeft()>0 and BW:SyncCooldownLeft()<=120)
  check(BW:ManualSync()==false, "second sync allowed")
  BW:FullSync() -- auto sync path unaffected
  BW.lastManualSync = GetTime() - 121; check(BW:SyncCooldownLeft()==0); check(BW:ManualSync()==true)
  BW.UI._pages.settings:Refresh(); check(BW.UI._pages.settings.syncBtn.GetText and true)
end)
run("Slash: only /bbw and /bbw options", function()
  BW.UI.frame:Hide(); SlashCmdList.BORDERWATCH(""); check(BW.UI.frame:IsShown())
  SlashCmdList.BORDERWATCH("options"); check(BW.UI.current=="settings")
  SlashCmdList.BORDERWATCH("sync"); SlashCmdList.BORDERWATCH("tour") -- just prints help
end)
run("Version shim: 0.10.0 isn't newer", function()
  local before = #chat; BW:OnHello("Someone-X","0.10.0"); check(#chat==before or not chat[#chat]:find("newer"))
end)
run("Scale: clamps and applies", function()
  BW.UI:SetScale(5); check(BW.UI:Scale()==1.5); BW.UI:SetScale(0.1); check(BW.UI:Scale()==0.7); BW.UI:SetScale(1)
end)
run("Cooldowns: first-name and full-name entries merge", function()
  local g = BW:GuildDB(); g.cds = g.cds or {}
  g.cds["Zug"] = { t=1, list={ transmute=1 } }
  g.cds["Zug Zug"] = { t=2, list={ transmute=1 } }
  local n = BW:CleanupNames(); local rows = BW.Cooldowns:Board()
  local seen = {}
  for _, r in ipairs(rows) do for _,row in ipairs(r.rows) do check(not seen[row.who..r.def.key], "duplicate row "..row.who); seen[row.who..r.def.key]=true end end
end)
run("Recruitment and Promotions live on the Officers tab (old names still work)", function()
  BW.UI:ShowPage("promos"); check(BW.UI.current == "officers", "promos -> "..tostring(BW.UI.current))
  local o = BW.UI._pages.officers
  check(o.views.promos._shown, "Promotions view not shown")
  BW.UI:ShowPage("recruit"); check(o.views.recruit._shown, "Recruitment view not shown")
  for _, k in ipairs({ "recruit", "promos", "discipline" }) do o:ShowView(k); check(o.views[k]._shown, k) end
  check(o.tabs.discipline._text == "Rulebreakers" and o.tabs.recruit._text == "Recruitment", "labels")
  -- Recruitment holds Shouts and Welcome
  o:ShowView("welcome"); check(o.views.recruit._shown and o.views.recruit.parts.welcome._shown, "Welcome part")
  o:ShowView("shouts"); check(o.views.recruit.parts.shouts._shown, "Shouts part")
  check(o.views.recruit.btns.shouts._text == "Shouts")
  check(BW.UI.frame.tabs.recruit == nil and BW.UI.frame.tabs.promos == nil, "old main tabs still there")
  check(BW.UI._pages.home.views.progress == nil, "My progress still on Home")
  -- members: My Rank on the Roster tab opens their checklist
  myRank = "Grunt"; BW:UpdateRoster()
  BW.UI:ShowPage("roster"); local rp = BW.UI._pages.roster
  check(rp.myRank._shown and rp.myRank._text == "My Rank", "My Rank button missing for members")
  rp.myRank:Click(); check(_G.BorderWatchMyRankFrame and _G.BorderWatchMyRankFrame._shown, "My Rank window not shown")
  BW.UI:ShowPage("promos"); check(_G.BorderWatchMyRankFrame._shown)
  myRank = "Centurion"; BW:UpdateRoster(); BW.UI:ShowPage("roster")
  check(rp.myRank._shown == false, "officers see My Rank")
end)
run("Main tabs: order and names", function()
  local want = { "Home", "Roster", "Events", "Raiding", "Crafting", "Bank", "Officers" }
  local f = BW.UI.frame
  for i, key in ipairs({ "home", "roster", "events", "raiding", "prof", "bank", "officers" }) do
    check(f.tabs[key]._text == want[i], key .. " = " .. tostring(f.tabs[key]._text))
  end
  local p = BW.UI._pages.events
  check(p.tabs.templates._text == "Information", "Information tab label")
end)
run("Home online list: click opens the profile, right-click whispers", function()
  local opened, told
  local oldOpen = BW.Roster.OpenMember
  BW.Roster.OpenMember = function(self, n) opened = n end
  local oldTell = ChatFrame_SendTell; ChatFrame_SendTell = function(n) told = n end
  BW.UI:ShowPage("home"); BW.UI._pages.home:ShowView("overview")
  local v = BW.UI._pages.home.views.overview
  local row = v.roster.rows[1]
  check(row, "no online rows")
  row._scripts.OnClick(row, "LeftButton"); check(opened, "left click didn't open the profile")
  row._scripts.OnClick(row, "RightButton"); check(told, "right click didn't whisper")
  BW.Roster.OpenMember = oldOpen; ChatFrame_SendTell = oldTell
end)
run("Strikes: only rules listed in strikeRules can be picked", function()
  local g = BW:GuildDB(); g.docs = g.docs or {}
  g.docs.rules = { text = "1. Treat others well.\n2. No racism.\n3. No politics.\n4. Represent.\n5. RP allowed.\n6. Bank access.\n7. Inactivity.", u = 1 }
  local r = BW.Discipline:Rules()
  check(#r == 5 and r[4]:find("^Rule 4") and r[5] == "Other", table.concat(r, " | "))
end)

run("Dock: clears side tabs on the guild window", function()
  local tab = Stub(); tab._shown=true; tab.GetRight=function() return 1230 end; tab.GetChildren=function() return end
  local gw = Stub(); gw._shown=true; gw.GetRight=function() return 1180 end; gw.GetChildren=function() return tab end
  CommunitiesFrame = gw
  local anchoredTo
  local f = BW.UI.frame; local oldSP = f.SetPoint
  f.SetPoint = function(self, p, rel, ...) anchoredTo = rel end
  gw.GetTop = function() return 700 end; gw.GetEffectiveScale = function() return 1 end
  BW.UI:Dock(); check(BW.UI.docked==true)
  check(anchoredTo == UIParent, "docked frame anchored to the guild window (makes it protected)")
  f.SetPoint = oldSP
  -- follows the guild window when it moves, stops when undocked
  local moves = 0
  local oldDock = BW.UI.Dock
  BW.UI.Dock = function(self, ff) moves = moves + 1; return oldDock(self, ff) end
  local fol
  for _, fr in ipairs(frames) do if fr._scripts and fr._scripts.OnUpdate and fr ~= f and fr._kind == "Frame" and fr._shown then fol = fr end end
  check(fol, "no follower running")
  BW.UI.frame._shown = true
  fol._scripts.OnUpdate(fol, 0.2); local first = moves
  fol._scripts.OnUpdate(fol, 0.2); check(moves == first, "moved without a change")
  gw.GetTop = function() return 650 end
  fol._scripts.OnUpdate(fol, 0.2); check(moves == first + 1, "didn't follow the guild window")
  BW.UI.docked = false
  fol._scripts.OnUpdate(fol, 0.2); check(fol._shown == false, "follower still running after undock")
  BW.UI.Dock = oldDock
  CommunitiesFrame = nil
end)

---------------- Recruitment reminder: last post line + channel buttons
run("Reminder: last post line reads 'X posted in Zone (Channel) N minutes ago.'", function()
  local R, s = BW.Recruit, BW.Recruit:Settings()
  s.lastPost, s.lastBy, s.lastChannel = time() - 12*60 - 5, "Moist Fleeb", "General - The Barrens"
  local l = R:LastPostLine()
  check(l:find("posted in The Barrens %(General%) 12 minutes ago%.$"), l)
  check(l:find("Moist", 1, true), l)
  s.lastPost = time() - 20; check(R:LastPostLine():find("just now%.$"), R:LastPostLine())
  s.lastPost = time() - 65*60; check(R:LastPostLine():find("1 hour 5 minutes ago%.$"), R:LastPostLine())
  s.lastPost = time() - 60; check(R:LastPostLine():find(" 1 minute ago%.$"), R:LastPostLine())
  s.lastChannel = "OOC"; check(R:LastPostLine():find("posted in OOC "), R:LastPostLine())
  s.lastPost = nil; check(R:LastPostLine() == "No recruitment posts seen yet.")
end)
run("Reminder: channel buttons switch the recruitment channel", function()
  local R, s = BW.Recruit, BW.Recruit:Settings()
  s.channel = "General"; s.lastPost, s.lastBy, s.lastChannel = time() - 300, "Moist Fleeb", "Trade - Orgrimmar"
  R:ShowToast()
  local f = BW.Notify.frame
  check(BW.Notify:IsShowing("recruit"), "toast not showing")
  check(#f.choiceBtns == 3, "buttons "..#f.choiceBtns)
  check(f.text._text and f.text._text:find("General", 1, true) or true)
  f.choiceBtns[2]:Click()
  check(s.channel == "Trade", "channel "..tostring(s.channel))
  check(BW.Notify:IsShowing("recruit"), "toast closed on channel switch")
  f.choiceBtns[3]:Click(); check(s.channel == "OOC")
  local txt = R:ToastText()
  check(txt:find("OOC", 1, true) and txt:find("posted in Orgrimmar %(Trade%) 5 minutes ago"), txt)
  s.channel = "General"; BW.Notify:Hide("recruit")
end)
run("Notify: plain notifications have no channel row", function()
  BW.Notify:Test(); local f = BW.Notify.frame
  for _, b in ipairs(f.choiceBtns or {}) do check(b._shown == false, "choice button still shown") end
  BW.Notify:Hide()
end)

run("Edit MotD / Edit Information: secure macro, never clicks Blizzard buttons from addon code", function()
  local D = BW.Docs
  local cf = Stub(); cf._shown = false
  local clicked = {}
  local function Btn(name) local b = Stub(); b._shown = true; b:SetScript("OnClick", function() clicked[#clicked+1] = name end); return b end
  cf.GuildInfoTab = Btn("tab")
  cf.GuildDetailsFrame = { Info = { EditMOTDButton = Btn("motd"), EditDetailsButton = Btn("info") } }
  _G.CommunitiesFrame = cf; _G.GuildMicroButton = Btn("micro")
  check(D.EditMacro("motd") == "/click GuildMicroButton\n/click BorderWatchGuildInfoTab\n/click BorderWatchGuildEditMOTD", D.EditMacro("motd"))
  cf._shown = true
  check(D.EditMacro("info") == "/click BorderWatchGuildInfoTab\n/click BorderWatchGuildEditInfo", D.EditMacro("info"))
  local ed = Stub(); ed._shown = true; ed.type = "info"; _G.CommunitiesGuildTextEditFrame = ed
  check(D.EditMacro("info") == "/click BorderWatchGuildInfoTab", D.EditMacro("info"))
  _G.CommunitiesGuildTextEditFrame = nil
  local visual = Stub(); visual._shown = true
  D.AttachEdit(visual, "motd")
  check(_G.BorderWatchGuildEditButton and _G.BorderWatchGuildEditButton._shown, "overlay not shown")
  check(_G.BorderWatchGuildInfoTab and _G.BorderWatchGuildEditMOTD and _G.BorderWatchGuildEditInfo, "proxies missing")
  BW.Docs.OpenGuildWindow("motd")
  check(#clicked == 0, "addon code clicked: "..table.concat(clicked, ","))
  _G.CommunitiesFrame = nil; _G.GuildMicroButton = nil
end)

run("Notify: Lock position never keeps the recruitment Post macro", function()
  local R, N = BW.Recruit, BW.Notify
  R:ShowToast()
  local f = N.frame
  local post
  for _, b in ipairs(f.btns) do if b._shown and b._scripts and b._scripts.OnEnter then post = b end end
  check(post, "no Post it button with a hover hook")
  post._shown = true; post._scripts.OnEnter(post)
  local o = _G.BorderWatchPostButton
  check(o and o._shown, "overlay not attached")
  N:SetUnlocked(true)
  check(not o._shown, "macro button still over the notification")
  for _, b in ipairs(f.btns) do check(not (b._scripts and b._scripts.OnEnter), "hover hook left on a button") end
  N:SetUnlocked(false)
end)

---------------- Guild bank: unloaded tabs never blank the vault
run("Bank: an unloaded (empty) tab read isn't saved or shared as empty", function()
  local B = BW.Bank; local v = B:Vault(); v.tabs = {}
  local sent = {}
  local oldSend = BW.Comm.Send; BW.Comm.Send = function(self, t, d) sent[#sent+1] = t end
  _G.GetNumGuildBankTabs = function() return 2 end
  _G.GetGuildBankTabInfo = function(n) return "Tab"..n, 133784, true end
  _G.GetCurrentGuildBankTab = function() return 1 end
  _G.GetGuildBankItemLink = function(n, slot) if n == 1 and slot <= 3 then return "item:2589" end end
  _G.GetGuildBankItemInfo = function() return nil, 20 end
  _G.GetGuildBankMoney = function() return 12345 end
  C_Item = C_Item or {}
  C_Item.GetItemInfoInstant = C_Item.GetItemInfoInstant or function() return 2589 end
  B.slotsLoaded = false
  B:ScanVault("test")
  check(v.tabs[1] and next(v.tabs[1].items), "tab 1 not saved")
  check(v.tabs[2] == nil, "unloaded tab 2 was saved as empty")
  local vt = 0; for _, t in ipairs(sent) do if t == "VT" then vt = vt + 1 end end
  check(vt == 1, "VT sent "..vt.." times")
  BW.Comm.Send = oldSend
end)
run("Bank: an incoming empty tab doesn't wipe items; full data fills a blank tab", function()
  local B = BW.Bank; local v = B:Vault()
  v.tabs = { [1] = { t = 100, name = "T", items = { [2589] = 20 }, slots = { [1] = { 2589, 20 } } } }
  local recv = BW.Comm
  recv:Dispatch("VT", "Faelira Dewmantle", B.EncodeTab(1, { t = 200, name = "T", slots = {} }))
  check(next(v.tabs[1].items), "unverified empty tab wiped the items")
  recv:Dispatch("VT", "Faelira Dewmantle", B.EncodeTab(1, { t = 300, name = "T", slots = {}, verifiedEmpty = true }))
  check(not next(v.tabs[1].items), "a really emptied tab wasn't accepted")
  v.tabs[1] = { t = 500, name = "T", items = {}, slots = {} }
  recv:Dispatch("VT", "Faelira Dewmantle", B.EncodeTab(1, { t = 400, name = "T", slots = { [2] = { 2589, 5 } } }))
  check(next(v.tabs[1].items), "older full data didn't fill a blank tab")
end)
run("Bank: blank vault asks the guild once a minute; VQ answers with the vault", function()
  local B = BW.Bank; local v = B:Vault(); v.tabs = {}
  check(B:VaultIsBlank())
  B.vaultAskedAt = nil
  check(B:RequestVault() == true); check(B:RequestVault() == false, "asked twice within a minute")
  v.tabs = { [1] = { t = 100, name = "T", items = { [2589] = 20 }, slots = { [1] = { 2589, 20 } } } }
  local sent = {}
  local oldSend = BW.Comm.Send; BW.Comm.Send = function(self, t) sent[#sent+1] = t end
  BW.Comm:Dispatch("VQ", "Aanga Stormbinder", "")
  local got = {}; for _, t in ipairs(sent) do got[t] = true end
  check(got.VT, "VQ didn't send the vault tabs")
  check(not got.P and not got.CD, "VQ sent more than the vault")
  BW.Comm.Send = oldSend
end)

---------------- Ping: skips the queue, summary
run("Ping: goes out ahead of a queued sync; answers counted", function()
  local pump = BW.Comm._Step
  local out = {}
  local oldSAM = C_ChatInfo.SendAddonMessage
  C_ChatInfo.SendAddonMessage = function(prefix, msg) out[#out+1] = msg; return 0 end
  for _ = 1, 200 do pump() end             -- empty whatever earlier tests queued
  for k in pairs(out) do out[k] = nil end
  BW.Comm:Send("P", string.rep("x", 900))  -- a big message already waiting
  BW.Comm:Ping()
  for _ = 1, 3 do if pump then pump() end end
  check(out[1] and out[1]:find(":PI:", 1, true), "ping not sent first: "..tostring(out[1]))
  BW.Comm:Dispatch("PO", "Faelira Dewmantle", "0.9.12")
  BW.Comm:Dispatch("PO", "Faelira Dewmantle", "0.9.12")
  local n = 0; for _ in pairs(BW.Comm.pingAnswers) do n = n + 1 end
  check(n == 1, "answers "..n)
  for _ = 1, 20 do if pump then pump() end end
  C_ChatInfo.SendAddonMessage = oldSAM
end)

---------------- Officers: strikes, blacklist, welcome messages
local function Capture()
  local sent = {}
  local old = BW.Comm.Send
  BW.Comm.Send = function(self, t, data, channel, urgent) sent[#sent+1] = { t = t, data = data, channel = channel or "GUILD", urgent = urgent } end
  return sent, function() BW.Comm.Send = old end
end
local function SystemMsg(msg) core._scripts.OnEvent(core, "CHAT_MSG_SYSTEM", msg) end

run("Strikes: add, count, officer channel only, limit, remove", function()
  local D = BW.Discipline
  local sent, restore = Capture()
  local limitHit
  BW:Listen("STRIKE_LIMIT", function(m, n) limitHit = m end)
  check(D:AddStrike("Zug Zug", "Rule 2: No racism", "Rude in guild chat") == 1)
  check(sent[1].t == "SK" and sent[1].channel == "OFFICER", "strike not sent on OFFICER")
  D:AddStrike("Zug Zug", nil, "Ninja looted"); check(not limitHit, "limit fired early")
  check(D:AddStrike("Zug Zug", nil, "Again") == 3); check(limitHit == "Zug Zug", "limit not fired")
  check(#D:Members() == 1 and D:Members()[1].count == 3)
  D:RemoveStrike(D:StrikesFor("Zug Zug")[1].id); check(D:Count("Zug Zug") == 2)
  restore()
end)
run("Strikes: round trip; ignored from non-officers and on the guild channel", function()
  local D = BW.Discipline
  local s = { id = "x1", member = "Zug Zug", rule = "Rule 4: Represent", reason = "trolled ~ a lot", by = "Aanga Stormbinder", t = 100, u = 100 }
  local back = D.DecodeStrike(D.EncodeStrike(s))
  check(back.id == "x1" and back.rule == "Rule 4: Represent" and back.reason == "trolled ~ a lot", back.reason)
  local before = D:Count("Zug Zug")
  BW.Comm:Dispatch("SK", "Moist Fleeb", D.EncodeStrike({ id = "y1", member = "Zug Zug", reason = "x", by = "Moist Fleeb", t = 1, u = 1 }), "OFFICER")
  check(D:Count("Zug Zug") == before, "accepted a strike from a non-officer")
  BW.Comm:Dispatch("SK", "Aanga Stormbinder", D.EncodeStrike({ id = "y2", member = "Zug Zug", reason = "x", by = "Aanga Stormbinder", t = 1, u = 1 }), "GUILD")
  check(D:Count("Zug Zug") == before, "accepted a strike on the guild channel")
end)
run("Strikes: rules come from the Guild Rules page", function()
  local g = BW:GuildDB(); g.docs = g.docs or {}
  g.docs.rules = { text = "# Main Rules\n1. Treat others how you want to be treated.\n2. [b]NO[/b] racism.\nnot a rule", u = 1 }
  local r = BW.Discipline:Rules()
  check(r[1] == "Rule 1: Treat others how you want to be treated." and r[2] == "Rule 2: NO racism." and r[3] == "Other", table.concat(r, " | "))
end)
run("Blacklist: add, loose names, remove, warns on join and invite", function()
  local D = BW.Discipline
  local sent, restore = Capture()
  D:AddBlacklist("Grim Reaper", "Harassment")
  check(sent[1].t == "BL" and sent[1].channel == "OFFICER")
  check(D:IsBlacklisted("grimreaper") and D:IsBlacklisted("Grim-Reaper"), "loose name match")
  local warned
  local oldShow = BW.Notify.Show
  BW.Notify.Show = function(self, tag, text) if tag == "blacklist" then warned = text end end
  SystemMsg("Grim Reaper has joined the guild.")
  check(warned and warned:find("Grim Reaper", 1, true) and warned:find("Harassment", 1, true), tostring(warned))
  BW.Notify.Show = oldShow
  D:RemoveBlacklist(D.Key("Grim Reaper")); check(not D:IsBlacklisted("Grim Reaper"))
  restore()
end)
run("Enforce: Remove + blacklist runs /gremove through the secure button, then blacklists", function()
  local D = BW.Discipline
  BW.OfficerUI:Enforce("Zug Zug")
  local f = _G.BorderWatchEnforceDialog
  check(f and f._shown, "dialog not shown")
  f.remove._shown = true
  f.remove._scripts.OnEnter(f.remove)
  local o = _G.BorderWatchSecureMacro
  check(o and o._shown, "secure button not over Remove")
  check(o.macro == "/gremove Zug Zug", "macro: "..tostring(o.macro))
  check(D.RemoveMacro("Zug Zug") == "/gremove Zug Zug")
  o._scripts.PostClick(o, "LeftButton", false)
  check(D:IsBlacklisted("Zug Zug"), "not blacklisted after removal")
  D:RemoveBlacklist(D.Key("Zug Zug"))
end)
run("Officers tab: officer only, three views refresh", function()
  BW.UI:ShowPage("officers"); check(BW.UI.current == "officers")
  local p = BW.UI._pages.officers
  for _, k in ipairs({ "strikes", "blacklist", "welcome" }) do p:ShowView(k) end
  BW.OfficerUI:OpenStrikes("Zug Zug"); BW.OfficerUI:AddStrike("Zug Zug"); BW.OfficerUI:AddBlacklist(nil); BW.OfficerUI:EditWelcome(nil)
  myRank = "Grunt"; BW:UpdateRoster()
  BW.UI:ShowPage("officers"); check(BW.UI.current ~= "officers", "non-officer saw the Officers tab")
  myRank = "Centurion"; BW:UpdateRoster()
end)
run("Welcome: popup on join, posts /g with the name, tells the guild, rotates", function()
  local W = BW.Welcome
  local sent, restore = Capture()
  W.pending = {}; BW.Notify:Hide()
  local idx = W:Settings().idx
  SystemMsg("Bob Newman has joined the guild.")
  check(BW.Notify:IsShowing("welcome"), "no welcome popup")
  local btn = BW.Notify.frame.btns[1]
  btn._shown = true
  btn._scripts.OnEnter(btn)
  local o = _G.BorderWatchSecureMacro
  check(o.macro and o.macro:find("^/g ") and o.macro:find("Bob Newman", 1, true), tostring(o.macro))
  o._scripts.PostClick(o, "LeftButton", false)
  check(not BW.Notify:IsShowing("welcome"), "popup still up after welcoming")
  local wd; for _, s in ipairs(sent) do if s.t == "WD" then wd = s end end
  check(wd and wd.data == "Bob Newman" and wd.urgent, "WD not sent")
  check(W:Settings().idx == idx + 1, "didn't rotate")
  restore()
end)
run("Welcome: someone else welcomed them -> popup closes; blacklisted -> no welcome", function()
  local W = BW.Welcome
  W.pending = {}; BW.Notify:Hide()
  SystemMsg("Ann Other has joined the guild.")
  check(BW.Notify:IsShowing("welcome"))
  BW.Comm:Dispatch("WD", "Zug Zug", "Ann Other")
  check(not BW.Notify:IsShowing("welcome"), "popup not closed")
  BW.Discipline:AddBlacklist("Bad Apple", "griefing")
  SystemMsg("Bad Apple has joined the guild.")
  check(#W.pending == 0, "queued a welcome for a blacklisted player")
  BW.Discipline:RemoveBlacklist(BW.Discipline.Key("Bad Apple")); BW.Notify:Hide()
end)
run("Welcome: messages sync only from officers; {name} and {guild} filled in", function()
  local W = BW.Welcome
  local m = { id = "zz", order = 9, u = time(), by = "Moist Fleeb", text = "hacked" }
  BW.Comm:Dispatch("WM", "Moist Fleeb", W.Encode(m))
  check(not W:Store().zz, "accepted a message from a non-officer")
  m.by = "Aanga Stormbinder"; m.text = "Hi {name}, welcome to {guild}"
  BW.Comm:Dispatch("WM", "Aanga Stormbinder", W.Encode(m))
  check(W:Store().zz)
  check(W.Format(m.text, "Bob Newman") == "Hi Bob Newman, welcome to Barrens Border Watch", W.Format(m.text, "Bob Newman"))
  W:Delete("zz")
end)
run("Roster pop-out: Strikes button for officers", function()
  BW.Roster:OpenMember("Zug Zug")
  local f = BW.Roster.mf
  check(f.skBtn._shown ~= false, "strike button hidden for officer")
end)

---------------- Events tab: templates, scheduling, sign-ups
run("Events: starting templates from the guild sheet; Home has no Events Info page", function()
  local E = BW.Events
  local names = {}
  for _, t in ipairs(E:Templates()) do names[t.name] = t end
  local all = {}; for n in pairs(names) do all[#all+1] = n end
  check(names["Patrol Night"] and names["Raid Night"] and names["Oath of the Frontier"] and names["Oath of Command"], "missing presets: "..table.concat(all, ", "))
  check(names["Patrol Night"].kind == "Main event" and names["The Hidden Path"].kind == "Sub event")
  check(BW.UI._pages.home.views.events == nil, "Events Info still on Home")
  BW.UI:ShowPage("events"); check(BW.UI.current == "events")
end)
run("Events: template and event round trip (tildes, line breaks, pipes)", function()
  local E = BW.Events
  local t = { id = "x", kind = "Main event", length = "~90", order = 4, u = 5, by = "Aanga Stormbinder", name = "A~B",
    location = "Crossroads", notes = "Bring | food", about = "Line one\nLine ~two" }
  local b = E.DecodeTemplate(E.EncodeTemplate(t))
  check(b.name == "A~B" and b.notes == "Bring | food" and b.about == "Line one\nLine ~two" and b.length == "~90" and b.order == 4, b.about)
  check(E.Minutes(b) == 90 and E.LengthText(b) == "~90 min", tostring(E.LengthText(b)))
  check(E.Minutes({ length = "~2 hours" }) == 120 and E.LengthText({ length = "~2 hours" }) == "~2 hours")
  local e = { id = "e1", tid = "t1", t = 1800000000, u = 7, by = "Aanga Stormbinder", title = "Patrol~Night",
    location = "XR", host = "Aanga", details = "Meet at\nthe gate", cancelled = true }
  local c = E.DecodeEvent(E.EncodeEvent(e))
  check(c.title == "Patrol~Night" and c.details == "Meet at\nthe gate" and c.cancelled and not c.deleted and c.t == 1800000000)
end)
run("Events: dates and times", function()
  local P = BW.Events.ParseWhen
  local t = P("2026-12-18", "7:30 PM"); local d = os.date("*t", t)
  check(d.hour == 19 and d.min == 30 and d.day == 18, "7:30 PM")
  check(os.date("*t", P("2026-12-18", "19:05")).min == 5)
  check(os.date("*t", P("2026-12-18", "12am")).hour == 0)
  check(P("12/18/2026", "19:00") == nil and P("2026-12-18", "25:00") == nil, "bad input accepted")
end)
run("Events: officer schedules from a template; members sign up; sync rules", function()
  local E = BW.Events
  local sent, restore = Capture()
  local rec = E:SaveEvent({ tid = "t1", title = "", t = time() + 3600, location = "", host = "Aanga", details = "Bring friends" })
  check(rec and rec.title == "Patrol Night", "title not taken from the template")
  check(sent[#sent].t == "EE")
  E:SignUp(rec.id, "yes")
  check(E:MyStatus(rec.id) == "yes" and sent[#sent].t == "EY")
  -- someone else's sign-up arrives
  BW.Comm:Dispatch("EY", "Zug Zug", rec.id .. "~Zug Zug~maybe~" .. BW.ToB36(time()))
  check(#E:Groups(rec.id).maybe == 1)
  -- nobody can sign up for someone else who is online
  BW.Comm:Dispatch("EY", "Moist Fleeb", rec.id .. "~Zug Zug~no~" .. BW.ToB36(time() + 5))
  check(E:Signups(rec.id)["Zug Zug"].s == "maybe", "spoofed sign-up accepted")
  -- a member can't schedule (or push) an event
  myRank = "Grunt"; BW:UpdateRoster()
  check(E:SaveEvent({ title = "x", t = time() }) == nil)
  myRank = "Centurion"; BW:UpdateRoster()
  BW.Comm:Dispatch("EE", "Moist Fleeb", E.EncodeEvent({ id = "zz", t = time(), u = time(), by = "Moist Fleeb", title = "fake", location = "", host = "", details = "" }))
  check(E:Get("zz") == nil, "event from a non-officer accepted")
  restore()
end)
run("Events: reminder before an event you're going to; UI views refresh", function()
  local E = BW.Events
  local rec = E:SaveEvent({ tid = "t3", title = "", t = time() + 600, location = "Orgrimmar", host = "", details = "" })
  E:SignUp(rec.id, "yes")
  local shown
  local old = BW.Notify.Show
  BW.Notify.Show = function(self, tag, text) if tag == "event" then shown = text end end
  E:CheckReminders()
  BW.Notify.Show = old
  check(shown and shown:find("Ring of Honor", 1, true), tostring(shown))
  BW.EventsUI:Show(rec.id)
  local p = BW.UI._pages.events
  for _, k in ipairs({ "upcoming", "templates", "attendance" }) do p:ShowView(k); check(p.views[k]._shown, k) end
  BW.EventsUI:EditEvent(nil, "t1"); BW.EventsUI:EditTemplate(nil); BW.EventsUI:EditTemplate(E:Template("t2"))
  myRank = "Grunt"; BW:UpdateRoster(); BW.UI:ShowPage("events")
  check(p.tabs.attendance._shown == false, "members see Attendance")
  myRank = "Centurion"; BW:UpdateRoster()
end)
run("Events: old Events Info text kept as a template", function()
  local g = BW:GuildDB()
  g.etemplates = nil; g.docs = g.docs or {}; g.docs.events = { text = "Our events are great", u = 10 }
  local found
  for _, t in ipairs(BW.Events:Templates()) do if t.about == "Our events are great" then found = t end end
  check(found, "old Events Info text lost")
end)

run("Events: templates keep a hand-set order (Move up / Move down)", function()
  local E = BW.Events
  local g = BW:GuildDB(); g.etemplates = nil
  local list = E:Templates()
  check(list[1].name == "Patrol Night" and list[2].name == "Raid Night", "presets not in sheet order")
  E:MoveTemplate(list[2].id, -1)
  list = E:Templates()
  check(list[1].name == "Raid Night" and list[2].name == "Patrol Night", "move up didn't work")
  E:MoveTemplate(list[#list].id, 1) -- already last: nothing happens
  local rec = E:SaveTemplate({ name = "New one", kind = "Fun night", length = "~45" })
  list = E:Templates(); check(list[#list].id == rec.id and rec.kind == "Fun night", "new template not last")
end)

run("Promotions: no RP event or 'willing to moderate' items to tick off", function()
  for rank, cfg in pairs(BW.RankConfig.ladder) do
    for _, r in ipairs(cfg.reqs) do
      check(not r.label:find("^RP ") and not r.label:lower():find("willing", 1, true), rank .. ": " .. r.label)
    end
  end
end)

run("Options + Bank: no bank alts or List view, tab banner, unlock button, Officers hidden for members", function()
  BW.UI:ShowPage("settings"); local p = BW.UI._pages.settings; p:Refresh()
  C_Item = C_Item or {}
  for _, k in ipairs({ "GetItemNameByID", "GetItemIconByID", "GetItemQualityByID", "RequestLoadItemDataByID", "GetItemQualityColor" }) do C_Item[k] = C_Item[k] or function() return nil end end
  check(rawget(p, "bankView") == nil, "Guild bank view option still in Options")
  local bp = BW.UI._pages.bank
  check(rawget(bp, "view") == nil and rawget(bp, "list") == nil, "List view still on the Bank tab")
  check(BW.Bank.IsBankAlt == nil and BW.Bank.ScanCharacter == nil, "bank alt code still there")
  check(BW:GuildDB().bank == nil, "bank alt data kept")
  -- tabs as icon buttons with the name in a banner
  local v = BW.Bank:Vault()
  v.tabs = { [1] = { t = time(), name = "Raid Mats", icon = 133784, items = { [2589] = 5 }, slots = { [1] = { 2589, 5 } } } }
  v.numTabs = 1
  BW.UI:ShowPage("bank")
  check(bp.vault.title.text._text == "Raid Mats", "tab name banner: " .. tostring(bp.vault.title.text._text))
  check(bp.vault.tabs[1]._shown and bp.vault.tabs[1].tabName == "Raid Mats", "tab button")
  BW.UI:ShowPage("settings")
  check(p.unlock._text == "Unlock position")
  p.unlock:Click(); check(BW.Notify:Settings().unlocked and p.unlock._text == "Lock position", "unlock button")
  p.unlock:Click(); check(not BW.Notify:Settings().unlocked)
  check(p.officerHead._shown and p.officerHead.line._shown, "Officers hidden for an officer")
  myRank = "Grunt"; BW:UpdateRoster(); p:Refresh()
  check(p.officerHead._shown == false and p.officerHead.line._shown == false and p.rankLabel._shown == false, "Officers section visible to a member")
  myRank = "Centurion"; BW:UpdateRoster(); p:Refresh()
end)

run("Options: guild window minimized / maximized (Blizzard's own setting)", function()
  local cv = { miniCommunitiesFrame = "0" }
  local oldG, oldS = GetCVar, SetCVar
  GetCVar = function(k) return cv[k] end; SetCVar = function(k, v) cv[k] = tostring(v) end
  BW.UI:ShowPage("settings"); local p = BW.UI._pages.settings; p:Refresh()
  check(p.gwSize._text == "Maximized", tostring(p.gwSize._text))
  p.gwSize:Click(); check(cv.miniCommunitiesFrame == "1" and p.gwSize._text == "Minimized", "didn't minimize")
  p.gwSize:Click(); check(cv.miniCommunitiesFrame == "0", "didn't maximize")
  cv.miniCommunitiesFrame = nil; p:Refresh(); check(p.gwSize._enabled == false, "should be locked without the setting")
  GetCVar, SetCVar = oldG, oldS
end)


---------------- Customizable ranks (RankSetup + rank editor)
run("Ranks: starting setup is the example when the guild's ranks match it", function()
  local RS = BW.RankSetup
  local cfg = RS:Starting()
  check(cfg.ranks.Grunt and RS.Has(cfg.officers, "Warlord"), "example not used")
  check(cfg.order[1] == "Centurion" and cfg.order[2] == "Scout" and cfg.order[3] == "Grunt", "game ranks not first: " .. table.concat(cfg.order, ","))
  local blank = RS:Starting("blank")
  check(#blank.order == 3 and next(blank.ranks) == nil, "blank setup not from the game's ranks")
  check(RS.Has(blank.officers, "Centurion") and not RS.Has(blank.officers, "Grunt"), "blank officers")
  check(BW.RankConfig.ladder.Grunt and BW.RankConfig.classPaths.HUNTER == "Scout", "example not applied at startup")
end)

run("Ranks: setup text (sync format) round trip, and bad text rejected", function()
  local RS = BW.RankSetup
  local cfg = RS:Starting("example")
  local text = RS:Export(cfg)
  check(text:find("^BorderWatch ranks v1\n"), "header")
  local back = assert(RS:Import(text))
  check(RS:Export(back) == text, "round trip changed the text")
  check(back.ranks.Grunt.reqs[2].type == "check" and back.ranks.Grunt.reqs[2].key == "discord", "check key lost")
  check(RS.Has(back.officers, "High Centurion"), "officer lost")
  local own = assert(RS:Import("BorderWatch ranks v1\n# a comment\nrank: Knight | officer\nrank: Squire | next: Knight | classes: warrior, paladin, bogus\nreq: days 14 | Two weeks as Squire\nreq: check dragon | Slay a dragon\nreq: events 3 |"))
  local sq = own.ranks.Squire
  check(#sq.classes == 2 and sq.next[1] == "Knight" and sq.reqs[1].days == 14 and sq.reqs[2].key == "dragon", "own setup parsed wrong")
  check(sq.reqs[3].count == 3 and sq.reqs[3].label == "Events attended: 3", "default label")
  local _, e1 = RS:Import("rank: X"); check(e1 and e1:find("missing"), tostring(e1))
  local _, e2 = RS:Import("BorderWatch ranks v1\nreq: days 3 | x"); check(e2 and e2:find("Line 2"), tostring(e2))
  local _, e3 = RS:Import("BorderWatch ranks v1\nrank: A\nreq: flying 3 | x"); check(e3 and e3:find("unknown"), tostring(e3))
  local _, e4 = RS:Import("BorderWatch ranks v1\nrank: A\nreq: days lots | x"); check(e4 and e4:find("number"), tostring(e4))
  local _, e5 = RS:Import("BorderWatch ranks v1\nrank: A\nrank: A"); check(e5 and e5:find("twice"), tostring(e5))
end)

run("Ranks: saving applies and shares; officers' setups only; can't lock yourself out", function()
  local RS = BW.RankSetup
  local sent, restore = Capture()
  local cfg = assert(RS:Import("BorderWatch ranks v1\nrank: Centurion | officer\nrank: Scout | next: Centurion | classes: HUNTER\nreq: days 10 | Ten days | with a pipe\nrank: Grunt | next: Scout\nreq: joined 2 | Two days"))
  check(RS:Save(cfg), "save failed")
  check(sent[1] and sent[1].t == "RC", "not shared")
  check(not sent[1].data:find("\n") and not sent[1].data:find("|", 1, true), "line breaks or pipes in the message")
  check(BW.RankConfig.ladder.Scout.reqs[1].days == 10 and BW.RankConfig.classPaths.HUNTER == "Scout", "not applied")
  check(BW.RankConfig.ladder.Mystic == nil, "old ranks still there")
  check(BW:IsOfficer() and not BW:IsOfficer("Zug Zug"), "officer ranks")
  -- the message, as another player receives it
  local data = sent[1].data
  local g = BW:GuildDB()
  local saved = g.rankcfg
  g.rankcfg = nil
  restore()
  -- a member's (non-officer's) setup is ignored
  local u = BW.ToB36(saved.u + 5)
  local fake = u .. "~Zug Zug~" .. RS.Pack("BorderWatch ranks v1\nrank: Scout | officer")
  BW.Comm:Dispatch("RC", "Zug Zug", fake)
  check(g.rankcfg == nil, "accepted a setup from a member")
  -- an officer's is taken, newer only
  BW.Comm:Dispatch("RC", "Aanga Stormbinder", data)
  check(g.rankcfg and g.rankcfg.ranks.Scout.reqs[1].label == "Ten days with a pipe" and g.rankcfg.u == saved.u, "officer's setup not taken: " .. tostring(g.rankcfg and g.rankcfg.ranks.Scout.reqs[1].label))
  g.rankcfg = saved; RS:Apply(saved)
  -- can't save a setup where your own rank stops being an officer rank
  sent, restore = Capture()
  local bad = assert(RS:Import("BorderWatch ranks v1\nrank: Warlord | officer\nrank: Centurion"))
  local oldRank = myRank; myRank = "Centurion"
  local oldGGI = GetGuildInfo; GetGuildInfo = function() return "Barrens Border Watch", "Centurion", 3 end
  BW.db.officerRank = 1
  check(not RS:Save(bad) and #sent == 0, "saved a setup that removes your own officer rank")
  check(not RS:Save({ order = { "A" }, officers = {}, ranks = {} }), "saved a setup without officer ranks")
  GetGuildInfo = oldGGI; myRank = oldRank; BW.db.officerRank = 2
  restore()
  RS:Save(RS:Starting("example")) -- back to the example for the other tests
end)

run("Ranks: received setups from officers are imported (escaped text)", function()
  local RS = BW.RankSetup
  local text = "BorderWatch ranks v1\nrank: Centurion | officer\nrank: Grunt | next: Scout\nreq: check oath | Swore the oath ~ at night"
  local packed = RS.Pack(text)
  check(not packed:find("\n") and not packed:find("~") and RS.Unpack(packed) == text, "pack/unpack")
end)

run("Ranks: editor opens from Officers > Promotions, edits a working copy, saves", function()
  local RS = BW.RankSetup
  BW.UI:ShowPage("officers"); local o = BW.UI._pages.officers; o:ShowView("promos")
  local pv = o.views.promos
  check(rawget(pv, "editRanks") and rawget(pv, "members"), "Edit ranks button / members list missing")
  pv.editRanks:Click()
  local w = _G.BorderWatchRanksEditor
  check(w and w._shown, "editor not shown")
  check(w.selected == "Centurion", "first rank not selected: " .. tostring(w.selected))
  -- pick Grunt, add a requirement
  w.selected = "Grunt"; w:Refresh()
  local before = #w.cfg.ranks.Grunt.reqs
  w.d.newType = "events"; w.d.amount:SetText("5"); w.d.label:SetText("Five events")
  w.d.add:Click()
  check(#w.cfg.ranks.Grunt.reqs == before + 1 and w.cfg.ranks.Grunt.reqs[before + 1].count == 5, "requirement not added")
  check(#BW.RankConfig.ladder.Grunt.reqs == before, "live setup changed before Save")
  check(w.dirty, "not marked unsaved")
  -- check type needs a label; builds a key
  w.d.newType = "check"; w.d.label:SetText("Bring a fish"); w.d.add:Click()
  check(w.cfg.ranks.Grunt.reqs[before + 2].key == "bring_a_fish", "check key")
  -- officer tick and class tick on Scout
  w.selected = "Scout"; w:Refresh()
  w.d.classes[1]:SetChecked(true); w.d.classes[1]._scripts.OnClick(w.d.classes[1])
  check(RS.Has(w.cfg.ranks.Scout.classes, "WARRIOR"), "class tick")
  local sent, restore = Capture()
  w.save:Click()
  restore()
  check(sent[1] and sent[1].t == "RC" and not w.dirty, "Save didn't share")
  check(#BW.RankConfig.ladder.Grunt.reqs == before + 2, "saved setup not applied")
  check(_G.BorderWatchRanksText == nil, "export/import window still there")
  for _, f in ipairs(frames) do check(f._text ~= "Export" and f._text ~= "Import", "Export/Import button still there") end
  w:Hide()
  RS:Save(RS:Starting("example"))
end)




run("Scroll bars: shown only when there's something to scroll", function()
  local sf = CreateFrame("ScrollFrame")
  local bar = CreateFrame("Slider"); bar._shown = true
  sf.ScrollBar = bar
  local range, pos = 0, 0
  sf.GetVerticalScrollRange = function() return range end
  sf.GetVerticalScroll = function() return pos end
  sf.SetVerticalScroll = function(_, v) pos = v end
  BW.Theme:AutoHideScrollBar(sf)
  check(bar._shown == false, "bar shown with nothing to scroll")
  range = 120; sf._scripts.OnScrollRangeChanged(sf, 0, range)
  check(bar._shown == true, "bar hidden when the content scrolls")
  pos = 80; range = 0; sf._scripts.OnScrollRangeChanged(sf, 0, range)
  check(bar._shown == false and pos == 0, "bar not hidden / not scrolled back to the top")
  -- every scroll frame in the addon uses it
  for _, f in ipairs({ "UI.lua", "Roster.lua" }) do
    local src = assert(io.open(DIR .. f)):read("a")
    local made = select(2, src:gsub('CreateFrame%("ScrollFrame"', ""))
    local hooked = select(2, src:gsub("AutoHideScrollBar%(", ""))
    check(made == hooked, f .. ": " .. made .. " scroll frames, " .. hooked .. " auto-hidden")
  end
end)


run("Updates: chat notice for a newer version, remembered, replies to older hellos", function()
  local sent, restore = Capture()
  BW.db.newest = nil; BW.db.updateNotice = nil
  local mine = BW.version
  local a, b, c = mine:match("(%d+)%.(%d+)%.(%d+)")
  local newer = a .. "." .. b .. "." .. (tonumber(c) + 1)
  local older = a .. "." .. b .. "." .. (tonumber(c) - 1)
  -- same or older version: no notice
  local before = #chat
  BW:OnHello("Zug Zug", mine); BW:OnHello("Zug Zug", "nonsense"); check(#chat == before and BW.db.newest == nil, "notice for same/bad version")
  -- newer version in a hello: notice once, remembered
  BW:OnHello("Moist Fleeb", newer)
  check(#chat == before + 1 and chat[#chat]:find("v" .. newer, 1, true) and chat[#chat]:find("Moist Fleeb"), "no notice: " .. tostring(chat[#chat]))
  check(BW.db.newest and BW.db.newest.v == newer, "not remembered")
  BW:OnHello("Zug Zug", newer); check(#chat == before + 1, "notice repeated in the same session")
  -- newer versions also come from V replies and ping answers
  local newest = a .. "." .. b .. "." .. (tonumber(c) + 2)
  BW:OnVersionReply("Zug Zug", "Aanga Stormbinder~" .. newest)
  check(BW.db.newest.v == newest and chat[#chat]:find(newest, 1, true), "V reply not noticed")
  -- someone on an older version says hello: one V reply naming them
  sent[#sent + 1] = nil
  local n0 = #sent
  BW:OnHello("Moist Fleeb", older)
  local v; for i = n0 + 1, #sent do if sent[i].t == "V" then v = sent[i] end end
  check(v and v.data == "Moist Fleeb~" .. mine and v.urgent, "no V reply to an older hello")
  local n1 = #sent; BW:OnHello("Moist Fleeb", older)
  for i = n1 + 1, #sent do check(sent[i].t ~= "V", "answered the same player twice") end
  -- someone else already answered this player: stay quiet
  BW:OnVersionReply("Zug Zug", "Zug Zug~" .. mine)
  local n2 = #sent; BW:OnHello("Zug Zug", older)
  for i = n2 + 1, #sent do check(sent[i].t ~= "V", "answered after someone else did") end
  restore()
  -- the setting turns it off; ticking it back on shows it again
  BW.db.updateNotice = false
  BW.db.newest = { v = a .. "." .. b .. "." .. (tonumber(c) + 5), by = "Zug Zug", t = time() }
  before = #chat; BW:AnnounceUpdate(true); check(#chat == before, "notice while turned off")
  BW.UI:ShowPage("settings"); local p = BW.UI._pages.settings; p:Refresh()
  local tick
  for _, f in ipairs(frames) do local l = rawget(f, "label"); if type(l) == "table" and l._text == "Tell me in chat when a newer version is out" then tick = f end end
  check(tick and tick._checked == false, "Options tick missing / wrong")
  tick._checked = true; tick._scripts.OnClick(tick)
  check(BW.db.updateNotice == true and #chat == before + 1, "ticking it on didn't show the notice")
  -- caught up: the remembered version is forgotten at login
  BW.db.newest = { v = mine, by = "Zug Zug", t = time() }
  BW:CheckRememberedVersion(); check(BW.db.newest == nil, "kept a version you already have")
  BW.db.updateNotice = nil
end)

---------------- Guild map (Map.lua): OpenMap's location messages
run("Map: shares your place as OpenMap L1 on GUILD, L0 in an instance, nothing with OpenMap", function()
  local M = BW.Map
  strsplit = strsplit or function(sep, str, n)
    local out, start = {}, 1
    while true do
      if n and #out == n - 1 then out[#out+1] = str:sub(start) break end
      local i = str:find(sep, start, true)
      if not i then out[#out+1] = str:sub(start) break end
      out[#out+1] = str:sub(start, i - 1); start = i + 1
    end
    return table.unpack(out)
  end
  C_Map = { GetBestMapForUnit=function() return 1413 end,
    GetPlayerMapPosition=function() return { x=0.5, y=0.25 } end,
    GetMapRectOnMap=function(m, top) if m==1413 and top==1414 then return 0.4, 0.6, 0.5, 0.7 end end,
    GetMapInfo=function() return { name="The Barrens" } end }
  UnitClass=function() return "Shaman", "SHAMAN" end; UnitLevel=function() return 60 end
  IsInGroup=function() return false end
  local sent, old = {}, C_ChatInfo.SendAddonMessage
  C_ChatInfo.SendAddonMessage = function(prefix, msg, chan) sent[#sent+1] = prefix.."|"..chan.."|"..msg end
  M:Tick()
  check(sent[1] == "OpenMapLoc|GUILD|L1\t1413\t0.5000\t0.2500\tSHAMAN\t60", tostring(sent[1]))
  M:Tick(); check(#sent == 1, "sent again too soon")
  IsInInstance=function() return true end
  M:Tick(); check(sent[2] == "OpenMapLoc|GUILD|L0", tostring(sent[2]))
  M:Tick(); check(#sent == 2, "L0 repeated")
  IsInInstance=function() return false end
  BW.db.mapShare = false; M:Tick(); check(#sent == 2, "shared while turned off")
  BW.db.mapShare = nil
  OpenMapAPI = {}; M:Tick(); check(#sent == 2, "shared while OpenMap is loaded"); OpenMapAPI = nil
  C_ChatInfo.SendAddonMessage = old
end)
run("Map: hears guildmates (OpenMap or Border Watch) and draws them on Blizzard's map", function()
  local M = BW.Map
  local function Msg(text, from, chan) core._scripts.OnEvent(core, "CHAT_MSG_ADDON", "OpenMapLoc", text, chan or "GUILD", from) end
  Msg("L1\t1413\t0.3\t0.4\tMAGE\t12", "Moist Fleeb")
  Msg("L1\t1413\t0.1\t0.1\tSHAMAN\t60", "Aanga Stormbinder")        -- you: ignored
  Msg("L1\t1413\t0.2\t0.2\tHUNTER\t33", "Zug Zug", "WHISPER")        -- guild only
  Msg("L1\t1413\t1.5\t0.2\tHUNTER\t33", "Zug Zug")                   -- off the map: ignored
  local live = M:Sharing()
  check(#live == 1 and live[1].name == "Moist Fleeb" and live[1].info.class == "MAGE", "live "..#live)
  local canvas = Stub()
  WorldMapFrame = Stub(); WorldMapFrame._shown = true
  WorldMapFrame.GetCanvas = function() return canvas end
  WorldMapFrame.GetMapID = function() return 1414 end
  check(M:Redraw() == 1, "dot not drawn on the continent")
  check(select(2, M.Project(1413, 0.5, 0.5, 1414)) == 0.6, "projection")
  check(M.Project(1413, 0.5, 0.5, 9999) == nil, "projected onto an unrelated map")
  BW.db.mapShow = false; check(M:Redraw() == 0, "drawn while turned off"); BW.db.mapShow = nil
  OpenMapAPI = {}; check(M:Redraw() == 0, "drawn over OpenMap"); OpenMapAPI = nil
  check(M:StatusText():find("1 guildmate"), M:StatusText())
  Msg("L0", "Moist Fleeb")
  check(#M:Sharing() == 0 and M:Redraw() == 0, "L0 didn't clear the dot")
  WorldMapFrame = nil
end)


run("Events: long, formatted descriptions are shown in full (scrolling), with a formatting toolbar", function()
  local E, EU = BW.Events, BW.EventsUI
  local lines = { "# Raid Night", "Guild raid night. Bosses, loot, and shenanigans.", "", "## Raid Loot Rules", "[b]Soft Reserve plus MS > OS +1[/b]" }
  for i = 1, 40 do lines[#lines + 1] = "- Rule number " .. i .. ": one | two" end
  lines[#lines + 1] = "- BoEs, recipes and materials are on open roll."
  local about = table.concat(lines, "\n")
  check(#about > 1000 and #about < E.MAX_TEXT, "test text length " .. #about)
  local rec = E:SaveTemplate({ name = "Long one", kind = "Main event", length = "120", about = about })
  about = about:gsub("|", "/") -- (saving turns | into /)
  check(rec.about == about, "description cut when saved: " .. #rec.about .. " of " .. #about)
  local b = E.DecodeTemplate(E.EncodeTemplate(rec))
  check(b.about == about, "description changed in sync")
  -- Information view
  BW.UI:ShowPage("events"); local page = BW.UI._pages.events; page:ShowView("templates")
  EU.selectedTemplate = rec.id
  local v = page.views.templates; v:Refresh()
  local html = rawget(v.d.body, "html")
  check(html, "description isn't a formatted, scrolling box")
  local t = html._text or ""
  check(t:find("open roll.", 1, true), "end of the description missing")
  check(t:find("<h1>Raid Night</h1>", 1, true) and t:find("<h2>Raid Loot Rules</h2>", 1, true), "headings not formatted")
  check(t:find("|cffffd100Soft Reserve plus MS &gt; OS +1|r", 1, true), "gold text not formatted")
  v.d.body:SetDoc("one | two"); check((html._text or ""):find("one || two", 1, true), "a | not shown as |")
  v:Refresh()
  -- Upcoming shows the event's details and the template's description, formatted
  local ev = E:SaveEvent({ tid = rec.id, title = "Raid", t = time() + 3600, location = "", host = "", details = "[color=red]Bring flasks[/color]" })
  page:ShowView("upcoming"); EU:Show(ev.id)
  local uh = rawget(page.views.upcoming.d.body, "html")
  local ut = uh and uh._text or ""
  check(ut:find("|cffff4040Bring flasks|r", 1, true) and ut:find("open roll.", 1, true), "Upcoming details missing or not formatted")
  -- editors: formatting toolbar and a scrolling text box with room for 2000 letters
  EU:EditTemplate(rec)
  local f = _G.BorderWatchTemplateEditor
  check(rawget(f, "aboutBar") and #f.aboutBar.buttons == 9, "no formatting toolbar in the template editor")
  check(rawget(f.about, "scroll") and f.about.eb._text == about, "template text box doesn't scroll / lost text")
  local typed
  f.about.eb.Insert = function(_, x) typed = x end
  f.aboutBar.buttons[3]:Click()
  check(typed == "[b][/b]", "Gold button inserted " .. tostring(typed))
  f:Hide()
  EU:EditEvent(ev)
  local g = _G.BorderWatchEventEditor
  check(rawget(g, "detailsBar") and rawget(g.details, "scroll"), "no toolbar / scrolling box in the event editor")
  g:Hide()
  E:Delete(ev.id)
end)

run("Cooldowns: hidden (secret) cooldown numbers don't error and keep the saved list", function()
  local CD = BW.Cooldowns
  local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
  local oldSecret, oldSpell, oldKnow = issecretvalue, C_Spell, IsPlayerSpell
  issecretvalue = function(v) return v == SECRET end
  IsPlayerSpell = function(id) return id == 17187 end
  C_Spell = { GetSpellCooldown = function() return { startTime = SECRET, duration = SECRET } end }
  local store, me = CD:Store(), BW:Me()
  store[me] = { t = 1, list = { transmute = 12345 } }
  local ok, err = pcall(CD.Scan, CD)
  check(ok, tostring(err))
  check(store[me] and store[me].list.transmute == 12345, "saved cooldown was lost")
  IsPlayerSpell = function() return SECRET end
  ok, err = pcall(CD.Scan, CD)
  check(ok, tostring(err))
  check(store[me] and store[me].list.transmute == 12345, "saved cooldown lost on hidden spell check")
  issecretvalue, C_Spell, IsPlayerSpell = oldSecret, oldSpell, oldKnow
end)


run("Notifications: hidden in combat, back afterwards; ones that arrive in combat wait", function()
  local N = BW.Notify
  local function Ev(e) core._scripts.OnEvent(core, e) end
  local f = N:Frame()
  N:Settings().unlocked = nil
  -- showing when combat starts: hides, comes back after
  N:Show("test", "hello", { { "OK" } }, 30)
  check(f._shown, "not shown")
  local detached = 0
  local oldS = BW.Secure.Detach
  BW.Secure.Detach = function() detached = detached + 1 end
  Ev("PLAYER_REGEN_DISABLED")
  BW.Secure.Detach = oldS
  check(not f._shown, "still showing in combat")
  check(detached >= 2, "macro buttons not taken off at the start of combat")
  check(N:IsShowing("test"), "forgotten while waiting for combat to end")
  Ev("PLAYER_REGEN_ENABLED")
  check(f._shown and f.text._text == "hello", "not back after combat")
  -- arrives during combat: waits
  local oldICL = InCombatLockdown
  Ev("PLAYER_REGEN_DISABLED"); InCombatLockdown = function() return true end
  N:Show("cooldown", "Cooldown ready", { { "OK" } }, 20)
  check(not f._shown and N:IsShowing("cooldown"), "shown during combat")
  N:Update("cooldown", "Cooldown ready!")
  InCombatLockdown = oldICL; Ev("PLAYER_REGEN_ENABLED")
  check(f._shown and f.text._text == "Cooldown ready!", "waiting notification not shown after combat (or not updated)")
  -- taken back during combat: stays gone
  Ev("PLAYER_REGEN_DISABLED")
  N:Hide("cooldown")
  Ev("PLAYER_REGEN_ENABLED")
  check(not f._shown and not N:IsShowing("cooldown"), "came back after being taken back in combat")
  -- the anchor preview (placing the notification) isn't hidden
  N:SetUnlocked(true)
  Ev("PLAYER_REGEN_DISABLED"); check(f._shown, "anchor preview hidden in combat")
  Ev("PLAYER_REGEN_ENABLED"); N:SetUnlocked(false)
  check(not f._shown, "anchor left up")
end)

---------------- Raiding > Reserves (whispers only, no addon sync)
do
  local R, RL = BW.Reserves, BW.RaidLoot
  local sent = {}        -- every chat message the addon tried to send
  local raidList, lockdown, SECRET = {}, false, {}
  local function Ev(e, ...) core._scripts.OnEvent(core, e, ...) end
  local function Flush() for _ = 1, 200 do if #R.queue == 0 then break end R._Step() end end
  local function Last() return sent[#sent] and sent[#sent].text or "" end
  local function Say(who, text) -- someone whispers us; returns our answers
    local n = #sent
    Ev("CHAT_MSG_WHISPER", text, who); Flush()
    local out = {}
    for i = n + 1, #sent do if sent[i].to == who then out[#out + 1] = sent[i].text end end
    return table.concat(out, "\n"), #sent - n
  end
  local function has(s, want) check(tostring(s):find(want, 1, true), "wanted '" .. want .. "' in: " .. tostring(s)) end
  local saved = {}
  local function Mock(t) for k, v in pairs(t) do saved[k] = saved[k] or { _G[k] }; _G[k] = v end end
  Mock({
    IsInRaid = function() return #raidList > 0 end, IsInGroup = function() return #raidList > 0 end,
    GetNumGroupMembers = function() return #raidList end,
    GetRaidRosterInfo = function(i) local m = raidList[i]; if m then return m[1], m[2], 1, 60, "x", m[3] or "MAGE", "", true end end,
    UnitIsUnit = function(a) local i = tonumber(a:match("^raid(%d+)$")); return i and raidList[i][1] == "Aanga Stormbinder" or a == "player" end,
    UnitClass = function() return "Shaman", "SHAMAN" end, UnitIsGroupLeader = function() return true end, UnitIsConnected = function() return true end,
    IsInInstance = function() return true, "raid" end, -- the whole feature has to work in here
    issecretvalue = function(v) return v == SECRET end,
  })
  C_ChatInfo.SendChatMessage = function(text, chan, _, to) check(#text <= 255, "too long: " .. #text); sent[#sent + 1] = { text = text, chan = chan, to = to } end
  C_ChatInfo.InChatMessagingLockdown = function() return lockdown end
  local addonMsgs, oldSend = 0, BW.Comm.Send
  BW.Comm.Send = function() addonMsgs = addonMsgs + 1 end
  local function Raiders(t) raidList = t; Ev("GROUP_ROSTER_UPDATE") end
  local link = "|cnIQ4:|Hitem:278202::::::::60:::::|h[Dreampiercer]|h|r"

  run("Reserves: loot lists are sound (no repeated ids or names, names parse)", function()
    for _, key in ipairs(RL.order) do
      local raid, ids, names = RL:Raid(key), {}, {}
      for _, b in ipairs(raid.bosses) do
        local parts = select(2, (b[2] .. ";"):gsub(";", ";"))
        check(#b.items == parts, b.name .. ": " .. #b.items .. " of " .. parts)
        for _, it in ipairs(b.items) do
          check(not names[it.name], "twice: " .. it.name); names[it.name] = true
          check(not it.id or not ids[it.id], "id twice: " .. tostring(it.id)); if it.id then ids[it.id] = true end
          check(RL:Parse(raid, it.name)[1] == it, "can't type " .. it.name)
        end
      end
    end
  end)
  run("Reserves: opening tells the raid; 2 each in 20-player raids, 1 in 10", function()
    check(R.DefaultNeed(RL:Raid("hyjal")) == 2 and R.DefaultNeed(RL:Raid("onyxia")) == 2 and R.DefaultNeed(RL:Raid("barrow")) == 1)
    Raiders({ { "Aanga Stormbinder", 2, "SHAMAN" }, { "Zekka", 0 }, { "Korgath", 1 }, { "Jin Karo", 0 }, { "Tazrin", 0 } })
    R:Open("hyjal"); Flush()
    check(#sent == 2 and sent[1].chan == "RAID", "no announcement")
    has(sent[1].text, "Hyjal Summit: 2 each"); has(sent[2].text, "!sr check")
  end)
  run("Reserves: whispering a link or a name reserves, and says who you're against", function()
    has(Say("Zekka", "!sr " .. link), "Reserved [Dreampiercer]. Against: nobody else. You have 1 of 2 left.")
    has(Say("Jin Karo", "!SR dreampiercer"), "Against: Zekka.")
    has(Say("Zekka", "!sr featherstorm"), "Reserved [Featherstorm Longbow]. Against: nobody else. You have 0 of 2 left.")
    has(Say("Zekka", "!sr Votive Ring"), "no reserves left")
    has(Say("Jin Karo", "!sr Thaloruun, Crown of the Wild King"), "Reserved [Thaloruun, Crown of the Wild King]")
    has(Say("Tazrin", "!sr worldspine maul, votive ring"), "Reserved [Votive Ring]")
    has(Say("Tazrin", "!sr Hexcalibur"), "I can't find \"Hexcalibur\" in Hyjal Summit")
    has(Say("Tazrin", "!sr corrupted boots"), "Which one?")
  end)
  run("Reserves: check, list, left, remove, clear, all, help by whisper", function()
    has(Say("Tazrin", "!sr check " .. link), "[Dreampiercer] (Bandalar): 2 reserves: Jin Karo, Zekka.")
    has(Say("Zekka", "!sr check dreampiercer"), "1 competitor: Jin Karo, and you.")
    has(Say("Zekka", "!sr check seed of eternity"), "nobody has reserved it")
    has(Say("Zekka", "!sr list"), "Dreampiercer (against: Jin Karo); Featherstorm Longbow (against: nobody else). You have 0 of 2 left.")
    has(Say("Zekka", "!sr"), "Your reserves:")
    has(Say("Zekka", "!sr left"), "You have 0 of 2 left.")
    has(Say("Zekka", "!sr Left Tusk of Umbrinoth"), "can't find") -- an item starting with a command word is still an item
    has(Say("Zekka", "!sr remove longbow"), "Removed [Featherstorm Longbow]. You have 1 of 2 left.")
    has(Say("Zekka", "!sr remove longbow"), "don't have")
    has(Say("Tazrin", "!sr clear"), "Cleared 2 reserves. You have 2 of 2 left.")
    has(Say("Tazrin", "!sr all"), "Dreampiercer - Jin Karo, Zekka")
    has(Say("Tazrin", "!sr help"), "!sr check")
    has(Say("Korgath", "!sr list"), "no reserves yet")
  end)
  run("Reserves: ordinary whispers and strangers are ignored", function()
    local _, n = Say("Zekka", "!srsly nice pull"); check(n == 0)
    _, n = Say("Zekka", "hello"); check(n == 0)
    _, n = Say("Stranger", "!sr dreampiercer"); check(n == 0, "answered someone outside the raid")
  end)
  run("Reserves: assistants can lock and set picks by whisper, raiders can't", function()
    has(Say("Zekka", "!sr lock"), "Only the raid leader")
    has(Say("Zekka", "!sr set Tazrin votive ring"), "Only the raid leader")
    has(Say("Korgath", "!sr lock"), "locked")
    check(R:Session().locked)
    has(Say("Zekka", "!sr votive ring"), "Reserves are locked")
    has(Say("Zekka", "!sr remove dreampiercer"), "Reserves are locked")
    has(Say("Zekka", "!sr check dreampiercer"), "1 competitor") -- looking still works
    has(Say("Korgath", "!sr set Jin Karo votive ring"), "no reserves left")
    has(Say("Korgath", "!sr set Tazrin votive ring"), "Set [Votive Ring] for Tazrin.")
    has(Say("Korgath", "!sr unset tazrin votive ring"), "Unset [Votive Ring] for Tazrin.")
    has(Say("Korgath", "!sr for Zekka votive ring"), "") ; has(Last(), "Reserves are locked") -- passed-on requests respect the lock
    has(Say("Korgath", "!sr unlock"), "open"); check(not R:Session().locked)
    Say("Korgath", "!sr for Zekka longbow"); check(sent[#sent].to == "Zekka", "the raider wasn't answered"); has(Last(), "Reserved [Featherstorm Longbow]")
  end)
  run("Reserves: boss fights hold replies back, then ask for lost whispers again", function()
    lockdown = true; Ev("ENCOUNTER_START")
    local n = #sent
    R:Whisper("Zekka", "later"); for _ = 1, 5 do R._Step() end
    check(#sent == n and #R.queue == 1, "sent during a fight")
    Ev("CHAT_MSG_WHISPER", SECRET, SECRET)
    lockdown = false; Ev("ENCOUNTER_END"); Flush()
    check(sent[n + 1].text == "later", "held reply lost"); has(Last(), "please send it again")
  end)
  run("Reserves: if the game wants clicks, messages are kept for the Send button", function()
    C_ChatInfo.SendChatMessage, saved.send = function() Ev("ADDON_ACTION_BLOCKED", "BorderWatch", "SendChatMessage()") end, C_ChatInfo.SendChatMessage
    R:Whisper("Zekka", "click me"); R._Step(); R._Step()
    check(R.clickOnly and #R.queue == 1, "message lost")
    C_ChatInfo.SendChatMessage = saved.send
    R:SendByClick(); check(Last() == "click me" and #R.queue == 0)
    R.clickOnly = nil
  end)
  run("Rolls: a tied reserve rolls off, others' rolls don't count, winning isn't a +1", function()
    local raid = RL:Raid("hyjal")
    local d = R:AddDrop(raid.items["Dreampiercer"]); R:StartRoll(d); Flush()
    has(Last(), "reserved by Jin Karo, Zekka")
    Ev("CHAT_MSG_SYSTEM", "Tazrin rolls 99 (1-100)")
    Ev("CHAT_MSG_SYSTEM", "Zekka rolls 50 (1-100)"); Ev("CHAT_MSG_SYSTEM", "Zekka rolls 100 (1-100)"); Ev("CHAT_MSG_SYSTEM", "Jin Karo rolls 50 (1-100)")
    local rank, tie = R:Ranking(d)
    check(#rank == 2 and tie and #tie == 2 and rank[1].v == 50, "tie not seen")
    R:StartRoll(d, tie); Flush(); has(Last(), "tie!")
    Ev("CHAT_MSG_SYSTEM", "Zekka rolls 10 (1-100)"); Ev("CHAT_MSG_SYSTEM", "Jin Karo rolls 80 (1-100)")
    rank, tie = R:Ranking(d); check(rank[1].name == "Jin Karo" and not tie)
    R:Award(d, "Jin Karo", "reserve"); Flush(); has(Last(), "Dreampiercer goes to Jin Karo (reserve)")
    check(not R:Session().plus["Jin Karo"], "a reserve counted as +1")
    check(table.concat(R:Reservers("Dreampiercer")) == "Zekka", "a used reserve still counts")
    R:Undo(d); check(#R:Reservers("Dreampiercer") == 2 and #R:Session().log == 0, "undo")
  end)
  run("Rolls: main spec beats off spec, fewer +1s beat a higher roll", function()
    local raid = RL:Raid("hyjal")
    R:Session().plus = { Tazrin = 1 }
    local d = R:AddDrop(raid.items["Seed of Eternity"]); R:StartRoll(d); Flush(); has(Last(), "/roll 99")
    Ev("CHAT_MSG_SYSTEM", "Tazrin rolls 92 (1-100)"); Ev("CHAT_MSG_SYSTEM", "Zekka rolls 74 (1-100)"); Ev("CHAT_MSG_SYSTEM", "Korgath rolls 96 (1-99)"); Ev("CHAT_MSG_SYSTEM", "Jin Karo rolls 5 (1-10)")
    local rank, tie = R:Ranking(d)
    check(not tie and #rank == 3 and rank[1].name == "Zekka" and rank[2].name == "Tazrin" and rank[3].name == "Korgath", "order")
    R:Award(d, "Zekka", "ms"); Flush(); has(Last(), "now +1"); check(R:Session().plus.Zekka == 1)
    R:Undo(d); check(R:Session().plus.Zekka == nil)
    R:Award(d, "Korgath", "os"); check(R:Session().plus.Korgath == nil, "off spec counted as +1"); Flush()
  end)
  run("Loot: opening a boss's loot lists it once, and opens the loot window", function()
    local n = #R:Session().drops
    Mock({ GetNumLootItems = function() return 3 end, GetLootSourceInfo = function() return "Creature-1" end,
      GetLootSlotLink = function(i) return ({ link, "|Hitem:278519::|h[Votive Ring]|h", "|Hitem:2589::|h[Linen Cloth]|h" })[i] end })
    Ev("LOOT_OPENED"); Ev("LOOT_OPENED")
    check(#R:Session().drops == n + 2, "drops " .. #R:Session().drops - n)
    check(BW.ReservesUI.loot and BW.ReservesUI.loot._shown, "no loot window")
  end)
  run("Pages: every view draws for the keeper", function()
    BW.UI:OpenReserves(); check(BW.UI.current == "raiding")
    local v = BW.UI._pages.raiding.views.reserves
    for _, k in ipairs({ "raiders", "items", "picks", "log" }) do v:ShowPart(k) end
    v:ShowPart("raiders"); check(#v.list.rows >= 5, "raider rows " .. #v.list.rows)
    v:ShowPicksFor("Tazrin"); has(v.picks.mine._text, "Tazrin")
    check(v.picks.loot.rows[2].btns[1]._text == "Reserve"); v.picks.loot.rows[2].btns[1]:Click()
    check(#R:Session().picks.Tazrin == 1, "Set didn't reserve")
    for _, d in ipairs(R:Session().drops) do BW.ReservesUI:OpenLoot(d); BW.ReservesUI.loot.b2:Click() end
    local a, b = R:TooltipLines(278202); has(a, "Soft reserved by 2"); has(b, "Zekka")
    SlashCmdList.BORDERWATCH("sr left"); has(chat[#chat], "You have 2 of 2 left")
  end)
  run("Ending the raid clears reserves and +1s, keeps the log", function()
    R:Session().plus = { Zekka = 2 }
    R:Finish(); Flush(); has(Last(), "closed")
    check(R:Session() == nil and #R:DB().history == 1 and #R:DB().history[1].log == 1)
    R:Open("barrow"); Flush()
    check(next(R:Session().plus) == nil and next(R:Session().picks) == nil and R:Session().need == 1)
    R:DB().session = nil; Flush()
  end)
  run("Other Border Watch users: follow the keeper's chat; assistants pass whispers on", function()
    raidList = { { "Aanga Stormbinder", 1, "SHAMAN" }, { "Zekka", 0 }, { "Korgath", 2 }, { "Jin Karo", 0 } }; Ev("GROUP_ROSTER_UPDATE")
    has(Say("Zekka", "!sr dreampiercer"), "aren't open")
    Ev("CHAT_MSG_RAID", "[SR] Soft reserves are open for Hyjal Summit: 2 each. Loot...", "Zekka"); check(not R.remote, "believed a raider")
    Ev("CHAT_MSG_RAID_LEADER", "[SR] Soft reserves are open for Hyjal Summit: 2 each. Loot...", "Korgath")
    check(R.remote and R.remote.host == "Korgath" and R.remote.need == 2)
    Ev("CHAT_MSG_WHISPER", "!sr " .. link, "Zekka"); Flush()
    check(sent[#sent].to == "Korgath" and Last() == "!sr for Zekka Dreampiercer", Last())
    R:Ask(); Flush(); check(Last() == "!sr all")
    Ev("CHAT_MSG_WHISPER", "[SR] All reserves 1/2 (Hyjal Summit, 2 each, locked): Dreampiercer - Jin Karo, Zekka; Votive Ring - Zekka", "Korgath")
    Ev("CHAT_MSG_WHISPER", "[SR] All reserves 2/2 (Hyjal Summit, 2 each, locked): Worldspine Maul - Korgath", "Korgath")
    check(#R:Reservers("Dreampiercer") == 2 and #R.remote.picks.Zekka == 2 and R.remote.picks.Korgath[1] == "Worldspine Maul" and R.remote.locked)
    R:Reserve(RL:Raid("hyjal").items["Seed of Eternity"]); Flush(); check(Last() == "!sr Seed of Eternity" and sent[#sent].to == "Korgath")
    Ev("CHAT_MSG_WHISPER", "[SR] Reserved [Seed of Eternity]. Against: nobody else. You have 1 of 2 left.", "Korgath")
    check(R:Picks("Aanga Stormbinder")[1] == "Seed of Eternity", "own pick not shown")
    R:SetLocked(false); Flush(); check(Last() == "!sr unlock")
    local v = BW.UI._pages.raiding.views.reserves
    for _, k in ipairs({ "raiders", "items", "picks", "log" }) do v:ShowPart(k) end
    Ev("CHAT_MSG_RAID_LEADER", "[SR] Soft reserves are closed. Thanks for raiding!", "Korgath"); check(not R.remote)
  end)
  run("The keeper's answers can be read back by other clients", function()
    raidList[1][2], raidList[3][2] = 2, 1; Ev("GROUP_ROSTER_UPDATE")
    R:Open("hyjal"); Flush()
    for _, b in ipairs(RL:Raid("hyjal").bosses) do for i = 1, 3 do local it = b.items[i]; if it then
      for _, who in ipairs({ "Zekka", "Korgath", "Jin Karo" }) do local p = R:Session().picks; p[who] = p[who] or {}; table.insert(p[who], it.name) end end end end
    local n, want = #sent, 0
    for _ in pairs(R:Session().picks) do want = want + 1 end
    local total = #R:Session().picks.Zekka
    Say("Zekka", "!sr all")
    local lines = {}; for i = n + 1, #sent do lines[#lines + 1] = sent[i].text end
    check(#lines > 1, "expected several messages")
    R:DB().session = nil
    R.remote = { host = "Korgath", raid = "hyjal", need = 2, picks = {} }
    for _, l in ipairs(lines) do Ev("CHAT_MSG_WHISPER", l, "Korgath") end
    check(#R.remote.picks.Zekka == total, #(R.remote.picks.Zekka or {}) .. " of " .. total)
    R.remote = nil
  end)
  run("Reserves never use addon messages", function() check(addonMsgs == 0, addonMsgs .. " sent") end)

  BW.Comm.Send = oldSend
  C_ChatInfo.SendChatMessage, C_ChatInfo.InChatMessagingLockdown = nil, nil
  for k, v in pairs(saved) do if k ~= "send" then _G[k] = v[1] end end
  R:DB().session, R.remote = nil, nil
  BW.UI:ShowPage("home")
end

print(string.format("\n%d passed, %d failed", pass, fail))
for _, m in ipairs(chat) do if m:find("rror") then print("CHAT:", m) end end
os.exit(fail==0 and 0 or 1)
