-- SharpHook: Settings window, keybinds and slash commands
-- Settings live in their own window, styled like an old angler's tackle box:
-- weathered wood planks, brass trim and rivets, storybook lettering, and a
-- drawer down the left side for each group of options.
-- Blizzard's Interface Options keeps a small page that opens this window.

local _, ns = ...
local api, D = ns.api, ns.data
local O = {}
ns.options = O

local FLAT = "Interface\\Buttons\\WHITE8x8"
local MORPHEUS = "Fonts\\MORPHEUS.TTF"
local FRIZ = "Fonts\\FRIZQT__.TTF"

-- Tackle box palette
local WOOD_A = { 0.165, 0.105, 0.058 }
local WOOD_B = { 0.142, 0.088, 0.047 }
local WOOD_DARK = { 0.095, 0.058, 0.03 }
local BRASS = { 0.82, 0.63, 0.32 }
local BRASS_DIM = { 0.45, 0.32, 0.15 }
local CREAM = { 0.94, 0.87, 0.7 }
local TAN = { 0.7, 0.6, 0.44 }
local GOLD = { 1, 0.82, 0.4 }
local LEATHER = { 0.27, 0.165, 0.08 }

local KEEP_GAME_FONT = { koKR = true, zhCN = true, zhTW = true, ruRU = true }
local keepFont = GetLocale and KEEP_GAME_FONT[GetLocale()] or false

-------------------------------------------------------------------------------
-- Keybinds
-------------------------------------------------------------------------------
-- Every SharpHook action that can be bound. These also appear in the game's
-- Key Bindings menu under AddOns > SharpHook (see Bindings.xml).
O.BINDS = {
	{ cmd = "CLICK SharpHookCastButton:LeftButton", label = "Fishing key", tip = "Equips, lures, casts, reels. In combat it pulls your weapons." },
	{ cmd = "CLICK SharpHookLureButton:LeftButton", label = "Apply lure", tip = "Puts your best usable lure on the pole." },
	{ cmd = "CLICK SharpHookFightButton:LeftButton", label = "Fight!", tip = "Equips your real weapons. Works in combat." },
	{ cmd = "CLICK SharpHookBailButton:LeftButton", label = "Bail out!", tip = "Stops fishing, pulls your weapons, mounts up (out of combat)." },
	{ cmd = "SHARPHOOK_TOGGLEGEAR", label = "Swap gear", tip = "Fishing set on or off. Out of combat only." },
	{ cmd = "SHARPHOOK_JOURNAL", label = "Journal", tip = "Opens the catch journal." },
	{ cmd = "SHARPHOOK_POOLRUN", label = "Pool Run", tip = "Arrow to the nearest pool spot you haven't checked." },
	{ cmd = "SHARPHOOK_CALLOUT", label = "Call out", tip = "Posts the last hostile to Local Defense (or General)." },
}

local function KeyLabel(key)
	if not key then return nil end
	return GetBindingText and GetBindingText(key, "KEY_") or key
end

local function ActionName(action)
	if not action or action == "" then return nil end
	return _G["BINDING_NAME_" .. action] or action
end

function O:KeysFor(index)
	return GetBindingKey(self.BINDS[index].cmd)
end

-- Bind (or with key = nil, clear) one SharpHook action
function O:Bind(index, key)
	if InCombatLockdown() then return ns:Print("Keybinds can't change in combat.") end
	local b = self.BINDS[index]
	if not b then return end
	for _, old in ipairs({ GetBindingKey(b.cmd) }) do SetBinding(old) end
	if key then
		local prev = GetBindingAction(key)
		if prev and prev ~= "" and prev ~= b.cmd then
			ns:Print(string.format("|cffffffff%s|r was bound to |cffffd060%s|r. That binding was replaced.", KeyLabel(key), ActionName(prev)))
		end
		SetBinding(key, b.cmd)
		ns:Print(string.format("%s bound to |cffffffff%s|r.", b.label, KeyLabel(key)))
	else
		ns:Print(b.label .. " unbound.")
	end
	SaveBindings(GetCurrentBindingSet())
	ns:Fire("KEY_CHANGED")
	ns.fish.QueueRefresh()
end

-------------------------------------------------------------------------------
-- Tackle box building blocks
-------------------------------------------------------------------------------
local function SetFontSafe(fs, face, size, flags)
	if keepFont then face = STANDARD_TEXT_FONT end
	local ok = pcall(fs.SetFont, fs, face, size, flags or "")
	if not ok or not fs:GetFont() then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end

local function Label(parent, face, size, color, flags)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	SetFontSafe(fs, face, size, flags)
	fs:SetShadowColor(0, 0, 0, 0.95)
	fs:SetShadowOffset(1, -1)
	fs:SetJustifyH("LEFT")
	if color then fs:SetTextColor(color[1], color[2], color[3]) end
	return fs
end

local function Tex(parent, layer, c, a)
	local t = parent:CreateTexture(nil, layer)
	t:SetTexture(FLAT)
	t:SetVertexColor(c[1], c[2], c[3], a or 1)
	return t
end

-- Horizontal wood planks with seams and a faint grain line
local function Planks(frame, height, plank, dark)
	plank = plank or 30
	local n = math.ceil(height / plank)
	for i = 0, n - 1 do
		local c = dark and WOOD_DARK or ((i % 2 == 0) and WOOD_A or WOOD_B)
		local p = Tex(frame, "BACKGROUND", c, dark and 0.97 or 0.98)
		p:SetPoint("TOPLEFT", 0, -i * plank)
		p:SetPoint("TOPRIGHT", 0, -i * plank)
		p:SetHeight(math.min(plank, height - i * plank))
		local seam = Tex(frame, "BORDER", { 0, 0, 0 }, 0.45)
		seam:SetPoint("TOPLEFT", p, "TOPLEFT")
		seam:SetPoint("TOPRIGHT", p, "TOPRIGHT")
		seam:SetHeight(1)
		local grain = Tex(frame, "BORDER", { 1, 0.85, 0.6 }, 0.035)
		grain:SetPoint("LEFT", p, "LEFT", 0, (i % 3) - 1)
		grain:SetPoint("RIGHT", p, "RIGHT")
		grain:SetHeight(1)
	end
end

