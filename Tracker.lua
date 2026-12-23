-- SharpHook: Tracker
-- Sessions, catches, getaways, skill ETA, zone learning, journal data and pool spotting.

local _, ns = ...
local api, D = ns.api, ns.data
local T = {}
ns.tracker = T

local session
local castCounted = true
local pending, hover, castPool = {}, nil, nil
local clock
local function Tick()
	local s, now = session, GetTime()
	if not s or not clock then return end
	local stop = s.lastActive + (ns.db.idleSeconds or 60)
	local dt = math.max(0, math.min(now, stop) - clock)
	clock = now < stop and now or nil
	if dt <= 0 then return end
	s.active = s.active + dt
	ns.db.lifetime.seconds = ns.db.lifetime.seconds + dt
	local z = T:ZoneData()
	z.seconds = (z.seconds or 0) + dt
	s.curve[math.floor(s.active / 60)] = s.catches
	ns:Fire("FISH_TICK", dt)
end

local function Activity()
	Tick()
	session.lastActive = GetTime()
	if ns.fish.mode then clock = session.lastActive end
end

function T:IsActive() return clock ~= nil end
local lastSkill
local lastGetawaySkill

-------------------------------------------------------------------------------
-- Session
-------------------------------------------------------------------------------
local function NewSession()
	Tick()
	clock, pending, castPool, castCounted, T.looting = nil, {}, nil, true, false
	local _, base = ns.fish:EffectiveSkill()
	-- let Race Your Best and others close out the previous session
	if session and session.casts > 0 then ns:Fire("SESSION_END", session) end
	session = {
		started = time(),
		active = 0,
		casts = 0,
		catches = 0,
		getaways = 0,
		misses = 0,
		value = 0,
		items = {},
		recent = {},
		biteTotal = 0,
		skillStart = base,
		lastActive = GetTime(),
		curve = {},  -- [minute of active fishing] = catches by then (Race Your Best)
	}
	ns:Fire("STATS")
	return session
end

function T:Session()
	return session or NewSession()
end

function T:ResetSession()
	NewSession()
	ns:Print("Session reset.")
end

function T:FishPerHour()
	local s = self:Session()
	if s.active < 60 then return 0 end
	return s.catches / (s.active / 3600)
end

-- Pace for time estimates. A fresh session (after a reload or relog) has no
-- pace yet, so lean on your lifetime pace and hand over to this session's
-- over its first 10 minutes of fishing.
function T:EstimatePace()
	local s = self:Session()
	local L = ns.db.lifetime
	local lifetime = (L.seconds or 0) >= 300 and (L.catches or 0) >= 5 and L.catches / (L.seconds / 3600) or 0
	local session = self:FishPerHour()
	if session > 0 and s.catches == 0 then session = 0 end
	if lifetime <= 0 then return session end
	if session <= 0 then return lifetime end
	local w = math.min(1, s.active / 600)
	return w * session + (1 - w) * lifetime
end

-- Values are worked out live from current prices (AH when known, else vendor),
-- so a fresh AH scan updates every total immediately.
function T:SessionValue()
	return ns.prices:Total(self:Session().items)
end

function T:LifetimeValue()
	local total = 0
	for id, e in pairs(ns.db.fish) do
		total = total + ns.prices:Get(id) * (e.n or 0)
	end
	return total
end

function T:ValuePerHour()
	local s = self:Session()
	if s.active < 60 then return 0 end
	return self:SessionValue() / (s.active / 3600)
end

function T:AvgBite()
	local s = self:Session()
	return s.biteTotal / math.max(1, s.bites or 0)
end

-------------------------------------------------------------------------------
-- Skill tracking and ETA
-------------------------------------------------------------------------------
-- How this character's real skill ups compare to the community formula.
-- Each skill up stores (catches it took per point) / (formula at that skill),
-- so the learning carries over as the skill rises. 1.0 = exactly the formula.
local function SkillFactor()
	local obs = ns.cdb.skillRatio
	if not obs or #obs == 0 then return 1, 0 end
	local sum = 0
	for i = 1, #obs do sum = sum + obs[i] end
	local avg = sum / #obs
	-- trust real data more as it piles up: 1 skill up = 1/4 weight, 3 = 1/2, 10 = 3/4
	local w = #obs / (#obs + 3)
	return (1 - w) + w * avg, #obs
