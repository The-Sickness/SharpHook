-- SharpHook: Fishing engine
-- One key does it all, always with a real key press (no automation):
--   no pole equipped   -> swaps in your fishing gear / pole
--   pole, no lure      -> applies your best usable lure
--   ready              -> casts
--   line out          -> reels in on the splash (soft interact)
--   in combat          -> equips your real weapons (secure, works in combat)

local _, ns = ...
local api, D = ns.api, ns.data
local F = {}
ns.fish = F

F.state = "off"        -- off, gear, lure, ready, line, reel, combat
F.lineOut = false
F.channelStart, F.channelEnd = 0, 0

local GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local fishingName
local castButton, lureButton, fightButton, bindOwner, clickOwner
local Disarm -- double-click arm release; defined with the double-click code
local reelKeys, missingSince

-------------------------------------------------------------------------------
-- Queries
-------------------------------------------------------------------------------
function F.IsPole(itemID)
	if not itemID then return false end
	local _, _, _, _, _, classID, subID = api.ItemInfoInstant(itemID)
	return classID == D.POLE_CLASS and subID == D.POLE_SUBCLASS
end

function F:IsPoleEquipped()
	return F.IsPole(GetInventoryItemID("player", 16))
end

function F:FishingName()
	if not fishingName then
		fishingName = api.SpellName(D.FISHING_SPELL) or api.SpellName(D.FISHING_SPELL_MODERN) or "Fishing"
	end
	return fishingName
end

-- Returns base rank, max rank, total bonus (pole + lure + gear)
function F:GetSkill()
	local name = self:FishingName()
	if GetNumSkillLines and GetSkillLineInfo then
		for i = 1, GetNumSkillLines() do
			local skillName, isHeader, _, rank, temp, mod, maxRank = GetSkillLineInfo(i)
			if not isHeader and skillName == name then
				return rank or 0, maxRank or 0, (mod or 0) + (temp or 0)
			end
		end
	end
	if GetProfessions and GetProfessionInfo then
		local _, _, _, fishing = GetProfessions()
		if fishing then
			local _, _, rank, maxRank, _, _, _, mod = GetProfessionInfo(fishing)
			return rank or 0, maxRank or 0, mod or 0
		end
	end
	return 0, 0, 0
end

function F:EffectiveSkill()
	local base, _, bonus = self:GetSkill()
	return base + bonus, base, bonus
end

-- Lure on the pole? returns active, secondsLeft
function F:LureActive()
	if not self:IsPoleEquipped() then return false, 0 end
	local has, expiration = GetWeaponEnchantInfo()
	if has then return true, (expiration or 0) / 1000 end
	return false, 0
end

function F:BestLure()
	local base = self:GetSkill()
	local pref = ns.cdb and ns.cdb.preferredLure
	if pref and D.lures[pref] and api.ItemCount(pref) > 0 and base >= D.lures[pref][2] then
		return pref, D.lures[pref][1]
	end
	local bestID, bestBonus = nil, -1
	for id, info in pairs(D.lures) do
		if info[1] > bestBonus and base >= info[2] and api.ItemCount(id) > 0 then
			bestID, bestBonus = id, info[1]
		end
	end
	return bestID, bestBonus
end

function F:FindPoleInBags()
	local preferred = ns.cdb and ns.cdb.lastPole
	if preferred and api.ItemCount(preferred) > 0 then return preferred end
	local found
	api.ForEachBagItem(function(_, _, id)
		if F.IsPole(id) then found = id return true end
	end)
	return found
end

local function ItemName(id)
	if not id then return end
	return (api.ItemInfo(id))
end

-------------------------------------------------------------------------------
-- Gear sets
-------------------------------------------------------------------------------
local function Snapshot()
	local t = {}
	for _, s in ipairs(GEAR_SLOTS) do
		t[s] = GetInventoryItemID("player", s) or false
	end
	return t
end

