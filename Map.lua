-- SharpHook: Map
-- Pool spots and catch locations: storage, distance math, world map pins
-- (zone and continent), minimap pins, and the "where do I catch this?" view.

local _, ns = ...
local api, D = ns.api, ns.data
local M = {}
local lastMap, lastScale, lastW, lastH
ns.map = M

local FLAT = "Interface\\Buttons\\WHITE8x8"
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SAME_SPOT_YARDS = 30
local GRID = 100 -- catch locations are bucketed into a 100 x 100 grid per map

local POOL_COLOR = { 0.2, 0.65, 1 }
local WRECK_COLOR = { 0.75, 0.5, 0.25 }
local CATCH_COLOR = { 1, 0.6, 0.1 }
local DANGER_COLOR = { 1, 0.15, 0.1 }

M.focus = nil -- itemID shown on the map by "where do I catch this?"

-------------------------------------------------------------------------------
-- Geometry
-------------------------------------------------------------------------------
local sizeCache = {}

-- Width and height of a map in yards
function M:MapSize(mapID)
	if sizeCache[mapID] then return sizeCache[mapID][1], sizeCache[mapID][2] end
	local w, h
	if C_Map.GetMapWorldSize then
		local ok, a, b = pcall(C_Map.GetMapWorldSize, mapID)
		if ok and type(a) == "number" and a > 0 then w, h = a, b end
	end
	if not w and C_Map.GetWorldPosFromMapPos and CreateVector2D then
		local ok1, _, p1 = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(0, 0))
		local ok2, _, p2 = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(1, 1))
		if ok1 and ok2 and p1 and p2 then
			local ax, ay = p1:GetXY()
			local bx, by = p2:GetXY()
			w, h = math.abs(bx - ax), math.abs(by - ay)
		end
	end
	if not w or w == 0 then w, h = 3000, 2000 end
	sizeCache[mapID] = { w, h }
	return w, h
end

function M:Yards(mapID, x1, y1, x2, y2)
	local w, h = self:MapSize(mapID)
	local dx, dy = (x2 - x1) * w, (y2 - y1) * h
	return math.sqrt(dx * dx + dy * dy), dx, dy
end

function M.IsWreck(name)
	return name and (name:find("Wreckage", 1, true) or name:find("Debris", 1, true)) and true or false
end

-------------------------------------------------------------------------------
-- Storage
-------------------------------------------------------------------------------
-- Add or refresh a pool spot. src = "me" or "shared". Returns entry, isNew.
function M:AddPool(mapID, x, y, name, src, by, when)
	if not (mapID and x and y and name) then return end
	local list = ns.db.poolsSeen[mapID]
	if not list then list = {} ns.db.poolsSeen[mapID] = list end
	when = when or time()
	for _, p in ipairs(list) do
		if p.name == name and self:Yards(mapID, p.x, p.y, x, y) < SAME_SPOT_YARDS then
			if when > (p.t or 0) then p.t = when end
			p.seen = (p.seen or 1) + 1
			-- my own sighting outranks a shared one
			if src == "me" then p.src = "me" p.by = nil end
			return p, false
		end
	end
	local p = { name = name, x = x, y = y, t = when, seen = 1, zone = ns.ZoneKey(), src = src or "me", by = by }
	table.insert(list, p)
	return p, true
end

function M:Pools(mapID)
	return mapID and ns.db.poolsSeen[mapID] or {}
end

function M:AddCatch(mapID, x, y, itemID, qty, src)
	if not (mapID and x and y and itemID) then return end
	ns.db.catchGrid = ns.db.catchGrid or {}
	local byMap = ns.db.catchGrid[mapID]
	if not byMap then byMap = {} ns.db.catchGrid[mapID] = byMap end
	local cells = byMap[itemID]
	if not cells then cells = {} byMap[itemID] = cells end
	local cx = math.min(GRID - 1, math.max(0, math.floor(x * GRID)))
	local cy = math.min(GRID - 1, math.max(0, math.floor(y * GRID)))
	local key = cx .. ":" .. cy
	cells[key] = (cells[key] or 0) + (qty or 1)
	if M.focus == itemID or (not M.focus and ns.db.catchPins) then lastMap = nil end
	if src == "me" then ns:Fire("CATCH_SPOT", mapID, cx, cy, itemID, qty or 1) end