end

-- Returns table: base, max, eff, bonus, need (catches to next point), perPoint, toCap, capETA (sec), capped
function T:SkillInfo()
	local base, maxRank, bonus = ns.fish:GetSkill()
	local info = { base = base, max = maxRank, bonus = bonus, eff = base + bonus }
	-- one factor for both "next point" and "cap in", learned from real skill ups
	local factor, samples = SkillFactor()
	info.factor, info.samples = factor, samples
	local perPoint = D.CatchesPerPoint(base) * factor
	local since = ns.cdb.catchesSinceSkill or 0
	info.perPoint = perPoint
	info.need = math.max(1, math.ceil(perPoint - since))
	info.capped = maxRank > 0 and base >= maxRank
	local toCap = 0
	for s = base, math.max(base, maxRank - 1) do
		if s < maxRank then toCap = toCap + D.CatchesPerPoint(s) * factor end
	end
	info.toCap = math.max(0, math.ceil(toCap - since))
	local fph = self:EstimatePace()
	if fph > 0 then info.capETA = info.toCap / fph * 3600 end
	if info.capped then
		for _, r in ipairs(D.ranks) do
			if r.cap > maxRank then info.nextRank = r break end
		end
	end
	return info
end

local function CheckSkill()
	local base = ns.fish:GetSkill()
	if not base or base == 0 then return end
	if lastSkill and base > lastSkill then
		local since = ns.cdb.catchesSinceSkill or 0
		if since > 0 then
			local points = base - lastSkill
			local expected = D.CatchesPerPoint(lastSkill)
			local ratio = (since / points) / expected
			-- one freak skill up shouldn't swing the estimate
			ratio = math.max(0.25, math.min(4, ratio))
			ns.cdb.skillRatio = ns.cdb.skillRatio or {}
			table.insert(ns.cdb.skillRatio, ratio)
			while #ns.cdb.skillRatio > 10 do table.remove(ns.cdb.skillRatio, 1) end
		end
		ns.cdb.skillObs = nil -- 1.2.6 and older stored raw counts; replaced by ratios
		ns.cdb.catchesSinceSkill = 0
		if ns.db.skillAlert then
			PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST or 846)
			ns:Fire("TOAST", "Fishing " .. base, "Skill up", D.FISHING_ICON, { 0.2, 0.8, 1 })
		end
		ns:Fire("STATS")
	end
	lastSkill = base
end

-------------------------------------------------------------------------------
-- Zone requirement (reference + learned)
-------------------------------------------------------------------------------
function T:ZoneData(zone)
	zone = zone or ns.ZoneKey()
	local z = ns.db.zones[zone]
	if not z then
		z = { catches = 0, getaways = 0, items = {} }
		ns.db.zones[zone] = z
	end
	return z
end

-- Returns status ("junk", "escape", "clean", "unknown"), refMin, refClean, learnedEscape
function T:ZoneStatus(zone)
	zone = zone or ns.ZoneKey()
	local ref = D.zones[zone]
	local z = ns.db.zones[zone]
	local learned = z and z.learnedEscape
	local eff = ns.fish:EffectiveSkill()
	local status = "unknown"
	if ref then
		if eff < ref[1] then status = "junk"
		elseif eff < ref[2] then status = "escape"
		else status = "clean" end
	end
	if learned and eff <= learned then status = "escape" end
	return status, ref and ref[1], ref and ref[2], learned
end