local function EquipSet(set)
	if not set then return 0 end
	local changed = 0
	for _, s in ipairs(GEAR_SLOTS) do
		local want = set[s]
		if want and GetInventoryItemID("player", s) ~= want and api.ItemCount(want) > 0 then
			api.EquipItem(want, s)
			changed = changed + 1
		end
	end
	return changed
end

function F:SaveFishingSet()
	if InCombatLockdown() then return ns:Print("Can't save gear in combat.") end
	if not self:IsPoleEquipped() then
		return ns:Print("Equip your fishing pole and fishing gear first, then save.")
	end
	ns.cdb.fishSet = Snapshot()
	ns:Print("Fishing set saved. The fishing key now swaps it in for you.")
	ns:Fire("GEAR_CHANGED")
end

function F:SaveNormalSet()
	if InCombatLockdown() then return ns:Print("Can't save gear in combat.") end
	if self:IsPoleEquipped() then
		return ns:Print("Take the pole off and wear your normal gear first, then save.")
	end
	ns.cdb.normalSet = Snapshot()
	ns.cdb.returnSet = nil
	ns:Print("Normal set saved.")
end

function F:ToFishing()
	if InCombatLockdown() then return end
	-- remember what we're taking off so we can put it back
	local before = Snapshot()
	if ns.cdb.fishSet and ns.db.autoGear then
		local normal = {}
		for s, id in pairs(ns.cdb.fishSet) do
			if id and before[s] ~= id then normal[s] = before[s] end
		end
		-- A two-handed pole also displaces slot 17, even if the saved slot was empty.
		normal[16], normal[17] = before[16], before[17]
		ns.cdb.returnSet = normal
		local pole = ns.cdb.fishSet[16]
		if pole and api.ItemCount(pole) > 0 and EquipSet(ns.cdb.fishSet) > 0 then return true end
	end
	if not self:IsPoleEquipped() then
		local pole = self:FindPoleInBags()
		if pole then
			ns.cdb.returnSet = { [16] = before[16], [17] = before[17] }
			api.EquipItem(pole, 16)
			return true
		end
		ns:Print("No fishing pole in your bags.")
	end
end

function F:ToNormal()
	if InCombatLockdown() then return ns:Print("Use the Fight key in combat; full gear swaps wait until combat ends.") end
	local set = ns.cdb.returnSet or ns.cdb.normalSet
	if set and next(set) then
		EquipSet(set)
	elseif ns.cdb.weapons then
		EquipSet(ns.cdb.weapons)
	end
end

function F:ToggleGear()
	if self:IsPoleEquipped() then self:ToNormal() else self:ToFishing() end
end

function SharpHook_ToggleGear() F:ToggleGear() end

-------------------------------------------------------------------------------
-- CVar management (saved to disk so a crash while fishing still restores)
-------------------------------------------------------------------------------
-- Splash shares the effects bus, which is already at full volume with
-- Splash boost. Only override Master after an explicit choice, during a cast.
local MASTER = "Sound_MasterVolume"
local savedMaster
local function Percent(n)
	return math.max(0, math.min(100, math.floor(n + 0.5)))
end

function F:SplashPercent()
	local value = tonumber(ns.db.splashVolume)
	if value then return Percent(value) end
	return Percent(100 * (tonumber(savedMaster or GetCVar(MASTER)) or 0))
end

local function RestoreMaster()
	if savedMaster == nil then return end
	local ok, result = pcall(SetCVar, MASTER, savedMaster)
	if ok and result ~= false then
		savedMaster = nil
	elseif InCombatLockdown() then
		ns:AfterCombat("restoreMaster", RestoreMaster)
	end
end

function F:UpdateSplash()
	if not self.lineOut or not ns.db.splash or not tonumber(ns.db.splashVolume) or InCombatLockdown() then
		return RestoreMaster()
	end
	if savedMaster == nil then
		local current = GetCVar(MASTER)
		if not tonumber(current) then return end
		savedMaster = current
	end
	local ok, result = pcall(SetCVar, MASTER, tostring(self:SplashPercent()/100))
	if not ok or result == false then RestoreMaster() end
end

