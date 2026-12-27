-- SharpHook: Journal
-- This zone, all zones, every fish you've caught, spotted pools and lifetime records.

local _, ns = ...
local api, D = ns.api, ns.data
local J = {}
ns.journal = J

local FLAT = "Interface\\Buttons\\WHITE8x8"
local ROW_H = 26
local frame, scroll, child
local rows = {}
local tabs = {}
J.tab = "zone"
J.zone = nil

local function Text(parent, size, flags, kind)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(STANDARD_TEXT_FONT, size or 11, flags or "")
	ns.skin:Font(fs, size or 11, flags or "", kind)
	fs:SetShadowColor(0, 0, 0, 0.9)
	fs:SetShadowOffset(1, -1)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function Flat(parent, layer, r, g, b, a)
	local t = parent:CreateTexture(nil, layer)
	t:SetTexture(FLAT)
	t:SetVertexColor(r, g, b, a)
	return t
end

-------------------------------------------------------------------------------
-- Rows
-------------------------------------------------------------------------------
local function GetRow(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, child)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
	r:SetPoint("RIGHT", child, "RIGHT", 0, 0)
	r.bg = Flat(r, "BACKGROUND", 1, 1, 1, i % 2 == 0 and 0.03 or 0)
	r.bg:SetAllPoints()
	local hl = Flat(r, "HIGHLIGHT", 0.2, 0.8, 1, 0.1)
	hl:SetAllPoints()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(20, 20)
	r.icon:SetPoint("LEFT", 4, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.text = Text(r, 12)
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 4)
	r.text:SetPoint("RIGHT", r, "RIGHT", -140, 0)
	r.sub = Text(r, 9)
	r.sub:SetPoint("LEFT", r.icon, "RIGHT", 8, -7)
	r.sub:SetPoint("RIGHT", r, "RIGHT", -140, 0)
	r.sub:SetTextColor(0.6, 0.65, 0.7)
	r.right = Text(r, 12)
	r.right:SetPoint("RIGHT", -8, 4)
	r.right:SetJustifyH("RIGHT")
	r.bar = CreateFrame("StatusBar", nil, r)
	r.bar:SetStatusBarTexture(FLAT)
	r.bar:SetSize(120, 4)
	r.bar:SetPoint("RIGHT", -8, -7)
	r.bar:SetMinMaxValues(0, 1)
	local bbg = Flat(r.bar, "BACKGROUND", 1, 1, 1, 0.07)
	bbg:SetAllPoints()
	r:SetScript("OnEnter", function(self)
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
		elseif self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	r:SetScript("OnLeave", GameTooltip_Hide)
	r:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
	rows[i] = r
	return r
end

local function Render(list, resetScroll)
	for i, d in ipairs(list) do
		local r = GetRow(i)
		r.icon:SetTexture(d.icon or D.FISHING_ICON)
		r.icon:SetShown(d.icon ~= false)
		r.text:SetText(d.text or "")
		r.sub:SetText(d.sub or "")
		r.right:SetText(d.right or "")
		if d.frac then
			r.bar:Show()
			r.bar:SetValue(d.frac)
			local c = d.color or { 0.2, 0.8, 1 }
			r.bar:SetStatusBarColor(c[1], c[2], c[3])
		else
			r.bar:Hide()
		end
		r.itemID = d.itemID
		r.tip = d.tip
		r.onClick = d.onClick
		r:Show()
	end
	for i = #list + 1, #rows do rows[i]:Hide() end
	child:SetHeight(math.max(1, #list * ROW_H))
	if resetScroll then scroll:SetVerticalScroll(0) end
end

local function Header(text)
	return { icon = false, text = "|cff33ccff" .. text .. "|r" }
end

-------------------------------------------------------------------------------
-- Views
-------------------------------------------------------------------------------
local function ItemRow(id, n, total, sub)
	local name, _, quality = api.ItemInfo(id)
	local color = "ffffff"
	if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
		color = ITEM_QUALITY_COLORS[quality].hex and ITEM_QUALITY_COLORS[quality].hex:sub(5) or color
	end
	local pct = total > 0 and n / total or 0
	local price, source, scanned = ns.prices:Get(id)
	if price > 0 then
		local label = ns.prices.SOURCE_LABEL[source] or source
		if ns.prices:IsStale(scanned) then label = label .. ", old" end
		local each = ns.FormatMoney(price) .. " |cff8090a0each (" .. label .. ")|r"
		sub = sub and (sub .. "   " .. each) or each
	end
	return {
		icon = api.ItemIcon(id),
		text = "|cff" .. color .. (name or ("Item " .. id)) .. "|r",
		sub = sub,
		right = string.format("%d  |cff8090a0%.1f%%|r", n, pct * 100),
		frac = pct,
		itemID = id,
		onClick = function() ns.map:ShowCatches(id) end,
	}
end

local function ZoneView(zone)
	zone = zone or ns.ZoneKey()
	local list = {}
	local z = ns.db.zones[zone]
	local ref = D.zones[zone]
	local eff = ns.fish:EffectiveSkill()
	local status = ns.tracker:ZoneStatus(zone)
	local statusTxt = ({ junk = "|cffff5050Junk only|r", escape = "|cffffa040Fish escape|r", clean = "|cff40ff70Clean|r", unknown = "|cff8090a0Learning|r" })[status]
	list[#list + 1] = {
		icon = D.FISHING_ICON,
		text = zone .. "  " .. statusTxt,
		sub = string.format("Reference: catch %s, no getaways %s   Your skill %d%s",
			ref and ref[1] or "?", ref and ref[2] or "?", eff,
			z and z.learnedEscape and ("   Getaways seen up to " .. z.learnedEscape) or ""),
		right = z and string.format("%d caught", z.catches) or "",
		tip = "Reference numbers are Classic Era values. SharpHook also learns each zone from your own getaways, since WoW Forever values aren't published.",
	}
	if not z or z.catches == 0 then
		list[#list + 1] = { icon = false, text = "|cff8090a0Nothing caught here yet.|r" }
		return list
	end
	local items = {}
	local total = 0
	for id, n in pairs(z.items) do items[#items + 1] = { id = id, n = n } total = total + n end
	table.sort(items, function(a, b) return a.n > b.n end)
	list[#list + 1] = Header(string.format("Catches (%d, %d getaways)", z.catches, z.getaways or 0))
	for _, it in ipairs(items) do
		list[#list + 1] = ItemRow(it.id, it.n, total)
	end
	return list
end

local function ZonesView()
	local list = { Header("Every zone you've fished (click to open)") }
	local zones = {}
	for name, z in pairs(ns.db.zones) do
		if (z.catches or 0) + (z.getaways or 0) > 0 then zones[#zones + 1] = { name = name, z = z } end
	end
	table.sort(zones, function(a, b) return a.z.catches > b.z.catches end)
	local maxC = zones[1] and zones[1].z.catches or 1
	for _, e in ipairs(zones) do
		local z = e.z
		local ref = D.zones[e.name]
		local tries = z.catches + (z.getaways or 0)
		local escape = tries > 0 and (z.getaways or 0) / tries or 0
		local kinds = 0
		for _ in pairs(z.items) do kinds = kinds + 1 end
		list[#list + 1] = {
			icon = D.FISHING_ICON,
			text = e.name,
			sub = string.format("%d kinds  escape rate %.0f%%%s", kinds, escape * 100, ref and ("  needs " .. ref[2]) or ""),
			right = tostring(z.catches),
			frac = z.catches / maxC,
			color = escape > 0.1 and { 1, 0.6, 0.2 } or { 0.3, 0.9, 0.5 },
			onClick = function() J.zone = e.name J:Show("zone") end,
		}
	end
	if #zones == 0 then list[#list + 1] = { icon = false, text = "|cff8090a0Go catch something.|r" } end
	return list
end

local query, filter, order = "", 1, 1
local filters = { "All catches", "This zone", "Notable", "Rare+", "This session", "Favorites" }
local orders = { "Quantity", "Name", "Unit value", "Last catch" }
local function FishView()
	local list, fish, total = {}, {}, 0
	local here, session = ns.ZoneKey(), ns.tracker:Session()
	for id, e in pairs(ns.db.fish) do
		local name, _, quality = api.ItemInfo(id)
		name = name or ("Item " .. id)
		local match = name:lower():find(query, 1, true) or tostring(id):find(query, 1, true)
		if not match then
			for zone in pairs(e.zones or {}) do
				if zone:lower():find(query, 1, true) then match = true break end
			end
		end
		local show = filter == 1 or (filter == 2 and (e.zones or {})[here])
			or (filter == 3 and (D.notable[id] or (quality or 0) >= 2))
			or (filter == 4 and (quality or 0) >= 3)
			or (filter == 5 and session.items[id]) or (filter == 6 and e.favorite)
		if match and show then
			local key = e.n
			if order == 2 then key = name:lower()
			elseif order == 3 then key = ns.prices:Get(id)
			elseif order == 4 then key = e.last or e.first or 0 end
			fish[#fish + 1] = { id = id, e = e, key = key }
			total = total + e.n
		end
	end
	table.sort(fish, function(a,b)
		if a.key == b.key then return a.id < b.id end
		if order == 2 then return a.key < b.key end
		return a.key > b.key
	end)
	list[1] = Header(string.format("%d matches, %d lifetime items. Click for map. Shift to star. Ctrl to set goal.", #fish, total))
	if #fish == 0 then list[2] = Header("No matches. Try another name, zone or filter.") end
	for _, f in ipairs(fish) do
		local bestZone, bestN = nil, 0
		for zone, n in pairs(f.e.zones or {}) do
			if n > bestN then bestZone, bestN = zone, n end
		end
		local sub = string.format("first %s%s", date("%b %d", f.e.first or time()), bestZone and ("  best: " .. bestZone) or "")
		local row = ItemRow(f.id, f.e.n, total, sub)
		if f.e.favorite then row.text = "|cffffcf55*|r " .. row.text end
		local map = row.onClick
		row.onClick = function()
			if IsControlKeyDown() then ns.goals:Item(f.id)
			elseif IsShiftKeyDown() then
				f.e.favorite = not f.e.favorite
				J:Show()
			elseif map then map() end
		end
		list[#list + 1] = row
	end
	return list
end

local function PoolsView()
	local pools, mapID = ns.tracker:PoolsHere()
	local list = {
		{ icon = D.FISHING_ICON, text = "|cff33ccffStart Pool Run on this map|r", sub = "Arrow to the nearest spot you haven't checked lately", onClick = function() ns.run:Start() end },
		{ icon = 134269, text = "|cff33ccffOpen the map|r", sub = "Pool pins on the world map; click a pin to run to it", onClick = function() ns.map:OpenMapHere() end },
		Header(string.format("%d pool spots on this map (hover or fish a pool to log it)", #pools)),
	}
	local sorted = {}
	for _, p in ipairs(pools) do sorted[#sorted + 1] = p end
	table.sort(sorted, function(a, b) return (a.t or 0) > (b.t or 0) end)
	local mine, shared = 0, 0
	for _, p in ipairs(sorted) do
		if p.src == "shared" then shared = shared + 1 else mine = mine + 1 end
		local x, y = p.x * 100, p.y * 100
		local who = p.src == "shared" and ("  |cff66ccfffrom " .. (p.by or "guild") .. "|r") or ""
		list[#list + 1] = {
			icon = D.FISHING_ICON,
			text = p.name .. who,
			sub = string.format("%.1f, %.1f   seen %dx   last %s%s", x, y, p.seen or 1, date("%b %d %H:%M", p.t or time()),
				p.checked and ("   checked " .. date("%H:%M", p.checked)) or ""),
			right = "|cff33ccffRun to it|r",
			tip = "Click: Pool Run to this spot",
			onClick = function() ns.run:Start(mapID, p) end,
		}
	end
	if #sorted == 0 then
		list[#list + 1] = { icon = false, text = "|cff8090a0No pools logged here yet. Guildmates with SharpHook share theirs automatically.|r" }
	else
		list[3].text = list[3].text .. string.format("  |cff8090a0(%d yours, %d shared)|r", mine, shared)
	end
	return list
end

local function RecordsView()
	local L = ns.db.lifetime
	local tries = L.catches + L.getaways
	local s = ns.tracker:Session()
	local function Row(label, value, sub)
		return { icon = false, text = label, right = "|cffffffff" .. value .. "|r", sub = sub }
	end
	return {
		Header("Lifetime (account)"),
		Row("Fish caught", L.catches),
		Row("Casts", L.casts),
		Row("Getaways", L.getaways, tries > 0 and string.format("%.1f%% of hooked fish", L.getaways / tries * 100) or nil),
		Row("Time fishing", ns.FormatTime(L.seconds)),
		Row("Value of everything caught", ns.FormatMoney(ns.tracker:LifetimeValue()), "at today's prices: AH when known, vendor otherwise"),
		Row("Best fish per hour", string.format("%.0f", ns.db.best.fph or 0), "sessions over 10 minutes and 20 catches"),
		Row("Biggest session", ns.db.best.session or 0),
		Row("Best catch streak", ns.db.best.streak or 0, "catches in a row, no getaways or early pulls"),
		Row("Race ghost", ns.db.best.curveFph and string.format("%.0f fish/hr", ns.db.best.curveFph) or "not set",
			ns.db.best.curveDate and ("set " .. date("%b %d", ns.db.best.curveDate) .. ", " .. (ns.db.best.curveMinutes or 0) .. " minutes") or "fish a 15 minute session"),
		Header("This session"),
		Row("Caught / casts", s.catches .. " / " .. s.casts),
		Row("Missed hooks", s.misses, "pressed reel when nothing was biting"),
		Row("Fish per hour", string.format("%.0f", ns.tracker:FishPerHour())),
		Row("Session value", ns.FormatMoney(ns.tracker:SessionValue())),
		Row("Value per hour", ns.FormatMoney(ns.tracker:ValuePerHour())),
		Row("Skill gained", math.max(0, (ns.fish:GetSkill()) - (s.skillStart or 0))),
		Row("Active time", ns.FormatTime(s.active)),
	}
end


local function ClassColor(classFile)
	local c = classFile and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[classFile]
	if not c then return "ff8080" end
	return string.format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

J.planGoal, J.planMinutes = "gold", 30
local PLAN_TIMES = { 15, 30, 60, 120 }

local function PlanView()
	local list = { Header("Trip Planner: ranked from your own fishing and today's prices") }
	local goalName = J.planGoal == "gold" and "Gold" or "Skill"
	list[#list + 1] = {
		icon = D.FISHING_ICON, text = "Goal: |cffffffff" .. goalName .. "|r",
		sub = "Click to switch to " .. (J.planGoal == "gold" and "Skill" or "Gold"),
		onClick = function() J.planGoal = J.planGoal == "gold" and "skill" or "gold" J:Show("plan") end,
	}
	list[#list + 1] = {
		icon = false, text = "Time: |cffffffff" .. J.planMinutes .. " minutes|r", sub = "Click to change",
		onClick = function()
			for i, m in ipairs(PLAN_TIMES) do
				if m == J.planMinutes then J.planMinutes = PLAN_TIMES[i % #PLAN_TIMES + 1] break end
			end
			J:Show("plan")
		end,
	}
	local plan, thin = ns.smart:Plan(J.planGoal, J.planMinutes)
	local top = plan[1] and plan[1].score or 0
	for i = 1, math.min(6, #plan) do
		local e = plan[i]
		local status = ({ junk = "|cffff5050junk only|r", escape = "|cffffa040fish escape|r", clean = "|cff40ff70clean|r", unknown = "|cff8090a0learning|r" })[e.status] or ""
		local main = J.planGoal == "gold" and ns.FormatMoney(e.gold) or string.format("~%.1f skill", e.points)
		list[#list + 1] = {
			icon = D.FISHING_ICON,
			text = (i == 1 and "|cffffd060Best:|r " or "") .. e.zone .. (e.here and "  |cff33ccff(you're here)|r" or ""),
			sub = string.format("~%d fish, %s, ~%.1f skill points   %s   based on %s of your fishing",
				math.floor(e.fish + 0.5), ns.FormatMoney(e.gold), e.points, status, ns.FormatTime(e.hours * 3600)),
			right = main,
			frac = top > 0 and e.score / top or 0,
			color = { 1, 0.82, 0.3 },
		}
	end
	if #plan == 0 then
		list[#list + 1] = { icon = false, text = "|cff8090a0Fish at least 5 minutes in a zone and it shows up here.|r" }
	end
	if thin > 0 then
		list[#list + 1] = { icon = false, text = string.format("|cff8090a0%d more zone%s need a few more minutes of fishing to be planned.|r", thin, thin == 1 and "" or "s") }
	end
	if ns.tracker:SkillInfo().capped and J.planGoal == "skill" then
		list[#list + 1] = { icon = false, text = "|cffffd060Your skill is capped: train the next rank before chasing skill.|r" }
	end

	list[#list + 1] = Header("Lure Coach: is the lure paying for itself?")
	local v = ns.smart:LureVerdict()
	if v.ok then
		list[#list + 1] = { icon = api.ItemIcon(6530), text = v.verdict, sub = "Based on " .. v.scope }
	end
	for _, line in ipairs(v.lines) do
		list[#list + 1] = { icon = false, text = "|cffc0c8d0" .. line .. "|r" }
	end
	return list
end

local function PvPView()
	local list = { Header("Danger Map") }
	local level = ns.pvp:DangerLevel()
	local label = ({ high = "|cffff4040High|r", medium = "|cffffa040Medium|r", low = "|cff40ff70Low|r" })[level or "low"] or "unknown"
	list[#list + 1] = {
		icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", text = "Danger where you're standing: " .. label,
		sub = "Marks expire " .. ns.db.dangerMinutes .. " min after the last report at each spot. Click to view the map.",
		onClick = function() ns.map:OpenMapHere() end,
	}
	local nem = ns.pvp:NemesisList()
	list[#list + 1] = Header(string.format("Nemesis List (%d)  shift-click a name to forgive them", #nem))
	for _, e in ipairs(nem) do
		local n = e.n
		local lvl = n.level and (n.level < 0 and "??" or tostring(n.level)) or ""
		list[#list + 1] = {
			icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
			text = "|cff" .. ClassColor(n.classFile) .. e.name .. "|r  |cff8090a0" .. (n.class or "") .. " " .. lvl .. "|r",
			sub = string.format("near deaths %d, suspected attacks %d, seen %d times   last seen %s%s",
				n.kills or 0, n.attacks or 0, n.seen or 0, date("%b %d %H:%M", n.lastSeen or time()), n.zone and (" in " .. n.zone) or ""),
			right = (n.kills or 0) > 0 and ("|cffff4040" .. n.kills .. " death" .. (n.kills == 1 and "" or "s") .. "|r") or "",
			tip = "Shift-click to forgive and remove from your list",
			onClick = function()
				if IsShiftKeyDown() then ns.pvp:Forgive(e.name) J:Show("pvp") end
			end,
		}
	end
	if #nem == 0 then
		list[#list + 1] = { icon = false, text = "|cff8090a0Nobody yet. Suspected attackers while you fish end up here.|r" }
	end
	return list
end

local function TrophyView()
	local trophies = ns.db.trophyList or {}
	local list = { Header(string.format("Trophy Wall (%d)", #trophies)) }
	for _, t in ipairs(trophies) do
		local name, _, quality = api.ItemInfo(t.id)
		local color = "ffffff"
		if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] and ITEM_QUALITY_COLORS[quality].hex then
			color = ITEM_QUALITY_COLORS[quality].hex:sub(5)
		end
		list[#list + 1] = {
			icon = api.ItemIcon(t.id),
			text = "|cff" .. color .. (name or ("item " .. t.id)) .. "|r",
			sub = string.format("%s   %s   skill %d%s", date("%b %d, %Y %H:%M", t.t or time()), t.zone or "?", t.skill or 0,
				t.shot and "   |cff66ccffscreenshot saved|r" or ""),
			itemID = t.id,
		}
	end
	if #trophies == 0 then
		list[#list + 1] = { icon = false, text = "|cff8090a0Rare catches (blue or better, or your first of any green) land here.|r" }
	end
	return list
end

-------------------------------------------------------------------------------
-- Frame
-------------------------------------------------------------------------------
local TABS = {
	{ key = "zone", label = "This Zone" },
	{ key = "zones", label = "All Zones" },
	{ key = "fish", label = "Fish" },
	{ key = "pools", label = "Pools" },
	{ key = "plan", label = "Planner" },
	{ key = "pvp", label = "PvP" },
	{ key = "trophies", label = "Trophies" },
	{ key = "records", label = "Records" },
	{ key = "goals", label = "Goals" },
	{ key = "guide", label = "Guide" },
}

local WIDTH = 660

local function Build()
	frame = CreateFrame("Frame", "SharpHookJournal", UIParent)
	frame:SetSize(WIDTH, 460)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:SetClampedToScreen(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	tinsert(UISpecialFrames, "SharpHookJournal")

	local bg = Flat(frame, "BACKGROUND", 0.04, 0.06, 0.09, 0.95)
	bg:SetAllPoints()
	local accent = Flat(frame, "ARTWORK", 0.2, 0.8, 1, 0.9)
	accent:SetPoint("TOPLEFT")
	accent:SetPoint("TOPRIGHT")
	accent:SetHeight(2)
	local edges = {}
	for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = Flat(frame, "BORDER", 1, 1, 1, 0.08)
		t:SetPoint(pts[1])
		t:SetPoint(pts[2])
		if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
		edges[i] = t
	end
	ns.skin:Panel(frame, bg, edges, accent)

	local icon = frame:CreateTexture(nil, "ARTWORK")
	icon:SetSize(22, 22)
	icon:SetPoint("TOPLEFT", 12, -10)
	icon:SetTexture(D.FISHING_ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local title = Text(frame, 14, "", "title")
	title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
	ns.skin:Title(title)
	local sub = Text(frame, 12)
	sub:SetPoint("LEFT", title, "RIGHT", 8, 0)
	sub:SetText("|cff8090a0Journal|r")

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)

	local tabW = (WIDTH - 24 - (#TABS - 1) * 6) / #TABS
	for i, t in ipairs(TABS) do
		local b = CreateFrame("Button", nil, frame)
		b:SetSize(tabW, 22)
		b:SetPoint("TOPLEFT", 12 + (i - 1) * (tabW + 6), -42)
		b.bg = Flat(b, "BACKGROUND", 1, 1, 1, 0.05)
		b.bg:SetAllPoints()
		ns.skin:Button(b.bg, nil)
		b.line = Flat(b, "ARTWORK", 0.2, 0.8, 1, 1)
		ns.skin:Accent(b.line, 1)
		b.line:SetPoint("BOTTOMLEFT")
		b.line:SetPoint("BOTTOMRIGHT")
		b.line:SetHeight(2)
		local hl = Flat(b, "HIGHLIGHT", 0.2, 0.8, 1, 0.12)
		ns.skin:Accent(hl, 0.15)
		hl:SetAllPoints()
		b.text = Text(b, 11)
		b.text:SetPoint("CENTER")
		b.text:SetText(t.label)
		b:SetScript("OnClick", function()
			if t.key == "zone" then J.zone = nil end
			if t.key == "guide" then ns.guide.selected=nil end
			J:Show(t.key)
		end)
		b.key = t.key
		tabs[i] = b
	end

	ns.guide:Controls(frame)
	local tools = CreateFrame("Frame", nil, frame)
	frame.tools = tools
	tools:SetSize(634,28)
	tools:SetPoint("TOPLEFT",12,-70)
	local label = Text(tools,11)
	label:SetPoint("LEFT",0,0)
	label:SetText("Fish / zone")
	local search = CreateFrame("EditBox", "SharpHookFishSearch", tools, "InputBoxTemplate")
	tools.search = search
	search:SetSize(164,23)
	search:SetPoint("LEFT",76,0)
	search:SetAutoFocus(false)
	search:SetMaxLetters(64)
	local function RefreshList()
		if not scroll then return end
		scroll:SetVerticalScroll(0)
		J:Show("fish")
	end
	search:SetScript("OnTextChanged",function(self)
		query = self:GetText():lower()
		if frame:IsShown() and J.tab == "fish" then RefreshList() end
	end)
	search:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
	search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
	local function Control(x,w,label)
		local b = CreateFrame("Button",nil,tools,"UIPanelButtonTemplate")
		b:SetPoint("LEFT",x,0)
		b:SetSize(w,24)
		b:SetText(label)
		return b
	end
	local by = Control(250,130,filters[1])
	local sort = Control(385,156,"Sort: " .. orders[1])
	tools.by, tools.sort = by, sort
	by:SetScript("OnClick",function()
		filter = filter % #filters + 1
		by:SetText(filters[filter])
		RefreshList()
	end)
	sort:SetScript("OnClick",function()
		order = order % #orders + 1
		sort:SetText("Sort: " .. orders[order])
		RefreshList()
	end)
	Control(546,80,"Clear"):SetScript("OnClick",function()
		filter, order, query = 1, 1, ""
		by:SetText(filters[1])
		sort:SetText("Sort: " .. orders[1])
		search:SetText("")
		search:ClearFocus()
		RefreshList()
	end)

	scroll = CreateFrame("ScrollFrame", "SharpHookJournalScroll", frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 12, -74)
	scroll:SetPoint("BOTTOMRIGHT", -32, 12)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(WIDTH - 50, 1)
	scroll:SetScrollChild(child)
	scroll:SetScript("OnSizeChanged", function(self, w) child:SetWidth(w) end)
	frame:Hide()
end

function J:Show(tab, resetList)
	if not frame then Build() end
	local reset = resetList or (tab ~= nil and tab ~= J.tab) or not frame:IsShown() or tab == "zone"
	J.tab = tab or J.tab
	local fish = J.tab == "fish"
	frame.tools:SetShown(fish)
	if not fish then frame.tools.search:ClearFocus() end
	local guide = J.tab=="guide" and not ns.guide.selected
	ns.guide.bar:SetShown(guide)
	if not guide then ns.guide.bar.search:ClearFocus() end
	scroll:SetPoint("TOPLEFT", 12, (fish or guide) and -104 or -74)
	for _, b in ipairs(tabs) do
		local on = b.key == J.tab
		b.line:SetShown(on)
		b.text:SetTextColor(on and 1 or 0.6, on and 1 or 0.65, on and 1 or 0.7)
	end
	local list
	if J.tab == "zone" then list = ZoneView(J.zone)
	elseif J.tab == "zones" then list = ZonesView()
	elseif J.tab == "guide" then list = ns.guide:Rows()
	elseif J.tab == "goals" then list = ns.goals:Rows()
	elseif J.tab == "fish" then list = FishView()
	elseif J.tab == "pools" then list = PoolsView()
	elseif J.tab == "plan" then list = PlanView()
	elseif J.tab == "pvp" then list = PvPView()
	elseif J.tab == "trophies" then list = TrophyView()
	else list = RecordsView() end
	frame:Show()
	Render(list, reset)
end

function J:Toggle()
	if frame and frame:IsShown() then frame:Hide() else J.zone = nil self:Show() end
end

function SharpHook_ToggleJournal() J:Toggle() end

ns:Listen("STATS", function()
	if frame and frame:IsShown() and J.tab ~= "pools" then J:Show() end
end)


ns:On("GET_ITEM_INFO_RECEIVED", function(_, id, success)
	if not success or not frame or not frame:IsShown() or J.refreshPending then return end
	if (J.tab=="fish" and ns.db.fish[id]) or (J.tab=="guide" and ns.guide.index[id]) then
		J.refreshPending = true
		C_Timer.After(.15, function()
			J.refreshPending = nil
			if frame:IsShown() and (J.tab=="fish" or J.tab=="guide") then J:Show() end
		end)
	end
end)

ns:Listen("GOALS_CHANGED",function()
	if frame and frame:IsShown() and J.tab=="goals" then J:Show() end
end)

ns:Listen("DANGER_CHANGED", function()
	if frame and frame:IsShown() and J.tab == "pvp" then J:Show() end
end)
