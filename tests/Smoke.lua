-- Run from the repository root with lua tests/Smoke.lua. Simulates selected events without a WoW client.
UIErrorsFrame={AddMessage=function()end}
WorldFrame={HookScript=function()end} C_Map={}
local n={}
local function noop() end
local now=5000
time=function() return math.floor(now) end
GetTime=function()return now end
date=os.date
local scripts={}
local timers={}
local frames={}
local mt={}
local function obj(name)
 local o=setmetatable({scripts={},shown=true,nam=name},mt)
 if name then _G[name]=o end
 return o
end
local methods={
 CreateTexture=function()return obj()end, CreateFontString=function()return obj()end,
 CreateAnimationGroup=function()return obj()end,CreateAnimation=function()return obj()end,
 SetScript=function(self,k,f)self.scripts[k]=f end,HookScript=function(self,k,f)self.scripts[k]=f end,
 Show=function(self)self.shown=true end,Hide=function(self)self.shown=false end,
 IsShown=function(self)return self.shown end,SetShown=function(self,b)self.shown=b end,
 GetTop=function()return 500 end,GetBottom=function()return 200 end,GetWidth=function(self)return self.w or 420 end,GetHeight=function()return 400 end,
 SetSize=function(self,w,h)self.w=w self.h=h end,GetName=function(self)return self.nam end,GetOwner=function()end,
 GetFrameLevel=function()return 1 end,GetText=function(self)return self.txt or "" end,SetText=function(self,t)self.txt=t end,
 GetFont=function()return "font",12,"" end, GetVerticalScroll=function()return 0 end,
 GetStringWidth=function()return 50 end,GetStringHeight=function()return 10 end,GetScale=function()return 1 end}
