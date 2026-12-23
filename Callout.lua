-- SharpHook: Callouts
-- Posts Watchtower sightings to chat.
--   Automatic: party/raid (on by default) and guild (off by default). Addons are
--     allowed to post there without a key press.
--   Call out key (or clicking the HUD's Watchtower row): posts the latest hostile
--     to Local Defense or General. Blizzard only lets addons post to public
--     channels from a real key press or click, so this one is always manual.

local _, ns = ...
local api = ns.api
local C = {}
ns.callout = C

local GLOBAL_GAP = 8     -- seconds between any two automatic posts
local lastAuto = 0
local posted = {}        -- [guid] = { t = time, reason = reason } for automatic posts


local function Send(msg, chatType, channel)
	local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if not fn then return false end
	local ok = pcall(fn, msg, chatType, nil, channel)
	return ok
end

local function Safe(v)
	if v == nil or ns.Secret(v) then return nil end
	return v
end

-- "[SharpHook] Hostile: Stabby (Rogue 60) at Stranglethorn Vale 38.2, 72.4"
-- Kept in this exact shape: the chat filter below finds the name and class in
-- it to color the name for everyone running SharpHook.
function C:Describe(e)
	local name = Safe(e.name) or "unknown player"
	local class = Safe(e.class)
	local level = Safe(e.level)
	local parts = {}
	if class then parts[#parts + 1] = class end
	if level then parts[#parts + 1] = level < 0 and "??" or tostring(level) end
	local who = #parts > 0 and (name .. " (" .. table.concat(parts, " ") .. ")") or name
	local msg = "[SharpHook] Hostile: " .. who
	if ns.db.callZone then
		local zone = ns.ZoneKey()
		local mapID, x, y = api.PlayerXY()
		if ns.db.callCoords and mapID then
			msg = msg .. string.format(" at %s %.1f, %.1f", zone, x * 100, y * 100)
		else
			msg = msg .. " at " .. zone
		end
	end
	-- "|" starts escape codes in chat; never send a raw one
	msg = msg:gsub("|", "")
	return msg:sub(1, 250)
end

-------------------------------------------------------------------------------
-- Automatic posts (party / raid / guild)
-------------------------------------------------------------------------------
local STRONG = { targeting = true, attack = true, stealth = true }

local function AutoPost(e, reason)
	local db = ns.db
	if not (db.callParty or db.callGuild) then return end
	if db.callStrongOnly and not STRONG[reason] then return end
	if not e or not e.guid and not e.name then return end
	local now = GetTime()
	if now - lastAuto < GLOBAL_GAP and not STRONG[reason] then return end

	-- the same player is posted again only after the throttle, or when they
	-- escalate (spotted -> targeting / attacking)
	local key = Safe(e.guid) or Safe(e.name) or "?"
	local prev = posted[key]
	if prev and now - prev.t < (db.callThrottle or 120) then
		if not (STRONG[reason] and not STRONG[prev.reason]) then return end
	end

	local msg = C:Describe(e)
	local sent = false
	if db.callParty then
		if IsInRaid and IsInRaid() then sent = Send(msg, "RAID") or sent
		elseif IsInGroup and IsInGroup() then sent = Send(msg, "PARTY") or sent end
	end
	if db.callGuild and IsInGuild and IsInGuild() then
		sent = Send(msg, "GUILD") or sent
	end
	if sent then
		posted[key] = { t = now, reason = reason }
		lastAuto = now
	end
end

-------------------------------------------------------------------------------
-- Call out key / Watchtower row click (public channel)
-------------------------------------------------------------------------------
local function FindChannel(prefix)
	if not GetChannelList then return end
	local list = { GetChannelList() }
	-- returns id, name, disabled triples
	for i = 1, #list, 3 do
		local id, name = list[i], list[i + 1]
		if type(name) == "string" and not ns.Secret(name) and name:find("^" .. prefix) then return id, name end
	end
end

function C:CallOut()
	local recent = ns.watch:Recent(120)
	local e = recent[1]
	if not e then
		return ns:Print("No hostile players seen in the last 2 minutes.")
	end
	local msg = self:Describe(e)
	local prefix = ns.db.callGeneral and "General" or "LocalDefense"
	local id = FindChannel(prefix)
	if not id and prefix == "LocalDefense" then
		-- some clients label it "Local Defense" with a space
		id = FindChannel("Local Defense")
	end
	if not id then
		return ns:Print(string.format("You're not in the %s channel here. Change the Call out channel in /sh options.",
			ns.db.callGeneral and "General" or "Local Defense"))
	end
	if not Send(msg, "CHANNEL", id) then
		ns:Print("The game didn't allow that post. Use the Call out key or click the Watchtower row.")
	end
end

function SharpHook_CallOut() C:CallOut() end

-------------------------------------------------------------------------------
-- Class colored, clickable names in SharpHook callouts
-- Chat strips color codes from sent messages, so the color is added on the
-- receiving side. Everyone running SharpHook (you included) sees it.
-------------------------------------------------------------------------------
local classByName

local function ClassToken(localized)
	if not classByName then
		classByName = {}
		for _, list in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
			for token, name in pairs(list) do classByName[name] = token end
		end
	end
	if classByName[localized] then return classByName[localized] end
	-- English fallback: "Rogue" -> "ROGUE", "Death Knight" -> "DEATHKNIGHT"
	local token = localized:upper():gsub("%s+", "")
	if RAID_CLASS_COLORS and RAID_CLASS_COLORS[token] then return token end
end

local function ColorHex(token)
	local c = token and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[token]
	if not c then return end
	if c.colorStr then return c.colorStr end
	return string.format("ff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

local PREFIX = "[SharpHook] Hostile: "

local function Recolor(msg)
	if type(msg) ~= "string" or ns.Secret(msg) or not ns.db or ns.db.callColor == false then return end
	if msg:sub(1, #PREFIX) ~= PREFIX then return end
	local rest = msg:sub(#PREFIX + 1)
	local name, inner = rest:match("^(.-) %((.-)%)")
	if not name or name == "" or name == "unknown player" then return end
	local className = inner:match("^(.-)%s*[%d%?]*$")
	local hex = className and ColorHex(ClassToken(className))
	if not hex then return end
	local link = "|Hplayer:" .. name .. "|h|c" .. hex .. name .. "|r|h"
	return PREFIX .. link .. rest:sub(#name + 1)
end
C.Recolor = Recolor

local function Filter(_, _, msg, ...)
	local ok, colored = pcall(Recolor, msg)
	if ok and colored then return false, colored, ... end
	return false, msg, ...
end

local CHAT_EVENTS = {
	"CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
	"CHAT_MSG_RAID_WARNING", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_CHANNEL",
	"CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
}

local function AddFilters()
	local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
	if not add then return end
	for _, ev in ipairs(CHAT_EVENTS) do pcall(add, ev, Filter) end
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
ns:Listen("HOSTILE", function(e, reason) AutoPost(e, reason) end)
ns:Listen("LOGIN", AddFilters)

ns:Listen("FISHING_MODE", function(on)
	if not on then wipe(posted) end
end)
