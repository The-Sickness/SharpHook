-- SharpHook: PvP
-- Nemesis List: records suspected combat encounters while you fished, and
--   warns you when they come back.
-- Danger Map: every sighting, attack and death leaves heat on the map; Pool Run
--   steers around hot spots.
-- Lookout Network: guild and party members running SharpHook share hostile
--   sightings, so a ganker seen two docks over shows up on your HUD.
-- Bail-Out Key: one press stops fishing, pulls your weapons, and mounts up
--   (out of combat).

local _, ns = ...
local api = ns.api
local P = {}
ns.pvp = P

local GRID = 50               -- danger heat grid per map (cells of 2%)
local expiryTimer, nextExpiry
local NEMESIS_ALERT_GAP = 300 -- seconds between nemesis warnings for the same player
local WEIGHT = { spotted = 1, targeting = 2, stealth = 2, attack = 4, death = 6, net = 0.5 }

local function Safe(v)
	if ns.Secret(v) or v == nil then return nil end
	return v
end

local function Warn(msg, strong)
	if RaidNotice_AddMessage and RaidWarningFrame then
		RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 0.3, b = 0.1 })
	end
	if ns.db.watchSound then
		ns.Play(strong and "threat" or "spotted", strong and 8959 or 8960)
	end
end

local function ClassColored(name, classFile)
	local c = classFile and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[classFile]
	if not c then return name end
	return string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), name)
end

local function LocalClass(classFile)
	return classFile and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile] or classFile
end

-------------------------------------------------------------------------------
-- Danger Map
-------------------------------------------------------------------------------
local function DangerTable(mapID)
	ns.db.danger = ns.db.danger or {}
	local t = ns.db.danger[mapID]
	if not t then t = {} ns.db.danger[mapID] = t end
	return t
end

local function CellOf(x, y)
	local cx = math.min(GRID - 1, math.max(0, math.floor(x * GRID)))
	local cy = math.min(GRID - 1, math.max(0, math.floor(y * GRID)))
	return cx, cy, cx .. ":" .. cy
end

-- A cell represents one location. Only new activity there extends its life.
local function Lifetime()
	return 60 * (ns.db.dangerMinutes or 15)
end

function P:Remaining(c, now)
	if type(c) ~= "table" or type(c.t) ~= "number" or type(c.w) ~= "number" then return 0 end
	local age = (now or time()) - c.t
	if age < 0 or c.t <= 0 then return 0 end
	return math.max(0, Lifetime() - age)
end

-- One timer for the earliest expiry across all zones, including an open map.
local function Schedule(at)
	if nextExpiry and nextExpiry <= at then return end
	if expiryTimer then expiryTimer:Cancel() end
	nextExpiry = at
	expiryTimer = C_Timer.NewTimer(math.max(1, at - time()), function()
		expiryTimer, nextExpiry = nil, nil
		P:PruneDanger()
	end)
end

function P:PruneDanger()
	if expiryTimer then expiryTimer:Cancel() end
	expiryTimer, nextExpiry = nil, nil
	local now, soonest = time(), nil
	for mapID, cells in pairs(ns.db.danger or {}) do
		for key, c in pairs(cells) do
			local left = self:Remaining(c, now)
			if left == 0 then
				cells[key] = nil
			elseif not soonest or left < soonest then
				soonest = left
			end
		end
		if not next(cells) then ns.db.danger[mapID] = nil end
	end
	if soonest then Schedule(now + soonest) end
	ns:Fire("DANGER_CHANGED")
end

function P:AddDanger(mapID, x, y, kind)
	if not (mapID and x and y) or not ns.db.dangerMap then return end
	local _, _, key = CellOf(x, y)
	local t = DangerTable(mapID)
	local c = t[key]
	local now = time()
	if self:Remaining(c, now) == 0 then
		c = { w = 0, n = 0, a = 0, k = 0, t = now }
		t[key] = c
	end
	-- decay what's there before adding, so weight stays "as of now"
	c.w = self:Decayed(c, now) + (WEIGHT[kind] or 1)
	c.t = now
	Schedule(now + Lifetime())
	if kind == "attack" then c.a = c.a + 1
	elseif kind == "death" then c.k = c.k + 1
	else c.n = c.n + 1 end
	ns:Fire("DANGER_CHANGED")
