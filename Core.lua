-- Etiquette: shared constants, palette and small UI helpers.
local addonName, ns = ...

ns.name = addonName
ns.MEDIA = "Interface\\AddOns\\" .. addonName .. "\\media\\"

-- RollOnLoot roll types.
ns.ROLL_TYPE = { pass = 0, need = 1, greed = 2, disenchant = 3, transmog = 4 }

---------------------------------------------------------------------------
-- Palette (flat; sampled from the design mock)
---------------------------------------------------------------------------
ns.C = {
	panel       = { 0.067, 0.090, 0.125, 0.97 },
	panelBorder = { 0.169, 0.208, 0.259, 1 },
	divider     = { 0.169, 0.208, 0.259, 1 },
	text        = { 0.84, 0.87, 0.90, 1 },
	textDim     = { 0.62, 0.67, 0.73, 1 },
	track       = { 0.149, 0.192, 0.251, 1 },
	timer       = { 0.118, 0.608, 0.914, 1 },
	timerLow    = { 0.949, 0.431, 0.235, 1 },
	timerDone   = { 0.36, 0.40, 0.46, 1 },
	portrait    = { 0.60, 0.64, 0.69, 1 },
	portraitBg  = { 0.10, 0.12, 0.16, 1 },
	waitFill    = { 0.098, 0.125, 0.165, 1 },
	waitBorder  = { 0.24, 0.28, 0.34, 1 },
	disFill     = { 0.13, 0.15, 0.19, 1 },
	disBorder   = { 0.22, 0.25, 0.30, 1 },
	gold        = { 1.00, 0.80, 0.27, 1 },
}

-- Visual style for each roll choice (used by buttons and party badges).
-- art names the game's "lootroll-toast-icon-<art>-*" atlases (classic theme).
ns.STYLE = {
	need = {
		label = NEED or "Need", icon = "dice", art = "need",
		fill = { 0.180, 0.420, 0.165 }, border = { 0.357, 0.749, 0.290 }, fg = { 0.91, 0.96, 0.88 },
	},
	greed = {
		label = GREED or "Greed", icon = "coins", art = "greed",
		fill = { 0.541, 0.392, 0.125 }, border = { 0.902, 0.678, 0.235 }, fg = { 1.00, 0.95, 0.81 },
	},
	transmog = {
		label = TRANSMOGRIFY or "Transmog", icon = "transmog", art = "transmog",
		fill = { 0.360, 0.220, 0.520 }, border = { 0.700, 0.480, 0.950 }, fg = { 0.95, 0.90, 1.00 },
	},
	disenchant = {
		label = ROLL_DISENCHANT or "Disenchant", icon = "dice", art = "greed",
		fill = { 0.150, 0.320, 0.550 }, border = { 0.400, 0.650, 0.950 }, fg = { 0.90, 0.95, 1.00 },
	},
	pass = {
		label = PASS or "Pass", icon = "pass", art = "pass",
		fill = { 0.192, 0.227, 0.275 }, border = { 0.365, 0.404, 0.463 }, fg = { 0.79, 0.82, 0.86 },
	},
}

