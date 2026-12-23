-- SharpHook: Themes
-- Six looks for the HUD, Pool Run arrow, toasts and journal. Frames register
-- their pieces here (panel, fonts, bars, rows, buttons, accents) and the
-- current theme is painted over them; switching themes repaints everything live.
--
-- Every theme keeps a dark background on purpose: the HUD's values use colored
-- text (green catches, gold value, red warnings) that needs a dark backdrop.

local _, ns = ...
local S = {}
ns.skin = S

local FLAT = "Interface\\Buttons\\WHITE8x8"
local BAR_SHINY = "Interface\\TargetingFrame\\UI-StatusBar"
local FRIZ = "Fonts\\FRIZQT__.TTF"
local MORPHEUS = "Fonts\\MORPHEUS.TTF"
local ARIALN = "Fonts\\ARIALN.TTF"

-- Display order in the options picker
S.order = { "sharp", "classic", "oldfashioned", "newwave", "minimal", "deepsea" }

S.themes = {
	sharp = {
		name = "Sharp", desc = "Dark glass, cyan accent",
		bg = { 0.04, 0.06, 0.09, 0.9 }, edge = { 1, 1, 1, 0.08 },
		accent = { 0.2, 0.8, 1 }, accentLine = true,
		row = { 1, 1, 1, 0.04 }, button = { 1, 1, 1, 0.06 }, hover = { 0.2, 0.8, 1, 0.2 },
		barTex = FLAT, barBg = { 1, 1, 1, 0.07 }, skill = { 0.25, 0.75, 1 }, timer = { 0.2, 0.8, 1 },
		title = "|cff33ccffSharp|r|cffffffffHook|r",
	},
	classic = {
		name = "Classic", desc = "Blizzard dialog frame, gold trim",
		backdrop = {
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true, tileSize = 32, edgeSize = 20,
			insets = { left = 5, right = 5, top = 5, bottom = 5 },
		},
		bdColor = { 1, 1, 1, 1 }, bdBorder = { 1, 1, 1, 1 },
		accent = { 1, 0.82, 0 }, accentLine = false,
		row = { 0, 0, 0, 0.35 }, button = { 0.45, 0.08, 0.06, 0.9 }, hover = { 1, 0.82, 0, 0.25 },
		barTex = BAR_SHINY, barBg = { 0, 0, 0, 0.5 }, skill = { 0, 0.55, 1 }, timer = { 1, 0.7, 0 },
		font = FRIZ, titleFont = FRIZ, titleSize = 13,
		title = "|cffffd100SharpHook|r",
	},
	oldfashioned = {
		name = "Old Fashioned", desc = "Leather and brass, storybook lettering",
		backdrop = {
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		},
		bdColor = { 0.2, 0.12, 0.06, 0.97 }, bdBorder = { 0.85, 0.65, 0.3, 1 },
		accent = { 0.85, 0.65, 0.3 }, accentLine = false,
		row = { 0.45, 0.3, 0.15, 0.25 }, button = { 0.35, 0.22, 0.1, 0.9 }, hover = { 0.85, 0.65, 0.3, 0.3 },
		barTex = BAR_SHINY, barBg = { 0, 0, 0, 0.4 }, skill = { 0.78, 0.56, 0.2 }, timer = { 0.85, 0.65, 0.3 },
		titleFont = MORPHEUS, titleSize = 17,
		title = "|cffe6c27aSharpHook|r",
	},
	newwave = {
		name = "New Wave", desc = "Synthwave neon on deep purple",
		bg = { 0.07, 0.02, 0.13, 0.93 }, edge = { 1, 0.25, 0.85, 0.6 },
		accent = { 1, 0.25, 0.85 }, accentLine = true,
		row = { 0.35, 0.1, 0.6, 0.25 }, button = { 0.3, 0.05, 0.45, 0.8 }, hover = { 0.2, 0.95, 1, 0.3 },
		barTex = FLAT, barBg = { 1, 1, 1, 0.08 }, skill = { 1, 0.25, 0.85 }, timer = { 0.2, 0.95, 1 },
		font = ARIALN, titleFont = ARIALN, titleSize = 15,
		title = "|cffff40d9Sharp|r|cff33f2ffHook|r",
	},
	minimal = {
		name = "Minimal", desc = "No frame, just outlined text",
		bg = { 0, 0, 0, 0.3 }, edge = { 0, 0, 0, 0 },
		accent = { 1, 1, 1 }, accentLine = false,
		row = { 0, 0, 0, 0 }, button = { 0, 0, 0, 0.35 }, hover = { 1, 1, 1, 0.15 },
		barTex = FLAT, barBg = { 0, 0, 0, 0.45 }, skill = { 0.9, 0.9, 0.9 }, timer = { 1, 1, 1 },
		outline = true,
		title = "|cffffffffSharpHook|r",
	},
	deepsea = {
		name = "Deep Sea", desc = "Navy water, aqua glow",
		bg = { 0.01, 0.07, 0.15, 0.93 }, edge = { 0.2, 0.9, 0.8, 0.35 },
		accent = { 0.2, 1, 0.8 }, accentLine = true,
		row = { 0.1, 0.4, 0.5, 0.15 }, button = { 0.05, 0.25, 0.35, 0.8 }, hover = { 0.2, 1, 0.8, 0.25 },
		barTex = FLAT, barBg = { 1, 1, 1, 0.06 }, skill = { 0.15, 0.8, 0.75 }, timer = { 0.2, 1, 0.8 },
		title = "|cff33ffccSharp|r|cffcfe8ffHook|r",
	},
}

