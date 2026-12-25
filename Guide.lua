-- Curated fishing checklist. Location and skill hints are estimates.
-- References and data scope are documented in GUIDE.md.
local _,ns = ...
local api=ns.api
local G={entries={},index={},filter=1,group=1,query=""}
ns.guide=G
local groups={"All waters","Inland","Coast","Schools","Special"}
local filters={"All","Missing","Found","This zone"}
local function Add(id,name,group,zones,use,tip)
	local e={id=id,name=name,group=group,zones=zones,use=use,tip=tip}
	G.entries[#G.entries+1]=e
	G.index[id]=e
end
local inland={"Feralas","Moonglade","Western Plaguelands"}
local coast={"Tanaris","Feralas","Azshara"}
local deep={"Eastern Plaguelands","Winterspring"}
Add(6291,"Raw Brilliant Smallfish",2,{"Elwynn Forest","Dun Morogh","Teldrassil"},"Brilliant Smallfish / Fish Bowl")
Add(6289,"Raw Longjaw Mud Snapper",2,{"Westfall","Dun Morogh","Silverpine Forest"},"Longjaw Mud Snapper")
Add(6317,"Raw Loch Frenzy",2,{"Loch Modan"},"Loch Frenzy Delight")
Add(6308,"Raw Bristle Whisker Catfish",2,{"Duskwood","Wetlands","Hillsbrad Foothills"},"Bristle Whisker Catfish")
Add(8365,"Raw Mithril Head Trout",2,{"Stranglethorn Vale","Desolace","Dustwallow Marsh"},"Mithril Head Trout / Fishing Rack")
Add(13758,"Raw Redgill",2,inland,"Filet of Redgill")
Add(13759,"Raw Nightfin Snapper",2,inland,"Nightfin Soup","Classic timing: try midnight to 6 am, server time")
Add(13760,"Raw Sunscale Salmon",2,inland,"Poached Sunscale Salmon","Classic timing: try noon to 6 pm, server time")
Add(13889,"Raw Whitescale Salmon",2,deep,"Baked Salmon")
Add(13890,"Raw Plated Armorfish",2,deep,"Plated Armorfish")
Add(13757,"Lightning Eel",2,{"Deadwind Pass"},"Cooking ingredient")
Add(6303,"Raw Slitherskin Mackerel",3,{"Durotar","Darkshore","The Barrens"},"Slitherskin Mackerel")
Add(6361,"Raw Rainbow Fin Albacore",3,{"Darkshore","The Barrens"},"Rainbow Fin Albacore")
Add(12238,"Darkshore Grouper",3,{"Darkshore"},"Food")
Add(6362,"Raw Rockscale Cod",3,{"Stranglethorn Vale","Dustwallow Marsh","Tanaris"},"Rockscale Cod")
Add(4603,"Raw Spotted Yellowtail",3,coast,"Spotted Yellowtail")
Add(13754,"Raw Glossy Mightfish",3,coast,"Cooked Glossy Mightfish")
Add(13755,"Raw Winter Squid",3,coast,"Grilled Squid / Seasonal Fish Steaks","Classic season: approximately September to March")
Add(13756,"Raw Summer Bass",3,coast,"Hot Smoked Bass / Seasonal Fish Steaks","Classic season: approximately March to September")
Add(13893,"Large Raw Mightfish",3,{"Azshara"},"Mightfish Steak","Bay of Storms. Deeper water may need higher skill.")
Add(13888,"Darkclaw Lobster",3,{"Azshara"},"Lobster Stew","Try the Bay of Storms with a lure.")
Add(6358,"Oily Blackmouth",3,{"The Barrens","Wetlands","Stranglethorn Vale"},"Alchemy / Blackmouth Oil")
Add(6359,"Firefin Snapper",3,{"Wetlands","Tanaris","Stranglethorn Vale"},"Alchemy / Fire Oil")
Add(13422,"Stonescale Eel",3,coast,"Alchemy / Stonescale Oil")
Add(21071,"Raw Sagefish",4,{"Hillsbrad Foothills","Stonetalon Mountains"},"Smoked Sagefish","Look for Sagefish Schools.")
Add(21153,"Raw Greater Sagefish",4,{"Alterac Mountains","Stranglethorn Vale"},"Sagefish Delight","Look for Greater Sagefish Schools.")
Add(6522,"Deviate Fish",4,{"The Barrens","Wailing Caverns"},"Savory Deviate Delight / Elixir of Giant Growth","Try the oases or Deviate Fish schools.")
Add(19807,"Speckled Tastyfish",5,{"Stranglethorn Vale"},"Fishing Extravaganza","Sunday 14:00 to 16:00 server time. Look for Tastyfish schools.")
Add(251524,"Whimsyfin",5,{"Redridge Mountains"},"Savory Whimsyfin Delight","Forever: try the river or small lake east of Lake Everstill.")

local function Found(id)
	local e=ns.db.fish[id]
	return e and (e.n or 0)>0 or false
end
local function Here(e,zone)
	for _,z in ipairs(e.zones) do if zone==z then return true end end
	local seen=ns.db.fish[e.id]
	return seen and seen.zones and seen.zones[zone] or false
end
function G:Total(group)
	local done,total=0,0
	for _,e in ipairs(self.entries) do
		if not group or group==1 or e.group==group then
			total=total+1
			if Found(e.id) then done=done+1 end
		end
	end
	return done,total
end
local function Name(e)
	return api.ItemInfo(e.id) or e.name
end
local function Matches(e)
	if G.group~=1 and G.group~=e.group then return false end
	if G.filter==2 and Found(e.id) or G.filter==3 and not Found(e.id) then return false end
	if G.filter==4 and not Here(e,ns.ZoneKey()) then return false end
	if G.query=="" then return true end
	local parts={e.name,Name(e),tostring(e.id),table.concat(e.zones," "),e.use}
	local seen=ns.db.fish[e.id]
	for zone in pairs(seen and seen.zones or {}) do parts[#parts+1]=zone end
	return table.concat(parts," "):lower():find(G.query,1,true)~=nil
end

local function Row(text,sub,right,click,id,frac)
	return {text=text,sub=sub,right=right,onClick=click,icon=id and api.ItemIcon(id) or false,itemID=id,frac=frac}
end
local function Show(id)
	G.selected=id
	ns.journal:Show("guide",true)
end
local function Details(e)
	local id=e.id
	local seen=ns.db.fish[id]
	local price,source,stamp=ns.prices:Get(id)
	local pinned=ns.cdb.pinFish==id
	local rows={
		Row("|cff68e7cc< Back to collection|r",nil,"",function() Show(nil) end),
		Row(Name(e),groups[e.group].."   /   "..e.use,Found(id) and (seen.n.." caught") or "Missing",nil,id),
		Row("Estimated unit price",(ns.prices.SOURCE_LABEL[source] or source)..(ns.prices:IsStale(stamp) and " (old scan)" or ""),ns.FormatMoney(price)),
		Row("Track on the Guide panel","Pin one fish at a time on this character.",pinned and "Unpin" or "Pin",function()
			if pinned then ns.cdb.pinFish=nil else ns.cdb.pinFish=id end
			ns.panels:Refresh()
			Show(id)
		end),
		Row("Start a catch goal","Uses the target amount selected in Goals.","Set goal",function() ns.goals:Item(id) end),
	}
	local function AddRow(...) rows[#rows+1]=Row(...) end
	if e.tip then AddRow("|cffffce75Fishing tip|r",e.tip) end
	AddRow("|cff68e7ccSuggested waters|r","Classic zone estimates, including gear and lures. Specific waters vary.","Bite / clean")
	for _,zone in ipairs(e.zones) do
		local skill=ns.data.zones[zone]
		local hint=skill and (skill[1].." / "..skill[2]) or "Unknown"
		AddRow(zone,Here(e,ns.ZoneKey()) and zone==ns.ZoneKey() and "You are here" or nil,hint)
	end
	AddRow("|cff68e7ccYour account history|r",seen and ("First: "..date("%b %d, %Y",seen.first or time()).."    Last: "..(seen.last and date("%b %d, %Y",seen.last) or "Unknown")) or "No personal catches logged.")
	local map=ns.map:BestMapFor(id)
	if map then
		AddRow("Open catch map","Includes shared spots. Shared catches do not count toward completion.","Map",function() ns.map:ShowCatches(id) end)
	end
	local places={}
	for zone,n in pairs(seen and seen.zones or {}) do places[#places+1]={zone,n} end
	table.sort(places,function(a,b)return a[2]>b[2] end)
	for _,v in ipairs(places) do
		local zone=v[1]
		AddRow(zone,"Open zone journal",tostring(v[2]),function() ns.journal.zone=zone ns.journal:Show("zone") end)
	end
	return rows
end
function G:Rows()
	if self.selected and self.index[self.selected] then return Details(self.index[self.selected]) end
	local done,total=self:Total(self.group)
	local rows={Row("|cff68e7cc"..groups[self.group].."   /   Account collection|r","Click a fish for uses, suggested locations, history and goals.",
		string.format("%d / %d   %.0f%%",done,total,done*100/total),nil,nil,done/total)}
	for _,e in ipairs(self.entries) do
		if Matches(e) then
			local id=e.id
			local label=Name(e)
			if ns.cdb.pinFish==id then label="|cffffcd61*|r "..label end
			local sub=table.concat(e.zones,", ")
			rows[#rows+1]=Row(label,sub,Found(id) and ("|cff65edb9"..ns.db.fish[id].n.." caught|r") or "Missing",function() Show(id) end,id)
		end
	end
	if #rows==1 then rows[2]=Row("No matches","Clear search or change the water and discovery filters.") end
	return rows
end

function G:Controls(frame)
	local bar=CreateFrame("Frame",nil,frame)
	self.bar=bar
	bar:SetPoint("TOPLEFT",12,-70)
	bar:SetSize(634,28)
	local label=bar:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
	label:SetPoint("LEFT",0,0)
	label:SetText("Search")
	local search=CreateFrame("EditBox","SharpHookGuideSearch",bar,"InputBoxTemplate")
	bar.search=search
	search:SetPoint("LEFT",58,0)
	search:SetSize(185,23)
	search:SetAutoFocus(false)
	search:SetMaxLetters(64)
	search:SetScript("OnEscapePressed",function(b) b:ClearFocus() end)
	search:SetScript("OnEnterPressed",function(b) b:ClearFocus() end)
	search:SetScript("OnTextChanged",function(b)
		G.query=b:GetText():lower()
		if frame:IsShown() and ns.journal.tab=="guide" then Show(nil) end
	end)
	local function Button(x,w,text,fn)
		local b=CreateFrame("Button",nil,bar,"UIPanelButtonTemplate")
		b:SetPoint("LEFT",x,0)
		b:SetSize(w,24)
		b:SetText(text)
		b:SetScript("OnClick",fn)
		return b
	end
	bar.group=Button(253,144,groups[1],function(b)
		G.group=G.group%#groups+1
		b:SetText(groups[G.group])
		Show(nil)
	end)
	bar.filter=Button(401,137,filters[1],function(b)
		G.filter=G.filter%#filters+1
		b:SetText(filters[G.filter])
		Show(nil)
	end)
	Button(543,85,"Clear",function()
		G.filter,G.group,G.query=1,1,""
		bar.group:SetText(groups[1])
		bar.filter:SetText(filters[1])
		search:SetText("")
		search:ClearFocus()
		Show(nil)
	end)
end

ns.panels:Add("Guide",function(f)
	local done,total=G:Total()
	local e=G.index[ns.cdb.pinFish]
	if not e then
		for _,item in ipairs(G.entries) do
			if not Found(item.id) and Here(item,ns.ZoneKey()) then e=item break end
		end
	end
	f.lines[1]:SetText("Account collection")
	f.values[1]:SetText(done.." / "..total)
	f.lines[2]:SetText(e and Name(e) or "Pick a fish in Guide")
	f.values[2]:SetText(ns.cdb.pinFish and "Pinned" or e and "Missing here" or "")
	f.lines[3]:SetText(e and e.zones[1] or ns.ZoneKey())
	f.values[3]:SetText(e and groups[e.group] or "")
	f.lines[4]:SetText("Personal catches")
	f.values[4]:SetText(e and Found(e.id) and ns.db.fish[e.id].n or 0)
	f.bar:SetValue(done/total)
end,"guide")