end

-- Map with the most recorded catches of this item
function M:BestMapFor(itemID)
	local best, bestN = nil, 0
	for mapID, byMap in pairs(ns.db.catchGrid or {}) do
		local cells = byMap[itemID]
		if cells then
			local n = 0
			for _, c in pairs(cells) do n = n + c end
			if n > bestN then best, bestN = mapID, n end
		end
	end
	return best, bestN
end

-------------------------------------------------------------------------------
-- Pin factory
-------------------------------------------------------------------------------
local function MakePin(parent, size)
	local pin = CreateFrame("Button", nil, parent)
	pin:SetSize(size, size)
	pin.sharpHookPin = true
	local ring = pin:CreateTexture(nil, "BACKGROUND")
	ring:SetTexture(FLAT)
	ring:SetPoint("TOPLEFT", -1.5, 1.5)
	ring:SetPoint("BOTTOMRIGHT", 1.5, -1.5)
	ring:SetVertexColor(0, 0, 0, 0.85)
	local dot = pin:CreateTexture(nil, "ARTWORK")
	dot:SetTexture(FLAT)
	dot:SetAllPoints()
	-- round pins where the client supports masks, square ones otherwise
	if pin.CreateMaskTexture and ring.AddMaskTexture then
		local m1, m2 = pin:CreateMaskTexture(), pin:CreateMaskTexture()
		if m1 and m2 then
			m1:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			m1:SetAllPoints(ring)
			ring:AddMaskTexture(m1)
			m2:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			m2:SetAllPoints(dot)
			dot:AddMaskTexture(m2)
		end
	end
	pin.ring, pin.dot = ring, dot
	pin:SetScript("OnEnter", function(self)
		if not self.info then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local i = self.info
		if i.kind == "pool" then
			local p = i.pool
			GameTooltip:AddLine(p.name, POOL_COLOR[1], POOL_COLOR[2], POOL_COLOR[3])
			GameTooltip:AddLine(string.format("Seen %dx, last %s", p.seen or 1, date("%b %d %H:%M", p.t or time())), 1, 1, 1)
			if p.src == "shared" and p.by then GameTooltip:AddLine("Shared by " .. p.by, 0.6, 0.8, 1) end
			if p.checked then GameTooltip:AddLine("Pool Run checked " .. date("%H:%M", p.checked), 0.7, 0.7, 0.7) end
			GameTooltip:AddLine("Click: Pool Run to this spot", 0.2, 0.8, 1)
		elseif i.kind == "spot" then
			GameTooltip:AddLine("Fishing location", 1, .65, .15)
			GameTooltip:AddLine(i.n .. " items recorded here, including shared catches", 1, 1, 1)
		elseif i.kind == "danger" then
			local c = i.cell
			GameTooltip:AddLine("Hostile activity", DANGER_COLOR[1], DANGER_COLOR[2], DANGER_COLOR[3])
			GameTooltip:AddLine(string.format("%d sighting%s, %d attack%s, %d death%s", c.n or 0, (c.n or 0) == 1 and "" or "s",
				c.a or 0, (c.a or 0) == 1 and "" or "s", c.k or 0, (c.k or 0) == 1 and "" or "s"), 1, 1, 1)
			GameTooltip:AddLine("Last: " .. date("%b %d %H:%M", c.t or time()), 0.7, 0.7, 0.7)
			GameTooltip:AddLine("Expires at " .. date("%H:%M:%S", time() + ns.pvp:Remaining(c)), 1, 0.8, 0.45)
		elseif i.kind == "ping" then
			GameTooltip:AddLine("Lookout: " .. (i.name or "?"), DANGER_COLOR[1], DANGER_COLOR[2], DANGER_COLOR[3])
			GameTooltip:AddLine("Spotted by a guild or party member", 0.8, 0.8, 0.8)
		else
			local name = api.ItemInfo(i.itemID) or ("item " .. i.itemID)
			GameTooltip:AddLine(name, CATCH_COLOR[1], CATCH_COLOR[2], CATCH_COLOR[3])
			GameTooltip:AddLine(i.n .. " caught around here", 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	pin:SetScript("OnClick", function(self)
		if self.info and self.info.kind == "pool" and ns.run then
			ns.run:Start(self.info.mapID, self.info.pool)
		end
	end)
	return pin
end

local function Paint(pin, color, alpha)
	pin.dot:SetVertexColor(color[1], color[2], color[3], alpha or 1)
end

-------------------------------------------------------------------------------
-- World map overlay
-------------------------------------------------------------------------------
local overlay, wmPins, wmUsed = nil, {}, 0
local banner
-- Hostile updates must never recycle or hide fishing buttons.
local dangerPins, dangerDirty = {}, true
local BuildWorldMap

local function WMPin()
	wmUsed = wmUsed + 1
	local pin = wmPins[wmUsed]
	if not pin then
		pin = MakePin(overlay, 12)
		wmPins[wmUsed] = pin
	end
	return pin
end

-- Where does (x, y) on mapID land on the map being shown? nil if not on it.
local function Project(mapID, x, y, shown)
	if mapID == shown then return x, y end
	if not C_Map or not C_Map.GetMapRectOnMap then return end
	local ok, left, right, top, bottom = pcall(C_Map.GetMapRectOnMap, mapID, shown)
	if not ok or ns.Secret(left,right,top,bottom) then return end
	if type(left)~="number" or type(right)~="number" or type(top)~="number" or type(bottom)~="number" then return end
	if right==left or top==bottom then return end
	return left + x * (right - left), top + y * (bottom - top)
end

local function PlaceWM(pin, px, py, size, scale)
	local w, h = overlay:GetWidth() or 0, overlay:GetHeight() or 0
	if w <= 0 or h <= 0 then pin:Hide() return end
	pin:SetScale(1 / scale)
	pin:SetSize(size, size)
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", overlay, "TOPLEFT", px * w * scale, -py * h * scale)
	pin:Show()
end

local function RefreshDanger(shown,scale)
	local used = 0
	if ns.db.dangerMap and ns.db.dangerMapShow then
		ns.pvp:EachDanger(shown,function(x,y,cell,w)
			used = used+1
			local pin = dangerPins[used]
			if not pin then
				pin = MakePin(overlay,12)
				pin:SetFrameLevel(overlay:GetFrameLevel())
				dangerPins[used] = pin
			end
			Paint(pin,DANGER_COLOR,math.min(.85,.3+w*.06))
			pin.info = {kind="danger",cell=cell}
			PlaceWM(pin,x,y,7+math.min(w,12)*1.1,scale)
		end)
	end
	for i=used+1,#dangerPins do dangerPins[i]:Hide() end
	dangerDirty = false
end

function M:RefreshWorldMap()
	if not overlay or not WorldMapFrame:IsShown() then return end
	wmUsed = 0
	local shown = WorldMapFrame:GetMapID()
	local scroll = WorldMapFrame.ScrollContainer
	local scale = scroll.GetCanvasScale and scroll:GetCanvasScale() or 1
	if not shown or scale <= 0 or overlay:GetWidth() <= 0 or overlay:GetHeight() <= 0 then
		lastMap = nil
		return
	end
	RefreshDanger(shown,scale)

	if ns.db.mapPins and shown then
		for mapID, list in pairs(ns.db.poolsSeen) do
			local zoneView = mapID == shown
			for _, p in ipairs(list) do
				local px, py = Project(mapID, p.x, p.y, shown)
				if px and px >= 0 and px <= 1 and py >= 0 and py <= 1 then
					local pin = WMPin()
					Paint(pin, M.IsWreck(p.name) and WRECK_COLOR or POOL_COLOR, p.src == "shared" and 0.75 or 1)
					pin.info = { kind = "pool", pool = p, mapID = mapID }
					pin:SetFrameLevel(overlay:GetFrameLevel()+2)
					PlaceWM(pin, px, py, zoneView and 12 or 7, scale)
				end
			end
		end
	end

	-- Individual item focus takes priority. Otherwise combine catches in the
	-- same grid cell into one pin, independent of whether a pool was hovered.
	if M.focus or ns.db.catchPins then
		for mapID, byMap in pairs(ns.db.catchGrid or {}) do
			local cells = M.focus and byMap[M.focus] or nil
			if not M.focus and mapID == shown then
				cells = {}
				for _, counts in pairs(byMap) do
					for key,n in pairs(counts) do cells[key] = (cells[key] or 0) + n end
				end
			end
			for key,n in pairs(cells or {}) do
				local cx,cy = key:match("^(%d+):(%d+)$")
				if cx then
					local px,py = Project(mapID,(tonumber(cx)+.5)/GRID,(tonumber(cy)+.5)/GRID,shown)
					if px and px>=0 and px<=1 and py>=0 and py<=1 then
						local pin = WMPin()
						Paint(pin,CATCH_COLOR,.8)
						pin:SetFrameLevel(overlay:GetFrameLevel()+1)
						pin.info = { kind=M.focus and "catch" or "spot", itemID=M.focus, n=n }
						PlaceWM(pin,px,py,M.focus and (8+math.min(n,10)) or 8,scale)
					end
				end
			end
		end
	end

	for i = wmUsed + 1, #wmPins do wmPins[i]:Hide() end

	if banner then
		if M.focus then
			local name = api.ItemInfo(M.focus) or ("item " .. M.focus)
			banner.text:SetText("|cffff9933Recorded spots for|r |cffffffff" .. name .. "|r")
			banner:Show()
		else
			banner:Hide()
		end
	end
end

BuildWorldMap = function()
	if overlay then return end
	local scroll = WorldMapFrame and WorldMapFrame.ScrollContainer
	if not scroll then return end
	local canvas = scroll.Child or (scroll.GetCanvas and scroll:GetCanvas())
	if not canvas then return end
	overlay = CreateFrame("Frame", "SharpHookMapOverlay", canvas)
	overlay:SetAllPoints(canvas)
	overlay:SetFrameLevel((canvas:GetFrameLevel() or 1) + 2000)

	banner = CreateFrame("Frame", nil, WorldMapFrame.ScrollContainer)
	banner:SetSize(320, 26)
	banner:SetPoint("TOP", WorldMapFrame.ScrollContainer, "TOP", 0, -8)
	banner:SetFrameLevel((overlay:GetFrameLevel() or 1) + 50)
	local bg = banner:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture(FLAT)
	bg:SetVertexColor(0.04, 0.06, 0.09, 0.9)
	banner.text = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	banner.text:SetPoint("LEFT", 10, 0)
	local clear = CreateFrame("Button", nil, banner, "UIPanelButtonTemplate")
	clear:SetSize(60, 20)
	clear:SetPoint("RIGHT", -4, 0)
	clear:SetText("Clear")
	clear:SetScript("OnClick", function() M:ClearFocus() end)
	banner:Hide()

	-- redraw when the shown map, zoom or size changes
	local acc = 0
	overlay:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		if acc < 0.2 then return end
		acc = 0
		local shown = WorldMapFrame:GetMapID()
		local scale = WorldMapFrame.ScrollContainer.GetCanvasScale and WorldMapFrame.ScrollContainer:GetCanvasScale() or 1
		local w,h = overlay:GetWidth(),overlay:GetHeight()
		if not shown or w<=0 or h<=0 or scale<=0 then lastMap=nil return end
		if shown ~= lastMap or scale ~= lastScale or w ~= lastW or h ~= lastH then
			lastMap, lastScale, lastW, lastH = shown, scale, w,h
			M:RefreshWorldMap()
		elseif dangerDirty then
			RefreshDanger(shown,scale)
		end
	end)
	WorldMapFrame:HookScript("OnShow", function() lastMap = nil end)
end

-------------------------------------------------------------------------------
-- "Where do I catch this?"
-------------------------------------------------------------------------------
function M:ShowCatches(itemID)
	local mapID = self:BestMapFor(itemID)
	local name = api.ItemInfo(itemID) or ("item " .. itemID)
	if not mapID then
		return ns:Print("No catch spots for " .. name .. " yet. Every catch from now on is mapped.")
	end
	if InCombatLockdown() then return ns:Print("The map can't open in combat.") end
	self.focus = itemID
	ns.db.catchFocus = itemID
	if not WorldMapFrame or not WorldMapFrame:IsShown() then
		if ToggleWorldMap then ToggleWorldMap() elseif WorldMapFrame then WorldMapFrame:Show() end
	end
	BuildWorldMap()
	if not WorldMapFrame then return end
	if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(mapID) end
	lastMap = nil
	self:RefreshWorldMap()
end

function M:ClearFocus()
	self.focus = nil
	ns.db.catchFocus = nil
	lastMap = nil
	self:RefreshWorldMap()
end

function M:OpenMapHere()
	if InCombatLockdown() then return end
	if not WorldMapFrame or not WorldMapFrame:IsShown() then
		if ToggleWorldMap then ToggleWorldMap() elseif WorldMapFrame then WorldMapFrame:Show() end
	end
	BuildWorldMap()
	if not WorldMapFrame then return end
	local mapID = api.MapID()
	if mapID and WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(mapID) end
	lastMap = nil
end

-------------------------------------------------------------------------------
-- Minimap pins
-------------------------------------------------------------------------------
-- Minimap diameter in yards per zoom level (outdoors)
local MINIMAP_YARDS = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }
local mmPins, mmUsed = {}, 0

