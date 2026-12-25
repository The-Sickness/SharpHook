-- The compact HUD owns the tabs. Floating windows never own secure controls.
local _, ns = ...
local P = { tabs = {}, frames = {} }
ns.panels = P
local function Text(f,x,y,w,size)
	local t = f:CreateFontString(nil,"OVERLAY")
	ns.skin:Font(t,size or 12,"")
	t:SetPoint("TOPLEFT",x,-y)
	t:SetWidth(w)
	t:SetWordWrap(false)
	t:SetJustifyH("LEFT")
	return t
end

local function Button(parent,x,y,w,label,click)
	local f = CreateFrame("Button",nil,parent)
	f:SetPoint("TOPLEFT",x,-y)
	f:SetSize(w,22)
	local glow = f:CreateTexture(nil,"HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetColorTexture(.3,.8,1,.16)
	f.caption = Text(f,0,5,w,11)
	f.caption:SetJustifyH("CENTER")
	f.caption:SetText(label)
	f:SetScript("OnClick",click)
	return f
end

function P:Add(name, render, open)
	self.tabs[#self.tabs+1] = {name=name, render=render, open=open}
end

local function Detail(f,i,label,value)
	f.lines[i]:SetText(label)
	f.values[i]:SetText(value or "")
end

P:Add("Fishing",function(f)
	local s = ns.tracker:Session()
	local info = ns.tracker:SkillInfo()
	Detail(f,1,"Fishing skill",info.base.." / "..info.max.."  |cff6adcca+"..info.bonus.."|r")
	Detail(f,2,"Successful casts",s.casts > 0 and string.format("%.1f%%",100*s.catches/s.casts) or "-")
	Detail(f,3,"Average bite",string.format("%.1fs",ns.tracker:AvgBite()))
	Detail(f,4,"Recent catches")
	for i,icon in ipairs(f.icons) do
		local id = s.recent[i]
		icon:SetShown(id ~= nil)
		if id then
			icon:SetTexture(ns.api.ItemIcon(id))
			local _,_,q = ns.api.ItemInfo(id)
			local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
			f.edges[i]:SetColorTexture(c and c.r or .4,c and c.g or .5,c and c.b or .6,1)
		end
		f.edges[i]:SetShown(id ~= nil)
	end
	f.bar:SetValue(info.base/math.max(1,info.max))
end,"zone")

P:Add("Economy",function(f)
	local s = ns.tracker:Session()
	local gross,cost = ns.tracker:SessionValue(),s.lureCost or 0
	local best,value = nil,0
	for id in pairs(s.items) do
		local p = ns.prices:Get(id)
		if p > value then best,value = id,p end
	end
	Detail(f,1,"Gross per hour",s.active >= 60 and ns.FormatMoney(ns.tracker:ValuePerHour()) or "Under 1 min")
	Detail(f,2,"Lure expense",ns.FormatMoney(cost))
	Detail(f,3,"Estimated net",(gross < cost and "- " or "")..ns.FormatMoney(math.abs(gross-cost)))
	Detail(f,4,best and (ns.api.ItemInfo(best) or "Top item") or "Top item",best and ns.FormatMoney(value) or "-")
end,"records")

P:Add("Explorer",function(f)
	local map,x,y = ns.api.PlayerXY()
	local nearby = {}
	if map then
		for _,p in ipairs(ns.map:Pools(map)) do
			nearby[#nearby+1] = {pool=p,yd=ns.map:Yards(map,x,y,p.x,p.y)}
		end
		table.sort(nearby,function(a,b) return a.yd < b.yd end)
	end
	for i=1,3 do
		local entry = nearby[i]
		if entry then
			local wait = ns.smart:WaitFor(entry.pool,map)
			Detail(f,i,entry.pool.name,string.format("%.0f yd   %s",entry.yd,wait>0 and ("~"..ns.FormatClock(wait)) or "Check"))
		else
			Detail(f,i,i==1 and "No pool spots logged" or "")
		end
	end
	local top = ns.smart:Plan("gold",30)[1]
	Detail(f,4,top and top.zone or "Fish 5 min for a tip",top and "Best 30m value" or "")
end,"pools")

P:Add("Watch",function(f)
	local list = ns.db.watch and ns.watch:Recent(60) or {}
	for i=1,3 do
		local e = list[i]
		local icon = f.classes[i]
		local uv = e and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[e.classFile]
		icon:SetShown(uv ~= nil)
		if uv then icon:SetTexCoord(unpack(uv)) end
		if e then
			local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[e.classFile]
			f.lines[i]:SetTextColor(c and c.r or 1,c and c.g or 1,c and c.b or 1)
			local flag = e.targeting and "|cffff6655Targeting|r" or e.stealth and "Lost" or e.source=="net" and "Shared" or "Seen"
			Detail(f,i,e.name or "Unknown",flag.."  "..math.floor(GetTime()-e.t).."s")
		else
			f.lines[i]:SetTextColor(1,1,1)
			Detail(f,i,i==1 and (ns.db.watch and "No recent sightings" or "Watchtower off") or "")
		end
	end
	local level,weight = ns.pvp:DangerLevel()
	Detail(f,4,"Local activity",ns.db.dangerMap and weight>0 and level or "Unknown")
end,"pvp")

function P:Refresh()
	for _,tab in ipairs(self.tabs) do
		local f = self.frames[tab.name]
		if f and f:IsShown() then tab.render(f) end
	end
end

local function MakePanel(tab,i)
	local key = tab.name
	local f = CreateFrame("Frame",nil,UIParent)
	f:Hide()
	f:SetSize(352,132)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart",function(self)
		if ns.db.hud.floating[key] and not ns.db.hud.locked and not InCombatLockdown() then self:StartMoving() end
	end)
	f:SetScript("OnDragStop",function(self)
		self:StopMovingOrSizing()
		if ns.db.hud.floating[key] then
			local point,_,relative,x,y = self:GetPoint()
			ns.db.hud.floating[key] = {point,relative,x,y}
		end
	end)
	local bg = f:CreateTexture(nil,"BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture("Interface\\Buttons\\WHITE8x8")
	local rule = f:CreateTexture(nil,"ARTWORK")
	rule:SetPoint("TOPLEFT")
	rule:SetPoint("BOTTOMLEFT")
	rule:SetWidth(3)
	rule:SetColorTexture(1,1,1,1)
	ns.skin:Panel(f,bg,{},rule)
	f.title = Text(f,13,9,166,12)
	f.title:SetText("|cff6ae3ce"..key.."|r")
	Button(f,183,4,62,"Journal",function() ns.journal:Show(tab.open) end)
	f.pin = Button(f,248,4,63,"Detach",function() P:Detach(key,i) end)
	Button(f,317,4,24,"X",function()
		local h = ns.db.hud
		h.floating[key] = nil
		if h.activeTab==key then h.activeTab="" end
		P:Layout()
	end)
	f.lines,f.values,f.icons,f.edges,f.classes = {},{},{},{},{}
	for n=1,4 do
		local y = 34+(n-1)*22
		local left = key=="Watch" and n<4 and 36 or 13
		f.lines[n]=Text(f,left,y,202-left)
		f.values[n]=Text(f,204,y,134)
		f.values[n]:SetJustifyH("RIGHT")
		if key=="Watch" and n<4 then
			local icon = f:CreateTexture(nil,"ARTWORK")
			icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
			icon:SetSize(16,16)
			icon:SetPoint("TOPLEFT",13,-y+1)
			f.classes[n]=icon
		end
	end
	if key=="Fishing" then
		for j=1,6 do
			local icon=f:CreateTexture(nil,"OVERLAY")
			icon:SetPoint("TOPRIGHT",-16-(j-1)*24,-97)
			icon:SetSize(18,18)
			local edge=f:CreateTexture(nil,"ARTWORK")
			edge:SetPoint("CENTER",icon,"CENTER")
			edge:SetSize(20,20)
			f.icons[j],f.edges[j]=icon,edge
		end
	end
	f.bar=CreateFrame("StatusBar",nil,f)
	f.bar:SetPoint("BOTTOMLEFT",13,6)
	f.bar:SetSize(325,4)
	f.bar:SetMinMaxValues(0,1)
	ns.skin:Bar(f.bar,"skill")
	f.bar:SetShown(key=="Fishing" or key=="Goals" or key=="Guide")
	return f
end

function P:Select(key)
	local h = ns.db.hud
	if h.floating[key] then self.frames[key]:Raise() return end
	h.activeTab = h.activeTab==key and "" or key
	self:Layout()
end

function P:Detach(key,i)
	local h = ns.db.hud
	if h.floating[key] then
		h.floating[key]=nil
		h.activeTab=key
	else
		h.floating[key]={"CENTER","CENTER",-210,300-138*(i or 1)}
		if h.activeTab==key then h.activeTab="" end
	end
	self:Layout()
end

function P:Reset()
	ns.db.hud.floating={}
	ns.db.hud.activeTab="Fishing"
	self:Layout()
end

function P:Build(deck)
	self.deck=deck
	local width=328/#self.tabs
	for i,tab in ipairs(self.tabs) do
		local key=tab.name
		self.frames[key]=MakePanel(tab,i)
		tab.button=Button(deck.detail,(i-1)*width,56,width,key,function() P:Select(key) end)
	end
	C_Timer.NewTicker(2,function() P:Refresh() end)
end

function P:Layout()
	if not self.deck then return end
	if InCombatLockdown() then return ns:AfterCombat("panelLayout",function() P:Layout() end) end
	local h = ns.db.hud
	local compact = self.deck:IsShown() and h.layout=="compact"
	for _,tab in ipairs(self.tabs) do
		local k=tab.name
		local f,pos=self.frames[k],h.floating[k]
		local active = h.activeTab==k
		tab.button.caption:SetText((pos and "|cffffcb70" or active and "|cff6ae3ce" or "|cff9daebd")..k.."|r")
		f:ClearAllPoints()
		f:SetScale(pos and h.panelScale or h.scale)
		f:SetAlpha(h.panelAlpha)
		if pos then
			f:SetPoint(pos[1],UIParent,pos[2],pos[3],pos[4])
		else
			local bottom=self.deck:GetBottom()
			if bottom and bottom<140 then
				f:SetPoint("BOTTOMLEFT",self.deck,"TOPLEFT",0,3)
			else
				f:SetPoint("TOPLEFT",self.deck,"BOTTOMLEFT",0,-3)
			end
		end
		f.pin.caption:SetText(pos and "Dock" or "Detach")
		f:SetShown((pos and ns.hud:Want()) or (not pos and compact and active) or false)
	end
	self:Refresh()
end
ns:Listen("STATS",function() P:Refresh() end)
ns:Listen("HOSTILE",function() P:Refresh() end)
ns:Listen("HOSTILE_NET",function() P:Refresh() end)
