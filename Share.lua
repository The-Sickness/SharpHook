-- SharpHook: Shared sightings
-- SharpHook users in your party/raid and guild share the pools they spot and
-- where they catch each fish, so everyone's map fills in together. When you
-- enter a zone, one guildmate who knows its pools sends you their list.
--
-- Messages (prefix "SharpHook"), fields separated by "|":
--   P|v1|mapID|x|y|name|time     pool sighting (live)
--   R|v1|mapID|x|y|name|time     pool list reply to a zone request
--   C|v1|mapID|cx|cy|itemID|qty  catch spot (grid cell)
--   Q|v1|mapID                   "send me what you know about this map"

local _, ns = ...
local api, D = ns.api, ns.data
local S = {}
ns.share = S

local PREFIX = "SharpHook"
local VERSION = "v1"
local SEND_GAP = 0.35      -- seconds between messages, per channel
local QUEUE_MAX = 200
local REPLY_MAX = 25       -- pools per zone reply
local ASK_EVERY = 30 * 60  -- ask about the same map at most every 30 min

local queues = { GUILD = {}, PARTY = {}, RAID = {} }
local lastSend = { GUILD = 0, PARTY = 0, RAID = 0 }
local asked = {}         -- [mapID] = time asked
local pendingReply = {}  -- [mapID] = timer
local seenReply = {}     -- [mapID] = time someone else replied

local function Enabled()
	return C_ChatInfo and C_ChatInfo.SendAddonMessage and true or false
end

local function GroupChannel()
	if not ns.db.shareParty then return end
	if IsInRaid and IsInRaid() then return "RAID" end
	if IsInGroup and IsInGroup() then return "PARTY" end
end

local function GuildChannel()
	if ns.db.shareGuild and IsInGuild and IsInGuild() then return "GUILD" end
end

local pump = CreateFrame("Frame")
pump:Hide()

local function Allowed(channel, kind)
	if not ns.db or not channel then return false end
	if channel ~= GuildChannel() and channel ~= GroupChannel() then return false end
	if kind == "C" then return ns.db.shareCatches end
	if kind == "H" then return ns.db.lookoutShare end
	return ns.db.pools
end

local function Queue(channel, msg)
	if not Enabled() or not Allowed(channel, msg:sub(1, 1)) then return end
	local q = queues[channel]
	if #q >= QUEUE_MAX then return end
	q[#q + 1] = msg
	pump:Show()
end

local function Broadcast(msg)
	Queue(GroupChannel(), msg)
	Queue(GuildChannel(), msg)
end

pump:SetScript("OnUpdate", function(self)
	local now, busy = GetTime(), false
	for channel, q in pairs(queues) do
		if #q > 0 and now - lastSend[channel] >= SEND_GAP then
			local msg = table.remove(q, 1)
			if Allowed(channel, msg:sub(1, 1)) then
				lastSend[channel] = now
				pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, channel)
			end
		end
		if #q > 0 then busy = true end
	end
	if not busy then self:Hide() end
end)

local function Coord(n)
	return string.format("%.4f", n)
end

local function CleanName(name)
	-- the separator can't appear inside a field
	return (name:gsub("|", ""))
end

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------
function S:SendPool(mapID, p, kind)
	Broadcast(table.concat({ kind or "P", VERSION, mapID, Coord(p.x), Coord(p.y), CleanName(p.name), p.t or time() }, "|"))
end

-- Lookout Network: share a hostile sighting (fields are cleaned of separators)
function S:SendHostile(mapID, x, y, name, classFile, level, reason)
	if not (mapID and x and y and name) then return end
	Broadcast(table.concat({ "H", VERSION, mapID, Coord(x), Coord(y), CleanName(name),
		classFile or "", level or 0, reason or "spotted" }, "|"))
end

function S:SendCatch(mapID, cx, cy, itemID, qty)
	if not ns.db.shareCatches then return end
	Broadcast(table.concat({ "C", VERSION, mapID, cx, cy, itemID, qty or 1 }, "|"))
end

function S:Ask(mapID)
	if not mapID or mapID % 1 ~= 0 or not (GuildChannel() or GroupChannel()) then return end
	if asked[mapID] and time() - asked[mapID] < ASK_EVERY then return end
	asked[mapID] = time()
	Queue(GuildChannel(), table.concat({ "Q", VERSION, mapID }, "|"))
	Queue(GroupChannel(), table.concat({ "Q", VERSION, mapID }, "|"))
end