-------------------------------------------------------------------------------
-- Catches
-------------------------------------------------------------------------------
local function RecordItem(itemID, qty)
	local s = T:Session()
	local zone = ns.ZoneKey()
	local z = T:ZoneData(zone)
	local db = ns.db

	s.items[itemID] = (s.items[itemID] or 0) + qty
	z.items[itemID] = (z.items[itemID] or 0) + qty

	local entry = db.fish[itemID]
	local isNew = not entry
	if isNew then
		entry = { n = 0, first = time(), zones = {} }
		db.fish[itemID] = entry
	end
	entry.n = entry.n + qty
	entry.zones[zone] = (entry.zones[zone] or 0) + qty

	local name, _, quality, _, _, _, _, _, _, icon = api.ItemInfo(itemID)

	local mapID, x, y = api.PlayerXY()
	if mapID then ns.map:AddCatch(mapID, x, y, itemID, qty, "me") end

	-- one entry per fish type, most recently caught first (counts live in s.items)
	for i = #s.recent, 1, -1 do
		if s.recent[i] == itemID then table.remove(s.recent, i) end
	end
	table.insert(s.recent, 1, itemID)

	icon = icon or api.ItemIcon(itemID)
	ns:Fire("CATCH_ITEM", itemID, qty, quality, isNew)
	if isNew and db.newFishAlert then
		ns:Fire("TOAST", name or ("Item " .. itemID), "New in your journal", icon, { 0.4, 1, 0.4 })
		PlaySound(SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST or 31578)
	elseif db.rareAlert and ((quality and quality >= 2) or D.notable[itemID]) then
		ns:Fire("TOAST", name or ("Item " .. itemID), "Notable catch", icon, { 1, 0.82, 0 })
		PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
	end
end

-- Count successful hooks separately from items actually collected.
local function OnLoot()
	local fishing = IsFishingLoot and IsFishingLoot()
	if ns.Secret(fishing) or not fishing then return end
	if castCounted and not T.looting then return end
	for i = 1, GetNumLootItems() do
		local link = GetLootSlotLink(i)
		if not ns.Secret(link) and link then
			local id = tonumber(link:match("item:(%d+)"))
			local _, _, qty = GetLootSlotInfo(i)
			if ns.Secret(qty) or type(qty) ~= "number" then qty = 1 end
			if id then pending[i] = { id, qty } end
		end
	end
	if castCounted then return end
	T.looting = true
	castCounted = true
	Activity()
	local s = T:Session()
	s.catches = s.catches + 1
	ns.db.lifetime.catches = ns.db.lifetime.catches + 1
	ns.cdb.catchesSinceSkill = (ns.cdb.catchesSinceSkill or 0) + 1
	local bite = GetTime() - (ns.fish.channelStart or GetTime())
	if bite > 0 and bite < 31 then
		s.biteTotal = s.biteTotal + bite
		s.bites = (s.bites or 0) + 1
	end

	local z = T:ZoneData()
	z.catches = z.catches + 1

	-- Consume only the sighting associated with this cast.
	if castPool and castPool.map == api.MapID() then
		castPool.pool.fishedAt = time()
	end
	castPool = nil

	if s.active > 600 and s.catches >= 20 then
		local fph = T:FishPerHour()
		if fph > (ns.db.best.fph or 0) then ns.db.best.fph = fph end
	end
	if s.catches > (ns.db.best.session or 0) then ns.db.best.session = s.catches end
	ns:Fire("CATCH")
	ns:Fire("STATS")
end

local ESCAPED = ERR_FISH_ESCAPED or "Your fish got away!"
local NOT_HOOKED = ERR_FISH_NOT_HOOKED or "No fish are hooked."

local function OnError(_, _, message)
	if ns.Secret(message) or castCounted then return end
	if message == ESCAPED or message == NOT_HOOKED then
		castCounted, castPool = true, nil
		Activity()
	end
	if message == ESCAPED then
		local s = T:Session()
		s.getaways = s.getaways + 1
		ns.db.lifetime.getaways = ns.db.lifetime.getaways + 1
		local z = T:ZoneData()
		z.getaways = z.getaways + 1
		local eff = ns.fish:EffectiveSkill()
		if not z.learnedEscape or eff > z.learnedEscape then z.learnedEscape = eff end
		lastGetawaySkill = eff
		ns:Fire("ESCAPE")
		ns:Fire("STATS")
	elseif message == NOT_HOOKED then
		local s = T:Session()
		s.misses = s.misses + 1
		ns:Fire("MISSED")
		ns:Fire("STATS")
	end
end

