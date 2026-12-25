-- SharpHook: HUD
-- Compact glass panel: next action, bobber timer, skill + ETA, zone status,
-- lure timer, session stats, recent catches, Watchtower and event countdown.

local _, ns = ...
local api, D = ns.api, ns.data
local H = {}
ns.hud = H

local FLAT = "Interface\\Buttons\\WHITE8x8"
local ACCENT = { 0.2, 0.8, 1 }
local WIDTH = 286
local PAD = 10

local hud, rows = nil, {}

-------------------------------------------------------------------------------
-- Small builders
-------------------------------------------------------------------------------
local function Glass(f, r, g, b, a)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture(FLAT)
	bg:SetVertexColor(r or 0.04, g or 0.06, b or 0.09, a or 0.9)
	local edges = {}
	for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = f:CreateTexture(nil, "BORDER")
		t:SetTexture(FLAT)
		t:SetVertexColor(1, 1, 1, 0.08)
		t:SetPoint(pts[1])
		t:SetPoint(pts[2])
		if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
		edges[i] = t
	end
	return bg, edges
end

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

local function Bar(parent, h, kind)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetHeight(h)
	bar:SetStatusBarTexture(FLAT)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture(FLAT)
	bg:SetVertexColor(1, 1, 1, 0.07)
	bar.bg = bg
	ns.skin:Bar(bar, kind)
	return bar
end