local function MMPin()
	mmUsed = mmUsed + 1
	local pin = mmPins[mmUsed]
	if not pin then
		pin = MakePin(Minimap, 10)
		pin:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 6)
		mmPins[mmUsed] = pin
	end
	return pin
end

-- Player relative position of a spot in minimap pixels; also returns yards
function M:MinimapOffset(mapID, x, y, px, py)
	local yards, ex, sy = self:Yards(mapID, px, py, x, y)
	local ny = -sy -- north up
	if GetCVar("rotateMinimap") == "1" and GetPlayerFacing then
		local f = GetPlayerFacing()
		if type(f) == "number" and not ns.Secret(f) then
			local c, s = math.cos(f), math.sin(f)
			ex, ny = c * ex + s * ny, -s * ex + c * ny
		end
	end
	local zoom = Minimap:GetZoom() or 0
	local radiusYd = (MINIMAP_YARDS[zoom] or 466) / 2
	local radiusPx = Minimap:GetWidth() / 2
	return ex / radiusYd * radiusPx, ny / radiusYd * radiusPx, yards, radiusYd
end

function M:RefreshMinimap()
	mmUsed = 0
	if ns.db.minimapPins and Minimap:IsVisible() then
		local mapID, px, py = api.PlayerXY()
		if mapID then
			local target = ns.run and ns.run.active and ns.run.target
			for _, p in ipairs(self:Pools(mapID)) do
				local ox, oy, yards, radiusYd = self:MinimapOffset(mapID, p.x, p.y, px, py)
				local isTarget = p == target
				if yards <= radiusYd * 0.95 or isTarget then
					if yards > radiusYd * 0.95 then
						-- keep the Pool Run target on the rim so you can see which way it is
						local k = (radiusYd * 0.95) / yards
						ox, oy = ox * k, oy * k
					end
					local pin = MMPin()
					Paint(pin, M.IsWreck(p.name) and WRECK_COLOR or POOL_COLOR, p.src == "shared" and 0.75 or 1)
					pin:SetSize(isTarget and 14 or 9, isTarget and 14 or 9)
					pin.ring:SetVertexColor(isTarget and 1 or 0, isTarget and 0.85 or 0, isTarget and 0.2 or 0, 0.9)
					pin.info = { kind = "pool", pool = p, mapID = mapID }
					pin:ClearAllPoints()
					pin:SetPoint("CENTER", Minimap, "CENTER", ox, oy)
					pin:Show()
				end
			end
		end
	end
	-- Lookout Network pings: where a guild or party member saw a hostile
	if ns.db.minimapPins and ns.pvp and Minimap:IsVisible() then
		local mapID, px, py = api.PlayerXY()
		if mapID then
			for _, ping in ipairs(ns.pvp:Pings(60)) do
				if ping.mapID == mapID then
					local ox, oy, yards, radiusYd = self:MinimapOffset(mapID, ping.x, ping.y, px, py)
					if yards > radiusYd * 0.95 then
						local k = (radiusYd * 0.95) / yards
						ox, oy = ox * k, oy * k
					end
					local pin = MMPin()
					Paint(pin, DANGER_COLOR, 1)
					pin:SetSize(11, 11)
					pin.ring:SetVertexColor(1, 1, 1, 0.9)
					pin.info = { kind = "ping", name = ping.name }
					pin:ClearAllPoints()
					pin:SetPoint("CENTER", Minimap, "CENTER", ox, oy)
					pin:Show()
				end
			end
		end
	end
	for i = mmUsed + 1, #mmPins do mmPins[i]:Hide() end
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
ns:Listen("LOGIN", function()
	ns.db.catchGrid = ns.db.catchGrid or {}
	M.focus = ns.db.catchFocus
	-- older versions stored pools without a source
	for _, list in pairs(ns.db.poolsSeen) do
		for _, p in ipairs(list) do p.src = p.src or "me" end
	end
	BuildWorldMap()
	C_Timer.NewTicker(0.2, function()
		if not overlay and WorldMapFrame then BuildWorldMap() end
		if ns.db.minimapPins or mmUsed > 0 then M:RefreshMinimap() end
	end)
end)