end

function P:Decayed(c, now)
	local left = self:Remaining(c, now)
	if left <= 0 then return 0 end
	return c.w * 0.5 ^ (1 - left / Lifetime())
end

-- Heat around a point: this cell and its neighbours
function P:DangerAt(mapID, x, y)
	local t = mapID and ns.db.danger and ns.db.danger[mapID]
	if not t then return 0 end
	local cx, cy = CellOf(x, y)
	local sum = 0
	for dx = -1, 1 do
		for dy = -1, 1 do
			local c = t[(cx + dx) .. ":" .. (cy + dy)]
			if c then sum = sum + self:Decayed(c) end
		end
	end
	return sum
end

function P:DangerLevel(mapID, x, y)
	if not mapID then
		local m, px, py = api.PlayerXY()
		mapID, x, y = m, px, py
	end
	if not mapID then return nil, 0 end
	local w = self:DangerAt(mapID, x, y)
	if w >= 6 then return "high", w end
	if w >= 2 then return "medium", w end
	return "low", w
end

-- Iterate a map's cells: fn(x, y, cell, weight)
function P:EachDanger(mapID, fn)
	local t = ns.db.danger and ns.db.danger[mapID]
	if not t then return end
	for key, c in pairs(t) do
		local cx, cy = key:match("^(%d+):(%d+)$")
		cx, cy = tonumber(cx), tonumber(cy)
		local w = self:Decayed(c)
		if cx and w > 0 then fn((cx + 0.5) / GRID, (cy + 0.5) / GRID, c, w) end
	end
end

-------------------------------------------------------------------------------
-- Nemesis List
-------------------------------------------------------------------------------
local function Nemesis(name, create)
	ns.db.nemesis = ns.db.nemesis or {}
	local n = ns.db.nemesis[name]
	if not n and create then
		n = { attacks = 0, kills = 0, seen = 0, first = time() }
		ns.db.nemesis[name] = n
	end
	return n
end

local function UpdateInfo(n, e)
	n.classFile = Safe(e.classFile) or n.classFile
	n.class = Safe(e.class) or n.class
	local lvl = Safe(e.level)
	if type(lvl) == "number" and lvl ~= 0 then n.level = lvl end
	n.lastSeen = time()
	n.zone = ns.ZoneKey()
end

local lastNemesisAlert = {}

