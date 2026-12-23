-- SharpHook: Prices
-- What your catch is worth. Price sources, best first:
--   1. TSM (if installed)          dbmarket, then dbminbuyout
--   2. Auctionator (if installed)  its last scanned price
--   3. SharpHook's own AH scan     fish you've caught, scanned when you open the AH
--   4. Vendor sell price
-- The game only answers auction queries while the Auction House is open, so the
-- built-in scan runs then and the results are saved per realm and faction.

local _, ns = ...
local api = ns.api
local P = {}
ns.prices = P

local SCAN_EVERY = 30 * 60   -- don't rescan the same AH more than every 30 minutes
local STALE = 3 * 86400      -- older own scans are still used, just flagged as old
local DEPTH = 10             -- price = cheapest unit price that covers this many items

local SOURCE_LABEL = { tsm = "TSM", auctionator = "Auctionator", scan = "AH", vendor = "Vendor" }
P.SOURCE_LABEL = SOURCE_LABEL

-------------------------------------------------------------------------------
-- Storage
-------------------------------------------------------------------------------
-- WoW Forever can return a blank realm name; fall back so the key is never "-Alliance"
local function RealmName()
	for _, fn in ipairs({ GetNormalizedRealmName, GetRealmName }) do
		if fn then
			local ok, r = pcall(fn)
			if ok and type(r) == "string" and not ns.Secret(r) and r ~= "" then return r end
		end
	end
	return "Forever"
end

local function RealmKey()
	local faction = UnitFactionGroup("player")
	if ns.Secret(faction) or type(faction) ~= "string" or faction == "" then faction = "Neutral" end
	return RealmName() .. "-" .. faction
end

local function Store()
	ns.db.ah = ns.db.ah or {}
	local key = RealmKey()
	if not ns.db.ah[key] then
		-- carry over prices saved under the blank realm key by 1.1.0 / 1.1.1
		local _, faction = key:match("^(.*)%-(.-)$")
		local old = ns.db.ah["-" .. (faction or "")]
		ns.db.ah[key] = old or { items = {}, lastScan = 0 }
		if old then ns.db.ah["-" .. faction] = nil end
	end
	return ns.db.ah[key]
end

-------------------------------------------------------------------------------
-- Lookups
-------------------------------------------------------------------------------
local function Valid(n)
	return type(n) == "number" and not ns.Secret(n) and n > 0
end

