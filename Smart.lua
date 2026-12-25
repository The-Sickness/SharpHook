-- SharpHook: Smart
-- Pool Respawn Learning: learns how long each pool spot takes to come back
--   and tells Pool Run which spots are likely up again.
-- Trip Planner: "I have 30 minutes, I want gold (or skill)": ranks zones from
--   your own history and today's prices.
-- Lure Coach: is the lure paying for itself? Compares your catches, getaways
--   and gold with and without one, minus what the lures cost.

local _, ns = ...
local api, D = ns.api, ns.data
local M = {}
ns.smart = M

-------------------------------------------------------------------------------
-- Pool Respawn Learning
-------------------------------------------------------------------------------
-- A spot is "gone" when Pool Run checked it and the pool wasn't there, or when
-- you fished it and walked away (pools deplete). The next sighting after that
-- gives a respawn sample: how long it was gone. Samples are an upper bound, so
-- the estimate leans on the shortest few.

local function Recheck()
	return (ns.db.runRecheck or 8) * 60
end

local function LowAverage(list, n)
	if not list or #list == 0 then return nil end
	local copy = {}
	for i, v in ipairs(list) do copy[i] = v end
	table.sort(copy)
	local k = math.min(n, #copy)
	local sum = 0
	for i = 1, k do sum = sum + copy[i] end
	return sum / k
end

local function Push(list, v, max)
	list[#list + 1] = v
	while #list > max do table.remove(list, 1) end
end

-- seconds a spot tends to stay gone; source says where the number came from
function M:RespawnEstimate(p, mapID)
	local own = (p.rs and #p.rs >= 2) and LowAverage(p.rs, 3)
	if own then return own, "spot" end
	local zone = ns.db.respawn and ns.db.respawn[mapID]
	local z = (zone and #zone >= 3) and LowAverage(zone, 5)
	if z then return z, "zone" end
	return Recheck(), "default"
end

-- seconds until the spot is worth checking (0 = go now)
function M:WaitFor(p, mapID)
	local now = time()
	if p.goneAt then
		local est = self:RespawnEstimate(p, mapID)
		return math.max(0, est - (now - p.goneAt))
	end
	if p.checked then
		return math.max(0, Recheck() - (now - p.checked))
	end
	return 0
end

-- Pool Run calls this when you leave a spot you checked
function M:EndVisit(p, visitStart)
	if not p or not visitStart then return end
	local now = time()
	local seen = (p.t or 0) >= visitStart - 5
	local fished = (p.fishedAt or 0) >= visitStart - 5
	if not seen then
		p.goneAt = p.checked or now     -- walked up, nothing there
	elseif fished then
		p.goneAt = now                  -- you fished it; it's likely depleted
	end
end

local function OnPool(p, mapID)
	if not p or not p.goneAt then return end
	local gone = (p.t or 0) - p.goneAt
	if gone < 30 then return end -- same visit, not a respawn
	p.rs = p.rs or {}
	Push(p.rs, gone, 5)
	ns.db.respawn = ns.db.respawn or {}
	ns.db.respawn[mapID] = ns.db.respawn[mapID] or {}
	Push(ns.db.respawn[mapID], gone, 20)
	p.goneAt = nil
	ns:Fire("POOLS_CHANGED")
end

-------------------------------------------------------------------------------
-- Trip Planner
-------------------------------------------------------------------------------
local MIN_SECONDS = 300 -- a zone needs 5 minutes of fishing to be planned

-- goal = "gold" or "skill"; minutes = trip length. Returns ranked list and
-- how many zones lack enough data.
function M:Plan(goal, minutes)
	local base, cap = ns.fish:GetSkill()
	local perPoint = D.CatchesPerPoint(base)
	local here = ns.ZoneKey()
	local list, thin = {}, 0
	for zone, z in pairs(ns.db.zones) do
		local secs = z.seconds or 0
		if secs >= MIN_SECONDS and (z.catches or 0) > 0 then
			local hours = secs / 3600
			local fph = z.catches / hours
			local tries = z.catches + (z.getaways or 0)
			local escape = tries > 0 and (z.getaways or 0) / tries or 0
			local value = ns.prices:Total(z.items)
			local gph = value / hours
			local status = ns.tracker:ZoneStatus(zone)
			local entry = {
				zone = zone, here = zone == here, hours = hours, status = status, escape = escape,
				fish = fph * minutes / 60,
				gold = gph * minutes / 60,
				points = (status == "junk") and 0 or math.min(math.max(0, cap - base), (fph * minutes / 60) / perPoint),
			}
			entry.score = goal == "gold" and entry.gold or entry.points
			list[#list + 1] = entry
		elseif (z.catches or 0) > 0 then
			thin = thin + 1
		end
	end
	table.sort(list, function(a, b)
		if a.score == b.score then
			if a.here ~= b.here then return a.here end
			return a.zone < b.zone
		end
		return a.score > b.score
	end)
	return list, thin
end

-------------------------------------------------------------------------------
-- Lure Coach
-------------------------------------------------------------------------------
local function Bucket(zoneName, lured)
	ns.db.coach = ns.db.coach or { zones = {}, luresUsed = 0, lureCost = 0 }
	local c = ns.db.coach
	c.zones = c.zones or {}
	local z = c.zones[zoneName]
	if not z then
		z = { lured = { sec = 0, catches = 0, escapes = 0, value = 0 }, bare = { sec = 0, catches = 0, escapes = 0, value = 0 } }
		c.zones[zoneName] = z
	end
	return lured and z.lured or z.bare
end

local lureWasOn = false
local lureCounts = {}

local function SnapshotLures()
	for id in pairs(D.lures) do lureCounts[id] = api.ItemCount(id) end
end

local function LureUsed()
	-- which lure just got used? the one whose bag count dropped
	local used
	for id in pairs(D.lures) do
		local now = api.ItemCount(id)
		if lureCounts[id] and now < lureCounts[id] then used = id end
		lureCounts[id] = now
	end
	if not used then return end
	local c = ns.db.coach
	c.luresUsed = (c.luresUsed or 0) + 1
	local cost = ns.prices:Get(used)
	c.lureCost = (c.lureCost or 0) + cost
	local session = ns.tracker:Session()
	session.lureCost = (session.lureCost or 0) + cost
end

local function CheckLure()
	local on = ns.fish:LureActive() and true or false
	if on and not lureWasOn then LureUsed() end
	lureWasOn = on
	return on
end

local function OnTick(dt)
	local b = Bucket(ns.ZoneKey(), CheckLure())
	b.sec = b.sec + (dt or 1)
end

local function Sum(dst, src)
	for k, v in pairs(src) do dst[k] = (dst[k] or 0) + v end
end

-- verdict for this zone if there's enough data, else across all zones.
-- Returns a table: { ok, scope, lines = { ... }, verdict, net }
function M:LureVerdict()
	local c = ns.db.coach
	if not c or not c.zones then return { ok = false, lines = { "Fish with and without a lure for 10 minutes each and the coach weighs in." } } end
	local zone = ns.ZoneKey()
	local function Enough(z) return z and z.lured.sec >= 600 and z.bare.sec >= 600 end
	local lured, bare, scope
	if Enough(c.zones[zone]) then
		lured, bare, scope = c.zones[zone].lured, c.zones[zone].bare, zone
	else
		lured, bare = {}, {}
		for _, z in pairs(c.zones) do Sum(lured, z.lured) Sum(bare, z.bare) end
		scope = "all zones"
		if (lured.sec or 0) < 600 or (bare.sec or 0) < 600 then
			return { ok = false, lines = { string.format("Need 10 minutes each with and without a lure (so far %s lured, %s bare).",
				ns.FormatTime(lured.sec or 0), ns.FormatTime(bare.sec or 0)) } }
		end
	end
	local lh, bh = lured.sec / 3600, bare.sec / 3600
	local lFph, bFph = lured.catches / lh, bare.catches / bh
	local lEsc = lured.escapes / math.max(1, lured.catches + lured.escapes)
	local bEsc = bare.escapes / math.max(1, bare.catches + bare.escapes)
	local lGph, bGph = lured.value / lh, bare.value / bh
	local totalLuredHours = 0
	for _, z in pairs(c.zones) do totalLuredHours = totalLuredHours + z.lured.sec / 3600 end
	local costPerHour = totalLuredHours > 0 and (c.lureCost or 0) / totalLuredHours or 0
	local net = lGph - bGph - costPerHour
	local lines = {
		string.format("With lure: %.0f fish/hr, %.0f%% get away, %s/hr", lFph, lEsc * 100, ns.FormatMoney(lGph)),
		string.format("No lure: %.0f fish/hr, %.0f%% get away, %s/hr", bFph, bEsc * 100, ns.FormatMoney(bGph)),
		string.format("Lures cost you about %s/hr (%d used)", ns.FormatMoney(costPerHour), c.luresUsed or 0),
	}
	local verdict
	if net > 0 then
		verdict = "|cff40ff70Keep using lures:|r they earn " .. ns.FormatMoney(net) .. "/hr more than they cost."
	elseif bEsc - lEsc > 0.05 then
		verdict = "|cffffd060Lures lose a little gold|r but stop " .. math.floor((bEsc - lEsc) * 100 + 0.5) .. "% of getaways. Worth it for skill, not for profit."
	else
		verdict = "|cffff6040Skip the lure here:|r it costs " .. ns.FormatMoney(-net) .. "/hr more than it brings in."
	end
	return { ok = true, scope = scope, lines = lines, verdict = verdict, net = net }
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
ns:Listen("LOGIN", function()
	ns.db.respawn = ns.db.respawn or {}
	ns.db.coach = ns.db.coach or { zones = {}, luresUsed = 0, lureCost = 0 }
	SnapshotLures()
	lureWasOn = ns.fish:LureActive() and true or false
end)

ns:Listen("FISHING_MODE", function(on)
	if on then
		SnapshotLures()
		lureWasOn = ns.fish:LureActive() and true or false
	end
end)
ns:On("UNIT_INVENTORY_CHANGED", function(_, unit)
	if unit == "player" and ns.db and ns.db.coach and ns.fish.mode then
		C_Timer.After(.3, function() if ns.fish.mode then CheckLure() end end)
	end
end)
ns:Listen("POOL", OnPool)
ns:Listen("FISH_TICK", OnTick)
ns:Listen("CATCH", function()
	local b = Bucket(ns.ZoneKey(), ns.fish:LureActive() and true or false)
	b.catches = b.catches + 1
end)
ns:Listen("ESCAPE", function()
	local b = Bucket(ns.ZoneKey(), ns.fish:LureActive() and true or false)
	b.escapes = b.escapes + 1
end)
ns:Listen("CATCH_ITEM", function(itemID, qty)
	local b = Bucket(ns.ZoneKey(), ns.fish:LureActive() and true or false)
	b.value = b.value + ns.prices:Get(itemID) * (qty or 1)
end)
ns:On("BAG_UPDATE_DELAYED", function()
	-- only raise counts here (you bought lures); a drop is left for the tick to
	-- notice, so it can tell which lure went onto the pole
	for id in pairs(D.lures) do
		local now = api.ItemCount(id)
		if now > (lureCounts[id] or 0) then lureCounts[id] = now end
	end
end)