-- Brass trim: 2px brass edges, a dark inner line, and a rivet in each corner
local function Trim(frame)
	for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local e = Tex(frame, "ARTWORK", BRASS, 1)
		e:SetPoint(pts[1])
		e:SetPoint(pts[2])
		if i <= 2 then e:SetHeight(2) else e:SetWidth(2) end
		local inner = Tex(frame, "ARTWORK", { 0, 0, 0 }, 0.6)
		local ox = (i == 3 and 2) or (i == 4 and -2) or 0
		local oy = (i == 1 and -2) or (i == 2 and 2) or 0
		inner:SetPoint(pts[1], ox, oy)
		inner:SetPoint(pts[2], ox, oy)
		if i <= 2 then inner:SetHeight(1) else inner:SetWidth(1) end
	end
	for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
		local r = Tex(frame, "OVERLAY", BRASS, 1)
		r:SetSize(7, 7)
		local x = corner:find("LEFT") and 5 or -5
		local y = corner:find("TOP") and -5 or 5
		r:SetPoint(corner, x, y)
		local shine = Tex(frame, "OVERLAY", { 1, 0.95, 0.75 }, 0.8)
		shine:SetSize(2, 2)
		shine:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
	end
end

-- Leather button with brass border
local function Button(parent, w, h, text)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	local border = Tex(b, "BACKGROUND", BRASS_DIM, 1)
	border:SetAllPoints()
	b.bg = Tex(b, "BORDER", LEATHER, 1)
	b.bg:SetPoint("TOPLEFT", 1, -1)
	b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
	local hl = Tex(b, "HIGHLIGHT", BRASS, 0.25)
	hl:SetPoint("TOPLEFT", 1, -1)
	hl:SetPoint("BOTTOMRIGHT", -1, 1)
	b.text = Label(b, FRIZ, 11, CREAM)
	b.text:SetPoint("CENTER")
	b.text:SetJustifyH("CENTER")
	b.text:SetText(text or "")
	b.border = border
	function b:SetLabel(t) self.text:SetText(t) end
	function b:SetSelected(on)
		self.border:SetVertexColor(on and BRASS[1] or BRASS_DIM[1], on and BRASS[2] or BRASS_DIM[2], on and BRASS[3] or BRASS_DIM[3])
		self.bg:SetVertexColor(on and 0.42 or LEATHER[1], on and 0.27 or LEATHER[2], on and 0.12 or LEATHER[3])
	end
	return b
end

-------------------------------------------------------------------------------
-- Key capture dialog (tackle box style)
-------------------------------------------------------------------------------
local capture
local IGNORE = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function WithMods(key)
	local mods = ""
	if IsAltKeyDown() then mods = mods .. "ALT-" end
	if IsControlKeyDown() then mods = mods .. "CTRL-" end
	if IsShiftKeyDown() then mods = mods .. "SHIFT-" end
	return mods .. key
end

local function Finish(key)
	local index = capture.index
	capture:Hide()
	if key then O:Bind(index, key) end
end

-- index defaults to 1 (the fishing key)
function O:CaptureKey(index)
	if InCombatLockdown() then return ns:Print("Keybinds can't change in combat.") end
	index = index or 1
	if not capture then
		capture = CreateFrame("Frame", "SharpHookKeyCapture", UIParent)
		capture:SetSize(380, 116)
		capture:SetPoint("CENTER", 0, 140)
		capture:SetFrameStrata("FULLSCREEN_DIALOG")
		capture:EnableMouse(true)
		capture:EnableKeyboard(true)
		if capture.SetPropagateKeyboardInput then capture:SetPropagateKeyboardInput(false) end
		Planks(capture, 116, 29)
		Trim(capture)
		capture.title = Label(capture, MORPHEUS, 18, GOLD)
		capture.title:SetPoint("TOP", 0, -16)
		capture.title:SetJustifyH("CENTER")
		capture.current = Label(capture, FRIZ, 12, CREAM)
		capture.current:SetPoint("TOP", capture.title, "BOTTOM", 0, -6)
		capture.current:SetJustifyH("CENTER")
		local s = Label(capture, FRIZ, 10, TAN)
		s:SetPoint("TOP", capture.current, "BOTTOM", 0, -8)
		s:SetWidth(350)
		s:SetJustifyH("CENTER")
		s:SetText("Shift, Ctrl and Alt combos work, so do middle and side mouse buttons.\nEscape cancels. Backspace unbinds.")
		capture:SetScript("OnKeyDown", function(self, key)
			if key == "ESCAPE" then return Finish(nil) end
			if key == "BACKSPACE" then
				local i = self.index
				self:Hide()
				return O:Bind(i, nil)
			end
			if IGNORE[key] then return end
			Finish(WithMods(key))
		end)
		capture:SetScript("OnMouseDown", function(_, button)
			local k = MOUSE[button]
			if k then Finish(WithMods(k)) end
		end)
		tinsert(UISpecialFrames, "SharpHookKeyCapture")
	end
	capture.index = index
	capture.title:SetText("Press a key for " .. O.BINDS[index].label)
	local cur = KeyLabel((O:KeysFor(index)))
	capture.current:SetText(cur and ("Current: |cffffffff" .. cur .. "|r") or "|cffb09a70Not bound yet|r")
	capture:Show()
end

-------------------------------------------------------------------------------
-- Settings data
-------------------------------------------------------------------------------
local function Get(path)
	local t = ns.db
	for part in path:gmatch("[^%.]+") do
		if type(t) ~= "table" then return nil end
		t = t[part]
	end
	return t
end

