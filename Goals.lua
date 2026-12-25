-- Contracts are repeatable. First completions unlock SharpHook-only titles.
local _,ns = ...
local G = {}
ns.goals = G
local contracts = {
	{"provider","The Provider","Land 100 successful casts","catch",100,"Provider"},
	{"treasure","Treasure Hunter","Loot 3 notable items","rare",3,"Treasure Hunter"},
	{"angler","Master Angler","Land 50 catches without an escape or early pull","streak",50,"Master Angler"},
	{"merchant","The Merchant","Loot an estimated 50 gold in catches","value",500000,"Merchant"},
	{"explorer","The Explorer","Land catches in 5 different zones","zone",5,"Explorer"},
	{"front","Behind Enemy Lines","Land 25 catches in contested territory","contested",25,"Frontier Angler"},
}
local byID={}
for _,c in ipairs(contracts) do byID[c[1]]=c end
local personal={
	catch={"Successful casts"}, minutes={"Active minutes"},
	value={"Estimated gold"}, skill={"Skill points gained"}, item={"Specific item"},
}
local function State() return ns.cdb.progress end
local function Refresh()
	ns:Fire("GOALS_CHANGED")
	ns.panels:Refresh()
end
local function Progress(a)
	if not a then return "-" end
	if a.kind=="value" then return string.format("%.2fg / %dg",a.n/10000,a.target/10000) end
	if a.kind=="minutes" then return ns.FormatClock(a.n).." / "..(a.target/60).."m" end
	return math.floor(a.n).." / "..a.target
end

function G:Start(id)
	local db,c=State(),byID[id]
	if not c or db.contract then return false end
	db.contract={id=id,name=c[2],kind=c[4],target=c[5],n=0,zones={}}
	Refresh()
	return true
end

function G:Goal(kind,amount,id)
	local db=State()
	if db.goal then ns:Print("Finish your current goal or Shift-click it in Goals to cancel.") return false end
	if not personal[kind] or not amount or amount<1 or amount>100000 or amount%1~=0 then return false end
	local name=personal[kind][1]
	if kind=="item" then
		if not id or id<1 or id%1~=0 or id>10000000 then return false end
		name=ns.api.ItemInfo(id) or ("Item "..id)
	end
	local mult=kind=="minutes" and 60 or kind=="value" and 10000 or 1
	db.goal={name=name,kind=kind,target=amount*mult,id=id,n=0,rank=ns.fish:GetSkill()}
	Refresh()
	return true
end

local function Complete(slot,a)
	local db=State()
	db[slot]=nil
	if slot=="contract" then
		local reward=byID[a.id]
		db.medals[a.id]=db.medals[a.id] or time()
		db.title=db.title or a.id
		db.finished=db.finished+1
	else
		db.personal=db.personal+1
		db.lastGoal=a.name
	end
	ns:Print(a.name.." complete!")
	C_Timer.After(.4,function()
		ns:Fire("TOAST",a.name,slot=="contract" and "Contract complete" or "Goal complete",ns.data.FISHING_ICON,{.4,1,.7})
		ns.Play("goal",31578)
	end)
	Refresh()
end

local function Add(slot,a,delta)
	if not a or delta==0 then return end
	a.n=math.max(0,a.n+delta)
	if a.n>=a.target then Complete(slot,a) end
end
local function Count(kind,delta,item)
	local db=State()
	local c,g=db.contract,db.goal
	if c and c.kind==kind then Add("contract",c,delta) end
	if g and g.kind==kind and (kind~="item" or item==g.id) then Add("goal",g,delta) end
end

ns:Listen("DB_READY",function()
	ns.cdb.progress=ns.cdb.progress or {medals={},finished=0,personal=0}
end)
ns:Listen("CATCH",function()
	Count("catch",1)
	Count("streak",1)
	local c=State().contract
	if not c then return end
	if c.kind=="zone" then
		local zone=ns.ZoneKey()
		if not ns.Secret(zone) and zone~="" and zone~="Unknown" and not c.zones[zone] then
			c.zones[zone]=true
			Add("contract",c,1)
		end
	elseif c.kind=="contested" then
		local get=GetZonePVPInfo or (C_PvP and C_PvP.GetZonePVPInfo)
		local kind=get and get()
		if not ns.Secret(kind) and kind=="contested" then Add("contract",c,1) end
	end
end)
local function Break()
	local c=State().contract
	if c and c.kind=="streak" then c.n=0 end
