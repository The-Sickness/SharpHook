-- Inventory, sound choices and end-of-outing reports.
local _, ns = ...
local api, D = ns.api, ns.data
local S = { lures = 0 }
ns.supplies = S

local sounds = {
	Bell = 8960, Alarm = 8959, Reward = 31578, Chime = 846,
}
function ns.Play(event, fallback, preview)
	local choice = ns.db.sounds[event]
	if choice == "Off" then return end
	local id = sounds[choice] or fallback
	if id then PlaySound(id, preview and "Master" or ns.db.soundChannel) end
end

local function FreeSlots()
	local count = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
	if not count then return nil end
	local total = 0
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local free, family = count(bag)
		if not ns.Secret(free, family) and (family or 0) == 0 then total = total + (free or 0) end
	end
	return total
end

local function Low(value, threshold)
	return value and value <= threshold
end

function S:Scan()
	local rank, count = ns.fish:GetSkill(), 0
	for id, lure in pairs(D.lures) do
		if rank >= lure[2] then count = count + api.ItemCount(id) end
	end
	self.free, self.lures = FreeSlots(), count
	local db = ns.db
	if ns.fish.mode and ns.hud and ns.hud.toast then
		local bags = Low(self.free, db.bagLimit)
		local lures = Low(count, db.lureLimit)
		if db.bagAlert and bags and (not self.lowBag or self.free == 0 and not self.full) then
			ns:Fire("TOAST", self.free == 0 and "Bags full" or "Low bag space",
				self.free .. " general slots free", 133633, {1, .45, .2})
			ns.Play("bags", 8959)
		elseif db.lureAlert and lures and (not self.lowLure or count == 0 and not self.empty) then
			ns:Fire("TOAST", "Low lure supply", count .. " usable lures left", api.ItemIcon(6530), {1,.78,.3})
			ns.Play("lures", 8960)
		end
		self.lowBag, self.full, self.lowLure, self.empty = bags, self.free == 0, lures, count == 0
	end
	ns:Fire("SUPPLY")
end

function S:Label(key)
	local value = self[key]
	if value == nil then return "?" end
	local limit = key == "free" and ns.db.bagLimit or ns.db.lureLimit
	if value == 0 then return "|cffff6255" .. value .. "|r" end
	if value <= limit then return "|cffffbc55" .. value .. "|r" end
	return tostring(value)
end

local function Update()
	if ns.db and (ns.fish.mode or (ns.hud and ns.hud:Want())) then S:Scan() end
end
ns:On("BAG_UPDATE_DELAYED", Update)
ns:On("SKILL_LINES_CHANGED", Update)
ns:Listen("LOGIN", function() S:Scan() end)

local report
local function BuildReport()
	local f = CreateFrame("Frame", "SharpHookSummary", UIParent)
	f:SetSize(332, 304)
	f:SetPoint("CENTER", 0, 60)
	f:SetFrameStrata("DIALOG")
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	tinsert(UISpecialFrames, "SharpHookSummary")
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetColorTexture(.025,.055,.083,.98)
	bg:SetAllPoints()
	local rule = f:CreateTexture(nil, "ARTWORK")
	rule:SetColorTexture(.24,.88,.75,1)
	rule:SetPoint("TOPLEFT")
	rule:SetPoint("TOPRIGHT")
	rule:SetHeight(3)
	local function Text(x, y, label, right)
		local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		t:SetPoint(right and "TOPRIGHT" or "TOPLEFT", x, -y)
		t:SetText(label)
		return t
	end
	Text(18,16,"|cff60e6ccSharpHook|r    Fishing session")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -3)
	f.values = {}
	for i, label in ipairs({"Active time", "Successful casts", "Escapes / early pulls", "Catches per hour",
		"Fishing skill gained", "New finds / notable items", "Estimated catch value", "Estimated lure cost", "Estimated net value"}) do
		local y = 47 + (i-1)*22
		Text(18, y, "|cffacc1d0" .. label .. "|r")
		f.values[i] = Text(-18, y, "", true)
	end
	local function Button(x, title, click)
		local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
		b:SetSize(142,24)
		b:SetPoint("BOTTOMLEFT", x, 16)
		b:SetText(title)
		b:SetScript("OnClick", click)
	end
	Button(18,"Journal",function() f:Hide() ns.journal:Show("records") end)
	Button(172,"New session",function() f:Hide() ns.tracker:ResetSession() end)
	return f
end

function S:Report()
	local s = ns.tracker:Session()
	if s.casts == 0 then return ns:Print("Cast your line to begin a session.") end
	if InCombatLockdown() then return ns:AfterCombat("report", function() S:Report() end) end
	report = report or BuildReport()
	local gross, cost = ns.tracker:SessionValue(), s.lureCost or 0
	local rows = {
		ns.FormatTime(s.active),
		string.format("%d / %d  (%.0f%%)", s.catches, s.casts, 100 * s.catches / s.casts),
		s.getaways .. " / " .. s.misses,
		s.active >= 60 and string.format("%.0f", ns.tracker:FishPerHour()) or "Under 1 min",
		"+" .. math.max(0, ns.fish:GetSkill() - s.skillStart),
		(s.discoveries or 0) .. " / " .. (s.notable or 0),
		ns.FormatMoney(gross), ns.FormatMoney(cost),
		(gross < cost and "- " or "") .. ns.FormatMoney(math.abs(gross - cost)),
	}
	for i, value in ipairs(rows) do report.values[i]:SetText(value) end
	report:Show()
end

ns:Listen("CATCH_ITEM", function(id, qty, quality, fresh)
	local s = ns.tracker:Session()
	if fresh then s.discoveries = (s.discoveries or 0) + 1 end
	if D.notable[id] or (quality and quality >= 2) then s.notable = (s.notable or 0) + qty end
end)

local generation = 0
ns:Listen("FISHING_MODE", function(on)
	generation = generation + 1
	if on then
		if report then report:Hide() end
		return S:Scan()
	end
	S.lowBag, S.lowLure, S.full, S.empty = nil, nil, nil, nil
	local token, session = generation, ns.tracker:Session()
	if session.casts == 0 then return end
	local function Finish()
		if token ~= generation or ns.fish.mode or session ~= ns.tracker:Session() or not ns.db.summary then return end
		if InCombatLockdown() then return ns:AfterCombat("outing", Finish) end
		S:Report()
	end
	C_Timer.After(4, Finish)
end)
ns:Listen("SESSION_END", function() if report then report:Hide() end end)