-------------------------------------------------------------------------------
-- Pool spotter (mouse over a pool and it's remembered on that map)
-------------------------------------------------------------------------------
local function IsPoolName(text)
	if not text or text == "" then return false end
	for _, w in ipairs(D.poolWords) do
		if text:find(w, 1, true) then return true end
	end
	return false
end

local function RecordPool(name)
	if not ns.db.pools then return end
	local map, x, y = api.PlayerXY()
	if not map then return end
	local now = GetTime()
	if hover and hover.map == map and hover.pool.name == name and now - hover.at < 5
		and ns.map:Yards(map, x, y, hover.x, hover.y) < 10 then
		hover.at = now
	else
		local p, fresh = ns.map:AddPool(map, x, y, name, "me")
		if not p then return end
		hover = { map = map, x = x, y = y, at = now, pool = p }
		ns:Fire("POOL", p, map, fresh, "me")
	end
	if ns.fish.lineOut and not castCounted then castPool, hover = hover, nil end
end

local function CheckTooltip(tt)
	if not ns.db or not ns.db.pools then return end
	if not (ns.fish.mode or (ns.run and ns.run.active)) then return end
	-- world object tooltips are owned by UIParent; map pins, minimap and other
	-- addons' tooltips are owned by their own frames and must not count
	local owner = tt.GetOwner and tt:GetOwner()
	if owner and owner ~= UIParent and owner ~= WorldFrame then return end
	local overUnit = UnitExists("mouseover")
	if ns.Secret(overUnit) or overUnit then return end
	local line = _G[tt:GetName() .. "TextLeft1"]
	local text = line and line:GetText()
	if ns.Secret(text) or type(text) ~= "string" then return end
	if IsPoolName(text) then RecordPool(text) end
end

function T:PoolsHere()
	local mapID = api.MapID()
	return mapID and ns.db.poolsSeen[mapID] or {}, mapID
end

-------------------------------------------------------------------------------
-- Stranglethorn Fishing Extravaganza
-------------------------------------------------------------------------------
function T:Extravaganza()
	if not C_DateAndTime or not C_DateAndTime.GetCurrentCalendarTime then return end
	local now = C_DateAndTime.GetCurrentCalendarTime()
	if not now then return end
	local e = D.extravaganza
	local minuteOfWeek = ((now.weekday - 1) * 24 + now.hour) * 60 + now.minute
	local startM = ((e.weekday - 1) * 24 + e.startHour) * 60
	local endM = ((e.weekday - 1) * 24 + e.endHour) * 60
	if minuteOfWeek >= startM and minuteOfWeek < endM then
		return true, (endM - minuteOfWeek) * 60
	end
	local untilM = startM - minuteOfWeek
	if untilM < 0 then untilM = untilM + 7 * 24 * 60 end
	return false, untilM * 60
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
ns:Listen("CAST", function()
	local s = T:Session()
	if GetTime() - (s.lastActive or 0) > 1800 and s.casts > 0 then s = NewSession() end
	Activity()
	castCounted, pending, T.looting, castPool = false, {}, false, nil
	if hover and GetTime() - hover.at <= 15 then
		local map, x, y = api.PlayerXY()
		if map == hover.map and ns.map:Yards(map, x, y, hover.x, hover.y) <= 15 then castPool = hover end
	end
	hover = nil
	s.casts = s.casts + 1
	ns.db.lifetime.casts = ns.db.lifetime.casts + 1
	ns:Fire("STATS")
end)

ns:Listen("FISHING_MODE", function(on)
	if not on then
		Tick()
		clock, hover, castPool = nil, nil, nil
	else
		local s = T:Session()
		if GetTime() - (s.lastActive or 0) > 1800 and s.casts > 0 then NewSession() end
	end
end)

ns:Listen("LOGIN", function()
	NewSession()
	lastSkill = ns.fish:GetSkill()
	GameTooltip:HookScript("OnShow", CheckTooltip)
	if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, function(tt)
			if tt == GameTooltip then CheckTooltip(tt) end
		end)
	end
	C_Timer.NewTicker(1, Tick)
end)

ns:On("LOOT_SLOT_CLEARED", function(_, slot)
	if ns.Secret(slot) then return end
	local item = pending[slot]
	if item then
		pending[slot] = nil
		RecordItem(item[1], item[2])
		ns:Fire("STATS")
	end
end)
ns:On("LOOT_CLOSED", function() pending, T.looting = {}, false end)

ns:On("PLAYER_LOGOUT", function()
	Tick()
	if session and session.casts > 0 then ns:Fire("SESSION_END", session) end
end)

ns:On("LOOT_OPENED", OnLoot)
ns:On("LOOT_READY", OnLoot)
ns:On("UI_ERROR_MESSAGE", OnError)
ns:On("SKILL_LINES_CHANGED", CheckSkill)
ns:On("CHAT_MSG_SKILL", CheckSkill)
