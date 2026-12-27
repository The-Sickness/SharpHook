-- SharpHook: Core
-- Namespace, API compatibility layer, saved variables, events and shared helpers.

local ADDON, ns = ...
SharpHook = ns
ns.name = ADDON
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") or "1.0.0"
ns.color = "33ccff"

-------------------------------------------------------------------------------
-- Binding labels (shown in the game's Key Bindings menu)
-------------------------------------------------------------------------------
BINDING_HEADER_SHARPHOOK = "SharpHook"
_G["BINDING_NAME_CLICK SharpHookCastButton:LeftButton"] = "Fishing key (equip, lure, cast, reel, fight)"
_G["BINDING_NAME_CLICK SharpHookLureButton:LeftButton"] = "Apply best lure"
_G["BINDING_NAME_CLICK SharpHookFightButton:LeftButton"] = "Fight! (equip combat weapons)"
BINDING_NAME_SHARPHOOK_TOGGLEGEAR = "Swap fishing / normal gear"
BINDING_NAME_SHARPHOOK_JOURNAL = "Open catch journal"
BINDING_NAME_SHARPHOOK_POOLRUN = "Start / stop Pool Run"
BINDING_NAME_SHARPHOOK_CALLOUT = "Call out last hostile (Local Defense)"
_G["BINDING_NAME_CLICK SharpHookBailButton:LeftButton"] = "Bail out! (stop fishing, weapons, mount)"

-------------------------------------------------------------------------------
-- API compatibility (WoW Forever runs the modern API; keep Classic fallbacks)
-------------------------------------------------------------------------------
local C_Item, C_Spell, C_Container = C_Item, C_Spell, C_Container
local api = {}
ns.api = api

function api.SpellName(id)
	if C_Spell and C_Spell.GetSpellName then
		local n = C_Spell.GetSpellName(id)
		if n then return n end
	end
	if GetSpellInfo then
		return (GetSpellInfo(id))
	end
end

function api.ItemInfo(item)
	if C_Item and C_Item.GetItemInfo then
		return C_Item.GetItemInfo(item)
	end
	return GetItemInfo(item)
end

function api.ItemInfoInstant(item)
	if C_Item and C_Item.GetItemInfoInstant then
		return C_Item.GetItemInfoInstant(item)
	end
	return GetItemInfoInstant(item)
end

function api.ItemIcon(itemID)
	if C_Item and C_Item.GetItemIconByID then
		return C_Item.GetItemIconByID(itemID)
	end
	return GetItemIcon and GetItemIcon(itemID) or 134400
end

function api.ItemCount(itemID)
	if C_Item and C_Item.GetItemCount then
		return C_Item.GetItemCount(itemID) or 0
	end
	return GetItemCount(itemID) or 0
end

function api.IsUsableItem(itemID)
	if C_Item and C_Item.IsUsableItem then
		return C_Item.IsUsableItem(itemID)
	end
	return IsUsableItem(itemID)
end

-- EquipItemByName moved into C_Item on the modern client
function api.EquipItem(item, slot)
	if C_Item and C_Item.EquipItemByName then
		return C_Item.EquipItemByName(item, slot)
	end
	if EquipItemByName then
		return EquipItemByName(item, slot)
	end
end

function api.NumSlots(bag)
	if C_Container and C_Container.GetContainerNumSlots then
		return C_Container.GetContainerNumSlots(bag) or 0
	end
	return GetContainerNumSlots(bag) or 0
end

function api.SlotItemID(bag, slot)
	if C_Container and C_Container.GetContainerItemID then
		return C_Container.GetContainerItemID(bag, slot)
	end
	return GetContainerItemID(bag, slot)
end

function api.SlotItemLink(bag, slot)
	if C_Container and C_Container.GetContainerItemLink then
		return C_Container.GetContainerItemLink(bag, slot)
	end
	return GetContainerItemLink(bag, slot)
end

function api.MapID()
	return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
end

function api.PlayerXY()
	local mapID = api.MapID()
	if not mapID or not C_Map.GetPlayerMapPosition then return end
	local pos = C_Map.GetPlayerMapPosition(mapID, "player")
	if not pos then return end
	local x, y = pos:GetXY()
	if ns.Secret(x,y) or not x or not y or (x == 0 and y == 0) then return end
	return mapID, x, y
end

-- Iterate every bag slot: calls fn(bag, slot, itemID); stop if fn returns true.
function api.ForEachBagItem(fn)
	local last = NUM_BAG_SLOTS or 4
	for bag = 0, last do
		for slot = 1, api.NumSlots(bag) do
			local id = api.SlotItemID(bag, slot)
			if id and fn(bag, slot, id) then return end
		end
	end
end

-------------------------------------------------------------------------------
-- Saved variables
-------------------------------------------------------------------------------
local defaults = {
	summary = true, bagAlert = true, lureAlert = true, bagLimit = 5, lureLimit = 2,
	soundChannel = "Master",
	sounds = { goal = "Reward", bags = "Alarm", lures = "Bell", rare = "Alarm", discovery = "Reward",
		skill = "Chime", threat = "Alarm", spotted = "Bell", expired = "Off" },
	hud = { activeTab = "Fishing", floating = {}, panelAlpha = 1, panelScale = 1, opacity = 1, layout = "compact", shown = true, locked = false, scale = 1, point = "CENTER", x = 320, y = -120, onlyFishing = true },
	journalPos = nil,
	idleSeconds = 60,
	oneKey = true,
	doubleClick = true,
	autoLure = true,
	autoGear = true,
	autoLoot = true,
	ahValue = true,
	ahAutoScan = true,
	theme = "sharp",
	nemesisAlert = true,
	dangerMap = true,
	dangerMinutes = 15,
	dangerMapShow = true,
	runAvoidDanger = true,
	lookoutShare = true,
	lookoutReceive = true,
	altTabGuard = true,
	raceBest = true,
	streaks = true,
	trophies = true,
	trophyShots = false,
	catchPins = true,
	mapPins = true,
	callParty = true,
	callColor = true,
	callGuild = false,
	callStrongOnly = false,
	callZone = true,
	callCoords = true,
	callGeneral = false,
	callThrottle = 120,
	minimapPins = true,
	shareGuild = true,
	shareParty = true,
	shareCatches = true,
	runRecheck = 8,
	catchGrid = {}, -- [mapID] = { [itemID] = { ["cx:cy"] = count } }
	splash = true,
	splashMusic = true,
	softRange = true,
	enemyPlates = true,
	watch = true,
	watchSound = true,
	watchFlash = true,
	watchAlways = false,
	rareAlert = true,
	newFishAlert = true,
	skillAlert = true,
	pools = true,
	minimap = { angle = 210, hide = false },
	-- account wide records
	lifetime = { casts = 0, catches = 0, getaways = 0, seconds = 0, value = 0 },
	fish = {},     -- [itemID] = { n = count, first = time, zones = { [zone] = n } }
	zones = {},    -- [zone] = { catches = n, getaways = n, items = { [itemID] = n }, learnedClean = skill, learnedEscape = skill, junk = n }
	poolsSeen = {},-- [mapID] = { { x=, y=, name=, t= }, ... }
	best = { fph = 0, session = 0 },
}

local charDefaults = {
	fishSet = nil,   -- [slot] = itemID
	normalSet = nil, -- [slot] = itemID
	weapons = nil,   -- { [16] = id, [17] = id }
	preferredLure = nil,
	keyHintShown = false,
}

local function Merge(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			Merge(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

-------------------------------------------------------------------------------
-- Events and internal messages
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers, messages = {}, {}

function ns:On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		-- events that don't exist on this client are skipped instead of erroring
		pcall(eventFrame.RegisterEvent, eventFrame, event)
	end
	table.insert(handlers[event], fn)
end

function ns:OnUnit(event, unit, fn)
	if not handlers[event] then
		handlers[event] = {}
		eventFrame:RegisterUnitEvent(event, unit)
	end
	table.insert(handlers[event], fn)
end

function ns:Listen(msg, fn)
	messages[msg] = messages[msg] or {}
	table.insert(messages[msg], fn)
end

function ns:Fire(msg, ...)
	local list = messages[msg]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then geterrorhandler()(err) end
	end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], event, ...)
		if not ok then geterrorhandler()(err) end
	end
end)