local function CVarPlan()
	local db = ns.db
	local plan = {}
	if db.autoLoot then plan.autoLootDefault = "1" end
	if db.softRange then
		plan.SoftTargetInteract = "3"
		plan.SoftTargetInteractRange = "30"
	end
	-- Soft target icons are left alone: the game's own cog setting is the user's choice.
	if db.splash then
		plan.Sound_EnableAllSound = "1"
		plan.Sound_EnableSFX = "1"
		plan.Sound_SFXVolume = "1.0"
		plan.Sound_AmbienceVolume = "0"
		plan.Sound_EnableSoundWhenGameIsInBG = "1"
		if db.splashMusic then plan.Sound_MusicVolume = "0" end
	end
	if db.enemyPlates and db.watch then plan.nameplateShowEnemies = "1" end
	return plan
end

local function ApplyCVars()
	if InCombatLockdown() then return ns:AfterCombat("cvars", ApplyCVars) end
	ns.db.savedCVars = ns.db.savedCVars or {}
	local saved = ns.db.savedCVars
	for cvar, value in pairs(CVarPlan()) do
		local current = GetCVar(cvar)
		if current ~= nil then
			if saved[cvar] == nil then saved[cvar] = current end
			pcall(SetCVar, cvar, value)
		end
	end
end

local function RestoreCVars()
	if InCombatLockdown() then return ns:AfterCombat("cvars", RestoreCVars) end
	local saved = ns.db.savedCVars
	if not saved then return end
	for cvar, value in pairs(saved) do
		pcall(SetCVar, cvar, value)
	end
	ns.db.savedCVars = nil
end
function F:ReapplySettings()
	if InCombatLockdown() then
		return ns:AfterCombat("cvars", function() self:ReapplySettings() end)
	end
	RestoreCVars()
	if self.mode then ApplyCVars() end
end
F.RestoreCVars = RestoreCVars
F.ApplyCVars = ApplyCVars