local function Icon(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	local tex = f:CreateTexture(nil, "ARTWORK")
	tex:SetAllPoints()
	tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.tex = tex
	-- 1px frame drawn BEHIND the icon (the icon covers its middle)
	local border = f:CreateTexture(nil, "BACKGROUND")
	border:SetPoint("TOPLEFT", -1, 1)
	border:SetPoint("BOTTOMRIGHT", 1, -1)
	border:SetTexture(FLAT)
	border:SetVertexColor(0, 0, 0, 0)
	f.border = border
	local count = Text(f, 10, "OUTLINE")
	count:SetPoint("BOTTOMRIGHT", 2, -1)
	count:SetJustifyH("RIGHT")
	f.count = count
	return f
end

local function KeyText()
	local key = ns.fish:GetKeys()
	if not key then return nil end
	return GetBindingText and GetBindingText(key, "KEY_") or key
end

local function Hex(r, g, b)
	return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function ClassColor(classFile)
	local c = classFile and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[classFile]
	if c then return c.r, c.g, c.b end
	return 1, 0.3, 0.3
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function Build()
	hud = CreateFrame("Frame", "SharpHookHUD", UIParent)
	hud:SetSize(WIDTH, 300)
	hud:SetFrameStrata("MEDIUM")
	hud:SetClampedToScreen(true)
	hud:SetMovable(true)
	hud:EnableMouse(true)
	hud:RegisterForDrag("LeftButton")
	hud:SetScript("OnDragStart", function(self)
		if ns.db.hud.locked or InCombatLockdown() then return end
		self:StartMoving()
	end)
	hud:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, _, x, y = self:GetPoint()
		ns.db.hud.point, ns.db.hud.x, ns.db.hud.y = point, x, y
	end)
	local hudBg, hudEdges = Glass(hud)

	local accent = hud:CreateTexture(nil, "ARTWORK")
	accent:SetTexture(FLAT)
	accent:SetPoint("TOPLEFT")
	accent:SetPoint("TOPRIGHT")
	accent:SetHeight(2)
	accent:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
	hud.accent = accent
	ns.skin:Panel(hud, hudBg, hudEdges, accent)

	-- Header
	local icon = hud:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("TOPLEFT", PAD, -8)
	icon:SetTexture(D.FISHING_ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	hud.supply = Text(hud, 10, "")
	hud.supply:SetPoint("TOPRIGHT", -31, -12)
	local title = Text(hud, 12, "", "title")
	title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
	ns.skin:Title(title)


	-- Action line (clickable: does exactly what the fishing key does)
	local action = CreateFrame("Button", "SharpHookHUDAction", hud, "SecureActionButtonTemplate")
	action:SetPoint("TOPLEFT", PAD, -32)
	action:SetPoint("TOPRIGHT", -PAD, -32)
	action:SetHeight(26)
	ns.fish:RegisterCastButton(action)
	local abg = action:CreateTexture(nil, "BACKGROUND")
	abg:SetAllPoints()
	abg:SetTexture(FLAT)
	abg:SetVertexColor(1, 1, 1, 0.05)
	action.bg = abg
	local hl = action:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetTexture(FLAT)
	hl:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.12)
	ns.skin:Accent(hl, 0.15)
	action.text = Text(action, 13, "")
	action.text:SetPoint("CENTER")
	action.text:SetJustifyH("CENTER")
	hud.action = action

	local timer = Bar(hud, 4, "timer")
	timer:SetPoint("TOPLEFT", action, "BOTTOMLEFT", 0, -1)
	timer:SetPoint("TOPRIGHT", action, "BOTTOMRIGHT", 0, -1)
	timer:SetStatusBarColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
	hud.timer = timer

	-- Zone row: its own strip, full zone name left, status + skill needed right
	local zoneRow = CreateFrame("Frame", nil, hud)
	zoneRow:SetPoint("TOPLEFT", action, "BOTTOMLEFT", 0, -8)
	zoneRow:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	zoneRow:SetHeight(20)
	local zbg = zoneRow:CreateTexture(nil, "BACKGROUND")
	zbg:SetAllPoints()
	zbg:SetTexture(FLAT)
	zbg:SetVertexColor(1, 1, 1, 0.04)
	ns.skin:Row(zbg)
	zoneRow.status = Text(zoneRow, 10, "")
	zoneRow.status:SetPoint("RIGHT", -6, 0)
	zoneRow.status:SetJustifyH("RIGHT")
	zoneRow.name = Text(zoneRow, 11, "")
	zoneRow.name:SetPoint("LEFT", 6, 0)
	zoneRow.name:SetPoint("RIGHT", zoneRow.status, "LEFT", -8, 0)
	zoneRow:EnableMouse(true)
	zoneRow:RegisterForDrag("LeftButton")
	zoneRow:SetScript("OnDragStart", function() hud:GetScript("OnDragStart")(hud) end)
	zoneRow:SetScript("OnDragStop", function() hud:GetScript("OnDragStop")(hud) end)
	zoneRow:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(ns.ZoneKey(), 1, 1, 1)
		GameTooltip:AddLine("Clean: your skill with lure and gear is high enough that no fish get away.", 0.3, 1, 0.45, true)
		GameTooltip:AddLine("Fish escape: under the zone's number, some hooked fish get away. A lure usually fixes it.", 1, 0.65, 0.2, true)
		GameTooltip:AddLine("Junk only: far under. Mostly junk or nothing.", 1, 0.3, 0.3, true)
		GameTooltip:AddLine("Learning: no number known; SharpHook learns it from your getaways.", 0.6, 0.65, 0.7, true)
		GameTooltip:Show()
	end)
	zoneRow:SetScript("OnLeave", GameTooltip_Hide)
	hud.zoneRow = zoneRow

	-- Skill block
	local skillLabel = Text(hud, 11, "")
	skillLabel:SetPoint("TOPLEFT", zoneRow, "BOTTOMLEFT", 0, -8)
	hud.skillLabel = skillLabel

	-- close button (top right)
	local close = CreateFrame("Button", nil, hud)
	close:SetSize(18, 18)
	close:SetPoint("TOPRIGHT", -5, -8)
	close.bg = close:CreateTexture(nil, "BACKGROUND")
	close.bg:SetAllPoints()
	close.bg:SetTexture(FLAT)
	close.bg:SetVertexColor(1, 1, 1, 0)
	close.text = Text(close, 13, "")
	close.text:SetPoint("CENTER", 0, 1)
	close.text:SetJustifyH("CENTER")
	close.text:SetText("x")
	close.text:SetTextColor(0.6, 0.65, 0.7)
	close:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(1, 0.2, 0.2, 0.35)
		self.text:SetTextColor(1, 1, 1)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Close", 1, 1, 1)
		GameTooltip:AddLine("Bring it back with the minimap button or /sh", 0.7, 0.75, 0.8)
		GameTooltip:Show()
	end)
	close:SetScript("OnLeave", function(self)
		self.bg:SetVertexColor(1, 1, 1, 0)
		self.text:SetTextColor(0.6, 0.65, 0.7)
		GameTooltip:Hide()
	end)
	close:SetScript("OnClick", function() H:Close() end)
	hud.close = close

	local skillBar = Bar(hud, 8, "skill")
	skillBar:SetPoint("TOPLEFT", skillLabel, "BOTTOMLEFT", 0, -4)
	skillBar:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	skillBar:SetStatusBarColor(0.25, 0.75, 1)
	hud.skillBar = skillBar
	local effMark = skillBar:CreateTexture(nil, "OVERLAY")
	effMark:SetTexture(FLAT)
	effMark:SetSize(2, 12)
	effMark:SetVertexColor(1, 0.85, 0.2)
	hud.effMark = effMark
	local zoneMark = skillBar:CreateTexture(nil, "OVERLAY")
	zoneMark:SetTexture(FLAT)
	zoneMark:SetSize(2, 12)
	zoneMark:SetVertexColor(1, 1, 1, 0.8)
	hud.zoneMark = zoneMark

	local eta = Text(hud, 10, "")
	eta:SetPoint("TOPLEFT", skillBar, "BOTTOMLEFT", 0, -4)
	eta:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	eta:SetTextColor(0.75, 0.8, 0.85)
	hud.eta = eta

	-- Lure row
	local lureIcon = CreateFrame("Button", "SharpHookHUDLure", hud, "SecureActionButtonTemplate")
	lureIcon:SetSize(24, 24)
	-- Secure buttons can't anchor to text, even through a chain of anchors, so
	-- this hangs off the HUD frame itself. Layout() measures where the ETA line
	-- ends and moves it there (out of combat); -143 is the starting guess.
	lureIcon:SetPoint("TOPLEFT", hud, "TOPLEFT", PAD, -143)
	ns.fish:RegisterLureButton(lureIcon)
	lureIcon.tex = lureIcon:CreateTexture(nil, "ARTWORK")
	lureIcon.tex:SetAllPoints()
	lureIcon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local lhl = lureIcon:CreateTexture(nil, "HIGHLIGHT")
	lhl:SetAllPoints()
	lhl:SetTexture(FLAT)
	lhl:SetVertexColor(1, 1, 1, 0.15)
	lureIcon:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local id = ns.fish:BestLure()
		if id then
			GameTooltip:SetItemByID(id)
			GameTooltip:AddLine("Click to apply", 0.2, 0.8, 1)
			local v = ns.smart and ns.smart:LureVerdict()
			if v and v.ok then
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine("Lure Coach (" .. v.scope .. ")", 1, 0.82, 0.4)
				GameTooltip:AddLine(v.verdict, 1, 1, 1, true)
			end
		else
			GameTooltip:SetText("No usable lure in bags")
			GameTooltip:AddLine("Lures are optional. They add fishing skill for 10 minutes.", 1, 1, 1, true)
			GameTooltip:AddLine("Shiny Bauble and Nightcrawlers sell at fishing supply and trade goods vendors.", 0.7, 0.75, 0.8, true)
		end
		GameTooltip:Show()
	end)
	lureIcon:SetScript("OnLeave", GameTooltip_Hide)
	hud.lureIcon = lureIcon

	local lureText = Text(hud, 11, "")
	lureText:SetPoint("TOPLEFT", lureIcon, "TOPRIGHT", 8, -1)
	lureText:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	hud.lureText = lureText
	local lureBar = Bar(hud, 5, "lure")
	lureBar:SetPoint("BOTTOMLEFT", lureIcon, "BOTTOMRIGHT", 8, 1)
	lureBar:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	lureBar:SetMinMaxValues(0, 600)
	hud.lureBar = lureBar

	-- Stats row
	local stats = CreateFrame("Frame", nil, hud)
	stats:SetPoint("TOPLEFT", lureIcon, "BOTTOMLEFT", 0, -10)
	stats:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	stats:SetHeight(30)
	local sbg = stats:CreateTexture(nil, "BACKGROUND")
	sbg:SetAllPoints()
	sbg:SetTexture(FLAT)
	sbg:SetVertexColor(1, 1, 1, 0.04)
	ns.skin:Row(sbg)
	hud.cells = {}
	local labels = { "Casts", "Caught", "Escaped", "Fish/hr", "Value" }
	local cellW = (WIDTH - PAD * 2) / #labels
	for i, label in ipairs(labels) do
		local v = Text(stats, 12, "")
		v:SetPoint("TOP", stats, "TOPLEFT", cellW * (i - 0.5), -3)
		v:SetJustifyH("CENTER")
		local l = Text(stats, 9, "")
		l:SetPoint("TOP", v, "BOTTOM", 0, -1)
		l:SetJustifyH("CENTER")
		l:SetText(label)
		l:SetTextColor(0.55, 0.6, 0.65)
		hud.cells[i] = v
	end
	hud.stats = stats

	-- Recent catches
	hud.recent = {}
	for i = 1, 6 do
		local ic = Icon(hud, 22)
		ic:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", (i - 1) * 26, -8)
		ic:EnableMouse(true)
		ic:SetScript("OnEnter", function(self)
			if not self.itemID then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			local n = ns.tracker:Session().items[self.itemID]
			if n then GameTooltip:AddLine("Caught this session: " .. n, 0.2, 0.8, 1) end
			GameTooltip:Show()
		end)
		ic:SetScript("OnLeave", GameTooltip_Hide)
		hud.recent[i] = ic
	end
	local bite = Text(hud, 10, "")
	bite:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	bite:SetPoint("TOP", stats, "BOTTOM", 0, -14)
	bite:SetJustifyH("RIGHT")
	bite:SetTextColor(0.6, 0.65, 0.7)
	hud.bite = bite

	-- Race Your Best (left) and catch streak (right)
	local race = Text(hud, 10, "")
	race:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", 0, -38)
	hud.race = race
	local streak = Text(hud, 10, "")
	streak:SetPoint("TOPRIGHT", stats, "BOTTOMRIGHT", 0, -38)
	streak:SetJustifyH("RIGHT")
	hud.streak = streak

	-- Watchtower
	local watch = CreateFrame("Frame", nil, hud)
	watch:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", 0, -54)
	watch:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	watch:SetHeight(18)
	watch.bg = watch:CreateTexture(nil, "BACKGROUND")
	watch.bg:SetAllPoints()
	watch.bg:SetTexture(FLAT)
	watch.title = Text(watch, 10, "")
	watch.title:SetPoint("TOPLEFT", 6, -4)
	watch.lines = {}
	for i = 1, 3 do
		local l = Text(watch, 11, "")
		l:SetPoint("TOPLEFT", 6, -4 - i * 14)
		l:SetPoint("RIGHT", watch, "RIGHT", -6, 0)
		watch.lines[i] = l
	end
	-- click the Watchtower row to call out the latest hostile (a real click is
	-- what lets an addon post to Local Defense / General)
	watch:EnableMouse(true)
	watch:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then ns.callout:CallOut() end
	end)
	watch:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Watchtower", 1, 1, 1)
		GameTooltip:AddLine(string.format("Click: call out the last hostile in %s", ns.db.callGeneral and "General" or "Local Defense"), 0.2, 0.8, 1, true)
		GameTooltip:Show()
	end)
	watch:SetScript("OnLeave", GameTooltip_Hide)
	hud.watch = watch

	-- Event line
	local event = Text(hud, 10, "")
	event:SetPoint("TOPLEFT", watch, "BOTTOMLEFT", 0, -6)
	event:SetPoint("RIGHT", hud, "RIGHT", -PAD, 0)
	hud.event = event

	-- Footer buttons
	local function FooterButton(label, onClick, tip)
		local b = CreateFrame("Button", nil, hud)
		b:SetHeight(18)
		b.bg = b:CreateTexture(nil, "BACKGROUND")
		b.bg:SetAllPoints()
		b.bg:SetTexture(FLAT)
		b.bg:SetVertexColor(1, 1, 1, 0.06)
		local h2 = b:CreateTexture(nil, "HIGHLIGHT")
		h2:SetAllPoints()
		h2:SetTexture(FLAT)
		h2:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.2)
		ns.skin:Button(b.bg, h2)
		b.text = Text(b, 10, "")
		b.text:SetPoint("CENTER")
		b.text:SetText(label)
		b:SetScript("OnClick", onClick)
		if tip then
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(tip, 1, 1, 1, 1, true)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", GameTooltip_Hide)
		end
		return b
	end
	local footer = {
		FooterButton("Gear", function(_, btn)
			if btn == "RightButton" then
				if ns.fish:IsPoleEquipped() then ns.fish:SaveFishingSet() else ns.fish:SaveNormalSet() end
			else
				ns.fish:ToggleGear()
			end
		end, "Left-click: swap fishing / normal gear\nRight-click: save what you're wearing as the fishing set (pole on) or normal set (pole off)"),
		FooterButton("Journal", function() SharpHook_ToggleJournal() end, "Catch journal, zones, pools and records"),
		FooterButton("Run", function() ns.run:Toggle() end, "Pool Run: arrow to the nearest pool spot you haven't checked"),
		FooterButton("Key", function() ns.options:CaptureKey() end, "Set your one fishing key"),
		FooterButton("Options", function() ns.options:Open() end),
	}
	local fw = (WIDTH - PAD * 2 - 6 * (#footer - 1)) / #footer
	for i, b in ipairs(footer) do
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetWidth(fw)
		b:SetPoint("BOTTOMLEFT", hud, "BOTTOMLEFT", PAD + (i - 1) * (fw + 6), 8)
	end
	hud.footer = footer

	-- Toast
	local toast = CreateFrame("Frame", "SharpHookToast", UIParent)
	toast:SetSize(260, 44)
	toast:SetPoint("TOP", UIParent, "TOP", 0, -140)
	toast:SetFrameStrata("HIGH")
	local toastBg, toastEdges = Glass(toast)
	ns.skin:Panel(toast, toastBg, toastEdges, nil)
	toast.icon = toast:CreateTexture(nil, "ARTWORK")
	toast.icon:SetSize(32, 32)
	toast.icon:SetPoint("LEFT", 6, 0)
	toast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	toast.title = Text(toast, 13, "")
	toast.title:SetPoint("TOPLEFT", toast.icon, "TOPRIGHT", 8, -1)
	toast.title:SetPoint("RIGHT", -8, 0)
	toast.sub = Text(toast, 10, "")
	toast.sub:SetPoint("BOTTOMLEFT", toast.icon, "BOTTOMRIGHT", 8, 2)
	toast.sub:SetTextColor(0.7, 0.75, 0.8)
	toast.stripe = toast:CreateTexture(nil, "ARTWORK")
	toast.stripe:SetTexture(FLAT)
	toast.stripe:SetPoint("TOPLEFT")
	toast.stripe:SetPoint("BOTTOMLEFT")
	toast.stripe:SetWidth(3)
	local ag = toast:CreateAnimationGroup()
	local hold = ag:CreateAnimation("Alpha")
	hold:SetFromAlpha(1) hold:SetToAlpha(1) hold:SetDuration(2.8) hold:SetOrder(1)
	local fade = ag:CreateAnimation("Alpha")
	fade:SetFromAlpha(1) fade:SetToAlpha(0) fade:SetDuration(0.6) fade:SetOrder(2)
	ag:SetScript("OnFinished", function() toast:Hide() end)
	toast.anim = ag
	toast:Hide()
	H.toast = toast
	-- everything exists: refreshes may run now (they skip a half built HUD)
	hud.built = true
end

-------------------------------------------------------------------------------
-- Refresh
-------------------------------------------------------------------------------
local function ActionText(state)
	local key = KeyText()
	local k = key and ("|cffffffff[" .. key .. "]|r ") or "|cffff8040Set a key|r  "
	if state == "off" or state == "gear" then
		return k .. "|cffffd060Gear up|r"
	elseif state == "lure" then
		local name = api.ItemInfo((ns.fish:BestLure()) or 0)
		return k .. "|cffffd060Apply " .. (name or "lure") .. "|r"
	elseif state == "ready" then
		return k .. "|cff33ccffCast|r"
	elseif state == "line" then
		return k .. "|cff40ff70Reel in on the splash|r"
	elseif state == "reel" then
		return k .. "|cff40ff70Reel in on the splash|r"
	elseif state == "combat" then
		return k .. "|cffff3030FIGHT! Weapons|r"
	end
	return k
end

-- Compact and Strip share a secure cast surface. Geometry only changes out of combat.
local deck
local function BuildDeck()
	local f = CreateFrame("Frame", "SharpHookCompact", UIParent)
	deck = f
	f:Hide()
	f:SetSize(352, 174)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if not ns.db.hud.locked and not InCombatLockdown() then self:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, _, x, y = self:GetPoint()
		local p = ns.db.hud
		p.point, p.x, p.y = point, x, y
		ns.panels:Layout()
	end)
	local bg, edges = Glass(f)
	local rule = f:CreateTexture(nil, "ARTWORK")
	rule:SetColorTexture(1,1,1,1)
	rule:SetPoint("TOPLEFT")
	rule:SetPoint("BOTTOMLEFT")
	rule:SetWidth(3)
	ns.skin:Panel(f, bg, edges, rule)
	local function Label(parent, x, y, w, size, align)
		local t = Text(parent, size, "")
		t:SetPoint("TOPLEFT", x, -y)
		t:SetWidth(w)
		t:SetJustifyH(align or "LEFT")
		return t
	end
	local function Link(parent, x, y, w, label, fn)
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(w,20)
		b:SetPoint("TOPLEFT",x,-y)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(.3,.72,1,.17)
		b.text = Label(b,0,4,w,11,"CENTER")
		b.text:SetText(label)
		b:SetScript("OnClick",fn)
		return b
	end
	f.place = Label(f,13,8,185,11)
	Link(f,201,4,53,"Journal",function() ns.journal:Show("fish") end)
	Link(f,257,4,62,"Settings",function() ns.options:Open("looks") end)
	Link(f,321,4,22,"X",function() H:Close() end)
	local action = CreateFrame("Button", "SharpHookCompactCast", f, "SecureActionButtonTemplate")
	action:SetPoint("TOPLEFT",12,-27)
	action:SetSize(328,32)
	ns.fish:RegisterCastButton(action)
	local shade = action:CreateTexture(nil,"BACKGROUND")
	shade:SetAllPoints()
	shade:SetColorTexture(.18,.65,.74,.14)
	local hl = action:CreateTexture(nil,"HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(.23,.8,.91,.13)
	local icon = action:CreateTexture(nil,"ARTWORK")
	icon:SetSize(22,22)
	icon:SetPoint("LEFT",5,0)
	icon:SetTexture(D.FISHING_ICON)
	icon:SetTexCoord(.08,.92,.08,.92)
	f.action = Label(action,34,8,244,14)
	f.clock = Label(action,278,8,44,13,"RIGHT")
	f.bar = Bar(f,4,"timer")
	f.bar:SetPoint("TOPLEFT",12,-59)
	f.bar:SetWidth(328)
	f.line = Label(f,13,70,326,11)
	local panel = CreateFrame("Frame",nil,f)
	f.detail = panel
	panel:SetPoint("TOPLEFT",12,-90)
	panel:SetSize(328,78)
	f.values = {}
	for i, caption in ipairs({"CAUGHT", "PER HOUR", "VALUE", "BAG SLOTS", "LURES"}) do
		local x = (i-1)*66
		local t = Label(panel,x,0,64,10,"CENTER")
		t:SetTextColor(.61,.72,.81)
		t:SetText(caption)
		f.values[i] = Label(panel,x,13,64,14,"CENTER")
	end
	f.watch = Link(panel,0,32,205,"",function() ns.callout:CallOut() end)
	f.watch.text:SetJustifyH("LEFT")
	Link(panel,208,32,58,"Report",function() ns.supplies:Report() end)
	Link(panel,268,32,60,"Pool Run",function() ns.run:Toggle() end)
	local elapsed = 0
	f:SetScript("OnUpdate", function(self, dt)
		elapsed = elapsed + dt
		if elapsed < .1 then return end
		elapsed = 0
		local fish = ns.fish
		if fish.lineOut then
			local left = math.max(0, fish.channelEnd - GetTime())
			self.bar:SetValue(left / math.max(.1, fish.channelEnd - fish.channelStart))
			self.clock:SetText(string.format("%.1fs", left))
		else
			self.clock:SetText("")
			self.bar:SetValue(0)
		end
		if self.state ~= fish.state then
			self.state = fish.state
			self.action:SetText(ActionText(fish.state))
		end
	end)
end

local function RefreshDeck()
	if not deck or not deck:IsShown() then return end
	local t, stock = ns.tracker, ns.supplies
	local s = t:Session()
	local active, left = ns.fish:LureActive()
	local rank, cap = ns.fish:GetSkill()
	local recent = ns.db.watch and ns.watch:Recent(60) or {}
	local hostile = recent[1]
	local threat = hostile and ("|cffff7262" .. (hostile.targeting and "Targeted by " or "Nearby  ") .. (hostile.name or "?") .. "|r")
	local paused = s.casts > 0 and not t:IsActive()
	deck.place:SetText("|cff66e6cf" .. ns.ZoneKey() .. "|r")
	deck.action:SetText(ActionText(ns.fish.state))
	local lure = active and ns.FormatClock(left) or "none"
	if ns.db.hud.layout == "strip" then
		deck.line:SetText(threat or ("Lure  " .. lure .. "     Supply  " .. stock:Label("lures")
			.. "     Free  " .. stock:Label("free") .. "     Caught  " .. s.catches))
		return
	end
	deck.line:SetText(string.format("Skill  %d/%d      Lure  %s      %s", rank, cap, lure,
		paused and "|cffffbf59Paused|r" or ns.FormatTime(s.active)))
	deck.values[1]:SetText("|cff65ebbb" .. s.catches .. "|r")
	deck.values[2]:SetText(s.active >= 60 and string.format("%.0f",t:FishPerHour()) or "-")
	deck.values[3]:SetText(hud.cells[5]:GetText() or "")
	deck.values[4]:SetText(stock:Label("free"))
	deck.values[5]:SetText(stock:Label("lures"))
	deck.watch.text:SetText(threat or (ns.db.watch and "|cff85bfb4No recent sightings|r" or "|cff96a4b4Watchtower off|r"))
	deck.watch:SetEnabled(hostile ~= nil)
end


function H:RefreshState()
	if not hud or hud.built ~= true then return end
	RefreshDeck()
	local state = ns.fish.state
	hud.action.text:SetText(ActionText(state))
	if state == "combat" then
		hud.action.bg:SetVertexColor(1, 0.1, 0.1, 0.25)
	elseif state == "reel" then
		hud.action.bg:SetVertexColor(0.2, 0.9, 0.4, 0.15)
	else
		local b = ns.skin:Current().button
		hud.action.bg:SetVertexColor(b[1], b[2], b[3], math.min(b[4], 0.5))
	end
end

local ZONE_STATUS = {
	junk = { "Junk only", 1, 0.3, 0.3 },
	escape = { "Fish escape", 1, 0.65, 0.2 },
	clean = { "Clean", 0.3, 1, 0.45 },
	unknown = { "Learning", 0.6, 0.65, 0.7 },
}

function H:RefreshSkill()
	if not hud or hud.built ~= true then return end
	local T = ns.tracker
	local info = T:SkillInfo()
	local bonusTxt = info.bonus > 0 and ("  |cffffd060+" .. info.bonus .. "|r") or ""
	hud.skillLabel:SetText(string.format("Fishing |cffffffff%d|r|cff8090a0/%d|r%s", info.base, info.max, bonusTxt))

	local maxBar = math.max(info.max, 1)
	local scaleMax = math.max(maxBar, info.eff, 1)
	hud.skillBar:SetMinMaxValues(0, scaleMax)
	hud.skillBar:SetValue(info.base)
	local w = hud.skillBar:GetWidth()
	hud.effMark:ClearAllPoints()
	hud.effMark:SetPoint("CENTER", hud.skillBar, "LEFT", math.min(w, w * info.eff / scaleMax), 0)

	local status, refMin, refClean, learned = T:ZoneStatus()
	local zs = ZONE_STATUS[status]
	local zone = ns.ZoneKey()
	local need = refClean and ("  |cff8090a0needs|r |cffffffff" .. refClean .. "|r")
		or (learned and ("  |cff8090a0escapes up to|r |cffffffff" .. learned .. "|r") or "")
	hud.zoneRow.name:SetText(zone)
	hud.zoneRow.status:SetText(string.format("|cff%s%s|r%s", Hex(zs[2], zs[3], zs[4]), zs[1], need))
	if refClean and refClean <= scaleMax then
		hud.zoneMark:Show()
		hud.zoneMark:ClearAllPoints()
		hud.zoneMark:SetPoint("CENTER", hud.skillBar, "LEFT", w * refClean / scaleMax, 0)
	else
		hud.zoneMark:Hide()
	end

	if info.capped and info.nextRank then
		hud.eta:SetText("|cffffd060Skill capped.|r Train " .. info.nextRank.name ..
			(info.nextRank.note and (": " .. info.nextRank.note) or ""))
	elseif info.base >= 300 then
		hud.eta:SetText("|cff40ff70Max skill.|r Go catch something rare.")
	else
		local eta = info.capETA and ("  cap in ~" .. ns.FormatTime(info.capETA)) or ""
		hud.eta:SetText(string.format("Next point ~%d catch%s%s", info.need, info.need == 1 and "" or "es", eta))
	end
end

function H:RefreshLure()
	if not hud or hud.built ~= true then return end
	local active, left = ns.fish:LureActive()
	local best, bonus = ns.fish:BestLure()
	if active then
		hud.lureIcon.tex:SetTexture(api.ItemIcon(best or 6529))
		hud.lureIcon.tex:SetDesaturated(false)
		hud.lureIcon:SetAlpha(1)
		hud.lureText:SetText(string.format("Lure on  |cffffffff%s|r", ns.FormatClock(left)))
		hud.lureBar:SetValue(left)
		local r = left < 60 and 1 or 0.3
		hud.lureBar:SetStatusBarColor(r, left < 60 and 0.4 or 0.85, 0.35)
	elseif best then
		hud.lureIcon.tex:SetTexture(api.ItemIcon(best))
		hud.lureIcon.tex:SetDesaturated(false)
		hud.lureIcon:SetAlpha(1)
		local name = api.ItemInfo(best) or "Lure"
		hud.lureText:SetText(string.format("|cffffd060No lure|r  %s +%d (x%d)", name, bonus, api.ItemCount(best)))
		hud.lureBar:SetValue(0)
	else
		-- empty slot: a greyed out Shiny Bauble so it reads as "no lure", not a button
		hud.lureIcon.tex:SetTexture(api.ItemIcon(6529))
		hud.lureIcon.tex:SetDesaturated(true)
		hud.lureIcon:SetAlpha(0.45)
		hud.lureText:SetText("|cff8090a0No lure in bags. Optional, adds skill.|r")
		hud.lureBar:SetValue(0)
	end
end

function H:RefreshStats()
	if not hud or hud.built ~= true then return end
	local T = ns.tracker
	local s = T:Session()
	hud.cells[1]:SetText(s.casts)
	hud.cells[2]:SetText("|cff40ff70" .. s.catches .. "|r")
	hud.cells[3]:SetText(s.getaways > 0 and ("|cffff9040" .. s.getaways .. "|r") or "0")
	hud.cells[4]:SetText(string.format("%.0f", T:FishPerHour()))
	local v = T:SessionValue()
	-- compact: 1.2g / 34s / 45c, so low level catches don't read as zero
	local cell
	if v >= 10000 then cell = string.format("|cffffd700%.1fg|r", v / 10000)
	elseif v >= 100 then cell = string.format("|cffc7c7cf%ds|r", math.floor(v / 100))
	else cell = string.format("|cffeda55f%dc|r", math.floor(v)) end
	hud.cells[5]:SetText(cell)
	RefreshDeck()

	for i, ic in ipairs(hud.recent) do
		local id = s.recent[i]
		if id then
			ic.itemID = id
			ic.tex:SetTexture(api.ItemIcon(id))
			ic.count:SetText(s.items[id] or "")
			local _, _, q = api.ItemInfo(id)
			local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
			if c and q >= 2 then ic.border:SetVertexColor(c.r, c.g, c.b, 1) else ic.border:SetVertexColor(0, 0, 0, 0.9) end
			ic:Show()
		else
			ic.itemID = nil
			ic:Hide()
		end
	end
	local avg = T:AvgBite()
	hud.bite:SetText(avg > 0 and string.format("avg bite %.1fs", avg) or "")
	H:RefreshRace()
end

function H:RefreshRace()
	if not hud or hud.built ~= true then return end
	local fun = ns.fun
	local diff = fun and fun:Race()
	if diff then
		local col = diff > 0 and "40ff70" or (diff < 0 and "ff6040" or "c0c8d0")
		hud.race:SetText(string.format("Race |cff%s%s%d|r vs your best", col, diff > 0 and "+" or "", diff))
	elseif ns.db.raceBest and not (ns.db.best and ns.db.best.curve) then
		hud.race:SetText("|cff8090a0Race: fish 15 min to set your ghost|r")
	else
		hud.race:SetText("")
	end
	if ns.db.streaks and fun then
		local best = ns.db.best and ns.db.best.streak or 0
		hud.streak:SetText(string.format("Streak |cffffffff%d|r |cff8090a0best %d|r", fun.streak or 0, best))
	else
		hud.streak:SetText("")
	end
end

function H:RefreshWatch()
	if not hud or hud.built ~= true then return end
	local w = hud.watch
	if not ns.db.watch then
		w.title:SetText("|cff8090a0Watchtower off|r")
		w.bg:SetVertexColor(1, 1, 1, 0.03)
		for _, l in ipairs(w.lines) do l:SetText("") end
		w:SetHeight(18)
		return
	end
	local list = ns.watch:Recent(60)
	if #list == 0 then
		local danger = ""
		if ns.pvp and ns.db.dangerMap then
			local level = ns.pvp:DangerLevel()
			if level == "high" then danger = "  |cffff4040danger here: high|r"
			elseif level == "medium" then danger = "  |cffffa040danger here: medium|r" end
		end
		w.title:SetText("|cff40ff70Watchtower|r  |cff8090a0all clear|r" .. danger)
		w.bg:SetVertexColor(0.2, 1, 0.4, 0.05)
		for _, l in ipairs(w.lines) do l:SetText("") end
		w:SetHeight(18)
		return
	end
	w.title:SetText(string.format("|cffff4040Watchtower|r  |cffffffff%d hostile%s nearby|r", #list, #list == 1 and "" or "s"))
	w.bg:SetVertexColor(1, 0.1, 0.1, 0.12)
	local now = GetTime()
	local shown = 0
	for i = 1, 3 do
		local e = list[i]
		local l = w.lines[i]
		if e then
			local r, g, b = ClassColor(e.classFile)
			local lvl = e.level and (e.level < 0 and "??" or tostring(e.level)) or ""
			local flags = ""
			if e.targeting then flags = flags .. " |cffff2020TARGETING YOU|r" end
			if e.stealth then flags = flags .. " |cffc080ffLOST SIGHT|r" end
			if e.source == "net" and e.by then flags = flags .. " |cff66ccffvia " .. e.by .. "|r" end
			l:SetText(string.format("|cff%s%s|r |cff8090a0%s %s  %ds|r%s",
				Hex(r, g, b), e.name or "?", e.class or "", lvl, math.floor(now - e.t), flags))
			shown = i
		else
			l:SetText("")
		end
	end
	w:SetHeight(18 + shown * 14)
end

function H:RefreshEvent()
	if not hud or hud.built ~= true then return end
	local live, secs = ns.tracker:Extravaganza()
	if live then
		local have = api.ItemCount(D.tastyfish)
		hud.event:SetText(string.format("|cffffd060Fishing Extravaganza LIVE|r %s left  Tastyfish |cffffffff%d/40|r", ns.FormatTime(secs), have))
	elseif secs and secs < 86400 then
		hud.event:SetText("|cff8090a0Fishing Extravaganza in|r " .. ns.FormatTime(secs))
	else
		hud.event:SetText("")
	end
end

function H:Layout()
	if not hud or hud.built ~= true then return end
	-- stack height = top part to watch block + event + footer
	local top = hud:GetTop()
	local bottomOf = hud.event:GetText() ~= "" and hud.event or hud.watch
	if not top or not bottomOf:GetBottom() then return end
	if InCombatLockdown() then return end
	-- park the (secure) lure button just under the ETA line, measured live
	local etaBottom = hud.eta:GetBottom()
	if etaBottom then
		-- GetTop/GetBottom of the HUD and its text share one coordinate scale
		local offset = math.floor(etaBottom - top - 8 + 0.5)
		if offset ~= hud.lureOffset then
			hud.lureOffset = offset
			hud.lureIcon:ClearAllPoints()
			hud.lureIcon:SetPoint("TOPLEFT", hud, "TOPLEFT", PAD, offset)
		end
	end
	local h = top - bottomOf:GetBottom() + 36
	hud:SetHeight(math.max(200, h))
end

function H:RefreshAll()
	if not hud or hud.built ~= true then return end
	self:RefreshState()
	self:RefreshSkill()
	self:RefreshLure()
	self:RefreshStats()
	self:RefreshWatch()
	self:RefreshEvent()
	self:Layout()
end

-------------------------------------------------------------------------------
-- Visibility and position
-------------------------------------------------------------------------------
function H:ApplyPosition()
	if not hud then return end
	if InCombatLockdown() then return ns:AfterCombat("hudPosition", function() H:ApplyPosition() end) end
	local p = ns.db.hud
	hud:ClearAllPoints()
	hud:SetPoint(p.point or "CENTER", UIParent, p.point or "CENTER", p.x or 0, p.y or 0)
	hud:SetScale(p.scale or 1)
	deck:ClearAllPoints()
	deck:SetPoint(p.point or "CENTER", UIParent, p.point or "CENTER", p.x or 0, p.y or 0)
	deck:SetScale(p.scale or 1)
	deck:SetHeight(p.layout == "strip" and 89 or 174)
	deck.detail:SetShown(p.layout ~= "strip")
	hud:SetAlpha(p.opacity)
	deck:SetAlpha(p.opacity)
	ns.panels:Layout()
end

-- Visibility
--   Auto mode (default, "hud.onlyFishing"): equipping the pole opens the HUD,
--   putting it away closes it. The X, /sh and the minimap button override that
--   until the next time you equip or unequip the pole.
--   Auto off: the HUD stays however you last left it.
H.visible = nil -- manual override for the current pole state; nil = follow the pole

local function Auto() return ns.db.hud.onlyFishing ~= false end

function H:Want()
	if Auto() then
		if H.visible == nil then return ns.fish.mode and true or false end
		return H.visible
	end
	return ns.db.hud.shown ~= false
end

function H:UpdateVisibility()
	if not hud or hud.built ~= true then return end
	if InCombatLockdown() then return ns:AfterCombat("hudVis", function() H:UpdateVisibility() end) end
	local want = self:Want()
	self:ApplyPosition()
	hud:SetShown(want and ns.db.hud.layout == "full")
	deck:SetShown(want and ns.db.hud.layout ~= "full")
	ns.panels:Layout()
	if want then
		ns.supplies:Scan()
		self:RefreshAll()
	end
end

function H:Close()
	if Auto() then H.visible = false else ns.db.hud.shown = false end
	if InCombatLockdown() then
		ns:Print("HUD closes when combat ends.")
	end
	self:UpdateVisibility()
	if not ns.db.hudCloseHint2 then
		ns.db.hudCloseHint2 = true
		if Auto() then
			ns:Print("HUD hidden. It opens again next time you equip your pole, or click the minimap button / type /sh.")
		else
			ns:Print("HUD hidden. Click the minimap button or type /sh to bring it back.")
		end
	end
end

function H:Toggle()
	local show = not self:Want()
	if Auto() then H.visible = show else ns.db.hud.shown = show end
	self:UpdateVisibility()
end

-------------------------------------------------------------------------------
-- Ticker: timers that move every frame-ish
-------------------------------------------------------------------------------
local acc = 0
local function OnUpdate(_, elapsed)
	acc = acc + elapsed
	if acc < 0.1 then return end
	acc = 0
	if not hud:IsShown() then return end
	local F = ns.fish
	if F.lineOut then
		local total = math.max(0.1, F.channelEnd - F.channelStart)
		hud.timer:SetValue((F.channelEnd - GetTime()) / total)
		hud.timer:SetAlpha(1)
		if hud.lastState ~= F.state then
			hud.lastState = F.state
			H:RefreshState()
		end
	else
		hud.timer:SetValue(0)
		hud.timer:SetAlpha(0.3)
	end
end

local slow = 0
local function SlowTick()
	if deck and deck:IsShown() then RefreshDeck() return end
	if not hud or not hud:IsShown() then return end
	slow = slow + 1
	H:RefreshLure()
	H:RefreshWatch()
	if slow % 10 == 0 then
		H:RefreshRace()
		H:RefreshEvent()
		H:RefreshSkill()
		H:Layout()
	end
end

-------------------------------------------------------------------------------
-- Toasts, raid warnings and minimap button
-------------------------------------------------------------------------------
ns:Listen("TOAST", function(title, sub, icon, color)
	local t = H.toast
	if not t then return end
	t.title:SetText(title or "")
	t.sub:SetText(sub or "")
	t.icon:SetTexture(icon or D.FISHING_ICON)
	color = color or ACCENT
	t.title:SetTextColor(color[1], color[2], color[3])
	t.stripe:SetVertexColor(color[1], color[2], color[3], 1)
	t.anim:Stop()
	t:SetAlpha(1)
	t:Show()
	t.anim:Play()
end)

local function Warn(msg)
	if RaidNotice_AddMessage and RaidWarningFrame then
		RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 0.3, b = 0.1 })
	else
		UIErrorsFrame:AddMessage(msg, 1, 0.3, 0.1)
	end
end

ns:Listen("HOSTILE", function(e, reason)
	RefreshDeck()
	local r, g, b = ClassColor(e.classFile)
	local name = "|cff" .. Hex(r, g, b) .. (e.name or "?") .. "|r"
	local lvl = e.level and (e.level < 0 and " ??" or (" " .. e.level)) or ""
	if reason == "targeting" then
		Warn("HOSTILE " .. name .. lvl .. " is targeting you!")
	elseif reason == "stealth" then
		Warn(name .. lvl .. " dropped out of sight near you. Stealth?")
	elseif reason == "attack" then
		Warn(name .. lvl .. " may be attacking you!")
	else
		Warn("Hostile nearby: " .. name .. " " .. (e.class or "") .. lvl)
	end
	H:RefreshWatch()
	H:Layout()
end)

ns:Listen("UNDER_ATTACK", function()
	local key = KeyText()
	Warn("FIGHT!" .. (key and (" Press " .. key .. " to grab your weapons") or " Use the Fight key"))
end)

local function BuildMinimap()
	local b = CreateFrame("Button", "SharpHookMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local overlay = b:CreateTexture(nil, "OVERLAY")
	overlay:SetSize(53, 53)
	overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	overlay:SetPoint("TOPLEFT")
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetSize(20, 20)
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetPoint("TOPLEFT", 7, -5)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetSize(17, 17)
	icon:SetTexture(D.FISHING_ICON)
	icon:SetPoint("TOPLEFT", 7, -6)

	-- Sit on the rim, outside the ring, whatever size this client's minimap is.
	-- Square minimaps (some UI addons) get their corners filled out properly.
	local function Place()
		local a = math.rad(ns.db.minimap.angle or 210)
		local x, y = math.cos(a), math.sin(a)
		local rx = (Minimap:GetWidth() or 140) / 2 + 10
		local ry = (Minimap:GetHeight() or 140) / 2 + 10
		local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
		if shape == "SQUARE" then
			local m = math.max(math.abs(x), math.abs(y))
			if m > 0 then x, y = x / m, y / m end
		end
		b:ClearAllPoints()
		b:SetPoint("CENTER", Minimap, "CENTER", x * rx, y * ry)
	end
	Minimap:HookScript("OnSizeChanged", Place)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local s = Minimap:GetEffectiveScale()
			ns.db.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
			Place()
		end)
	end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnClick", function(_, btn)
		if btn == "RightButton" then ns.options:Open()
		elseif IsShiftKeyDown() then SharpHook_ToggleJournal()
		else H:Toggle() end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("|cff33ccffSharp|rHook")
		local eff, base, bonus = ns.fish:EffectiveSkill()
		GameTooltip:AddDoubleLine("Fishing", string.format("%d (+%d) = %d", base, bonus, eff), 0.8, 0.8, 0.8, 1, 1, 1)
		local s = ns.tracker:Session()
		GameTooltip:AddDoubleLine("Session", string.format("%d caught / %d casts", s.catches, s.casts), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine("Lifetime", ns.db.lifetime.catches .. " fish", 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Left-click: toggle HUD", 0.2, 0.8, 1)
		GameTooltip:AddLine("Shift-click: journal", 0.2, 0.8, 1)
		GameTooltip:AddLine("Right-click: options", 0.2, 0.8, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	Place()
	if ns.db.minimap.hide then b:Hide() end
	H.minimap = b
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
ns:Listen("LOGIN", function()
	Build()
	BuildDeck()
	ns.panels:Build(deck)
	BuildMinimap()
	-- 1.3.4: older builds could switch auto mode off from /sh, or leave the HUD
	-- closed for good from the X. Start everyone on pole controlled visibility.
	if not ns.db.hudAutoV2 then
		ns.db.hudAutoV2 = true
		ns.db.hud.onlyFishing = true
		ns.db.hud.shown = true
	end
	H:ApplyPosition()
	hud:SetScript("OnUpdate", OnUpdate)
	C_Timer.NewTicker(1, SlowTick)
	H:UpdateVisibility()
	C_Timer.After(1, function() H:RefreshAll() end)
	if not ns.fish:GetKeys() and not ns.cdb.keyHintShown then
		ns.cdb.keyHintShown = true
		C_Timer.After(5, function()
			ns:Print("Set your fishing key with |cffffffff/sh key|r (or Key Bindings > AddOns > SharpHook). One key equips, lures, casts, reels and fights.")
		end)
	end
end)

-- the pole decides: equip opens, unequip closes (clears any X or /sh override)
ns:Listen("FISHING_MODE", function(on)
	if Auto() then H.visible = on and true or false end
	H:UpdateVisibility()
end)
ns:Listen("STATE", function() H:RefreshState() end)
ns:Listen("THEME", function() H:RefreshAll() end)
ns:Listen("HOSTILE_NET", function() H:RefreshWatch() H:Layout() end)
ns:Listen("CATCH", function() H:RefreshRace() end)
ns:Listen("ESCAPE", function() H:RefreshRace() end)
ns:Listen("MISSED", function() H:RefreshRace() end)
ns:Listen("STATS", function() H:RefreshStats() H:RefreshSkill() end)
ns:Listen("SUPPLY", function()
	if not hud then return end
	hud.supply:SetText("Free " .. ns.supplies:Label("free") .. "   Lures " .. ns.supplies:Label("lures"))
	RefreshDeck()
end)
ns:Listen("KEY_CHANGED", function() H:RefreshState() end)
ns:Listen("GEAR_CHANGED", function() H:RefreshAll() end)
ns:Listen("COMBAT_END", function() H:RefreshAll() end)
ns:On("ZONE_CHANGED_NEW_AREA", function() H:RefreshSkill() H:RefreshEvent() end)
ns:On("UNIT_INVENTORY_CHANGED", function(_, unit) if unit == "player" then H:RefreshLure() end end)