local function CheckNemesis(e)
	if not ns.db.nemesisAlert then return end
	local name = Safe(e.name)
	if not name or name == "?" then return end
	local n = Nemesis(name)
	if not n or (n.attacks + n.kills) == 0 then return end
	local now = GetTime()
	if lastNemesisAlert[name] and now - lastNemesisAlert[name] < NEMESIS_ALERT_GAP then return end
	lastNemesisAlert[name] = now
	local parts = {}
	if n.kills > 0 then parts[#parts + 1] = string.format("near %d death%s", n.kills, n.kills == 1 and "" or "s") end
	if n.attacks > 0 then parts[#parts + 1] = string.format("suspected attacks: %d", n.attacks) end
	Warn("|cffff3030NEMESIS|r " .. ClassColored(name, n.classFile) .. " is back. " .. table.concat(parts, ", ") .. ".", true)
	if ns.fun then ns.fun:Flash("nemesis") end
	ns:Fire("NEMESIS", name, n)
end

local function OnHostile(e, reason)
	local name = Safe(e.name)
	local mapID, x, y = api.PlayerXY()
	-- heat where YOU are: hostiles near you make this spot dangerous
	if mapID then P:AddDanger(mapID, x, y, reason) end

	if name and name ~= "?" then
		local n = Nemesis(name, reason == "attack")
		if n then
			UpdateInfo(n, e)
			n.seen = n.seen + 1
			if reason == "attack" and time() - (n.lastAttack or 0) > 60 then
				n.attacks = n.attacks + 1
				n.lastAttack = time()
			end
		end
		CheckNemesis(e)
	end

	-- Lookout Network: share it
	if ns.db.lookoutShare and e.source ~= "net" and name and mapID and ns.share and ns.share.SendHostile then
		P:ShareHostile(e, reason, mapID, x, y)
	end
end

-- Only associate a death with a recent, local fishing encounter.
local function OnDeath()
	local context = ns.watch.suspect
	ns.watch.suspect = nil
	if not context or not ns.db.watch or GetTime() - context.at > 20 then return end
	local mapID, x, y = api.PlayerXY()
	if not mapID or mapID ~= context.map then return end
	local best = context.entry
	if not Safe(best.name) or best.name == "?" then return end
	P:AddDanger(mapID, x, y, "death")
	local n = Nemesis(best.name, true)
	UpdateInfo(n, best)
	n.kills = n.kills + 1
	n.lastKill = time()
	ns:Print(string.format("%s nearby when you died (%d encounter%s).", ClassColored(best.name, n.classFile), n.kills, n.kills == 1 and "" or "s"))
	ns:Fire("NEMESIS", best.name, n)
end

function P:NemesisList()
	local list = {}
	for name, n in pairs(ns.db.nemesis or {}) do
		if (n.attacks + n.kills) > 0 then
			list[#list + 1] = { name = name, n = n, score = n.kills * 3 + n.attacks }
		end
	end
	table.sort(list, function(a, b) return a.score > b.score end)
	return list
end

function P:Forgive(name)
	if ns.db.nemesis then ns.db.nemesis[name] = nil end
	ns:Fire("NEMESIS")
end

-------------------------------------------------------------------------------
-- Lookout Network
-------------------------------------------------------------------------------
local lastShared, lastShareAny = {}, 0
local STRONG = { targeting = true, attack = true, stealth = true }

function P:ShareHostile(e, reason, mapID, x, y)
	local name = Safe(e.name)
	if not name then return end
	local now = GetTime()
	local prev = lastShared[name]
	if prev and now - prev.t < 60 and not (STRONG[reason] and not STRONG[prev.reason]) then return end
	if now - lastShareAny < 4 and not STRONG[reason] then return end
	lastShared[name] = { t = now, reason = reason }
	lastShareAny = now
	ns.share:SendHostile(mapID, x, y, name, Safe(e.classFile), Safe(e.level), reason)
end

P.pings = {} -- recent network sightings for the minimap: { mapID, x, y, t, name, classFile }
local lastNetAlert = 0

local function OnNetHostile(h)
	if not ns.db.lookoutReceive then return end
	if h.mapID ~= api.MapID() then return end
	-- show it in the Watchtower list, marked as coming from a lookout
	local key = "net:" .. h.name
	local e = ns.watch.seen[key] or {}
	ns.watch.seen[key] = e
	e.name = h.name
	e.classFile = h.classFile or e.classFile
	e.class = LocalClass(h.classFile) or e.class
	if h.level and h.level ~= 0 then e.level = h.level end
	e.t = GetTime()
	e.source = "net"
	e.by = h.by
	e.targeting = false
	table.insert(P.pings, { mapID = h.mapID, x = h.x, y = h.y, t = GetTime(), name = h.name, classFile = h.classFile })
	while #P.pings > 20 do table.remove(P.pings, 1) end
	P:AddDanger(h.mapID, h.x, h.y, "net")
	if GetTime() - lastNetAlert > 8 then
		lastNetAlert = GetTime()
		Warn(string.format("Lookout %s: %s %s nearby", h.by or "?", ClassColored(h.name, h.classFile), LocalClass(h.classFile) or ""), false)
	end
	if Nemesis(h.name) then CheckNemesis(e) end
	ns:Fire("HOSTILE_NET", e)
end

function P:Pings(window)
	local now, out = GetTime(), {}
	for _, p in ipairs(self.pings) do
		if now - p.t <= (window or 60) then out[#out + 1] = p end
	end
	return out
end

-------------------------------------------------------------------------------
-- Bail-Out Key
-------------------------------------------------------------------------------
local bail
local CLASS_MOUNTS = { 23214, 13819, 34767, 34769, 23161, 5784 } -- paladin chargers/warhorses, warlock steeds

local function MountLine()
	-- 1) the player's own choice: /sh bailmount <spell or item name>
	local chosen = ns.cdb.bailMount
	if chosen and chosen ~= "" then return "/use [nocombat,outdoors,nomounted] " .. chosen end
	-- 2) mount journal (modern client): a usable favorite, else any usable mount
	if C_MountJournal and C_MountJournal.GetMountIDs and C_MountJournal.GetMountInfoByID then
		local pick
		for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
			local name, spellID, _, _, isUsable, _, isFavorite, _, _, _, isCollected = C_MountJournal.GetMountInfoByID(id)
			if isCollected and isUsable and spellID then
				if isFavorite then pick = spellID break end
				pick = pick or spellID
			end
		end
		local spell = pick and api.SpellName(pick)
		if spell then return "/cast [nocombat,outdoors,nomounted] " .. spell end
	end
	-- 3) class mount spells
	for _, id in ipairs(CLASS_MOUNTS) do
		if IsSpellKnown and IsSpellKnown(id) then
			local spell = api.SpellName(id)
			if spell then return "/cast [nocombat,outdoors,nomounted] " .. spell end
		end
	end
	-- 4) a mount item in your bags (Classic style reins, horns, whistles)
	local found
	api.ForEachBagItem(function(_, _, id)
		local _, _, _, _, _, classID, subID = api.ItemInfoInstant(id)
		if classID == 15 and subID == 5 then found = id return true end
	end)
	local item = found and api.ItemInfo(found)
	if item then return "/use [nocombat,outdoors,nomounted] " .. item end