-------------------------------------------------------------------------------
-- Secure buttons and macro text
-------------------------------------------------------------------------------
local function CombatLines()
	local lines = {}
	local w = ns.cdb.weapons
	if w then
		for _, slot in ipairs({ 16, 17 }) do
			local name = ItemName(w[slot])
			if name then lines[#lines + 1] = "/equipslot [combat] " .. slot .. " " .. name end
		end
	end
	return lines
end

local function LureLines(lureID)
	local name = ItemName(lureID)
	if not name then return end
	return "/use [nocombat] " .. name .. "\n/use [nocombat] 16"
end

function F:NextAction()
	if InCombatLockdown() then return "combat" end
	if not self:IsPoleEquipped() then return "gear" end
	if ns.db.autoLure then
		local active = self:LureActive()
		if not active and self:BestLure() then return "lure" end
	end
	return "ready"
end

function F:BuildCastMacro()
	local lines = CombatLines()
	local action = self:NextAction()
	if action == "lure" then
		local l = LureLines((self:BestLure()))
		if l then lines[#lines + 1] = l else action = "ready" end
	end
	if action == "ready" then
		lines[#lines + 1] = "/cast [nocombat] " .. self:FishingName()
	elseif action == "gear" and not (ns.cdb.fishSet and ns.db.autoGear) then
		local pole = ItemName(self:FindPoleInBags())
		if pole then lines[#lines + 1] = "/equipslot [nocombat] 16 " .. pole end
	end
	return table.concat(lines, "\n"), action
end

function F:RefreshMacros()
	if InCombatLockdown() or not castButton then return end
	local text = self:BuildCastMacro()
	for _, b in ipairs(F.castButtons) do b:SetAttribute("macrotext", text) end

	local lure = self:BestLure()
	local lureName = ItemName(lure)
	local lureText = lureName and ("/use " .. lureName .. "\n/use 16") or ""
	for _, b in ipairs(F.lureButtons) do b:SetAttribute("macrotext", lureText) end

	local fight = {}
	local w = ns.cdb.weapons
	if w then
		for _, slot in ipairs({ 16, 17 }) do
			local name = ItemName(w[slot])
			if name then fight[#fight + 1] = "/equipslot " .. slot .. " " .. name end
		end
	end
	fightButton:SetAttribute("macrotext", table.concat(fight, "\n"))
	self:UpdateState()
end

local function CreateSecure(name)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", "")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetSize(1, 1)
	b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
	return b
end

F.castButtons, F.lureButtons = {}, {}

local function FiresNow(down)
	if down == nil then return true end
	local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")
	return (down and true or false) == (keyDown and true or false)
end

local function CastPreClick(self, _, down)
	if InCombatLockdown() then return end
	if FiresNow(down) and not F:IsPoleEquipped() then
		if ns.cdb.fishSet and ns.db.autoGear then
			F:ToFishing()
		else
			ns.cdb.returnSet = ns.cdb.weapons
		end
	end
	self:SetAttribute("macrotext", (F:BuildCastMacro()))
end

-- Any secure macro button can act as the fishing key (the HUD uses this)
function F:RegisterCastButton(b)
	b:SetAttribute("type", "macro")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetScript("PreClick", CastPreClick)
	table.insert(F.castButtons, b)
end

function F:RegisterLureButton(b)
	b:SetAttribute("type", "macro")
	b:RegisterForClicks("AnyUp", "AnyDown")
	table.insert(F.lureButtons, b)
end

local function BuildButtons()
	castButton = CreateSecure("SharpHookCastButton")
	lureButton = CreateSecure("SharpHookLureButton")
	fightButton = CreateSecure("SharpHookFightButton")

	F:RegisterCastButton(castButton)
	F:RegisterLureButton(lureButton)

	-- Owner of the "reel" override. A secure state driver drops the override the
	-- instant combat starts, so the same key falls back to the Fight macro.
	bindOwner = CreateFrame("Frame", "SharpHookBindOwner", UIParent, "SecureHandlerStateTemplate")
	bindOwner:SetAttribute("_onstate-combat", [[
		if newstate == "1" then self:ClearBindings() end
	]])
	RegisterStateDriver(bindOwner, "combat", "[combat] 1; 0")

	clickOwner = CreateFrame("Frame", "SharpHookClickOwner", UIParent)
end

-------------------------------------------------------------------------------
-- Keys
-------------------------------------------------------------------------------
local CAST_BINDING = "CLICK SharpHookCastButton:LeftButton"

function F:GetKeys()
	return GetBindingKey(CAST_BINDING)
end

function F:SetKey(key)
	if InCombatLockdown() then return ns:Print("Can't change bindings in combat.") end
	for _, old in ipairs({ self:GetKeys() }) do SetBinding(old) end
	if key then
		SetBindingClick(key, "SharpHookCastButton", "LeftButton")
		ns:Print("Fishing key set to |cffffffff" .. key .. "|r. It only does anything while you fish or fight.")
	end
	SaveBindings(GetCurrentBindingSet())
	ns:Fire("KEY_CHANGED")
end

-- Track which keys we actually armed. UPDATE_BINDINGS can also be emitted by
-- override changes, so only mutate the override when the key set changes.
local function SetReel(on, force)
	if not bindOwner or InCombatLockdown() then return end
	local keys = on and ns.db.oneKey and { F:GetKeys() } or {}
	local signature = #keys > 0 and table.concat(keys, " ") or nil
	if not force and signature == reelKeys then return end
	reelKeys = signature
	ClearOverrideBindings(bindOwner)
	for _, key in ipairs(keys) do
		SetOverrideBinding(bindOwner, true, key, "INTERACTTARGET")
	end
end

local watcher = CreateFrame("Frame")
watcher:Hide()
local elapsedAcc = 0

-- true = bobber is the soft target, false = nothing targeted, nil = can't tell.
-- On WoW Forever the soft target's GUID is often a secret value; that counts as
-- "can't tell", never as "not there". Used only for the HUD hint.
local function BobberTargeted()
	local ok, exists = pcall(UnitExists, "softinteract")
	if not ok or ns.Secret(exists) then return nil end
	if not exists then return false end
	local guid = UnitGUID("softinteract")
	if ns.Secret(guid) or type(guid) ~= "string" then return nil end
	return guid:find("^GameObject") ~= nil
end

local function OnChannelStop()
	local hadLine = F.lineOut
	F.lineOut, missingSince = false, nil
	RestoreMaster()
	watcher:Hide()
	SetReel(false)
	if hadLine then
		F:UpdateState()
		ns:Fire("LINE_IN")
	end
end

-- A lost CHANNEL_STOP must never leave the fishing key assigned to Interact.
-- Ignore a brief empty channel read and never compare a protected name.
watcher:SetScript("OnUpdate", function(self, elapsed)
	elapsedAcc = elapsedAcc + elapsed
	if elapsedAcc < 0.1 then return end
	elapsedAcc = 0
	local now = GetTime()
	if not F.lineOut or InCombatLockdown() or now >= F.channelEnd + 0.25 then
		return OnChannelStop()
	end
	local name = UnitChannelInfo("player")
	if not ns.Secret(name) and name ~= F:FishingName() then
		missingSince = missingSince or now
		if name or now - missingSince >= 0.25 then return OnChannelStop() end
		return
	end
	missingSince = nil
	SetReel(true)
	local prev = F.state
	F.state = BobberTargeted() == true and "reel" or "line"
	if prev ~= F.state then ns:Fire("STATE", F.state) end
end)

local function OnChannelStart()
	Disarm("cast")
	local name, _, _, startMS, endMS = UnitChannelInfo("player")
	if InCombatLockdown() or ns.Secret(name) or name ~= F:FishingName() then return OnChannelStop() end
	if ns.Secret(startMS) then startMS = nil end
	if ns.Secret(endMS) then endMS = nil end
	missingSince = nil
	F.lineOut = true
	F.channelStart = (startMS or GetTime() * 1000) / 1000
	F.channelEnd = math.min((endMS or (GetTime() + 30) * 1000) / 1000, GetTime() + 32)
	if F.channelEnd <= GetTime() then F.channelEnd = GetTime() + 30 end
	F.state = "line"
	elapsedAcc = 1
	watcher:Show()
	F:UpdateSplash()
	ns:Fire("CAST")
end

-- Double right-click cleanup uses the existing mouse-release guard.
function F:ResetFishingKey()
	if InCombatLockdown() then
		ns:Print("Fishing key reset queued until combat ends.")
		return ns:AfterCombat("resetFishingKey", function() F:ResetFishingKey() end)
	end
	Disarm("manual reset")
	OnChannelStop()
	SetReel(false, true)
	self:RefreshMacros()
	ns:Print("Temporary fishing bindings cleared. Your saved keys are unchanged.")
	self:KeyCheck()
end

function F:KeyCheck()
	local keys = { self:GetKeys() }
	ns:Print("Fishing: " .. self.state .. " / one-key " .. (ns.db.oneKey and "on" or "off")
		.. " / reel override: " .. (reelKeys or "none"))
	if #keys == 0 then return ns:Print("No fishing key in this binding set. Use /sh key to assign one.") end
	for _,key in ipairs(keys) do
		local action = GetBindingAction(key, true)
		if not ns.Secret(action) then ns:Print(key .. " currently runs " .. (action or "nothing")) end
	end
end

-- Double right-click to cast
-------------------------------------------------------------------------------
-- How it works: the first quick right-click on open water ARMS the next
-- right-click for a moment by binding the right mouse button to the fishing
-- key. The second click is then a normal key press on the cast button, so it
-- fires no matter how the game orders mouse handling. Holding the right button
-- to turn the camera never arms it, and the arm drops after DOUBLE_WINDOW.
local DOUBLE_WINDOW = 0.45   -- seconds the second click has
local CLICK_MAX = 0.3        -- a press longer than this is a camera drag, not a click
local rightDownAt = 0
local armed = false

local function Debug(...)
	if ns.db and ns.db.debugClick then ns:Print("|cff8090a0[double-click]|r", ...) end
end

-- Hand the right mouse button back to the game only once it's released.
-- Releasing it mid-press made the game see a button-up without the down and
-- leave the camera stuck in mouselook.
local releaseWatch = CreateFrame("Frame")
releaseWatch:Hide()
local releaseWhy

local function RightHeld()
	return IsMouseButtonDown and IsMouseButtonDown("RightButton")
end

local function FinishDisarm(why)
	if InCombatLockdown() then return ns:AfterCombat("clickOverride", function() FinishDisarm(why) end) end
	ClearOverrideBindings(clickOwner)
	armed = false
	Debug("disarmed (" .. (why or "?") .. ")")
	-- safety net: camera stuck in turn mode with no button held? stop it
	C_Timer.After(0.05, function()
		if IsMouselooking and IsMouselooking() and not RightHeld()
			and not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) and MouselookStop then
			pcall(MouselookStop)
			Debug("stopped a stuck camera turn")
		end
	end)
end

releaseWatch:SetScript("OnUpdate", function(self)
	if RightHeld() then return end
	self:Hide()
	FinishDisarm(releaseWhy)
end)

Disarm = function(why)
	if not armed then return end
	if RightHeld() then
		-- wait for the release, then give the button back
		releaseWhy = why
		releaseWatch:Show()
		return
	end
	FinishDisarm(why)
end

-- Is the cursor over something you'd normally right-click: a unit, or a world
-- object like your bobber? World object tooltips are owned by UIParent.
local function OverSomething()
	local ok, unit = pcall(UnitExists, "mouseover")
	if ok and not ns.Secret(unit) and unit then return "a unit" end
	if GameTooltip:IsVisible() and (GameTooltip:GetAlpha() or 0) > 0.5 then
		local owner = GameTooltip:GetOwner()
		if owner == UIParent or owner == WorldFrame or owner == nil then return "a world object" end
	end
end

local function Blocked()
	if not ns.db.doubleClick then return "option off" end
	if InCombatLockdown() then return "in combat" end
	if not F:IsPoleEquipped() then return "no pole equipped" end
	if IsMounted() then return "mounted" end
	if IsSwimming() then return "swimming" end
	if IsFlying and IsFlying() then return "flying" end
end

local function HookDoubleClick()
	WorldFrame:HookScript("OnMouseDown", function(_, button)
		if button ~= "RightButton" then return end
		rightDownAt = GetTime()
		Debug("right down")
	end)
	WorldFrame:HookScript("OnMouseUp", function(_, button)
		if button ~= "RightButton" then return end
		local held = GetTime() - rightDownAt
		if held > CLICK_MAX then return Debug(string.format("camera drag (%.2fs), not a click", held)) end
		if armed then return end
		local blocked = Blocked()
		if blocked then return Debug("not armed: " .. blocked) end
		local over = OverSomething()
		if over then return Debug("not armed: cursor over " .. over) end
		-- arm: the next right-click within the window is the fishing key
		castButton:SetAttribute("macrotext", (F:BuildCastMacro()))
		SetOverrideBindingClick(clickOwner, true, "BUTTON2", "SharpHookCastButton", "LeftButton")
		armed = true
		Debug("armed, right-click again to cast")
		C_Timer.After(DOUBLE_WINDOW, function() Disarm("timeout") end)
	end)
end

-------------------------------------------------------------------------------
-- State and fishing mode
-------------------------------------------------------------------------------
function F:UpdateState()
	if self.lineOut then return end
	local prev = self.state
	if InCombatLockdown() then
		self.state = "combat"
	else
		self.state = self:NextAction()
		if self.state == "gear" and not self:IsPoleEquipped() then self.state = "off" end
	end
	if prev ~= self.state then ns:Fire("STATE", self.state) end
end

local function TrackWeapons()
	local mh = GetInventoryItemID("player", 16)
	if mh and not F.IsPole(mh) then
		ns.cdb.weapons = { [16] = mh, [17] = GetInventoryItemID("player", 17) or false }
	elseif mh and F.IsPole(mh) then
		ns.cdb.lastPole = mh
	end
end

local function CheckMode()
	local pole = F:IsPoleEquipped()
	if pole and not F.mode then
		F.mode = true
		if not ns.cdb.returnSet then ns.cdb.returnSet = ns.cdb.normalSet or ns.cdb.weapons end
		ApplyCVars()
		ns:Fire("FISHING_MODE", true)
	elseif not pole and F.mode then
		F.mode = false
		OnChannelStop()
		Disarm("pole removed")
		ns.cdb.returnSet = nil
		RestoreCVars()
		ns:Fire("FISHING_MODE", false)
	end
end

local refreshPending = false
local function QueueRefresh()
	if refreshPending then return end
	refreshPending = true
	C_Timer.After(0.3, function()
		refreshPending = false
		F:RefreshMacros()
	end)
end
F.QueueRefresh = QueueRefresh

ns:Listen("DB_READY", function()
	BuildButtons()
end)

ns:Listen("LOGIN", function()
	-- crash recovery: restore sound/loot settings if we never got to put them back
	if ns.db.savedCVars and not F:IsPoleEquipped() then RestoreCVars() end
	-- 1.0.6: SharpHook no longer touches the soft target icons; put back what the
	-- player had if an older version changed them
	local saved = ns.db.savedCVars
	if saved then
		for _, cvar in ipairs({ "SoftTargetIconGameObject", "SoftTargetIconInteract" }) do
			if saved[cvar] ~= nil then
				pcall(SetCVar, cvar, saved[cvar])
				saved[cvar] = nil
			end
		end
	end
	TrackWeapons()
	CheckMode()
	HookDoubleClick()
	-- item names may not be cached yet at login
	C_Timer.After(2, QueueRefresh)
	C_Timer.After(8, QueueRefresh)
end)

ns:On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
	if slot == 16 or slot == 17 then
		TrackWeapons()
		CheckMode()
	end
	QueueRefresh()
end)

ns:On("BAG_UPDATE_DELAYED", QueueRefresh)
ns:On("UNIT_INVENTORY_CHANGED", function(_, unit) if unit == "player" then QueueRefresh() end end)
ns:On("SKILL_LINES_CHANGED", QueueRefresh)
ns:On("UPDATE_BINDINGS", function() ns:Fire("KEY_CHANGED") end)
ns:On("GET_ITEM_INFO_RECEIVED", QueueRefresh)

ns:On("UNIT_SPELLCAST_CHANNEL_START", function(_, unit) if unit == "player" then OnChannelStart() end end)
ns:On("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit) if unit == "player" then OnChannelStop() end end)

ns:Listen("COMBAT_START", function()
	-- The secure state driver clears the override during lockdown.
	reelKeys = nil
	OnChannelStop()
	Disarm("combat")
	F.state = "combat"
	ns:Fire("STATE", "combat")
end)

ns:Listen("COMBAT_END", function()
	CheckMode()
	F:RefreshMacros()
	SetReel(F.lineOut, true)
end)

local function ReleaseTemporaryKeys()
	OnChannelStop()
	Disarm("transition")
end
ns:On("PLAYER_LEAVING_WORLD", ReleaseTemporaryKeys)
ns:On("PLAYER_DEAD", ReleaseTemporaryKeys)
ns:On("PLAYER_ENTERING_WORLD", function()
	ReleaseTemporaryKeys()
	SetReel(false, true)
	QueueRefresh()
end)
ns:On("UNIT_SPELLCAST_INTERRUPTED", function(_, unit, _, spellID)
	if unit == "player" and not ns.Secret(spellID) and
		(spellID == D.FISHING_SPELL or spellID == D.FISHING_SPELL_MODERN) then OnChannelStop() end
end)

ns:On("PLAYER_LOGOUT", function()
	RestoreMaster()
	-- leave the client exactly how we found it
	if ns.db and ns.db.savedCVars then
		for cvar, value in pairs(ns.db.savedCVars) do pcall(SetCVar, cvar, value) end
		ns.db.savedCVars = nil
	end
end)