local function Set(path, value)
	local t = ns.db
	local parts = {}
	for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
	for i = 1, #parts - 1 do t = t[parts[i]] end
	t[parts[#parts]] = value
end

local CVAR_OPTIONS = { autoLoot = true, splash = true, splashMusic = true, softRange = true, enemyPlates = true, watch = true }

local function OnChanged(path)
	if CVAR_OPTIONS[path] and ns.fish.mode then
		ns.fish:ReapplySettings()
	end
	if path == "splash" then ns.fish:UpdateSplash() O:Refresh() end
	if path == "minimap.hide" and ns.hud.minimap then
		ns.hud.minimap:SetShown(not ns.db.minimap.hide)
	end
	if path == "dangerMinutes" then ns.pvp:PruneDanger() end
	if path == "dangerMap" or path == "dangerMapShow" then ns:Fire("DANGER_CHANGED") end
	if path == "hud.onlyFishing" then ns.hud.visible = nil end
	if path:find("^hud") then ns.hud:UpdateVisibility() end
	if path == "mapPins" or path == "catchPins" or path == "minimapPins" then ns:Fire("POOLS_CHANGED") end
	ns.fish.QueueRefresh()
	ns.hud:RefreshAll()
end

-- Drawers: each has a fish icon (item ID or texture) and its rows
local DRAWERS = {
	{
		key = "casting", name = "Casting", icon = D.FISHING_ICON,
		blurb = "How the fishing key and your mouse cast and reel.",
		rows = {
			{ "oneKey", "One key reel", "The fishing key reels in while your line is out." },
			{ "softRange", "Stretch interact range while fishing", "Raises the soft interact range so far casts can still be reeled with the key." },
			{ "doubleClick", "Double right-click to cast", "Double right-click open water with a pole equipped." },
		},
	},
	{
		key = "tackle", name = "Tackle Box", item = 6530,
		blurb = "Lures, gear sets, looting and sound.",
		top = "gearsets",
		rows = {
			{ "splash", "Splash boost", "With the pole equipped, sound effects run at full volume and ambience is muted." },
			{ "splashMusic", "Mute music while fishing" },
			{ "bagAlert", "Warn when general bag slots run low" },
			{ "lureAlert", "Warn when usable lures run low" },
			{ "autoLure", "Lure first", "When your pole has no lure, the next press applies your best usable lure." },
			{ "autoGear", "Swap full fishing set", "With no pole on, the key swaps in your saved fishing set." },
			{ "autoLoot", "Auto loot while fishing" },
		},
	},
	{
		key = "lookout", name = "Lookout", item = 6359,
		blurb = "The Watchtower: hostile players spotted while you fish.",
		rows = {
			{ "watch", "Watch for hostile players while fishing" },
			{ "watchSound", "Sound alerts" },
			{ "watchFlash", "Red screen edge flash" },
			{ "enemyPlates", "Show enemy nameplates while fishing", "Nameplates let the Watchtower see players before they reach you." },
			{ "watchAlways", "Watch even when not fishing", "Spotting and the Call out key work everywhere, pole or not." },
			{ "nemesisAlert", "Nemesis warnings", "Suspected attackers get a special warning when they come back. List in the journal's PvP tab." },
			{ "dangerMap", "Record the Danger Map", "Sightings, attacks and deaths leave heat where they happened. Each new report resets the timer at that spot. Shortening the timer removes older marks immediately." },
			{ "dangerMapShow", "Show danger heat on the world map", "Red marks, bigger where it's hotter." },
			{ "runAvoidDanger", "Pool Run avoids hot spots", "Very dangerous spots are only picked when nothing else is ready." },
			{ "lookoutShare", "Lookout Network: share sightings", "Guild and party members running SharpHook see the hostiles you spot." },
			{ "lookoutReceive", "Lookout Network: show their sightings", "Hostiles your guild or party spots in your zone show on your HUD and minimap." },
			{ "altTabGuard", "Alt-Tab Guard", "Flashes the WoW icon on your taskbar when a hostile targets or attacks you, your lure runs out, or your skill caps." },
		},
	},
	{
		key = "callouts", name = "Callouts", item = 6358,
		blurb = "Posting sightings to chat.",
		rows = {
			{ "callParty", "Post sightings to party or raid", "Automatic, when you're in a group." },
			{ "callGuild", "Post sightings to guild", "Automatic. Off by default so busy zones don't spam your guild." },
			{ "callStrongOnly", "Only post when they target, attack or stealth near you", "Skips plain sightings." },
			{ "callZone", "Include the zone" },
			{ "callCoords", "Include coordinates", "Your position, for example 38.2, 72.4. Needs the zone turned on." },
			{ "callColor", "Class color enemy names in callouts", "Chat strips colors from sent text, so only players running SharpHook see the color." },
			{ "callGeneral", "Call out key posts to General", "Off: posts to Local Defense. Public channels only work from your key press or a click." },
		},
	},
	{
		key = "logbook", name = "Logbook", item = 6522,
		blurb = "Alerts, the journal and what your catch is worth.",
		rows = {
			{ "summary", "Show session report after putting away the pole", "Re-equip within four seconds to skip it. Use New session to clear the totals." },
			{ "rareAlert", "Notable catch alerts" },
			{ "newFishAlert", "New journal entry alerts" },
			{ "skillAlert", "Skill up alerts" },
			{ "ahValue", "Use Auction House prices", "Uses TSM or Auctionator if installed, otherwise SharpHook's own scan. Off means vendor price." },
			{ "ahAutoScan", "Scan fish prices when the AH opens", "Only fish in your journal, at most every 30 minutes. /sh scan forces one." },
			{ "raceBest", "Race Your Best", "Your best session runs alongside you on the HUD: are you ahead of your best pace?" },
			{ "streaks", "Catch streaks", "Counts catches in a row with no getaway and no early pull." },
			{ "trophies", "Trophy Wall", "Rare catches get a dated trophy in the journal." },
			{ "trophyShots", "Screenshot trophies", "Takes a screenshot for each trophy. They go to your WoW Screenshots folder." },
		},
	},
	{
		key = "charts", name = "Charts", item = 13422,
		blurb = "Pool pins, Pool Run and sharing with your guild and party.",
		rows = {
			{ "pools", "Log pools you hover or fish from" },
			{ "mapPins", "Pool pins on the world map", "Zone and continent maps." },
			{ "catchPins", "Show all catch locations on zone maps", "Orange dots include shared catches. Clear a selected fish to return to this view." },
			{ "minimapPins", "Pool pins on the minimap" },
			{ "shareGuild", "Share data with your guild", "Channel access for pools, catch locations and Lookout reports." },
			{ "shareParty", "Share data with your party or raid" },
			{ "shareCatches", "Share where you catch each fish", "Feeds everyone's \"where do I catch this?\" map." },
		},
	},
	{
		key = "looks", name = "Looks", item = 6303,
		blurb = "The look of the HUD, Pool Run, toasts and journal.",
		top = "themes",
		rows = {
			{ "hud.onlyFishing", "Open the HUD with your pole", "Equip the pole: it opens. Put it away: it closes. Off: it stays as you leave it." },
			{ "hud.locked", "Lock the HUD in place" },
			{ "minimap.hide", "Hide the minimap button" },
		},
	},
	{
		key = "sounds", name = "Sounds", icon = D.FISHING_ICON,
		blurb = "Choose a sound for each alert. Test previews it on Master.",
	},
	{
		key = "hotkeys", name = "Hotkeys", item = 6289,
		blurb = "Click a button, then press a key. Right-click to unbind.",
		top = "binds",
	},
}

-------------------------------------------------------------------------------
-- Settings window
-------------------------------------------------------------------------------
local WIN_W, WIN_H = 680, 520
local SIDE_W = 170
local win, scroll, scrollChild
local drawerButtons, pages = {}, {}
local checks, bindButtons, themeButtons = {}, {}, {}
O.current = "casting"

local function Header(parent, text, y)
	local h = Label(parent, MORPHEUS, 17, GOLD)
	h:SetPoint("TOPLEFT", 12, y)
	h:SetText(text)
	local line = Tex(parent, "ARTWORK", BRASS, 0.55)
	line:SetHeight(1)
	line:SetPoint("LEFT", h, "RIGHT", 10, 0)
	line:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
	return y - 28
end

local function CheckRow(parent, row, y, width)
	local path, label, desc = row[1], row[2], row[3]
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(26, 26)
	cb:SetPoint("TOPLEFT", 14, y)
	local fs = Label(parent, FRIZ, 12, CREAM)
	fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
	fs:SetText(label)
	local w = fs.GetStringWidth and fs:GetStringWidth() or 200
	cb:SetHitRectInsets(0, -((w or 200) + 8), 0, 0)
	local h = 30
	if desc then
		local d = Label(parent, FRIZ, 10, TAN)
		d:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
		d:SetWidth(width - 70)
		d:SetWordWrap(true)
		d:SetText(desc)
		local dh = d.GetStringHeight and d:GetStringHeight() or 12
		h = h + math.max(12, dh or 12) + 2
	end
	cb:SetScript("OnClick", function(self)
		Set(path, self:GetChecked() and true or false)
		OnChanged(path)
	end)
	cb.path = path
	checks[#checks + 1] = cb
	return y - h
end

local function GearSetsBlock(page, y)
	local note = Label(page, FRIZ, 10, TAN)
	note:SetPoint("TOPLEFT", 16, y)
	note:SetWidth(page:GetWidth() - 32)
	note:SetWordWrap(true)
	note:SetText("Wear your fishing hat, gloves, boots and pole, then save the fishing set. Take them off and save the normal set.")
	y = y - 30
	local fish = Button(page, 180, 24, "Save fishing set")
	fish:SetPoint("TOPLEFT", 16, y)
	fish:SetScript("OnClick", function() ns.fish:SaveFishingSet() end)
	local normal = Button(page, 180, 24, "Save normal set")
	normal:SetPoint("LEFT", fish, "RIGHT", 10, 0)
	normal:SetScript("OnClick", function() ns.fish:SaveNormalSet() end)
	return y - 38
end

local function ThemesBlock(page, y)
	for i, key in ipairs(ns.skin.order) do
		local theme = ns.skin.themes[key]
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local btn = Button(page, 146, 26, theme.name)
		btn:SetPoint("TOPLEFT", 16 + col * 154, y - row * 32)
		btn:SetScript("OnClick", function()
			ns.skin:Set(key)
			O:Refresh()
		end)
		btn:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(theme.name, 1, 1, 1)
			GameTooltip:AddLine(theme.desc, 0.7, 0.75, 0.8)
			GameTooltip:Show()
		end)
		btn:SetScript("OnLeave", GameTooltip_Hide)
		btn.key = key
		themeButtons[#themeButtons + 1] = btn
	end
	y = y - 2 * 32 - 4
	local note = Label(page, FRIZ, 10, TAN)
	note:SetPoint("TOPLEFT", 16, y)
	note:SetText("Compact shows stats. Strip stays small. Full shows the original HUD.")
	return y - 26
end

local function BindsBlock(page, y)
	for i, b in ipairs(O.BINDS) do
		local label = Label(page, FRIZ, 12, CREAM)
		label:SetPoint("TOPLEFT", 16, y - 5)
		label:SetText(b.label)
		local btn = Button(page, 150, 24, "")
		btn:SetPoint("TOPLEFT", 130, y)
		btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		btn:SetScript("OnClick", function(_, mouse)
			if mouse == "RightButton" then O:Bind(i, nil) else O:CaptureKey(i) end
		end)
		local tip = Label(page, FRIZ, 10, TAN)
		tip:SetPoint("LEFT", btn, "RIGHT", 10, 0)
		tip:SetPoint("RIGHT", page, "RIGHT", -12, 0)
		tip:SetWordWrap(false)
		tip:SetText(b.tip)
		bindButtons[i] = btn
		y = y - 32
	end
	local note = Label(page, FRIZ, 10, TAN)
	note:SetPoint("TOPLEFT", 16, y - 4)
	note:SetWidth(page:GetWidth() - 32)
	note:SetWordWrap(true)
	note:SetText("These are also in the game's Key Bindings under AddOns, SharpHook.")
	return y - 30
end

-- Choices share the same saved values and refresh paths as the slash commands.
local choices = {}
local tones = { "Off", "Bell", "Chime", "Reward", "Alarm" }
local groups = {
	lookout = { { "dangerMinutes", "Red dot lifetime (min)", { 1, 5, 10, 15, 30, 60 } } },
	looks = {
		{ "hud.layout", "HUD layout", { "compact", "strip", "full" } },
		{ "hud.opacity", "Main HUD opacity", { .45,.6,.75,.85,1 } },
		{ "hud.panelAlpha", "Panel opacity", { .45,.6,.75,.85,1 } },
		{ "hud.panelScale", "Detached panel scale", { .65,.75,.85,1,1.15,1.3,1.5,1.75,2 } },
		{ "hud.scale", "HUD scale", { .5, .65, .75, .85, .9, 1, 1.1, 1.2, 1.35, 1.5, 1.75, 2 } },
	},
	tackle = {
		{ "bagLimit", "Free slot warning", { 0, 1, 2, 3, 5, 8, 10, 15, 20 } },
		{ "lureLimit", "Lure warning", { 0, 1, 2, 3, 5, 10, 15, 20 } },
		{ "preferredLure", "Preferred lure", { 0, 6529, 6530, 6811, 6532, 7307, 6533 } },
	},
	logbook = { { "idleSeconds", "Pause after (seconds)", { 30, 45, 60, 90, 120, 180, 300 } } },
	charts = { { "runRecheck", "Recheck pools (minutes)", { 1, 2, 4, 5, 8, 10, 15, 20, 30, 60, 120 } } },
	callouts = { { "callThrottle", "Repeat delay (seconds)", { 10, 30, 60, 90, 120, 180, 300, 600, 1800 } } },
	sounds = {
		{ "soundChannel", "Sound channel", { "Master", "SFX", "Music", "Ambience" } },
		{ "sounds.spotted", "Hostile sighted", tones },
		{ "sounds.threat", "Threat / nemesis", tones },
		{ "sounds.discovery", "New discovery", tones },
		{ "sounds.rare", "Notable catch", tones },
		{ "sounds.goal", "Goal or contract complete", tones },
		{ "sounds.skill", "Skill gain", tones },
		{ "sounds.bags", "Bag space", tones },
		{ "sounds.lures", "Lure supply", tones },
		{ "sounds.expired", "Lure expired", tones },
	},
}

local function Choice(page, y, row)
	local path, label, values = unpack(row)
	local title = Label(page, FRIZ, 12, CREAM)
	title:SetPoint("TOPLEFT", 18, y - 6)
	title:SetText(label)
	local lure = path == "preferredLure"
	local function Read()
		if lure then return ns.cdb.preferredLure or 0 end
		return Get(path)
	end
	local b = Button(page, 180, 26, "")
	b:SetPoint("TOPLEFT", 188, y)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local function Update()
		local value = Read()
		if lure then value = value == 0 and "Automatic" or ns.api.ItemInfo(value) or ("Item " .. value) end
		b:SetLabel(tostring(value))
	end
	choices[#choices+1] = Update
	local function Step(reverse)
		local i, current = 0, Read()
		for k,v in ipairs(values) do if v == current then i = k break end end
		local value = values[(i + (reverse and -2 or 0)) % #values + 1]
		if lure then
			ns.cdb.preferredLure = value ~= 0 and value or nil
		else
			Set(path,value)
		end
		if path == "bagLimit" or path == "lureLimit" then ns.supplies:Scan() end
		OnChanged(path)
		Update()
	end
	b:SetScript("OnClick",function(_, mouse) Step(mouse == "RightButton") end)
	local nextButton = Button(page, 58, 26, values == tones and "Test" or "Next")
	nextButton:SetPoint("LEFT",b,"RIGHT",5,0)
	nextButton:SetScript("OnClick",function()
		if values == tones then ns.Play(path:sub(8), 8960, true) else Step(false) end
	end)
	return y - 34
end

local function ExtraControls(page, y, key)
	if groups[key] then
		local hint = Label(page, FRIZ, 10, TAN)
		hint:SetPoint("TOPLEFT",18,y)
		hint:SetText("Click a value to advance. Right-click to go back.")
		y = y - 18
		for _, row in ipairs(groups[key]) do y = Choice(page, y, row) end
	end
	if key == "looks" then
		local reset = Button(page,178,24,"Dock all panels")
		reset:SetPoint("TOPLEFT",18,y)
		reset:SetScript("OnClick",function() ns.panels:Reset() end)
		y = y - 32
	elseif key == "lookout" then
		local t = Label(page, FRIZ, 12, CREAM)
		t:SetPoint("TOPLEFT",18,y-6)
		t:SetText("Bail-out mount")
		local edit = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
		edit:SetSize(172,24)
		edit:SetPoint("TOPLEFT",192,y)
		edit:SetMaxLetters(70)
		edit:SetAutoFocus(false)
		local function Reset()
			edit:SetText(ns.cdb.bailMount or "auto")
			edit:ClearFocus()
		end
		local function Apply()
			local name = edit:GetText():match("^%s*(.-)%s*$")
			if name:find("[%c/;]") then return Reset() end
			ns.cdb.bailMount = name ~= "" and name:lower() ~= "auto" and name or nil
			ns:AfterCombat("mountChoice",function() ns.pvp:RefreshBail() end)
			Reset()
		end
		edit:SetScript("OnEscapePressed",Reset)
		edit:SetScript("OnEnterPressed",Apply)
		page:HookScript("OnShow",Reset)
		local apply = Button(page,58,26,"Save")
		apply:SetPoint("LEFT",edit,"RIGHT",8,0)
		apply:SetScript("OnClick",Apply)
		y = y - 36
	elseif key == "logbook" then
		local report = Button(page,160,26,"Session report")
		report:SetPoint("TOPLEFT",18,y)
		report:SetScript("OnClick",function() ns.supplies:Report() end)
		local scan = Button(page,160,26,"Scan prices at AH")
		scan:SetPoint("LEFT",report,"RIGHT",8,0)
		scan:SetScript("OnClick",function() ns.prices:Scan(true) end)
		y = y - 36
	end
	return y
end


local function SplashSlider(page, y)
	local label = Label(page, FRIZ, 12, CREAM)
	label:SetPoint("TOPLEFT", 18, y - 4)
	label:SetText("Splash volume")
	local pct = Label(page, FRIZ, 12, GOLD)
	pct:SetPoint("TOPLEFT", 325, y - 4)
	local slider = CreateFrame("Slider", "SharpHookSplashVolume", page)
	slider:SetPoint("TOPLEFT", 128, y)
	slider:SetSize(186, 22)
	slider:SetOrientation("HORIZONTAL")
	slider:SetMinMaxValues(0, 100)
	slider:SetValueStep(1)
	if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
	local rail = Tex(slider, "BACKGROUND", BRASS_DIM, .75)
	rail:SetPoint("LEFT", 0, 0)
	rail:SetSize(186, 5)
	local fill = Tex(slider, "ARTWORK", GOLD, .9)
	fill:SetPoint("LEFT", 0, 0)
	fill:SetHeight(5)
	local knob = Tex(slider, "OVERLAY", CREAM, 1)
	knob:SetSize(10, 18)
	slider:SetThumbTexture(knob)
	local reset = Button(page, 66, 24, "Auto")
	reset:SetPoint("TOPLEFT", 373, y)
	local hint = Label(page, FRIZ, 10, TAN)
	hint:SetPoint("TOPLEFT", 18, y - 29)
	hint:SetWidth(page:GetWidth()-38)
	hint:SetWordWrap(true)
	local syncing = false
	local function Paint(value)
		pct:SetText(value .. "%")
		fill:SetWidth(math.max(1,186 * value/100))
		fill:SetShown(value > 0)
		local mode = ns.db.splashVolume == nil and "Auto follows your normal volume." or "Auto restores your usual level."
		hint:SetText("Sets Master for all game sounds during a cast. " .. mode)
	end
	local function Update()
		syncing = true
		local value = ns.fish:SplashPercent()
		slider:SetValue(value)
		slider:EnableMouse(ns.db.splash)
		slider:SetAlpha(ns.db.splash and 1 or .4)
		Paint(value)
		syncing = false
	end
	choices[#choices+1] = Update
	slider:SetScript("OnValueChanged", function(_, value)
		if syncing or not ns.db.splash then return end
		ns.db.splashVolume = math.floor(value+.5)
		Paint(ns.db.splashVolume)
		ns.fish:UpdateSplash()
	end)
	reset:SetScript("OnClick", function()
		ns.db.splashVolume = nil
		ns.fish:UpdateSplash()
		Update()
	end)
	return y - 62
end

local function BuildPage(drawer)
	local page = CreateFrame("Frame", nil, scrollChild)
	page:SetPoint("TOPLEFT")
	page:SetWidth(scrollChild:GetWidth())
	local y = -10
	y = Header(page, drawer.name, y)
	local blurb = Label(page, FRIZ, 11, TAN)
	blurb:SetPoint("TOPLEFT", 14, y + 6)
	blurb:SetText(drawer.blurb or "")
	y = y - 18
	if drawer.top == "gearsets" then y = GearSetsBlock(page, y)
	elseif drawer.top == "themes" then y = ThemesBlock(page, y)
	elseif drawer.top == "binds" then y = BindsBlock(page, y) end
	if drawer.key ~= "tackle" then y = ExtraControls(page, y, drawer.key) end
	for _, row in ipairs(drawer.rows or {}) do
		y = CheckRow(page, row, y, page:GetWidth())
		if row[1] == "splash" then y = SplashSlider(page, y) end
	end
	if drawer.key == "tackle" then y = ExtraControls(page, y, drawer.key) end
	page.height = -y + 16
	page:SetHeight(page.height)
	page:Hide()
	return page
end

function O:Select(key)
	O.current = key
	for _, b in ipairs(drawerButtons) do
		local on = b.key == key
		b.sel:SetShown(on)
		b.bar:SetShown(on)
		b.text:SetTextColor(on and GOLD[1] or CREAM[1], on and GOLD[2] or CREAM[2], on and GOLD[3] or CREAM[3])
	end
	for k, page in pairs(pages) do page:SetShown(k == key) end
	if pages[key] then
		scrollChild:SetHeight(math.max(1, pages[key].height or 1))
		scroll:SetVerticalScroll(0)
	end
	self:Refresh()
end

local function BuildWindow()
	win = CreateFrame("Frame", "SharpHookSettings", UIParent)
	win:SetSize(WIN_W, WIN_H)
	win:SetPoint("CENTER")
	win:SetFrameStrata("DIALOG")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	tinsert(UISpecialFrames, "SharpHookSettings")
	Planks(win, WIN_H, 32)
	Trim(win)

	-- Header: the tackle box lid
	local icon = win:CreateTexture(nil, "ARTWORK")
	icon:SetSize(34, 34)
	icon:SetPoint("TOPLEFT", 18, -14)
	icon:SetTexture(D.FISHING_ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local iconRing = Tex(win, "BORDER", BRASS, 1)
	iconRing:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
	iconRing:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
	local title = Label(win, MORPHEUS, 26, GOLD)
	title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, 2)
	title:SetText("SharpHook")
	local sub = Label(win, MORPHEUS, 13, TAN)
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 2, -1)
	sub:SetText("Angler's Tackle Box")
	local ver = Label(win, FRIZ, 10, TAN)
	ver:SetPoint("TOPRIGHT", -46, -20)
	ver:SetText("v" .. ns.version)
	local lidLine = Tex(win, "ARTWORK", BRASS, 0.8)
	lidLine:SetHeight(2)
	lidLine:SetPoint("TOPLEFT", 10, -60)
	lidLine:SetPoint("TOPRIGHT", -10, -60)

	local close = Button(win, 24, 24, "X")
	close:SetPoint("TOPRIGHT", -14, -14)
	close.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
	close:SetScript("OnClick", function() win:Hide() end)

	-- Drawers (left)
	local side = CreateFrame("Frame", nil, win)
	side:SetPoint("TOPLEFT", 12, -66)
	side:SetPoint("BOTTOMLEFT", 12, 12)
	side:SetWidth(SIDE_W)
	Planks(side, WIN_H - 78, 40, true)
	local sideEdge = Tex(side, "ARTWORK", BRASS, 0.6)
	sideEdge:SetWidth(1)
	sideEdge:SetPoint("TOPRIGHT")
	sideEdge:SetPoint("BOTTOMRIGHT")
	for i, d in ipairs(DRAWERS) do
		local b = CreateFrame("Button", nil, side)
		b:SetSize(SIDE_W - 1, 40)
		b:SetPoint("TOPLEFT", 0, -(i - 1) * 42 - 4)
		b.sel = Tex(b, "BACKGROUND", BRASS, 0.18)
		b.sel:SetAllPoints()
		b.bar = Tex(b, "ARTWORK", BRASS, 1)
		b.bar:SetWidth(3)
		b.bar:SetPoint("TOPLEFT")
		b.bar:SetPoint("BOTTOMLEFT")
		local hl = Tex(b, "HIGHLIGHT", BRASS, 0.1)
		hl:SetAllPoints()
		local ic = b:CreateTexture(nil, "ARTWORK")
		ic:SetSize(26, 26)
		ic:SetPoint("LEFT", 12, 0)
		ic:SetTexture(d.item and api.ItemIcon(d.item) or d.icon)
		ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local ring = Tex(b, "BORDER", BRASS_DIM, 1)
		ring:SetPoint("TOPLEFT", ic, "TOPLEFT", -1, 1)
		ring:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 1, -1)
		b.text = Label(b, MORPHEUS, 15, CREAM)
		b.text:SetPoint("LEFT", ic, "RIGHT", 10, 0)
		b.text:SetText(d.name)
		b.key = d.key
		b:SetScript("OnClick", function() O:Select(d.key) end)
		drawerButtons[i] = b
	end

	-- Page area (right)
	local area = CreateFrame("Frame", nil, win)
	area:SetPoint("TOPLEFT", side, "TOPRIGHT", 8, 0)
	area:SetPoint("BOTTOMRIGHT", -12, 12)
	local shade = Tex(area, "BACKGROUND", { 0, 0, 0 }, 0.22)
	shade:SetAllPoints()
	scroll = CreateFrame("ScrollFrame", "SharpHookSettingsScroll", area, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 4, -4)
	scroll:SetPoint("BOTTOMRIGHT", -26, 4)
	scrollChild = CreateFrame("Frame", nil, scroll)
	scrollChild:SetSize(WIN_W - SIDE_W - 12 - 8 - 12 - 30, 1)
	scroll:SetScrollChild(scrollChild)

	for _, d in ipairs(DRAWERS) do pages[d.key] = BuildPage(d) end
	win:SetScript("OnShow", function() O:Refresh() end)
	win:Hide()
end

function O:Refresh()
	if not win then return end
	for _, update in ipairs(choices) do update() end
	for _, cb in ipairs(checks) do cb:SetChecked(Get(cb.path) and true or false) end
	for i, btn in ipairs(bindButtons) do
		local key = KeyLabel((O:KeysFor(i)))
		btn:SetLabel(key and ("|cffffffff" .. key .. "|r") or "|cffe08850Not bound|r")
	end
	local _, current = ns.skin:Current()
	for _, btn in ipairs(themeButtons) do btn:SetSelected(btn.key == current) end
end
O.RefreshPanel = O.Refresh

function O:Open(drawer)
	if not win then BuildWindow() end
	win:Show()
	if win.Raise then win:Raise() end
	self:Select(drawer or O.current or "casting")
end

function O:Toggle()
	if win and win:IsShown() then win:Hide() else self:Open() end
end

-------------------------------------------------------------------------------
-- Blizzard Interface Options page: just a doorway to the tackle box
-------------------------------------------------------------------------------
local stub = CreateFrame("Frame")
stub.name = "SharpHook"

local function BuildStub()
	local t = stub:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	t:SetPoint("TOPLEFT", 16, -16)
	t:SetText("|cff33ccffSharp|rHook")
	local s = stub:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
	s:SetText("SharpHook's settings have their own window.")
	local b = CreateFrame("Button", nil, stub, "UIPanelButtonTemplate")
	b:SetSize(220, 28)
	b:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, -14)
	b:SetText("Open SharpHook Settings")
	b:SetScript("OnClick", function() O:Open() end)
	local h = stub:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	h:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -10)
	h:SetText("Also: /sh options, the HUD's Options button, or right-click the minimap button.")
end

ns:Listen("LOGIN", function()
	BuildStub()
	if Settings and Settings.RegisterCanvasLayoutCategory then
		local cat = Settings.RegisterCanvasLayoutCategory(stub, "SharpHook")
		Settings.RegisterAddOnCategory(cat)
		O.category = cat
	elseif InterfaceOptions_AddCategory then
		InterfaceOptions_AddCategory(stub)
	end
end)

ns:Listen("KEY_CHANGED", function() if win and win:IsShown() then O:Refresh() end end)
ns:Listen("THEME", function() if win and win:IsShown() then O:Refresh() end end)

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------
local HELP = {
	"|cffffffff/sh splash [0-100 or auto]|r adjust cast volume",
	"|cffffffff/sh spots|r show saved pools and catch locations",
	"|cffffffff/sh mapcheck|r count saved fishing locations",
	"|cffffffff/sh keycheck|r show active fishing bindings",
	"|cffffffff/sh fixkey|r release temporary fishing overrides without rebinding",
	"|cffffffff/sh guide|r encyclopedia and collection",
	"|cffffffff/sh goals|r contracts and achievements",
	"|cffffffff/sh goal|r catch, minutes, value, skill or item + amount (then item ID)",
	"|cffffffff/sh dock|r return all panels to Compact",
	"|cffffffff/sh layout compact|r, strip or full",
	"|cffffffff/sh summary|r fishing report",
	"|cffffffff/sh fish|r search catches",
	"|cffffffff/sh sounds|r choose alert sounds",
	"|cffffffff/sh|r toggle the HUD",
	"|cffffffff/sh options|r settings window",
	"|cffffffff/sh key|r set your fishing key",
	"|cffffffff/sh keys|r all keybinds",
	"|cffffffff/sh journal|r catch journal",
	"|cffffffff/sh theme [name]|r switch look: Sharp, Classic, Old Fashioned, New Wave, Minimal, Deep Sea",
	"|cffffffff/sh run|r start or stop Pool Run",
	"|cffffffff/sh nemesis|r your Nemesis List",
	"|cffffffff/sh plan|r Trip Planner and Lure Coach",
	"|cffffffff/sh trophies|r your Trophy Wall",
	"|cffffffff/sh bailmount <name|auto>|r mount the Bail-out key uses",
	"|cffffffff/sh recheck <minutes>|r how long before Pool Run rechecks a spot",
	"|cffffffff/sh map|r open the map with your pool pins",
	"|cffffffff/sh callout|r post the last hostile to Local Defense (or General)",
	"|cffffffff/sh callgap <seconds>|r how long before the same player is posted again",
	"|cffffffff/sh gear|r swap fishing / normal gear",
	"|cffffffff/sh savefish|r / |cffffffffsavenormal|r save gear sets",
	"|cffffffff/sh lure <itemID|auto>|r preferred lure",
	"|cffffffff/sh scale <0.5-2>|r HUD scale",
	"|cffffffff/sh lock|r / |cffffffffunlock|r HUD",
	"|cffffffff/sh reset|r new session",
	"|cffffffff/sh scan|r price your fish at the open Auction House",
	"|cffffffff/sh prices [itemID]|r show where each fish's price comes from",
}

SLASH_SHARPHOOK1 = "/sharphook"
SLASH_SHARPHOOK2 = "/sh"
SlashCmdList.SHARPHOOK = function(msg)
	local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
	if cmd == "" then
		ns.hud:Toggle()
	elseif cmd == "guide" or cmd == "collection" or cmd == "encyclopedia" then
		ns.guide.selected=nil
		ns.journal:Show("guide",true)
	elseif cmd == "goals" or cmd == "contracts" or cmd == "achievements" then
		ns.journal:Show("goals")
	elseif cmd == "goal" then
		ns.goals:Command(arg)
	elseif cmd == "dock" then
		ns.db.hud.layout = "compact"
		ns.panels:Reset()
		ns.hud:UpdateVisibility()
		O:Refresh()
	elseif cmd == "layout" then
		if arg == "strip" or arg == "compact" or arg == "full" then
			ns.db.hud.layout = arg
			ns.hud:UpdateVisibility()
			O:Refresh()
		else O:Open("looks") end
	elseif cmd == "summary" or cmd == "report" then
		ns.supplies:Report()
	elseif cmd == "fish" then
		ns.journal:Show("fish")
	elseif cmd == "splash" then
		if arg == "" then return O:Open("tackle") end
		local level = tonumber(arg)
		if arg == "auto" then
			ns.db.splashVolume = nil
		elseif level and level >= 0 and level <= 100 and level%1 == 0 then
			ns.db.splashVolume = level
		else
			return ns:Print("Use /sh splash 0-100 or /sh splash auto.")
		end
		ns.fish:UpdateSplash()
		O:Refresh()
		ns:Print("Cast Master volume: " .. (level and (level .. "%") or "Auto") ..
			(ns.db.splash and "" or " (enable Splash boost in Tackle Box)"))
	elseif cmd == "sounds" then
		O:Open("sounds")
	elseif cmd == "fixkey" then
		ns.fish:ResetFishingKey()
	elseif cmd == "keycheck" then
		ns.fish:KeyCheck()
	elseif cmd == "key" then
		O:CaptureKey(1)
	elseif cmd == "keys" or cmd == "binds" then
		O:Open("hotkeys")
	elseif cmd == "theme" or cmd == "look" then
		local ok, name
		if arg ~= "" then ok, name = ns.skin:Set(arg) else ok, name = ns.skin:Cycle() end
		if ok then
			ns:Print("Look: |cffffffff" .. name .. "|r")
		else
			ns:Print("Unknown look. Pick one: Sharp, Classic, Old Fashioned, New Wave, Minimal, Deep Sea.")
		end
		O:Refresh()
	elseif cmd == "debugclick" then
		ns.db.debugClick = not ns.db.debugClick
		ns:Print("Double-click debug " .. (ns.db.debugClick and "ON: right-click open water and watch chat." or "off."))
	elseif cmd == "callout" then
		ns.callout:CallOut()
	elseif cmd == "callgap" then
		local n = tonumber(arg)
		if n and n >= 10 and n <= 1800 then
			ns.db.callThrottle = n
			ns:Print("Same player is posted again after " .. n .. " seconds.")
		else
			ns:Print("Callout gap is " .. (ns.db.callThrottle or 120) .. " seconds. Use /sh callgap <10 to 1800>.")
		end
	elseif cmd == "nemesis" or cmd == "pvp" then
		ns.journal:Show("pvp")
	elseif cmd == "plan" or cmd == "planner" or cmd == "coach" then
		ns.journal:Show("plan")
	elseif cmd == "trophies" or cmd == "trophy" then
		ns.journal:Show("trophies")
	elseif cmd == "bailmount" then
		local raw = (msg or ""):match("^%s*%S+%s+(.-)%s*$")
		if not raw or raw == "" or raw:lower() == "auto" then
			ns.cdb.bailMount = nil
			ns:Print("Bail-out mount: automatic.")
		else
			ns.cdb.bailMount = raw
			ns:Print("Bail-out mount: |cffffffff" .. raw .. "|r")
		end
		ns.pvp:RefreshBail()
	elseif cmd == "run" then
		ns.run:Toggle()
	elseif cmd == "recheck" then
		local n = tonumber(arg)
		if n and n >= 1 and n <= 120 then
			ns.db.runRecheck = n
			ns:Print("Pool Run rechecks spots after " .. n .. " minutes.")
		else
			ns:Print("Pool Run recheck is " .. (ns.db.runRecheck or 8) .. " minutes. Use /sh recheck <1 to 120>.")
		end
	elseif cmd == "mapcheck" then
		ns.map:SpotCheck()
	elseif cmd == "spots" then
		ns.map:ShowSpots()
	elseif cmd == "map" then
		ns.map:OpenMapHere()
	elseif cmd == "journal" or cmd == "j" then
		SharpHook_ToggleJournal()
	elseif cmd == "gear" then
		ns.fish:ToggleGear()
	elseif cmd == "savefish" then
		ns.fish:SaveFishingSet()
	elseif cmd == "savenormal" then
		ns.fish:SaveNormalSet()
	elseif cmd == "lure" then
		local id = tonumber(arg)
		if id and D.lures[id] then
			ns.cdb.preferredLure = id
			ns:Print("Preferred lure set.")
		else
			ns.cdb.preferredLure = nil
			ns:Print("Lure choice: automatic (best usable).")
		end
		ns.fish.QueueRefresh()
	elseif cmd == "scale" then
		local n = tonumber(arg)
		if n and n >= 0.5 and n <= 2 then
			ns.db.hud.scale = n
			ns.hud:ApplyPosition()
		end
	elseif cmd == "lock" or cmd == "unlock" then
		ns.db.hud.locked = cmd == "lock"
		ns:Print("HUD " .. cmd .. "ed.")
		O:Refresh()
	elseif cmd == "scan" then
		ns.prices:Scan(true)
	elseif cmd == "prices" or cmd == "price" then
		ns.prices:Diagnose(tonumber(arg) or (arg and tonumber(arg:match("item:(%d+)"))))
	elseif cmd == "reset" then
		ns.tracker:ResetSession()
	elseif cmd == "options" or cmd == "config" or cmd == "settings" then
		O:Open()
	else
		ns:Print("commands:")
		for _, line in ipairs(HELP) do print("   " .. line) end
	end
end