end

function P:BuildBailMacro()
	local lines = { "/stopcasting" }
	local w = ns.cdb.weapons
	if w then
		for _, slot in ipairs({ 16, 17 }) do
			local name = w[slot] and api.ItemInfo(w[slot])
			if name then lines[#lines + 1] = "/equipslot " .. slot .. " " .. name end
		end
	end
	local mount = MountLine()
	if mount then lines[#lines + 1] = mount end
	return table.concat(lines, "\n"), mount ~= nil
end

function P:RefreshBail()
	if not bail or InCombatLockdown() then return end
	bail:SetAttribute("macrotext", (self:BuildBailMacro()))
end

local bailPending = false
local function QueueBail()
	if bailPending then return end
	bailPending = true
	C_Timer.After(0.5, function()
		bailPending = false
		P:RefreshBail()
	end)
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
ns:Listen("DB_READY", function()
	bail = CreateFrame("Button", "SharpHookBailButton", UIParent, "SecureActionButtonTemplate")
	bail:SetAttribute("type", "macro")
	bail:SetAttribute("macrotext", "/stopcasting")
	bail:RegisterForClicks("AnyUp", "AnyDown")
	bail:SetSize(1, 1)
	bail:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
end)

ns:Listen("LOGIN", function()
	ns.db.nemesis = ns.db.nemesis or {}
	ns.db.danger = ns.db.danger or {}
	P:PruneDanger()
	C_Timer.After(3, QueueBail)
end)

ns:Listen("HOSTILE", OnHostile)
ns:Listen("NET_HOSTILE", OnNetHostile)
ns:Listen("COMBAT_END", QueueBail)
ns:On("PLAYER_DEAD", OnDeath)
ns:On("PLAYER_EQUIPMENT_CHANGED", QueueBail)
ns:On("BAG_UPDATE_DELAYED", QueueBail)
