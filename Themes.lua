-- Etiquette: visual themes. "modern" is the flat look drawn from the addon's
-- own media; "classic" recreates the game's default loot roll window.
local _, ns = ...
local C, STYLE = ns.C, ns.STYLE

local function Copy(c)
	return { c[1], c[2], c[3], c[4] }
end

-- The palette in Core.lua is the modern theme. Snapshot it before any theme
-- recolours those tables in place.
local MODERN_COLORS, MODERN_STYLES = {}, {}
for k, c in pairs(C) do MODERN_COLORS[k] = Copy(c) end
for k, s in pairs(STYLE) do
	MODERN_STYLES[k] = { fill = Copy(s.fill), border = Copy(s.border), fg = Copy(s.fg) }
end

local GOLD_TEXT = { 1.00, 0.82, 0.00 }
local ROLES = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local TOOLTIP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 12,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

ns.THEMES = {
	modern = {
		label = "Modern",
		layout = "modern",
		font = "Fonts\\ARIALN.TTF", fontScale = 1,
		shadow = { 0.5, 0, -1 },      -- alpha, x, y
		tintIcons = true,
		icons = { transmog = ns.MEDIA .. "coins" },
	},
	-- The game's own group loot roll window (Blizzard's GroupLootFrame toast),
	-- with Etiquette's party list in a tooltip-style strip underneath.
	classic = {
		label = "Classic",
		layout = "toast",
		font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fontScale = 0.86,
		fontSizes = { title = 12, count = 12, timer = 10, plan = 10, name = 11, roll = 10,
		              chip = 11, empty = 11, dots = 12, mover = 10 },
		shadow = { 1, 1, -1 },
		tintIcons = false,
		statusBar = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
		backdrops = {
			panel = false, button = false, badge = false, portrait = false, item = false, check = false,
			strip = TOOLTIP, control = TOOLTIP,
		},
		icons = {
			dice     = { atlas = "lootroll-toast-icon-need-up" },
			coins    = { atlas = "lootroll-toast-icon-greed-up" },
			transmog = { atlas = "lootroll-toast-icon-transmog-up" },
			pass     = { atlas = "lootroll-toast-icon-pass-up" },
			crown    = "Interface\\GroupFrame\\UI-Group-LeaderIcon",
			role_tank   = { ROLES, 0, 19 / 64, 22 / 64, 41 / 64 },
			role_healer = { ROLES, 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
			role_dps    = { ROLES, 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
		},
		-- only the entries that differ from the modern palette
		colors = {
			text        = { 1, 1, 1, 1 },
			textDim     = { GOLD_TEXT[1], GOLD_TEXT[2], GOLD_TEXT[3], 1 },
			track       = { 0, 0, 0, 1 },
			timer       = { 1, 1, 0, 1 },          -- the default window's yellow bar
			timerLow    = { 1, 1, 0, 1 },
			timerDone   = { 0.45, 0.45, 0.45, 1 },
			waitFill    = { 0, 0, 0, 0.75 },
			waitBorder  = { 0.50, 0.50, 0.50, 1 },
		},
		styles = {
			need       = { border = { 0.35, 0.80, 0.28 }, fg = GOLD_TEXT },
			greed      = { border = { 0.95, 0.72, 0.22 }, fg = GOLD_TEXT },
			transmog   = { border = { 0.75, 0.52, 1.00 }, fg = GOLD_TEXT },
			disenchant = { border = { 0.40, 0.65, 0.95 }, fg = GOLD_TEXT },
			pass       = { border = { 0.60, 0.60, 0.60 }, fg = GOLD_TEXT },
		},
	},
}
ns.THEME_ORDER = { "modern", "classic" }
ns.theme = ns.THEMES.modern

local function Set(dst, src)
	for i = 1, 4 do dst[i] = src[i] end
end

local function ApplyPalette(theme)
	for k, c in pairs(MODERN_COLORS) do Set(C[k], (theme.colors and theme.colors[k]) or c) end
	for k, s in pairs(MODERN_STYLES) do
		local o = theme.styles and theme.styles[k] or s
		Set(STYLE[k].fill, o.fill or s.fill)
		Set(STYLE[k].border, o.border or s.border)
		Set(STYLE[k].fg, o.fg or s.fg)
	end
end

-- Switch theme and restyle everything already on screen or in the pool.
function ns:SetTheme(key)
	if not self.THEMES[key] then key = "modern" end
	self.themeKey = key
	self.theme = self.THEMES[key]
	if self.db then self.db.theme = key end
	ApplyPalette(self.theme)
	for _, box in ipairs(self.boxes) do box:ApplyTheme() end
	for fs, info in pairs(self.fonts) do self.ApplyFont(fs, info) end
	if self.anchor then self:ApplySettings() end
	for _, f in ipairs(self.active) do f:ApplyTheme() end
	for _, f in ipairs(self.pool) do f:ApplyTheme() end
end
