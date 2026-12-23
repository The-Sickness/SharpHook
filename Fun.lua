-- SharpHook: Fun
-- Race Your Best: your best session runs alongside you as a pace ghost.
-- Catch Streaks: consecutive catches with no getaway and no early pull.
-- Trophy Wall: rare catches get a dated trophy (and a screenshot, optional).
-- Alt-Tab Guard: flashes the WoW icon on your taskbar when something needs
--   you while you're tabbed out (hostile on you, lure out, skill capped).

local _, ns = ...
local api, D = ns.api, ns.data
local F = {}
ns.fun = F

local RACE_MIN_SECONDS = 15 * 60 -- a session must be 15 minutes to become the ghost
local STREAK_CALLS = { [10] = true, [25] = true, [50] = true, [100] = true, [200] = true }
local TROPHY_MAX = 200

-------------------------------------------------------------------------------
-- Alt-Tab Guard
-------------------------------------------------------------------------------
local lastFlash = 0
function F:Flash(reason)
	if not ns.db.altTabGuard or not FlashClientIcon then return end
	if GetTime() - lastFlash < 3 then return end
	lastFlash = GetTime()
	-- only flashes while the game window is in the background
	pcall(FlashClientIcon)
end

-------------------------------------------------------------------------------
-- Race Your Best
-------------------------------------------------------------------------------
local function CopyCurve(curve)
	local t = {}
	for k, v in pairs(curve or {}) do t[k] = v end
	return t
end

-- Catches the ghost had by this minute of fishing
local function GhostAt(minute)
	local best = ns.db.best
	local curve = best and best.curve
	if not curve then return nil end
	if curve[minute] then return curve[minute] end
	local lastM, lastV = -1, 0
	for m, v in pairs(curve) do
		if m <= minute and m > lastM then lastM, lastV = m, v end
	end
	if lastM < 0 then return 0 end
	-- past the end of the ghost's session: keep it going at its average pace
	if minute > lastM and best.curveFph then
		return lastV + best.curveFph * (minute - lastM) / 60
	end
	return lastV
end

-- diff (positive = ahead), ghost catches, ghost fish/hr; nil when there's no ghost yet
function F:Race()
	if not ns.db.raceBest then return nil end
	local s = ns.tracker:Session()
	if s.active < 60 then return nil end
	local ghost = GhostAt(math.floor(s.active / 60))
	if not ghost then return nil end
	return s.catches - math.floor(ghost + 0.5), ghost, ns.db.best.curveFph
end

local function OnSessionEnd(s)
	if not s or (s.active or 0) < RACE_MIN_SECONDS or not s.curve then return end
	local fph = s.catches / (s.active / 3600)
	local best = ns.db.best
	if fph > (best.curveFph or 0) then
		best.curve = CopyCurve(s.curve)
		best.curveFph = fph
		best.curveDate = time()
		best.curveMinutes = math.floor(s.active / 60)
	end
end

-------------------------------------------------------------------------------
-- Catch Streaks
-------------------------------------------------------------------------------
F.streak = 0
local beatThisSession = false

local function OnCatch()
	if not ns.db.streaks then return end
	F.streak = F.streak + 1
	local best = ns.db.best
	if F.streak > (best.streak or 0) then
		best.streak = F.streak
		if not beatThisSession and F.streak >= 10 then
			beatThisSession = true
			ns:Fire("TOAST", "New streak record!", F.streak .. " clean catches in a row", D.FISHING_ICON, { 0.4, 1, 0.6 })
		end
	elseif STREAK_CALLS[F.streak] then
		ns:Fire("TOAST", F.streak .. " in a row", "Clean catch streak (best " .. (best.streak or 0) .. ")", D.FISHING_ICON, { 0.4, 1, 0.6 })
	end
end

local function Break()
	F.streak = 0
	beatThisSession = false
end

-------------------------------------------------------------------------------
-- Trophy Wall
-------------------------------------------------------------------------------
local function IsTrophy(itemID, quality, isNew)
	if type(quality) ~= "number" then return false end
	if quality >= 3 then return true end         -- blue or better, every time
	if quality == 2 and isNew then return true end -- first ever green
	return false
end

local function OnCatchItem(itemID, qty, quality, isNew)
	if not ns.db.trophies or not IsTrophy(itemID, quality, isNew) then return end
	ns.db.trophyList = ns.db.trophyList or {}
	local list = ns.db.trophyList
	local base, _, bonus = ns.fish:GetSkill()
	local shot = ns.db.trophyShots and Screenshot ~= nil
	table.insert(list, 1, { id = itemID, t = time(), zone = ns.ZoneKey(), skill = base + (bonus or 0), shot = shot })
	while #list > TROPHY_MAX do table.remove(list) end
	local name = api.ItemInfo(itemID) or ("item " .. itemID)
	ns:Fire("TOAST", name, "Added to your Trophy Wall", api.ItemIcon(itemID), { 0.6, 0.4, 1 })
	if shot then
		-- give the toast a moment to show so it's in the picture
		C_Timer.After(0.7, function() pcall(Screenshot) end)
	end
	ns:Fire("TROPHY")
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
local lureWasOn, capFlagged = false, false

ns:Listen("LOGIN", function()
	ns.db.trophyList = ns.db.trophyList or {}
	lureWasOn = ns.fish:LureActive() and true or false
end)

ns:Listen("SESSION_END", OnSessionEnd)
ns:Listen("SESSION_END", Break)
ns:Listen("CATCH", OnCatch)
ns:Listen("ESCAPE", Break)
ns:Listen("MISSED", Break)
ns:Listen("CATCH_ITEM", OnCatchItem)

-- Alt-Tab Guard triggers
ns:Listen("HOSTILE", function(_, reason)
	if reason == "targeting" or reason == "attack" or reason == "stealth" then F:Flash(reason) end
end)
ns:Listen("UNDER_ATTACK", function() F:Flash("attack") end)
ns:Listen("FISH_TICK", function()
	local on = ns.fish:LureActive() and true or false
	if lureWasOn and not on and ns.fish:IsPoleEquipped() then F:Flash("lure") ns.Play("expired", 8960) end
	lureWasOn = on
end)
ns:Listen("STATS", function()
	local info = ns.tracker:SkillInfo()
	if info.capped and not capFlagged then
		capFlagged = true
		F:Flash("cap")
	elseif not info.capped then
		capFlagged = false
	end
end)