-- Clients whose built in Latin fonts lack their alphabet keep the game font
local KEEP_GAME_FONT = { koKR = true, zhCN = true, zhTW = true, ruRU = true }
local keepFont = GetLocale and KEEP_GAME_FONT[GetLocale()] or false

function S:Current()
	local key = ns.db and ns.db.theme
	return self.themes[key] or self.themes.sharp, (self.themes[key] and key) or "sharp"
end

-------------------------------------------------------------------------------
-- Registry
-------------------------------------------------------------------------------
local panels, fonts, bars, rows, buttons, accents, titles = {}, {}, {}, {}, {}, {}, {}

-- A frame's background: flat bg texture + 1px edge textures, or a Blizzard
-- style backdrop for themes that use one. accent is the thin top line.
function S:Panel(frame, bg, edges, accent)
	table.insert(panels, { f = frame, bg = bg, edges = edges or {}, accent = accent })
	self:PaintPanel(panels[#panels])
end

function S:Font(fs, size, flags, kind)
	fs.skinSize, fs.skinFlags, fs.skinKind = size or 11, flags or "", kind or "body"
	table.insert(fonts, fs)
	self:PaintFont(fs)
end

function S:Bar(bar, kind)
	bar.skinKind = kind
	table.insert(bars, bar)
	self:PaintBar(bar)
end

function S:Row(tex)
	table.insert(rows, tex)
	self:PaintRow(tex)
end

function S:Button(bg, hover)
	table.insert(buttons, { bg = bg, hover = hover })
	self:PaintButton(buttons[#buttons])
end

function S:Accent(tex, alpha)
	table.insert(accents, { t = tex, a = alpha or 1 })
	local t = self:Current()
	tex:SetVertexColor(t.accent[1], t.accent[2], t.accent[3], alpha or 1)
end

function S:Title(fs)
	table.insert(titles, fs)
	fs:SetText((self:Current()).title)
end

-------------------------------------------------------------------------------
-- Painting
-------------------------------------------------------------------------------
local function EnsureBackdrop(f)
	if f.SetBackdrop then return true end
	if BackdropTemplateMixin and Mixin then
		Mixin(f, BackdropTemplateMixin)
		if f.OnBackdropSizeChanged then f:HookScript("OnSizeChanged", f.OnBackdropSizeChanged) end
		return f.SetBackdrop ~= nil
	end
	return false
end

function S:PaintPanel(p)
	local t = self:Current()
	local usedBackdrop = false
	if t.backdrop and EnsureBackdrop(p.f) then
		local ok = pcall(p.f.SetBackdrop, p.f, t.backdrop)
		if ok then
			usedBackdrop = true
			p.f:SetBackdropColor(unpack(t.bdColor))
			p.f:SetBackdropBorderColor(unpack(t.bdBorder))
		end
	elseif p.f.SetBackdrop then
		pcall(p.f.SetBackdrop, p.f, nil)
	end
	if usedBackdrop then
		if p.bg then p.bg:Hide() end
		for _, e in ipairs(p.edges) do e:Hide() end
	else
		local bg = t.bg or { 0.04, 0.06, 0.09, 0.9 }
		local edge = t.edge or { 1, 1, 1, 0.08 }
		if p.bg then p.bg:Show() p.bg:SetVertexColor(bg[1], bg[2], bg[3], bg[4]) end
		for _, e in ipairs(p.edges) do e:Show() e:SetVertexColor(edge[1], edge[2], edge[3], edge[4]) end
	end
	if p.accent then
		p.accent:SetShown(t.accentLine and true or false)
		p.accent:SetVertexColor(t.accent[1], t.accent[2], t.accent[3], 0.9)
	end
end

function S:PaintFont(fs)
	local t = self:Current()
	local isTitle = fs.skinKind == "title"
	local face = (isTitle and t.titleFont) or t.font or STANDARD_TEXT_FONT
	if keepFont then face = STANDARD_TEXT_FONT end
	local size = (isTitle and t.titleSize) or fs.skinSize
	local flags = t.outline and "OUTLINE" or fs.skinFlags
	local ok = pcall(fs.SetFont, fs, face, size, flags)
	-- a font file the client lacks leaves no font set: fall back to the game font
	if not ok or not fs:GetFont() then
		fs:SetFont(STANDARD_TEXT_FONT, size, flags)
	end
end

function S:PaintBar(bar)
	local t = self:Current()
	bar:SetStatusBarTexture(t.barTex or FLAT)
	if bar.bg then
		local c = t.barBg
		bar.bg:SetTexture(FLAT)
		bar.bg:SetVertexColor(c[1], c[2], c[3], c[4])
	end
	-- the lure bar's color changes with time left, so only its texture is themed
	local col = (bar.skinKind == "skill" and t.skill) or (bar.skinKind == "timer" and t.timer)
	if col then bar:SetStatusBarColor(col[1], col[2], col[3], 0.95) end
end

function S:PaintRow(tex)
	local c = self:Current().row
	tex:SetVertexColor(c[1], c[2], c[3], c[4])
end

function S:PaintButton(b)
	local t = self:Current()
	if b.bg then b.bg:SetVertexColor(t.button[1], t.button[2], t.button[3], t.button[4]) end
	if b.hover then b.hover:SetVertexColor(t.hover[1], t.hover[2], t.hover[3], t.hover[4]) end
end

function S:PaintAll()
	local t = self:Current()
	for _, p in ipairs(panels) do self:PaintPanel(p) end
	for _, fs in ipairs(fonts) do self:PaintFont(fs) end
	for _, b in ipairs(bars) do self:PaintBar(b) end
	for _, r in ipairs(rows) do self:PaintRow(r) end
	for _, b in ipairs(buttons) do self:PaintButton(b) end
	for _, a in ipairs(accents) do a.t:SetVertexColor(t.accent[1], t.accent[2], t.accent[3], a.a) end
	for _, fs in ipairs(titles) do fs:SetText(t.title) end
	ns:Fire("THEME")
end

-- Switch theme by key or display name (case and spaces ignored)
function S:Set(which)
	if type(which) ~= "string" then return false end
	local want = which:lower():gsub("[%s_%-]", "")
	for _, key in ipairs(self.order) do
		local name = self.themes[key].name:lower():gsub("[%s_%-]", "")
		if want == key or want == name then
			ns.db.theme = key
			self:PaintAll()
			return true, self.themes[key].name
		end
	end
	return false
end

function S:Cycle()
	local _, cur = self:Current()
	for i, key in ipairs(self.order) do
		if key == cur then
			local nextKey = self.order[i % #self.order + 1]
			return self:Set(nextKey)
		end
	end
	return self:Set("sharp")
end
