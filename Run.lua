-- SharpHook: Pool Run
-- Pools respawn at fixed spots. Pool Run points an arrow at the nearest known
-- spot you haven't checked lately. Walk up: if the pool is there, fish it; if
-- not, the spot is marked checked and the arrow moves on to the next one.

local _, ns = ...
local api = ns.api
local R = {}
ns.run = R

R.active = false
R.target = nil
R.mapID = nil

local CHECK_YARDS = 25     -- this close counts as "checked"
local CHECK_SECONDS = 3    -- after standing near it this long
local LEAVE_YARDS = 45     -- once checked, walking this far away moves on
local frame
local nearSince

local function Recheck()
	return (ns.db.runRecheck or 8) * 60
end

-- seconds until a spot is worth checking: Respawn Learning if loaded
local function WaitFor(p, mapID)
	if ns.smart then return ns.smart:WaitFor(p, mapID) end
	if p.checked then return math.max(0, Recheck() - (time() - p.checked)) end
	return 0
end

-- Nearest spot that's likely up. Danger Map: high danger spots only when
-- nothing else is ready, medium danger counts as 50% farther.
local function Candidates(mapID, px, py, skip)
	local best, bestScore, bestYd = nil, nil, nil
	local avoid = ns.db.runAvoidDanger and ns.pvp
	for _, p in ipairs(ns.map:Pools(mapID)) do
		if p ~= skip and WaitFor(p, mapID) <= 0 then
			local yd = ns.map:Yards(mapID, px, py, p.x, p.y)
			local score = yd
			if avoid then
				local level = ns.pvp:DangerLevel(mapID, p.x, p.y)
				if level == "high" then score = score + 100000
				elseif level == "medium" then score = score * 1.5 end
			end
			if not bestScore or score < bestScore then best, bestScore, bestYd = p, score, yd end
		end
	end
	return best, bestYd
end

local function SoonestRecheck(mapID)
	local soonest
	for _, p in ipairs(ns.map:Pools(mapID)) do
		local left = WaitFor(p, mapID)
		if left > 0 and (not soonest or left < soonest) then soonest = left end
	end
	return soonest
end

function R:Pick(skip)
	self.visitStart = nil
	local mapID, px, py = api.PlayerXY()
	self.mapID = mapID
	self.checkedHere = false
	nearSince = nil
	if not mapID then self.target = nil return end
	self.target = Candidates(mapID, px, py, skip)
end

-------------------------------------------------------------------------------
-- Arrow window
-------------------------------------------------------------------------------
local function Build()
	frame = CreateFrame("Frame", "SharpHookPoolRun", UIParent)
	frame:SetSize(210, 96)
	local pos = ns.db.runPos
	if pos then
		frame:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
	else
		frame:SetPoint("TOP", UIParent, "TOP", 0, -170)
	end
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, _, x, y = self:GetPoint()
		ns.db.runPos = { point = point, x = x, y = y }
	end)
	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture("Interface\\Buttons\\WHITE8x8")
	bg:SetVertexColor(0.04, 0.06, 0.09, 0.85)
	local accent = frame:CreateTexture(nil, "ARTWORK")
	accent:SetTexture("Interface\\Buttons\\WHITE8x8")
	accent:SetVertexColor(0.2, 0.8, 1, 0.9)
	accent:SetPoint("TOPLEFT")
	accent:SetPoint("TOPRIGHT")
	accent:SetHeight(2)
	ns.skin:Panel(frame, bg, nil, accent)

	local arrow = frame:CreateTexture(nil, "ARTWORK")
	arrow:SetSize(46, 46)
	arrow:SetPoint("LEFT", 10, 4)
	arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
	arrow:SetVertexColor(0.3, 0.85, 1)
	frame.arrow = arrow

	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	ns.skin:Font(frame.title, 12, "")
	frame.title:SetPoint("TOPLEFT", arrow, "TOPRIGHT", 8, -2)
	frame.title:SetPoint("RIGHT", -8, 0)
	frame.title:SetJustifyH("LEFT")
	frame.title:SetWordWrap(false)
	frame.dist = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	ns.skin:Font(frame.dist, 16, "")
	frame.dist:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
	frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	ns.skin:Font(frame.status, 10, "")
	frame.status:SetPoint("TOPLEFT", frame.dist, "BOTTOMLEFT", 0, -3)
	frame.status:SetPoint("RIGHT", -8, 0)
	frame.status:SetJustifyH("LEFT")
	frame.status:SetWordWrap(false)

	local function Btn(label, x, onClick)
		local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
		b:SetSize(64, 18)
		b:SetPoint("BOTTOMRIGHT", x, 6)
		b:SetText(label)
		b:SetScript("OnClick", onClick)
		return b
	end
	Btn("Stop", -6, function() R:Stop() end)
	Btn("Next", -74, function() R:Next() end)

	frame:SetScript("OnUpdate", function(_, elapsed) R:Update(elapsed) end)
	frame:Hide()