mt.__index=function(self,k)if methods[k] then return methods[k] end if k:match("^[A-Z]") then return noop end end
CreateFrame=function(t,name,parent,template)local f=obj(name) frames[#frames+1]=f return f end
UIParent=obj("UIParent") GameTooltip=obj("GameTooltip") Minimap=obj("Minimap")
GameTooltipTextLeft1=obj() GameTooltipTextLeft1:SetText("Oily Blackmouth School")
tinsert=table.insert UISpecialFrames={} SlashCmdList={} unpack=table.unpack
wipe=function(t) for k in pairs(t)do t[k]=nil end end
C_Timer={After=function(d,f)timers[#timers+1]=f end,NewTimer=function(d,f)timers[#timers+1]=f return obj() end,NewTicker=function(d,f)scripts[#scripts+1]=f return obj()end}
local function flush()local q=timers timers={} for _,f in ipairs(q)do f()end end
GetAddOnMetadata=function()return '2' end
local errors=0
geterrorhandler=function()return function(e) print('ERROR',e)errors=errors+1 end end
InCombatLockdown=function()return false end
UnitExists=function()return false end
UnitName=function()return 'me' end
GetRealZoneText=function()return 'Beach' end
GetRealmName=function()return 'realm' end
UnitFactionGroup=function()return 'Alliance' end
GetCVar=function()return '0' end
GetCVarBool=function()return false end
GetBindingKey=function()return 'K' end
GetBindingAction=function()return '' end
GetWeaponEnchantInfo=function()return false,0 end
GetInventoryItemID=function(_,slot)return slots[slot] end
slots={[16]=100,[17]=200}
RegisterStateDriver=noop SetCVar=noop PlaySound=noop
GetContainerNumSlots=function()return 0 end
GetItemCount=function()return 1 end
GetItemInfo=function(id)return 'Fish'..id,nil,1,nil,nil,nil,nil,nil,nil,123,100 end
GetItemInfoInstant=function(id)return id,nil,nil,nil,nil,2,id==300 and 20 or 2 end
EquipItemByName=function(id,s) slots[s]=id if id==300 then slots[17]=nil end end
GetSpellInfo=function()return 'Fishing' end
IsInGuild=function()return true end
IsInGroup=function()return false end
local sent=0
C_ChatInfo={SendAddonMessage=function()sent=sent+1 end}
strsplit=function(_,s)return s:match('(%w+)|(%w+)|(%w+)')end
IsFishingLoot=function()return true end
GetNumLootItems=function()return 1 end
GetLootSlotLink=function()return 'item:123' end
GetLootSlotInfo=function()return '','',2 end
GetContainerNumFreeSlots=function()return 4,0 end
local num=0
for file in io.lines('SharpHook.toc')do if file:find('.lua',1,true)then
 assert(loadfile(file))('SharpHook',n) num=num+1 end end
print('Loaded modules',num)
local function fire(e,...)frames[1].scripts.OnEvent(nil,e,...)end
n.api.PlayerXY=function()return 1,.1,.1 end
n.api.MapID=function()return 1 end
n.fish.GetSkill=function()return 100,101,0 end
fire('ADDON_LOADED','SharpHook')
fire('PLAYER_LOGIN')
n.cdb.fishSet={[16]=300,[17]=false}
n.cdb.normalSet={[16]=111,[17]=222}
n.fish:ToFishing()
assert(slots[16]==300)
fire('PLAYER_EQUIPMENT_CHANGED',16)
n.fish:ToNormal()
assert(slots[16]==100 and slots[17]==200 and n.cdb.normalSet[17]==222)
fire('PLAYER_EQUIPMENT_CHANGED',16)
n.fish:ToFishing()
fire('PLAYER_EQUIPMENT_CHANGED',16)
n.db.shareGuild=false n.db.shareParty=false
GameTooltip.scripts.OnShow(GameTooltip)
local p=n.map:Pools(1)[1]
assert(p,'missing pool')
n:Fire('CAST')
now=now+10
fire('LOOT_READY') fire('LOOT_OPENED')
assert(not n.db.fish[123])
fire('LOOT_SLOT_CLEARED',1) fire('LOOT_SLOT_CLEARED',1) fire('LOOT_CLOSED')
assert(n.db.fish[123].n==2 and n.tracker:Session().catches==1)
assert(p.fishedAt==now)
local t=p.fishedAt
now=now+5
n:Fire('CAST') fire('LOOT_READY') fire('LOOT_CLOSED')
assert(p.fishedAt==t and n.db.fish[123].n==2)
now=now+1801
for _,f in ipairs(scripts)do f()end
assert(n.tracker:Session().active==75,n.tracker:Session().active)
n:Fire('CAST')
assert(n.tracker:Session().casts==1)
fire('CHAT_MSG_ADDON','SharpHook','Q|v1|1','GUILD','friend')
flush()
local function pump()for _,f in ipairs(frames)do if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f,.2) end end end
pump()
assert(sent==0)
n.db.shareGuild=true
fire('CHAT_MSG_ADDON','SharpHook','Q|v1|1','GUILD','friend')
flush() pump() assert(sent==1,sent)
fire('PLAYER_DEAD')
assert(not next(n.db.danger))
n.db.zones.Beach.seconds=310
assert(n.smart:Plan('skill',120)[1].points<=1)
n.options:Open('looks')
for _,key in ipairs({'zone','zones','fish','plan','records','pvp','trophies','pools'})do n.journal:Show(key)end
assert(errors==0,errors)
print('PASS')
-- Channel suppression applies even after a message has been queued.
n.share:SendPool(1,p)
n.db.shareGuild=false
now=now+1
pump()
assert(sent==1)
n.db.shareGuild=true
fire('CHAT_MSG_ADDON','SharpHook','Q|v1|1','PARTY','friend')
flush() pump() assert(sent==1)
n.db.shareGuild=false
-- Targeting alone and an unrelated death must not add an attack or kill.
local e={name="Other",t=now,guid="abc",source="nameplate1",targeting=true}
n.watch.seen.abc=e
UnitExists=function()return true end
UnitCanAttack=UnitExists UnitIsPlayer=UnitExists UnitIsUnit=UnitExists
UnitGUID=function()return "abc" end
UnitIsDeadOrGhost=function()return false end
UnitAffectingCombat=UnitIsDeadOrGhost
n.db.watchFlash=false n.db.watchSound=false n.db.callParty=false
n:Fire("COMBAT_START")
fire('PLAYER_DEAD')
assert(not n.db.nemesis.Other and not next(n.db.danger))
UnitAffectingCombat=UnitExists
e.lastStrong=now
e.alertTimes={targeting=now}
n:Fire("COMBAT_START")
assert(n.db.nemesis.Other.attacks==1)
fire('PLAYER_DEAD')
assert(n.db.nemesis.Other.kills==1)
fire('PLAYER_DEAD')
assert(n.db.nemesis.Other.kills==1)
if n.supplies then
 local cmd=SlashCmdList.SHARPHOOK
 for _,mode in ipairs({'compact','strip','full','compact'})do
  cmd('layout '..mode)
  assert(SharpHookCompact.shown==(mode~='full') and SharpHookHUD.shown==(mode=='full'))
  if mode~='full' then assert(SharpHookCompact.detail.shown==(mode=='compact')) end
 end
 assert(n.supplies.free==20 and n.supplies.lures==6)
 local played=0
 PlaySound=function()played=played+1 end
 GetContainerNumFreeSlots=function(bag)if bag==1 then return 50,1 end return 1,0 end
 fire('BAG_UPDATE_DELAYED') fire('BAG_UPDATE_DELAYED')
 assert(played==1 and n.supplies.free==4)
 GetContainerNumFreeSlots=function()return 0,0 end
 fire('BAG_UPDATE_DELAYED') fire('BAG_UPDATE_DELAYED')
 assert(played==2)
 n.db.sounds.lures='Off'
 GetItemCount=function()return 0 end
 fire('BAG_UPDATE_DELAYED')
 assert(played==2 and n.supplies.lures==0)
 cmd('fish')
 local tools=SharpHookJournal.tools
 for _,term in ipairs({'fish123','beach','no match','123',''})do
  tools.search:SetText(term)
  tools.search.scripts.OnTextChanged(tools.search)
  local ok=false
  for _,f in ipairs(frames) do if f.itemID==123 and f.shown and f.onClick then ok=true end end
  assert(ok==(term~='no match'),term)
 end
 for i=1,6 do tools.by.scripts.OnClick() end
 for i=1,4 do tools.sort.scripts.OnClick() end
 for _,k in ipairs({'sounds','lookout','logbook','tackle','charts','callouts','looks'})do n.options:Open(k)end
 cmd('summary')
 assert(SharpHookSummary.shown)
 SharpHookSummary:Hide()
 slots[16]=100
 fire('PLAYER_EQUIPMENT_CHANGED',16)
 flush()
 assert(SharpHookSummary.shown)
 assert(not SharpHookCompact.shown and not SharpHookHUD.shown)
end
assert(errors==0,errors)
print("PASS extended")