-- Answer a zone request, unless another SharpHook user answers first
local function ScheduleReply(mapID, channel)
	if pendingReply[mapID] then return end
	local list = ns.map:Pools(mapID)
	local mine = {}
	for _, p in ipairs(list) do if p.src == "me" then mine[#mine + 1] = p end end
	if #mine == 0 then return end
	table.sort(mine, function(a, b) return (a.t or 0) > (b.t or 0) end)
	local asking = time()
	pendingReply[mapID] = C_Timer.NewTimer(1 + math.random() * 5, function()
		pendingReply[mapID] = nil
		if seenReply[mapID] and seenReply[mapID] >= asking then return end
		for i = 1, math.min(REPLY_MAX, #mine) do
			local p = mine[i]
			Queue(channel, table.concat({ "R", VERSION, mapID, Coord(p.x), Coord(p.y), CleanName(p.name), p.t or time() }, "|"))
		end
	end)
end

-------------------------------------------------------------------------------
-- Receiving
-------------------------------------------------------------------------------
local function Num(s, lo, hi)
	local n = tonumber(s)
	if not n or n ~= n or math.abs(n) == math.huge then return end
	if lo and n < lo then return end
	if hi and n > hi then return end
	return n
end

local function IsPoolName(name)
	if type(name) ~= "string" or #name == 0 or #name > 60 then return false end
	for _, w in ipairs(D.poolWords) do
		if name:find(w, 1, true) then return true end
	end
	return false
end

local function OnMessage(_, prefix, text, channel, sender)
	if ns.Secret(prefix, channel) or prefix ~= PREFIX or not ns.db then return end
	if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" then return end
	if channel ~= GuildChannel() and channel ~= GroupChannel() then return end
	if ns.Secret(text, sender) or type(text) ~= "string" or type(sender) ~= "string" then return end
	local who = Ambiguate and Ambiguate(sender, "none") or sender
	if who == UnitName("player") then return end
	local kind, ver, a, b, c, d, e, f, g = strsplit("|", text)
	if ver ~= VERSION then return end
	local mapID = Num(a, 1)
	if not mapID or mapID % 1 ~= 0 then return end

	if kind == "P" or kind == "R" then
		if not ns.db.pools or not (ns.db.shareGuild or ns.db.shareParty) then return end
		local x, y, name, when = Num(b, 0, 1), Num(c, 0, 1), d, Num(e, 0)
		if not (x and y and IsPoolName(name)) then return end
		if when and when > time() + 300 then when = time() end
		if kind == "R" then seenReply[mapID] = time() end
		local p, isNew = ns.map:AddPool(mapID, x, y, name, "shared", who, when)
		if p then ns:Fire("POOL", p, mapID, isNew, "shared") end
	elseif kind == "C" then
		if not ns.db.shareCatches then return end
		local cx, cy, itemID, qty = Num(b, 0, 99), Num(c, 0, 99), Num(d, 1), Num(e, 1, 1000)
		if not (cx and cy and itemID and qty) or (cx % 1 + cy % 1 + itemID % 1 + qty % 1) ~= 0 then return end
		ns.map:AddCatch(mapID, (cx + 0.5) / 100, (cy + 0.5) / 100, itemID, qty or 1, "shared")
	elseif kind == "H" then
		-- Lookout Network: a guild or party member's Watchtower spotted a hostile
		local x, y = Num(b, 0, 1), Num(c, 0, 1)
		local name, classFile, level, reason = d, e, Num(f, -1, 100), g
		if not (x and y) or type(name) ~= "string" or #name == 0 or #name > 48 then return end
		if type(classFile) ~= "string" or not classFile:match("^%u+$") then classFile = nil end
		ns:Fire("NET_HOSTILE", { mapID = mapID, x = x, y = y, name = name, classFile = classFile, level = level, reason = reason, by = who })
	elseif kind == "Q" and ns.db.pools then
		if channel == "GUILD" or channel == "PARTY" or channel == "RAID" then
			ScheduleReply(mapID, channel)
		end
	end
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------
local function AskHere()
	if not ns.db.pools or not (ns.db.shareGuild or ns.db.shareParty) then return end
	S:Ask(api.MapID())
end

ns:Listen("LOGIN", function()
	if not Enabled() then return end
	if C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
	C_Timer.After(12, AskHere)
end)

ns:On("CHAT_MSG_ADDON", OnMessage)
ns:On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(3, AskHere) end)

ns:Listen("POOL", function(p, mapID, isNew, src)
	if src == "me" and p and (isNew or (p.seen or 0) % 5 == 0) then S:SendPool(mapID, p) end
end)

ns:Listen("CATCH_SPOT", function(mapID, cx, cy, itemID, qty)
	S:SendCatch(mapID, cx, cy, itemID, qty)
end)