end

local acc = 0
function R:Update(elapsed)
	acc = acc + elapsed
	if acc < 0.05 then return end
	acc = 0
	local mapID, px, py = api.PlayerXY()
	if not mapID then
		frame.title:SetText("Pool Run")
		frame.dist:SetText("")
		frame.status:SetText("No map position here")
		frame.arrow:Hide()
		return
	end
	if mapID ~= self.mapID then self:Pick() end
	local p = self.target
	if not p then
		frame.arrow:Hide()
		local known = #ns.map:Pools(mapID)
		frame.title:SetText("Pool Run")
		if known == 0 then
			frame.dist:SetText("No spots yet")
			frame.status:SetText("Hover or fish pools here to log them")
		else
			local soon = SoonestRecheck(mapID)
			frame.dist:SetText("All " .. known .. " checked")
			frame.status:SetText(soon and ("Next recheck in " .. ns.FormatTime(soon)) or "")
			if not soon or soon <= 0 then self:Pick() end
		end
		return
	end

	local yards, dx, dy = ns.map:Yards(mapID, px, py, p.x, p.y)
	-- heading: 0 = north, counterclockwise, same as GetPlayerFacing
	local facing = GetPlayerFacing and GetPlayerFacing()
	if type(facing) ~= "number" or ns.Secret(facing) then facing = 0 end
	local bearing = math.atan2(-dx, -dy)
	frame.arrow:SetRotation(bearing - facing)
	frame.arrow:Show()

	frame.title:SetText(p.name)
	frame.dist:SetText(string.format("%d yd", math.floor(yards + 0.5)))

	local fishing = ns.fish.lineOut
	if yards <= CHECK_YARDS then
		frame.arrow:SetVertexColor(0.3, 1, 0.45)
		self.visitStart = self.visitStart or time()
		if not self.checkedHere then
			nearSince = nearSince or GetTime()
			if GetTime() - nearSince >= CHECK_SECONDS then
				p.checked = time()
				self.checkedHere = true
				ns:Fire("POOLS_CHANGED")
			end
			frame.status:SetText("Looking for the pool...")
		else
			frame.status:SetText("Here? Fish it. Gone? Walk on or press Next")
		end
	else
		nearSince = nil
		frame.arrow:SetVertexColor(0.3, 0.85, 1)
		local seenAgo = time() - (p.t or 0)
		frame.status:SetText(seenAgo < 3600 and ("Seen " .. ns.FormatTime(seenAgo) .. " ago") or ("Last seen " .. date("%b %d", p.t or time())))
		if self.checkedHere and yards > LEAVE_YARDS and not fishing then
			if ns.smart then ns.smart:EndVisit(p, self.visitStart) end
			self.visitStart = nil
			self:Pick(p)
		end
	end
end

-------------------------------------------------------------------------------
-- Control
-------------------------------------------------------------------------------
function R:Start(mapID, pool)
	if not frame then Build() end
	self.active = true
	if pool then
		self.mapID = mapID
		self.target = pool
		self.checkedHere = false
		nearSince = nil
	else
		self:Pick()
	end
	frame:Show()
	local here = api.MapID()
	if not pool and here and #ns.map:Pools(here) == 0 then
		ns:Print("No pool spots known on this map yet. Hover pools or fish from them and they're added; guild and party sightings come in too.")
	end
	ns:Fire("RUN", true)
end

function R:Next()
	if not self.active then return end
	if self.target then
		self.target.checked = time()
		-- only teach respawn learning about spots you actually walked up to
		if ns.smart and self.visitStart then ns.smart:EndVisit(self.target, self.visitStart) end
	end
	self.visitStart = nil
	self:Pick(self.target)
	ns:Fire("POOLS_CHANGED")
end

function R:Stop()
	self.active = false
	self.target = nil
	if frame then frame:Hide() end
	ns:Fire("RUN", false)
end

function R:Toggle()
	if self.active then self:Stop() else self:Start() end
end

function SharpHook_PoolRun() R:Toggle() end

ns:Listen("POOL", function(p, mapID)
	-- a new pool showed up while running with nothing to go to: grab it
	if R.active and not R.target and mapID == api.MapID() then R:Pick() end
end)