end
ns:Listen("ESCAPE",Break)
ns:Listen("MISSED",Break)
ns:Listen("CATCH_ITEM",function(id,qty,quality)
	Count("item",qty,id)
	if ns.data.notable[id] or (quality and quality>=2) then Count("rare",qty) end
	local db=State()
	if (db.goal and db.goal.kind=="value") or (db.contract and db.contract.kind=="value") then
		Count("value",math.floor(ns.prices:Get(id)*qty))
	end
end)
ns:Listen("FISH_TICK",function(dt)
	local g=State().goal
	if g and g.kind=="minutes" then
		local before=math.floor(g.n/60)
		Count("minutes",dt)
		if State().goal and math.floor(g.n/60)~=before then ns:Fire("GOALS_CHANGED") end
	end
end)
ns:Listen("STATS",function()
	local g=State().goal
	if g and g.kind=="skill" then
		local rank=ns.fish:GetSkill()
		if rank>g.rank then
			local gain=rank-g.rank
			g.rank=rank
			Add("goal",g,gain)
		end
	end
end)

local function Title(db)
	return db.title and byID[db.title][6] or "No title"
end
local function Redraw() ns.journal:Show("goals") end
local amounts={5,10,20,30,50,100,250,500}
local selected=3
function G:Rows()
	local db=State()
	local rows={}
	local function Row(name,sub,value,click,frac)
		rows[#rows+1]={text=name,sub=sub,right=value,onClick=click,frac=frac,icon=false}
	end
	local function Active(key)
		local a=db[key]
		if not a then return end
		Row("|cff68e7cc"..a.name.."|r","Shift-click to abandon and lose this progress",Progress(a),function()
			if IsShiftKeyDown() then db[key]=nil Refresh() end
		end,a.n/a.target)
	end
	Row("|cff6ae3ceContracts|r","Pick one contract and one personal goal. Progress stays on this character.",db.finished.." finished")
	Active("contract")
	for _,c in ipairs(contracts) do
		local id=c[1]
		if not db.contract or db.contract.id~=id then
			Row(c[2],c[3],db.contract and "Waiting" or "Start",function() G:Start(id) end)
		end
	end
	Row("|cff6ae3cePersonal goal|r",db.lastGoal and ("Last completed: "..db.lastGoal) or "Ctrl-click an entry in Fish for an item goal.",db.personal.." finished")
	Active("goal")
	if not db.goal then
		Row("Target amount","Click to cycle, or use /sh goal catch 75",tostring(amounts[selected]),function()
			selected=selected%#amounts+1 Redraw()
		end)
		for _,kind in ipairs({"catch","minutes","value","skill"}) do
			Row(personal[kind][1],"Start counting from now","Start "..amounts[selected],function() G:Goal(kind,amounts[selected]) end)
		end
	end
	Row("|cff6ae3ceAchievements|r","Click an unlocked title to wear it on your Goals panel, or click again to clear.",Title(db))
	for _,c in ipairs(contracts) do
		local id=c[1]
		local earned=db.medals[id]
		Row(c[6],earned and ("Earned "..date("%b %d, %Y",earned)) or ("Complete "..c[2]),earned and (db.title==id and "Equipped" or "Equip") or "Locked",function()
			if earned then
				if db.title==id then db.title=nil else db.title=id end
				Refresh()
			end
		end)
	end
	return rows
end
function G:Item(id)
	if self:Goal("item",amounts[selected],id) then Redraw() end
end
function G:Command(arg)
	local kind,num,item=arg:match("^(%a+)%s+(%d+)%s*(%d*)$")
	if not self:Goal(kind,tonumber(num),tonumber(item)) then
		ns:Print("/sh goal <catch|minutes|value|skill> <amount> or /sh goal item <count> <itemID>")
	end
	Redraw()
end
ns.panels:Add("Goals",function(f)
	local db=State()
	local c,g=db.contract,db.goal
	local a=c or g
	G:Paint(f)
	f.lines[1]:SetText(c and c.name or "Choose a contract")
	f.values[1]:SetText(Progress(c))
	f.lines[2]:SetText(g and g.name or "Set a personal goal")
	f.values[2]:SetText(Progress(g))
	f.lines[3]:SetText("Completed")
	f.values[3]:SetText(db.finished.." jobs / "..db.personal.." goals")
	f.lines[4]:SetText("SharpHook title")
	f.values[4]:SetText(Title(db))
	f.bar:SetValue(a and a.n/a.target or 0)
end,"goals")

-- Each title has its own earned accent on the Goals panel.
local colors = {
	provider = {.3,.9,.6}, treasure = {1,.78,.24}, angler = {.35,.72,1},
	merchant = {1,.55,.22}, explorer = {.72,.5,1}, front = {1,.32,.33},
}
function G:Paint(f)
	local db = State()
	local c = colors[db.title]
	if c then
		f.bar:SetStatusBarColor(unpack(c))
		f.values[4]:SetTextColor(unpack(c))
		f.title:SetText("Goals")
		f.title:SetTextColor(unpack(c))
	else
		ns.skin:PaintBar(f.bar)
		f.values[4]:SetTextColor(1,1,1)
		f.title:SetTextColor(1,1,1)
		f.title:SetText("|cff6ae3ceGoals|r")
	end
end