ns.ROLE = {
	tank   = { icon = "role_tank",   color = { 0.20, 0.55, 0.92 } },
	healer = { icon = "role_healer", color = { 0.31, 0.80, 0.35 } },
	dps    = { icon = "role_dps",    color = { 0.86, 0.24, 0.24 } },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
function ns.Print(...)
	print("|cff1e9be9Etiquette|r:", ...)
end

-- Midnight-era clients can hand out "secret" values that addons may not
-- inspect. Treat those as unknown.
function ns.Safe(v)
	if issecretvalue and issecretvalue(v) then return nil end
	return v
end

-- Normalise a character name for matching: strip realm, lower-case. Some
-- clients print a surname in chat ("Gromdûr Ogrebane") while UnitName gives
-- only "Gromdûr"; character names can't contain spaces, so keep the first word.
function ns.Key(name)
	if type(name) ~= "string" then return nil end
	name = name:match("|h%[?(.-)%]?|h") or name
	name = name:match("^%s*(%S+)") or name
	name = name:gsub("%-.*$", "")
	return name:lower()
end

---------------------------------------------------------------------------
-- Theme-aware fonts and icons. ns.theme is set in Themes.lua; every font
-- string made through ns.Font is remembered so a theme switch can restyle it.
---------------------------------------------------------------------------
ns.fonts = setmetatable({}, { __mode = "k" })

function ns.ApplyFont(fs, info)
	local t = ns.theme
	local size = (info.key and t.fontSizes and t.fontSizes[info.key])
		or math.floor(info.size * (t.fontScale or 1) + 0.5)
	if not fs:SetFont(t.font, size, "") then
		fs:SetFont(STANDARD_TEXT_FONT, size, "")
	end
	local sh = t.shadow
	fs:SetShadowColor(0, 0, 0, sh[1])
	fs:SetShadowOffset(sh[2], sh[3])
	local c = info.color
	if c then fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
end

-- color is kept by reference: themes recolour the palette tables in place.
-- key names the text's role so a theme can give it an exact size.
function ns.Font(fs, size, color, key)
	local info = { size = size, color = color, key = key }
	ns.fonts[fs] = info
	ns.ApplyFont(fs, info)
	return fs
end

-- Icon names map to the theme's textures: a path, { path, l, r, t, b } or
-- { atlas = name }. Without a mapping the addon's own media/<name>.tga is used.
function ns.Icon(tex, name)
	local spec = ns.theme.icons and ns.theme.icons[name]
	if type(spec) == "table" and spec.atlas then
		tex:SetAtlas(spec.atlas)
	elseif type(spec) == "table" then
		tex:SetTexture(spec[1])
		tex:SetTexCoord(spec[2], spec[3], spec[4], spec[5])
	else
		tex:SetTexture(spec or (ns.MEDIA .. name))
		tex:SetTexCoord(0, 1, 0, 1)
	end
	return tex
end

-- Flat icons are white glyphs tinted with the style colour; game artwork is
-- already coloured, so it stays untinted and is desaturated when disabled.
function ns.TintIcon(tex, c, alpha, disabled)
	alpha = alpha or 1
	if ns.theme.tintIcons then
		tex:SetDesaturated(false)
		tex:SetVertexColor(c[1], c[2], c[3], alpha)
	else
		tex:SetDesaturated(disabled and true or false)
		tex:SetVertexColor(1, 1, 1, alpha)
	end
end

function ns.Lighten(c, amount)
	return {
		c[1] + (1 - c[1]) * amount,
		c[2] + (1 - c[2]) * amount,
		c[3] + (1 - c[3]) * amount,
		c[4] or 1,
	}
end

function ns.QualityColor(quality)
	if C_Item and C_Item.GetItemQualityColor then
		local r, g, b = C_Item.GetItemQualityColor(quality or 1)
		if r then return r, g, b end
	end
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
	if c then return c.r, c.g, c.b end
	return 1, 1, 1
end

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local SINGULAR = { Staves = "Staff" }
local function Singular(s)
	if GetLocale and GetLocale() ~= "enUS" then return s end
	if SINGULAR[s] then return SINGULAR[s] end
	if s:find("s$") and not s:find("ss$") and not s:find("ous$") then
		return s:sub(1, -2)
	end
	return s
end

-- "Epic • Two-Handed Sword". Second return is false when item data is not
-- cached yet (the caller should retry once it loads).
function ns.ItemSubtitle(link, quality)
	local parts = {}
	local qname = _G["ITEM_QUALITY" .. (quality or 1) .. "_DESC"]
	if qname then parts[#parts + 1] = qname end

	local ready = false
	if link and GetItemInfo then
		local _, _, _, _, _, itemType, subType, _, equipLoc, _, _, classID, subclassID = GetItemInfo(link)
		if itemType then
			ready = true
			local slot = equipLoc and equipLoc ~= "" and _G[equipLoc] or nil
			local desc
			if classID == 2 and subType then -- weapon
				desc = Singular(subType)
			elseif classID == 4 then         -- armor
				if subclassID == 0 or not subType then
					desc = slot
				else
					desc = slot and (subType .. " " .. slot) or subType
				end
			else
				desc = subType or itemType
			end
			if desc and desc ~= "" then parts[#parts + 1] = desc end
		end
	end
	return table.concat(parts, "  \226\128\162  "), ready
end

---------------------------------------------------------------------------
-- Rounded rectangle built from a single anti-aliased disc texture:
-- four quarter-circle corners plus stretched centre strips. Tinted with
-- SetColor so one texture serves every panel, button and badge.
---------------------------------------------------------------------------
local Rounded = {}
Rounded.__index = Rounded

function Rounded:SetColor(r, g, b, a)
	if type(r) == "table" then r, g, b, a = r[1], r[2], r[3], r[4] end
	for i = 1, #self do self[i]:SetVertexColor(r, g, b, a or 1) end
end

function Rounded:SetShown(shown)
	for i = 1, #self do self[i]:SetShown(shown) end
end

function ns.Rounded(parent, layer, sublevel, radius, inset)
	inset = inset or 0
	local obj = setmetatable({}, Rounded)
	local path = ns.MEDIA .. "circle"
	local function part(l, r, t, b)
		local tex = parent:CreateTexture(nil, layer, nil, sublevel)
		tex:SetTexture(path)
		tex:SetTexCoord(l, r, t, b)
		obj[#obj + 1] = tex
		return tex
	end
	local m1, m2 = 0.49, 0.51

	local tl = part(0, 0.5, 0, 0.5)
	tl:SetSize(radius, radius)
	tl:SetPoint("TOPLEFT", inset, -inset)
	local tr = part(0.5, 1, 0, 0.5)
	tr:SetSize(radius, radius)
	tr:SetPoint("TOPRIGHT", -inset, -inset)
	local bl = part(0, 0.5, 0.5, 1)
	bl:SetSize(radius, radius)
	bl:SetPoint("BOTTOMLEFT", inset, inset)
	local br = part(0.5, 1, 0.5, 1)
	br:SetSize(radius, radius)
	br:SetPoint("BOTTOMRIGHT", -inset, inset)

	local top = part(m1, m2, 0, 0.5)
	top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
	top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
	local bottom = part(m1, m2, 0.5, 1)
	bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT")
	bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
	local mid = part(m1, m2, m1, m2)
	mid:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
	mid:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
	return obj
end

---------------------------------------------------------------------------
-- Box: a border + fill pair. The flat theme draws an outer rounded rect in
-- the border colour with an inset rounded rect in the fill colour on top.
-- A theme's backdrops table can give the parent a Blizzard backdrop for the
-- box's kind instead (tinted the same way), or hide the box with false.
---------------------------------------------------------------------------
local Box = {}
Box.__index = Box
ns.boxes = {}

function Box:SetColors(fill, border)
	self.fillColor, self.borderColor = fill, border
	self:Paint()
end

function Box:Paint()
	local fill, border = self.fillColor, self.borderColor
	if not fill then return end
	if self.backdrop then
		local p = self.parent
		p:SetBackdropColor(fill[1], fill[2], fill[3], fill[4] or 1)
		p:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
	else
		self.fill:SetColor(fill)
		self.border:SetColor(border)
	end
end

function Box:ApplyTheme()
	local p = self.parent
	local bd = ns.theme.backdrops and ns.theme.backdrops[self.kind]
	local hidden = bd == false
	if hidden then bd = nil end
	if bd and not p.etqBackdrop and BackdropTemplateMixin and Mixin then
		Mixin(p, BackdropTemplateMixin)
		p:HookScript("OnSizeChanged", p.OnBackdropSizeChanged)
		p.etqBackdrop = true
	end
	if not p.etqBackdrop then bd = nil end
	self.backdrop = bd
	self.fill:SetShown(not bd and not hidden)
	self.border:SetShown(not bd and not hidden)
	if p.etqBackdrop then p:SetBackdrop(bd) end
	self:Paint()
end

function ns.Box(parent, radius, thickness, sublevel, kind)
	sublevel = sublevel or 0
	thickness = thickness or 1
	local box = setmetatable({
		parent = parent,
		kind = kind or "control",
		border = ns.Rounded(parent, "BACKGROUND", sublevel, radius, 0),
		fill = ns.Rounded(parent, "BACKGROUND", sublevel + 1, math.max(radius - thickness, 1), thickness),
	}, Box)
	ns.boxes[#ns.boxes + 1] = box
	box:ApplyTheme()
	return box
end