ns:Listen("POOLS_CHANGED", function() M:RefreshMinimap() end)
ns:Listen("POOL", function() lastMap = nil end)
ns:Listen("POOLS_CHANGED", function() lastMap = nil end)
ns:Listen("DANGER_CHANGED", function() dangerDirty = true end)

function M:SpotCheck()
	local here = api.MapID()
	local pools,localPools,spots,localSpots = 0,0,0,0
	for mapID,list in pairs(ns.db.poolsSeen) do
		pools = pools+#list
		if here==mapID then localPools=#list end
	end
	for mapID,items in pairs(ns.db.catchGrid) do
		local seen = {}
		for _,cells in pairs(items) do
			for key in pairs(cells) do
				if not seen[key] then
					seen[key] = true
					spots = spots+1
					if here==mapID then localSpots=localSpots+1 end
				end
			end
		end
	end
	ns:Print(string.format("Saved pools: %d here / %d total. Catch locations: %d here / %d total.",localPools,pools,localSpots,spots))
	ns:Print("Zone map "..tostring(here).." / pool pins "..(ns.db.mapPins and "on" or "off").." / catch pins "..(self.focus and ("item "..self.focus) or ns.db.catchPins and "on" or "off").." / overlay "..(overlay and "ready" or "waiting"))
end

function M:ShowSpots()
	if InCombatLockdown() then return ns:Print("Use /sh spots after combat.") end
	ns.db.mapPins,ns.db.catchPins = true,true
	self:ClearFocus()
	self:OpenMapHere()
	self:SpotCheck()
	ns.options:Refresh()
end