local function FromTSM(id)
	if not TSM_API or not TSM_API.GetCustomPriceValue then return nil, "TSM not loaded" end
	local notes = {}
	for _, src in ipairs({ "dbmarket", "dbminbuyout" }) do
		local ok, v = pcall(TSM_API.GetCustomPriceValue, src, "i:" .. id)
		if ok and Valid(v) then return v end
		notes[#notes + 1] = src .. ": " .. tostring(v)
	end
	return nil, table.concat(notes, "; ")
end

-- Returns price, or nil plus a note explaining why (used by /sh prices)
local function FromAuctionator(id)
	local a = Auctionator and Auctionator.API and Auctionator.API.v1
	if not a then return nil, "Auctionator not loaded" end
	local notes = {}
	if a.GetAuctionPriceByItemID then
		local ok, v = pcall(a.GetAuctionPriceByItemID, "SharpHook", id)
		if ok and Valid(v) then return v end
		notes[#notes + 1] = ok and ("by ID: " .. tostring(v)) or ("by ID error: " .. tostring(v))
	end
	-- some builds key prices by item link instead of plain ID
	local link = select(2, api.ItemInfo(id))
	if a.GetAuctionPriceByItemLink and link then
		local ok, v = pcall(a.GetAuctionPriceByItemLink, "SharpHook", link)
		if ok and Valid(v) then return v end
		notes[#notes + 1] = ok and ("by link: " .. tostring(v)) or ("by link error: " .. tostring(v))
	elseif not link then
		notes[#notes + 1] = "item not cached yet"
	end
	if #notes == 0 then notes[1] = "no price functions in Auctionator.API.v1" end
	return nil, table.concat(notes, "; ")
end

local function FromScan(id)
	local e = Store().items[id]
	if e and Valid(e.p) then return e.p, e.t end
end

local function FromVendor(id)
	local sell = select(11, api.ItemInfo(id))
	if Valid(sell) then return sell end
	return 0
end

-- Returns unit price in copper, source key, scan time (own scans only)
function P:Get(id)
	if not id then return 0, "vendor" end
	if ns.db.ahValue ~= false then
		local v = FromTSM(id)
		if v then return v, "tsm" end
		v = FromAuctionator(id)
		if v then return v, "auctionator" end
		local t
		v, t = FromScan(id)
		if v then return v, "scan", t end
	end
	return FromVendor(id), "vendor"
end

function P:IsStale(t)
	return t and (time() - t) > STALE
end

-- Sum value of a { [itemID] = count } table
function P:Total(items)
	local total = 0
	for id, n in pairs(items or {}) do
		total = total + self:Get(id) * n
	end
	return total
end

-- /sh prices: show every source's raw answer for your most caught fish
function P:Diagnose(onlyID)
	local ids = {}
	if onlyID then
		ids[1] = onlyID
	else
		local list = {}
		for id, e in pairs(ns.db.fish) do list[#list + 1] = { id = id, n = e.n or 0 } end
		table.sort(list, function(a, b) return a.n > b.n end)
		for i = 1, math.min(5, #list) do ids[i] = list[i].id end
	end
	if #ids == 0 then return ns:Print("No fish in your journal yet.") end
	ns:Print("Price check (" .. RealmKey() .. ", AH prices " .. (ns.db.ahValue ~= false and "on" or "OFF") .. "):")
	local A = Auctionator and Auctionator.API and Auctionator.API.v1
	print(string.format("   Auctionator: %s   TSM: %s", A and "loaded" or "not loaded", TSM_API and "loaded" or "not loaded"))
	for _, id in ipairs(ids) do
		local name = api.ItemInfo(id) or ("item " .. id)
		local price, source = self:Get(id)
		print(string.format("   |cffffffff%s|r (%d): using %s from %s", name, id, ns.FormatMoney(price), SOURCE_LABEL[source] or source))
		local v, why = FromAuctionator(id)
		print("      Auctionator: " .. (v and ns.FormatMoney(v) or ("none (" .. tostring(why) .. ")")))
		if TSM_API then
			local t, twhy = FromTSM(id)
			print("      TSM: " .. (t and ns.FormatMoney(t) or ("none (" .. tostring(twhy) .. ")")))
		end
		local sv, st = FromScan(id)
		print("      SharpHook scan: " .. (sv and (ns.FormatMoney(sv) .. date(" on %b %d %H:%M", st)) or "none"))
		print("      Vendor: " .. ns.FormatMoney(FromVendor(id)))
	end
end

-------------------------------------------------------------------------------
-- Built-in AH scanner
-------------------------------------------------------------------------------
local queue, current, scanning = {}, nil, false
local found, done, total = 0, 0, 0
local timeoutTimer
local modern = C_AuctionHouse and C_AuctionHouse.SendSearchQuery and true or false

local function ScanTargets()
	local list = {}
	for id in pairs(ns.db.fish) do
		local _, _, quality = api.ItemInfo(id)
		-- grey junk can't be sold on the AH; unknown quality still gets a look
		if quality == nil or quality >= 1 then list[#list + 1] = id end
	end
	return list
end

-- Walk results cheapest first until DEPTH items are covered; that unit price
-- ignores one lonely underpriced listing.
local function Settle(prices)
	table.sort(prices, function(a, b) return a.unit < b.unit end)
	local covered, unit = 0, nil
	for _, p in ipairs(prices) do
		unit = p.unit
		covered = covered + p.qty
		if covered >= DEPTH then break end
	end
	return unit
end

local Next

local function Record(id, unit)
	if current ~= id then return end
	if timeoutTimer then timeoutTimer:Cancel() timeoutTimer = nil end
	if Valid(unit) then
		Store().items[id] = { p = math.floor(unit), t = time() }
		found = found + 1
	end
	done = done + 1
	current = nil
	C_Timer.After(0.25, Next)
end

local function Finish(stopped)
	scanning = false
	current = nil
	wipe(queue)
	if timeoutTimer then timeoutTimer:Cancel() timeoutTimer = nil end
	if not stopped then Store().lastScan = time() end
	ns:Print(string.format("AH scan %s: %d of %d fish priced.", stopped and "stopped" or "done", found, total))
	ns:Fire("STATS")
end

-- modern AH (C_AuctionHouse)
local function ReadCommodity(id)
	local n = C_AuctionHouse.GetNumCommoditySearchResults(id) or 0
	local prices = {}
	for i = 1, math.min(n, 20) do
		local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
		if r and Valid(r.unitPrice) then prices[#prices + 1] = { unit = r.unitPrice, qty = r.quantity or 1 } end
	end
	return Settle(prices)
end

local function ReadItem(itemKey)
	local n = C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0
	local prices = {}
	for i = 1, math.min(n, 20) do
		local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
		if r and Valid(r.buyoutAmount) then
			local qty = r.quantity or 1
			prices[#prices + 1] = { unit = r.buyoutAmount / math.max(1, qty), qty = qty }
		end
	end
	return Settle(prices)
end

local function QueryModern(id)
	local key = C_AuctionHouse.MakeItemKey(id)
	local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
	C_AuctionHouse.SendSearchQuery(key, sorts, true)
end

-- classic AH (QueryAuctionItems)
local function QueryClassic(id)
	local name = api.ItemInfo(id)
	if not name then return Record(id, nil) end
	QueryAuctionItems(name, nil, nil, 0, false, nil, false, true)
end

local function ReadClassic(id)
	local prices = {}
	for i = 1, (GetNumAuctionItems("list")) or 0 do
		local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
		if itemID == id and Valid(buyout) and (count or 0) > 0 then
			prices[#prices + 1] = { unit = buyout / count, qty = count }
		end
	end
	return Settle(prices)
end

local function Ready()
	if modern then
		return not C_AuctionHouse.IsThrottledMessageSystemReady or C_AuctionHouse.IsThrottledMessageSystemReady()
	end
	return CanSendAuctionQuery and CanSendAuctionQuery()
end

Next = function()
	if not scanning or current then return end
	if #queue == 0 then return Finish(false) end
	if not Ready() then
		C_Timer.After(0.5, Next)
		return
	end
	current = table.remove(queue, 1)
	local id = current
	-- no answer in 4 seconds (not listed, or the server ignored us): move on
	timeoutTimer = C_Timer.NewTimer(4, function() timeoutTimer = nil Record(id, nil) end)
	if modern then QueryModern(id) else QueryClassic(id) end
	ns:Fire("SCAN_PROGRESS", done, total)
end

function P:Scan(force)
	if scanning then return end
	if not P.ahOpen then return ns:Print("Open the Auction House to scan fish prices.") end
	local store = Store()
	if not force and time() - (store.lastScan or 0) < SCAN_EVERY then return end
	local targets = ScanTargets()
	if #targets == 0 then
		if force then ns:Print("Catch some fish first. The scan only prices what's in your journal.") end
		return
	end
	queue = targets
	found, done, total = 0, 0, #targets
	scanning = true
	ns:Print(string.format("Scanning AH prices for %d fish...", total))
	Next()
end

function P:Scanning() return scanning, done, total end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local function OnShow()
	P.ahOpen = true
	if ns.db.ahAutoScan and ns.db.ahValue ~= false then
		-- give the AH UI a moment to settle before we query
		C_Timer.After(1.5, function() if P.ahOpen then P:Scan(false) end end)
	end
end

local function OnClose()
	P.ahOpen = false
	if scanning then Finish(true) end
end

ns:On("AUCTION_HOUSE_SHOW", OnShow)
ns:On("AUCTION_HOUSE_CLOSED", OnClose)

if modern then
	ns:On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, id)
		if scanning and id == current then Record(id, ReadCommodity(id)) end
	end)
	ns:On("ITEM_SEARCH_RESULTS_UPDATED", function(_, itemKey)
		if scanning and type(itemKey) == "table" and itemKey.itemID == current then
			Record(current, ReadItem(itemKey))
		end
	end)
	ns:On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
		if scanning and not current then Next() end
	end)
else
	ns:On("AUCTION_ITEM_LIST_UPDATE", function()
		if scanning and current then Record(current, ReadClassic(current)) end
	end)
end