-- Run a function as soon as we are out of combat.
local afterCombat = {}
function ns:AfterCombat(key, fn)
	if not InCombatLockdown() then
		fn()
	else
		afterCombat[key] = fn
	end
end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
function ns:Print(...)
	print("|cff" .. ns.color .. "SharpHook|r:", ...)
end

function ns.FormatTime(sec)
	sec = math.max(0, math.floor(sec or 0))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then return string.format("%dh %02dm", h, m) end
	if m > 0 then return string.format("%dm %02ds", m, s) end
	return string.format("%ds", s)
end

function ns.FormatClock(sec)
	sec = math.max(0, math.floor(sec or 0))
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

function ns.FormatMoney(copper)
	copper = math.floor(copper or 0)
	local g = math.floor(copper / 10000)
	local s = math.floor((copper % 10000) / 100)
	local c = copper % 100
	if g > 0 then
		return string.format("|cffffd700%dg|r |cffc7c7cf%ds|r", g, s)
	elseif s > 0 then
		return string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c)
	end
	return string.format("|cffeda55f%dc|r", c)
end

-- The modern client hands addons "secret" values (hidden text, GUIDs, names) that
-- can be passed around but never compared, indexed or read. Check before using.
local issecret = issecretvalue
function ns.Secret(...)
	if not issecret then return false end
	for i = 1, select("#", ...) do
		if issecret((select(i, ...))) then return true end
	end
	return false
end

function ns.ZoneKey()
	return GetRealZoneText() or GetZoneText() or "Unknown"
end

-------------------------------------------------------------------------------
-- Boot
-------------------------------------------------------------------------------
ns:On("ADDON_LOADED", function(_, name)
	if name ~= ADDON then return end
	SharpHookDB = SharpHookDB or {}
	SharpHookCharDB = SharpHookCharDB or {}
	Merge(SharpHookDB, defaults)
	Merge(SharpHookCharDB, charDefaults)
	ns.db = SharpHookDB
	ns.cdb = SharpHookCharDB
	ns:Fire("DB_READY")
end)

ns:On("PLAYER_LOGIN", function()
	ns:Fire("LOGIN")
end)

ns:On("PLAYER_REGEN_ENABLED", function()
	for key, fn in pairs(afterCombat) do
		afterCombat[key] = nil
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
	ns:Fire("COMBAT_END")
end)

ns:On("PLAYER_REGEN_DISABLED", function()
	ns:Fire("COMBAT_START")
end)
