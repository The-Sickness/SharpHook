-- SharpHook: Watchtower
-- PvP awareness while you fish. Hostile players spotted by nameplate, target or
-- mouseover are called out with class, level and whether they're targeting you.
-- Stealth classes whose nameplate suddenly drops close by are flagged as "lost
-- sight" (likely stealthed).
--
-- Note: the combat log is off limits to addons on the WoW Forever client, so the
-- Watchtower uses only unit and nameplate events.

local _, ns = ...
local W = {}
ns.watch = W

W.seen = {}           -- [guid] = { name, class, classFile, level, t, alerted, targeting, stealth, source }
local plates = {}     -- [nameplate unit] = guid
local THROTTLE = 90   -- seconds before the same player alerts again
local FORGET = 180
local STEALTHY = { ROGUE = true, DRUID = true }

function W:Active()
	return ns.db.watch and (ns.fish.mode or ns.db.watchAlways)
end

-- Most recent hostiles, newest first
function W:Recent(window)
	window = window or 60
	local now, list = GetTime(), {}
	for guid, e in pairs(self.seen) do
		if now - e.t <= window then
			e.guid = guid
			list[#list + 1] = e
		elseif now - e.t > FORGET then
			self.seen[guid] = nil
		end
	end
	table.sort(list, function(a, b) return a.t > b.t end)
	return list
end

-------------------------------------------------------------------------------
-- Alert flash (red screen edge)
-------------------------------------------------------------------------------
local flash
local function Flash(strong)
	if not ns.db.watchFlash then return end
	if not flash then
		flash = CreateFrame("Frame", nil, UIParent)
		flash:SetAllPoints(UIParent)
		flash:SetFrameStrata("FULLSCREEN_DIALOG")
		flash:EnableMouse(false)
		local tex = flash:CreateTexture(nil, "BACKGROUND")
		tex:SetAllPoints()
		tex:SetTexture("Interface\\FullScreenTextures\\LowHealth")
		tex:SetBlendMode("ADD")
		flash.tex = tex
		local ag = flash:CreateAnimationGroup()
		local a1 = ag:CreateAnimation("Alpha")
		a1:SetFromAlpha(0) a1:SetToAlpha(1) a1:SetDuration(0.18) a1:SetOrder(1)
		local a2 = ag:CreateAnimation("Alpha")
		a2:SetFromAlpha(1) a2:SetToAlpha(0) a2:SetDuration(0.5) a2:SetOrder(2)
		ag:SetScript("OnFinished", function() flash:SetAlpha(0) end)
		flash.anim = ag
		flash:SetAlpha(0)
	end
	flash.anim:Stop()
	flash.anim:SetLooping(strong and "REPEAT" or "NONE")
	flash.anim:Play()
	if strong then C_Timer.After(1.4, function() flash.anim:Stop() flash:SetAlpha(0) end) end
end

local function Sound(strong)
	if not ns.db.watchSound then return end
	if strong then
		PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
	else
		PlaySound(SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master")
	end
end

local function Alert(e, reason)
	local now = GetTime()
	local strong = reason == "targeting" or reason == "stealth" or reason == "attack"
	if e.alerted and now - e.alerted < THROTTLE and not strong then return end
	if strong and e.lastStrong and now - e.lastStrong < 20 then return end
	-- in busy contested zones, plain sightings share one alert every few seconds
	if not strong then
		if now - (W.lastSpotted or 0) < 6 then return end
		W.lastSpotted = now
	end
	e.alerted = now
	if strong then e.lastStrong = now end
	Sound(strong)
	Flash(strong)
	ns:Fire("HOSTILE", e, reason)
end

-------------------------------------------------------------------------------
-- Sources
-------------------------------------------------------------------------------
local function Note(guid, name, classFile, className, level, source)
	if not guid then return end
	local e = W.seen[guid]
	if not e then
		e = {}
		W.seen[guid] = e
	end
	e.guid = guid
	e.name = name or e.name or "?"
	e.classFile = classFile or e.classFile
	e.class = className or e.class
	if level and level ~= 0 then e.level = level end
	e.t = GetTime()
	e.source = source
	e.stealth = false
	return e
end

local Secret = ns.Secret

local function IsHostilePlayer(unit)
	if not UnitExists(unit) then return false end
	local isPlayer, canHit, canBeHit, dead = UnitIsPlayer(unit), UnitCanAttack("player", unit), UnitCanAttack(unit, "player"), UnitIsDeadOrGhost(unit)
	if Secret(isPlayer, canHit, canBeHit, dead) then return false end
	return isPlayer and canHit and canBeHit and not dead
end

local function CheckUnit(unit)
	if not W:Active() or not IsHostilePlayer(unit) then return end
	local className, classFile = UnitClass(unit)
	local guid, name, level = UnitGUID(unit), GetUnitName(unit, true), UnitLevel(unit)
	-- the game hid this player's details from addons: skip rather than error
	if Secret(guid, name, level, className, classFile) or not guid then return end
	local e = Note(guid, name, classFile, className, level, unit)
	if not e then return end
	local targeting = UnitIsUnit(unit .. "target", "player")
	if Secret(targeting) then targeting = e.targeting or false end
	if targeting and not e.targeting then
		e.targeting = true
		Alert(e, "targeting")
	else
		e.targeting = targeting
		Alert(e, "spotted")
	end
end

local function PlateAdded(unit)
	local guid = UnitGUID(unit)
	plates[unit] = (not Secret(guid)) and guid or nil
	CheckUnit(unit)
end

-- A Rogue or Druid whose plate vanishes right after being seen, while still
-- alive, most likely just stealthed.
local function PlateRemoved(unit)
	local guid = plates[unit]
	plates[unit] = nil
	if not guid or not W:Active() then return end
	local e = W.seen[guid]
	if not e or not STEALTHY[e.classFile] then return end
	if GetTime() - e.t > 3 then return end
	if UnitExists(unit) then
		local dead = UnitIsDeadOrGhost(unit)
		if Secret(dead) or dead then return end
	end
	e.stealth = true
	e.t = GetTime()
	Alert(e, "stealth")
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
ns:On("NAME_PLATE_UNIT_ADDED", function(_, unit) PlateAdded(unit) end)
ns:On("NAME_PLATE_UNIT_REMOVED", function(_, unit) PlateRemoved(unit) end)
ns:On("PLAYER_TARGET_CHANGED", function() CheckUnit("target") end)
ns:On("UPDATE_MOUSEOVER_UNIT", function() CheckUnit("mouseover") end)
ns:On("UNIT_TARGET", function(_, unit)
	if unit and unit:find("^nameplate") then
		CheckUnit(unit)
		local guid = UnitGUID(unit)
		if Secret(guid) or not guid then return end
		local e = W.seen[guid]
		if e then e.t = GetTime() end
	end
end)

ns:Listen("COMBAT_START", function()
	if not ns.fish.mode then return end
	-- if a hostile was targeting us a moment ago, name them as the attacker
	for _, e in ipairs(W:Recent(10)) do
		if e.targeting then Alert(e, "attack") break end
	end
	ns:Fire("UNDER_ATTACK")
	if ns.db.watch then Sound(true) Flash(true) end
end)

ns:Listen("FISHING_MODE", function(on)
	if not on then
		wipe(W.seen)
		wipe(plates)
	end
end)
