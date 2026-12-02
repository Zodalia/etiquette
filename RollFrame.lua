-- Etiquette: one roll window (item, roll buttons, timer, party status row).
-- Two layouts, picked by the theme: "modern" is the wide flat window; "toast"
-- (the classic theme) copies the game's own group loot window and lists the
-- party in a strip underneath it.
local _, ns = ...
local C, STYLE, ROLE = ns.C, ns.STYLE, ns.ROLE

-- modern layout
local W, PAD      = 640, 14
local ICON        = 54
local BTN_W       = 96
local BTN_H       = 40
local BTN_GAP     = 8
local BAR_H       = 8
local TIMER_TEXT_W = 112
local BAR_W       = W - PAD * 2 - TIMER_TEXT_W
local TIMER_Y     = PAD + ICON + 14
local SEP_Y       = TIMER_Y + BAR_H + 14
local ROW_Y       = SEP_Y + 12
local CELL_H      = 38
local BADGE       = 30
local H           = ROW_Y + CELL_H + PAD
local PLAN_H      = 22    -- extra height for the rule/plan line
local TEXT_W      = W - PAD - ICON - 14 - (BTN_W * 3 + BTN_GAP * 2 + PAD + 32)

-- toast layout: sizes and offsets from Blizzard's GroupLootFrameBaseTemplate
local T_W, T_H    = 277, 67
local T_ICON      = 34
local T_BTN       = 32
local T_BAR_W     = 190
local T_STRIP_Y   = T_H + 5             -- the party strip starts below the toast border
local T_PAD       = 8
local T_HEAD      = 12                  -- plan / timer text line at the top of the strip
local T_LINE      = 12                  -- room for a second plan line
local T_TOGGLE    = 16                  -- the "Need if anyone needs" line
local T_CELL_H    = 20
local T_CELL_GAP  = 6
local T_BADGE     = 18
local T_ROW_Y     = T_STRIP_Y + 6 + T_HEAD + 4
local T_H_FULL    = T_ROW_Y + T_CELL_H * 2 + 2 + 6
local T_INNER     = T_W - T_PAD * 2
local T_PLAN_W    = T_INNER - 70        -- leaves the timer text its corner
local TOAST_ART   = "Interface\\LootFrame\\LootToast"
local BUTTON_ART  = "lootroll-toast-icon-%s-%s"
local ITEM_BORDER = { [1] = "white", [2] = "green", [3] = "blue", [4] = "purple",
                      [5] = "orange", [6] = "artifact", [7] = "heirloom" }

local MAX_CELLS   = 4     -- the other four members of a party
local LINGER      = 4     -- seconds a finished window stays up
local FADE        = 0.4
local RULE_LEAD   = 3     -- apply rules this many seconds before the timer ends
local DEFAULT_BUFFER = 4  -- seconds after choosing/marking before the roll may go out

local function Toast()
	return ns.theme.layout == "toast"
end

-- Footprint of one window in the current theme (for the anchor / Edit Mode box).
function ns.FrameSize()
	if Toast() then return T_W, T_H_FULL end
	return W, H
end

-- Buffer after picking Need/Greed or changing a mark, so there is time to
-- mark party members even when everyone else has already rolled.
local function Buffer()
	return (ns.db and ns.db.buffer) or DEFAULT_BUFFER
end

ns.RULE_LEAD = RULE_LEAD

-- Choices that wait (as your pending roll) instead of rolling straight away.
local PENDING = { need = true, greed = true, transmog = true }

-- Marking a party member means "Yield to", whether your roll is Need or Greed.
-- A Greed roll can also be told to "Need if anyone needs"; Yield to wins.
local RULE = {
	yield = { label = "Yield to", tag = "YIELD", color = { 0.45, 0.72, 1.00 },
	          desc = "if they Need, you Pass" },
}
local NEED_IF_ANY = "Need if anyone needs"

local function Hex(c, text)
	return ("|cff%02x%02x%02x%s|r"):format(
		math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5), text)
end

-- "Tharn", "Tharn or Moki", "Tharn, Lirae or Moki"
local function NameList(names)
	if #names == 1 then return names[1] end
	return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

local RollFrame = {}

---------------------------------------------------------------------------
-- Status badge (party row + raid summary)
---------------------------------------------------------------------------
local function CreateBadge(parent, size)
	local b = CreateFrame("Frame", nil, parent)
	b.box = ns.Box(b, 6, 2, nil, "badge")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("CENTER")
	b.dots = ns.Font(b:CreateFontString(nil, "ARTWORK"), 14, C.textDim, "dots")
	b.dots:SetPoint("CENTER", 0, 3)
	b.dots:SetText("...")

	-- flat glyphs sit inside a box; the game's icons fill the badge
	function b:SetBadgeSize(s)
		self:SetSize(s, s)
		local inner = Toast() and s or s * 0.62
		self.icon:SetSize(inner, inner)
	end

	function b:SetStatus(status)
		local s = status and STYLE[status]
		if s then
			self.box:SetColors(s.fill, s.border)
			ns.Icon(self.icon, s.icon)
			ns.TintIcon(self.icon, s.fg)
			self.icon:Show()
			self.dots:Hide()
		else
			self.box:SetColors(C.waitFill, C.waitBorder)
			self.icon:Hide()
			self.dots:Show()
		end
	end
	b:SetBadgeSize(size)
	b:SetStatus(nil)
	return b
end

---------------------------------------------------------------------------
-- Roll buttons
---------------------------------------------------------------------------
local function ButtonOnEnter(self)
	self.hover = true
	self.owner:PaintButtons()
	local f = self.owner
	if self.reason then
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.reason, 1, 0.3, 0.3, 1, true)
		GameTooltip:Show()
	elseif not f:IsLocked() and not f.ruleNote then
		local d = C.textDim
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(STYLE[self.kind].label)
		if PENDING[self.kind] then
			local r = RULE.yield
			GameTooltip:AddLine("Rolls once everyone else has rolled and " .. Buffer()
				.. "s have passed since your last click, or " .. RULE_LEAD
				.. "s before the timer ends.", d[1], d[2], d[3], true)
			GameTooltip:AddLine("Then click party members to " .. r.label .. " them: " .. r.desc .. ".",
				r.color[1], r.color[2], r.color[3], true)
			if self.kind ~= "need" and f.buttons[1].allowed then
				local n = STYLE.need.border
				GameTooltip:AddLine("Tick \"" .. NEED_IF_ANY .. "\" to roll Need when anyone else does.",
					n[1], n[2], n[3], true)
			end
			if f.default == self.kind then
				GameTooltip:AddLine("Click again to clear.", d[1], d[2], d[3])
			end
		else
			GameTooltip:AddLine("Rolls immediately.", d[1], d[2], d[3])
		end
		GameTooltip:Show()
	end
end

local function ButtonOnLeave(self)
	self.hover = false
	self.owner:PaintButtons()
	if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function ButtonOnClick(self)
	self.owner:Choose(self.kind)
end

local function CreateButton(owner, kind)
	local b = CreateFrame("Button", nil, owner)
	b.owner, b.kind = owner, kind
	b.box = ns.Box(b, 7, 2, nil, "button")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.label = ns.Font(b:CreateFontString(nil, "ARTWORK"), 16)
	b.label:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
	-- the game's highlight art, added on hover or while chosen (toast layout)
	b.glow = b:CreateTexture(nil, "OVERLAY")
	b.glow:SetAllPoints()
	b.glow:SetBlendMode("ADD")
	b.glow:Hide()
	b:SetScript("OnEnter", ButtonOnEnter)
	b:SetScript("OnLeave", ButtonOnLeave)
	b:SetScript("OnClick", ButtonOnClick)
	return b
end

-- Point a button at a choice ("greed" button may become "transmog").
local function SetButtonKind(b, kind)
	b.kind = kind
	local s = STYLE[kind]
	b.label:SetText(s.label)
	b.icon:ClearAllPoints()
	if Toast() then
		b.icon:SetAllPoints() -- art (up / down) is set by PaintButtons
		b.glow:SetAtlas(BUTTON_ART:format(s.art, "highlight"))
	else
		ns.Icon(b.icon, s.icon)
		b.icon:SetSize(24, 24)
		local total = 24 + 8 + (b.label:GetStringWidth() or 0)
		b.icon:SetPoint("LEFT", math.max((BTN_W - total) / 2, 8), 0)
	end
end

-- Rolled (or roll closed): the chosen button stays lit, the rest fade out.
-- Pending default (waiting on rules): chosen button lit, the rest half-faded.
function RollFrame:PaintButtons()
	local locked = self:IsLocked() or self.ruleNote
	local pick = self.choice or self.default
	local toast = Toast()
	for _, b in ipairs(self.buttons) do
		local s = STYLE[b.kind]
		local chosen = b.allowed and pick == b.kind
		local alpha = 1
		if toast then
			-- like the game: disabled buttons are desaturated at 35%
			b.icon:SetAtlas(BUTTON_ART:format(s.art, chosen and "down" or "up"))
			b.icon:SetDesaturated(not b.allowed)
			b.icon:SetVertexColor(1, 1, 1, 1)
			b.glow:SetShown(b.allowed and (chosen or (b.hover and not locked)) or false)
			if not b.allowed then alpha = 0.35 end
		elseif not b.allowed then
			b.box:SetColors(C.disFill, C.disBorder)
			ns.TintIcon(b.icon, s.fg, 0.3, true)
			b.label:SetTextColor(s.fg[1], s.fg[2], s.fg[3], 0.3)
		else
			local fill, border = s.fill, s.border
			if chosen then
				border = ns.Lighten(s.border, 0.45)
			elseif b.hover and not locked then
				fill = ns.Lighten(s.fill, 0.10)
				border = ns.Lighten(s.border, 0.15)
			end
			b.box:SetColors(fill, border)
			ns.TintIcon(b.icon, s.fg, 1)
			b.label:SetTextColor(s.fg[1], s.fg[2], s.fg[3], 1)
		end
		if b.allowed and not chosen then
			if self.choice or locked then
				alpha = 0.35
			elseif self.default then
				alpha = 0.6
			end
		end
		b:SetAlpha(alpha)
	end
end

---------------------------------------------------------------------------
-- Party cell
---------------------------------------------------------------------------
local function CellOnEnter(self)
	local m = self.member
	if not m then return end
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetText(m.display)
	local s = m.status and STYLE[m.status]
	if s then
		GameTooltip:AddLine(s.label, s.border[1], s.border[2], s.border[3])
	else
		GameTooltip:AddLine("Waiting...", C.textDim[1], C.textDim[2], C.textDim[3])
	end
	if m.roll then GameTooltip:AddLine("Rolled " .. m.roll, 1, 1, 1) end
	if m.winner then GameTooltip:AddLine("Winner", C.gold[1], C.gold[2], C.gold[3]) end

	local f = self:GetParent()
	local mode = f:RuleMode()
	local r = mode and RULE[mode]
	if m.marked and r then
		GameTooltip:AddLine(r.label .. ": " .. r.desc, r.color[1], r.color[2], r.color[3])
	end
	local d = C.textDim
	if f:CanEditRules() then
		GameTooltip:AddLine(" ")
		if r then
			GameTooltip:AddLine((m.marked and "Click to clear " or "Click to ") .. r.label
				.. (m.marked and "" or " - " .. r.desc), d[1], d[2], d[3], true)
			self.hover:Show()
		else
			GameTooltip:AddLine("Choose Need or Greed, then click here to Yield to them.",
				d[1], d[2], d[3], true)
		end
	end
	GameTooltip:Show()
end

local function CellOnLeave(self)
	self.hover:Hide()
	if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function CellOnMouseUp(self, button)
	local m, f = self.member, self:GetParent()
	if not m or not f:CanEditRules() or not f:RuleMode() then return end
	if button == "RightButton" then
		m.marked = nil
	else
		m.marked = not m.marked or nil
	end
	f:OnRulesChanged(m)
	if self:IsMouseOver() then CellOnEnter(self) end
end

local function CreateCell(parent)
	local c = CreateFrame("Frame", nil, parent)
	c:EnableMouse(true)
	c:SetScript("OnEnter", CellOnEnter)
	c:SetScript("OnLeave", CellOnLeave)
	c:SetScript("OnMouseUp", CellOnMouseUp)

	c.hover = c:CreateTexture(nil, "BACKGROUND")
	c.hover:SetColorTexture(1, 1, 1, 0.04)
	c.hover:Hide()

	-- marked member tint (toast layout; the modern one colours the portrait border)
	c.mark = c:CreateTexture(nil, "BACKGROUND")
	c.mark:SetAllPoints()
	c.mark:Hide()

	c.divider = c:CreateTexture(nil, "BORDER")
	c.divider:SetColorTexture(C.divider[1], C.divider[2], C.divider[3], 1)
	c.divider:SetWidth(1)
	c.divider:SetPoint("TOPLEFT", 0, 0)
	c.divider:SetPoint("BOTTOMLEFT", 0, 0)

	c.holder = CreateFrame("Frame", nil, c)
	c.holder:SetSize(CELL_H, CELL_H)
	c.holderBox = ns.Box(c.holder, 6, 2, nil, "portrait")
	c.holderBox:SetColors(C.portraitBg, C.portrait)
	c.portrait = c.holder:CreateTexture(nil, "ARTWORK")
	c.portrait:SetPoint("TOPLEFT", 2, -2)
	c.portrait:SetPoint("BOTTOMRIGHT", -2, 2)

	c.badge = CreateBadge(c, BADGE)

	c.name = ns.Font(c:CreateFontString(nil, "ARTWORK"), 15, C.text, "name")
	c.name:SetJustifyH("LEFT")
	c.name:SetWordWrap(false)

	c.role = c:CreateTexture(nil, "ARTWORK")
	c.rollText = ns.Font(c:CreateFontString(nil, "ARTWORK"), 12, C.textDim, "roll")
	return c
end

-- Portrait, name over role + roll, badge on the right; cells side by side.
local function PlaceCellModern(c, x, y, cw, first, last)
	local left = first and 0 or 12
	local right = last and 0 or 10
	c:ClearAllPoints()
	c:SetPoint("TOPLEFT", x, -y)
	c:SetSize(cw, CELL_H)
	c.hover:ClearAllPoints()
	c.hover:SetPoint("TOPLEFT", -4, 4)
	c.hover:SetPoint("BOTTOMRIGHT", 4, -4)
	c.divider:SetShown(not first)
	c.holder:ClearAllPoints()
	c.holder:SetPoint("LEFT", left, 0)
	c.holder:Show()
	c.badge:SetBadgeSize(BADGE)
	c.badge:ClearAllPoints()
	c.badge:SetPoint("RIGHT", -right, 0)
	c.name:ClearAllPoints()
	c.name:SetPoint("TOPLEFT", c.holder, "TOPRIGHT", 9, -2)
	c.name:SetWidth(math.max(cw - left - CELL_H - 9 - BADGE - right - 6, 10))
	c.role:SetSize(15, 15)
	c.role:ClearAllPoints()
	c.role:SetPoint("BOTTOMLEFT", c.holder, "BOTTOMRIGHT", 9, 2)
	c.rollText:ClearAllPoints()
	c.rollText:SetPoint("LEFT", c.role, "RIGHT", 6, 0)
	c.rollText:SetJustifyH("LEFT")
	c.rollText:SetWidth(0)
end

-- One line: role icon, name, roll, status icon; cells in a 2 x 2 grid.
local function PlaceCellToast(c, x, y, cw)
	c:ClearAllPoints()
	c:SetPoint("TOPLEFT", x, -y)
	c:SetSize(cw, T_CELL_H)
	c.hover:ClearAllPoints()
	c.hover:SetAllPoints()
	c.divider:Hide()
	c.holder:Hide()
	c.role:SetSize(14, 14)
	c.role:ClearAllPoints()
	c.role:SetPoint("LEFT", 2, 0)
	c.badge:SetBadgeSize(T_BADGE)
	c.badge:ClearAllPoints()
	c.badge:SetPoint("RIGHT", -2, 0)
	c.rollText:ClearAllPoints()
	c.rollText:SetPoint("RIGHT", c.badge, "LEFT", -4, 0)
	c.rollText:SetJustifyH("RIGHT")
	c.rollText:SetWidth(24)
	c.name:ClearAllPoints()
	c.name:SetPoint("LEFT", c.role, "RIGHT", 4, 0)
	c.name:SetWidth(math.max(cw - 2 - 14 - 4 - 4 - 24 - 4 - T_BADGE - 2, 10))
end

local function PaintCell(c, m)
	c.member = m
	c.name:SetText(m.display)
	if m.winner then
		c.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
		ns.Icon(c.role, "crown")
		ns.TintIcon(c.role, C.gold)
	else
		c.name:SetTextColor(C.text[1], C.text[2], C.text[3])
		local r = ROLE[m.role] or ROLE.dps
		ns.Icon(c.role, r.icon)
		ns.TintIcon(c.role, r.color)
	end
	local toast = Toast()
	local mode = c:GetParent():RuleMode()
	local r = m.marked and mode and RULE[mode]
	c.holderBox:SetColors(C.portraitBg, r and r.color or C.portrait)
	c.mark:SetShown(toast and r and true or false)
	if r then c.mark:SetColorTexture(r.color[1], r.color[2], r.color[3], 0.22) end
	local info = {}
	if r and not toast then info[#info + 1] = Hex(r.color, r.tag) end
	if m.roll then info[#info + 1] = tostring(m.roll) end
	c.rollText:SetText(table.concat(info, "  "))
	c.badge:SetStatus(m.status)

	if m.unit and UnitExists(m.unit) then
		SetPortraitTexture(c.portrait, m.unit)
		c.portrait:SetTexCoord(0.12, 0.88, 0.12, 0.88)
	else
		c.portrait:SetTexture(m.portrait or "Interface\\Icons\\INV_Misc_QuestionMark")
		c.portrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
end

---------------------------------------------------------------------------
-- "Need if anyone needs" toggle (shown while your pending roll is Greed)
---------------------------------------------------------------------------
local CHECK      = 16
local CHECK_BOX  = "Interface\\Buttons\\UI-CheckBox-Up"
local CHECK_MARK = "Interface\\Buttons\\UI-CheckBox-Check"

local function ToggleOnEnter(self)
	local f = self:GetParent()
	local n, d, y = STYLE.need.border, C.textDim, RULE.yield.color
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetText(NEED_IF_ANY)
	GameTooltip:AddLine("If anyone else rolls Need, you roll Need instead of "
		.. STYLE[f.default or "greed"].label .. ".", n[1], n[2], n[3], true)
	GameTooltip:AddLine("Yield to comes first: if someone you yield to needs, you Pass.",
		y[1], y[2], y[3], true)
	GameTooltip:AddLine("Click to turn " .. (f.needIfAny and "off." or "on."), d[1], d[2], d[3])
	GameTooltip:Show()
end

local function ToggleOnLeave(self)
	if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function ToggleOnClick(self)
	self:GetParent():ToggleNeedIfAny()
	if self:IsShown() and self:IsMouseOver() then ToggleOnEnter(self) end
end

local function CreateToggle(parent)
	local t = CreateFrame("Button", nil, parent)
	t.check = CreateFrame("Frame", nil, t)
	t.check:SetSize(CHECK, CHECK)
	t.check:SetPoint("LEFT")
	t.check.box = ns.Box(t.check, 4, 1, nil, "check")   -- modern
	t.check.art = t.check:CreateTexture(nil, "ARTWORK")  -- classic: the game's checkbox
	t.check.art:SetAllPoints()
	t.check.art:SetTexture(CHECK_BOX)
	t.check.mark = t.check:CreateTexture(nil, "OVERLAY")
	t.label = ns.Font(t:CreateFontString(nil, "ARTWORK"), 14, C.textDim, "plan")
	t.label:SetPoint("LEFT", t.check, "RIGHT", 5, 0)
	t.label:SetJustifyH("LEFT")
	t.label:SetText(NEED_IF_ANY)
	t:SetScript("OnEnter", ToggleOnEnter)
	t:SetScript("OnLeave", ToggleOnLeave)
	t:SetScript("OnClick", ToggleOnClick)
	t:Hide()
	return t
end

---------------------------------------------------------------------------
-- Raid summary (shown instead of portraits when the group is > 5)
---------------------------------------------------------------------------
local SUMMARY = { "need", "greed", "pass", "waiting" }

local function CreateSummary(parent)
	local s = CreateFrame("Frame", nil, parent)
	s.chips = {}
	for _, kind in ipairs(SUMMARY) do
		local chip = CreateFrame("Frame", nil, s)
		chip.badge = CreateBadge(chip, BADGE)
		chip.badge:SetPoint("LEFT")
		chip.badge:SetStatus(kind ~= "waiting" and kind or nil)
		chip.text = ns.Font(chip:CreateFontString(nil, "ARTWORK"), 15, C.text, "chip")
		s.chips[kind] = chip
	end
	return s
end

local function PlaceSummary(s, toast)
	local prev
	for _, kind in ipairs(SUMMARY) do
		local chip = s.chips[kind]
		chip:ClearAllPoints()
		if toast then chip:SetSize(T_INNER / 4, T_CELL_H) else chip:SetSize(120, CELL_H) end
		if prev then chip:SetPoint("LEFT", prev, "RIGHT", toast and 0 or 14, 0) else chip:SetPoint("LEFT") end
		chip.badge:SetBadgeSize(toast and T_BADGE or BADGE)
		chip.text:ClearAllPoints()
		chip.text:SetPoint("LEFT", chip.badge, "RIGHT", toast and 4 or 8, 0)
		prev = chip
	end
	s:SetHeight(toast and T_CELL_H or CELL_H)
end

---------------------------------------------------------------------------
-- Frame construction
---------------------------------------------------------------------------
local function IconOnEnter(self)
	local f = self:GetParent()
	local d = f.data
	if not d then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if not d.isTest and GameTooltip.SetLootRollItem then
		GameTooltip:SetLootRollItem(f.rollID)
	elseif d.link then
		GameTooltip:SetHyperlink(d.link)
	else
		local r, g, b = ns.QualityColor(d.quality)
		GameTooltip:SetText(d.name, r, g, b)
		GameTooltip:AddLine(f.subtitle:GetText(), 1, 1, 1)
		GameTooltip:AddLine("Test item", C.textDim[1], C.textDim[2], C.textDim[3])
	end
	GameTooltip:Show()
end

local function IconOnLeave(self)
	if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function IconOnClick(self)
	local d = self:GetParent().data
	if d and d.link and IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then
		HandleModifiedItemClick(d.link)
	end
end

-- Widgets are made once; ApplyTheme places and skins them for the theme.
function ns.CreateRollFrame(parent)
	local f = CreateFrame("Frame", nil, parent)
	for k, v in pairs(RollFrame) do f[k] = v end
	f:Hide()
	f:EnableMouse(true)

	f.bg = ns.Box(f, 12, 1, -8, "panel")

	-- the game's loot toast artwork (toast layout)
	f.toastBg = f:CreateTexture(nil, "BACKGROUND", nil, -7)
	f.toastBg:SetTexture(TOAST_ART)
	f.toastBg:SetTexCoord(0.28222656, 0.55273438, 0.30859375, 0.57031250)
	f.toastBg:SetSize(T_W, T_H)
	f.toastBg:SetPoint("TOPLEFT")
	f.toastBorder = f:CreateTexture(nil, "BORDER", nil, -7)
	f.toastBorder:SetTexture(TOAST_ART)
	f.toastBorder:SetTexCoord(0.00097656, 0.28027344, 0.43750000, 0.73437500)
	f.toastBorder:SetSize(286, 76)
	f.toastBorder:SetPoint("CENTER", f.toastBg)
	f.strip = CreateFrame("Frame", nil, f)
	f.strip.box = ns.Box(f.strip, 6, 1, nil, "strip")

	-- item icon
	local ib = CreateFrame("Button", nil, f)
	ib.box = ns.Box(ib, 8, 3, nil, "item")
	ib.tex = ib:CreateTexture(nil, "ARTWORK")
	ib.qborder = ib:CreateTexture(nil, "OVERLAY")
	ib.qborder:SetSize(42, 42)
	ib.qborder:SetPoint("CENTER", 0, -2)
	ib.count = ns.Font(ib:CreateFontString(nil, "OVERLAY"), 13, { 1, 1, 1 }, "count")
	ib.count:SetDrawLayer("OVERLAY", 2) -- above the quality border
	ib:SetScript("OnEnter", IconOnEnter)
	ib:SetScript("OnLeave", IconOnLeave)
	ib:SetScript("OnClick", IconOnClick)
	f.iconButton = ib

	f.buttons = {
		CreateButton(f, "need"),
		CreateButton(f, "greed"),
		CreateButton(f, "pass"),
	}

	f.vdivider = f:CreateTexture(nil, "BORDER")

	-- name + subtitle
	f.title = ns.Font(f:CreateFontString(nil, "ARTWORK"), 21, nil, "title")
	f.title:SetJustifyH("LEFT")
	f.subtitle = ns.Font(f:CreateFontString(nil, "ARTWORK"), 14, C.textDim)
	f.subtitle:SetJustifyH("LEFT")
	f.subtitle:SetWordWrap(false)
	f.subtitle:SetWidth(TEXT_W)
	f.subtitle:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -7)

	-- timer: rounded (modern) or the game's status bar texture (toast)
	f.bar = CreateFrame("Frame", nil, f)
	f.bar.track = ns.Rounded(f.bar, "BACKGROUND", 0, BAR_H / 2, 0)
	f.bar.fillFrame = CreateFrame("Frame", nil, f.bar)
	f.bar.fillFrame:SetPoint("TOPLEFT")
	f.bar.fillFrame:SetPoint("BOTTOMLEFT")
	f.bar.fill = ns.Rounded(f.bar.fillFrame, "ARTWORK", 0, BAR_H / 2, 0)
	f.bar.flatTrack = f.bar:CreateTexture(nil, "BACKGROUND")
	f.bar.flatTrack:SetAllPoints()
	f.bar.flatFill = f.bar.fillFrame:CreateTexture(nil, "ARTWORK")
	f.bar.flatFill:SetAllPoints()
	f.timerText = ns.Font(f:CreateFontString(nil, "ARTWORK"), 15, C.text, "timer")
	f.timerText:SetJustifyH("RIGHT")

	-- rule / plan line (only shown while rules or a default roll are set)
	f.plan = ns.Font(f:CreateFontString(nil, "ARTWORK"), 14, C.textDim, "plan")
	f.plan:SetJustifyH("LEFT")
	f.plan:SetJustifyV("TOP")

	-- full-width separator (modern)
	f.sep = f:CreateTexture(nil, "BORDER")
	f.sep:SetHeight(1)

	-- party row
	f.cells = {}
	for i = 1, MAX_CELLS do f.cells[i] = CreateCell(f) end
	f.summary = CreateSummary(f)
	f.emptyText = ns.Font(f:CreateFontString(nil, "ARTWORK"), 14, C.textDim, "empty")
	f.emptyText:SetText("No other party members")
	f.plan:Hide()
	f.toggle = CreateToggle(f)

	-- pop-in animation
	f.anim = f:CreateAnimationGroup()
	local a = f.anim:CreateAnimation("Alpha")
	a:SetFromAlpha(0)
	a:SetToAlpha(1)
	a:SetDuration(0.2)
	a:SetSmoothing("OUT")

	f:SetScript("OnUpdate", f.OnUpdate)
	f:ApplyTheme()
	return f
end

function RollFrame:LayoutModern()
	self:SetWidth(W)
	local ib = self.iconButton
	ib:ClearAllPoints()
	ib:SetSize(ICON, ICON)
	ib:SetPoint("TOPLEFT", PAD, -PAD)
	ib.tex:ClearAllPoints()
	ib.tex:SetPoint("TOPLEFT", 3, -3)
	ib.tex:SetPoint("BOTTOMRIGHT", -3, 3)
	ib.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ib.count:ClearAllPoints()
	ib.count:SetPoint("BOTTOMRIGHT", -5, 5)

	-- buttons, right aligned: [Need] [Greed] [Pass]
	local b = self.buttons
	for _, btn in ipairs(b) do
		btn:ClearAllPoints()
		btn:SetSize(BTN_W, BTN_H)
	end
	b[3]:SetPoint("TOPRIGHT", -PAD, -(PAD + (ICON - BTN_H) / 2))
	b[2]:SetPoint("TOPRIGHT", b[3], "TOPLEFT", -BTN_GAP, 0)
	b[1]:SetPoint("TOPRIGHT", b[2], "TOPLEFT", -BTN_GAP, 0)
	self.vdivider:ClearAllPoints()
	self.vdivider:SetSize(1, ICON - 8)
	self.vdivider:SetPoint("RIGHT", b[1], "LEFT", -16, 0)

	self.title:ClearAllPoints()
	self.title:SetPoint("TOPLEFT", ib, "TOPRIGHT", 14, -6)
	self.title:SetWidth(TEXT_W)
	self.title:SetHeight(0)
	self.title:SetWordWrap(false)

	self.barW = BAR_W
	self.bar:ClearAllPoints()
	self.bar:SetSize(BAR_W, BAR_H)
	self.bar:SetPoint("TOPLEFT", PAD, -TIMER_Y)
	self.bar:SetFrameLevel(self:GetFrameLevel() + 1)
	self.timerText:ClearAllPoints()
	self.timerText:SetPoint("RIGHT", self, "TOPRIGHT", -PAD, -(TIMER_Y + BAR_H / 2))

	self.plan:ClearAllPoints()
	self.plan:SetPoint("TOPLEFT", PAD, -(TIMER_Y + BAR_H + 10))
	self.plan:SetWidth(W - PAD * 2)
	self.plan:SetWordWrap(false)
	self.toggle:ClearAllPoints()
	self.toggle:SetPoint("TOPRIGHT", -PAD, -(TIMER_Y + BAR_H + 9))
	PlaceSummary(self.summary, false)
end

-- Positions copied from the game's GroupLootFrame: icon at 10,-11, name at
-- 60,-15 (125 x 30), Need / Pass / Greed buttons in a 2 x 2 block on the
-- right, and a 190 x 8 timer tucked under the art along the bottom.
function RollFrame:LayoutToast()
	self:SetWidth(T_W)
	local ib = self.iconButton
	ib:ClearAllPoints()
	ib:SetSize(T_ICON, T_ICON)
	ib:SetPoint("TOPLEFT", 10, -11)
	ib.tex:ClearAllPoints()
	ib.tex:SetAllPoints()
	ib.tex:SetTexCoord(0, 1, 0, 1)
	ib.count:ClearAllPoints()
	ib.count:SetPoint("BOTTOMRIGHT", -5, 0)

	local need, greed, pass = self.buttons[1], self.buttons[2], self.buttons[3]
	for _, btn in ipairs(self.buttons) do
		btn:ClearAllPoints()
		btn:SetSize(T_BTN, T_BTN)
	end
	need:SetPoint("TOPLEFT", 202, -7)
	pass:SetPoint("TOPLEFT", 240, -5)
	greed:SetPoint("TOPLEFT", 202, -34)

	self.title:ClearAllPoints()
	self.title:SetPoint("TOPLEFT", 60, -15)
	self.title:SetSize(125, 30)
	self.title:SetWordWrap(true)
	self.title:SetJustifyV("MIDDLE")

	self.barW = T_BAR_W
	self.bar:ClearAllPoints()
	self.bar:SetSize(T_BAR_W, BAR_H)
	self.bar:SetPoint("TOPLEFT", 3, -(T_H - 2 - BAR_H))
	self.bar:SetFrameLevel(math.max(self:GetFrameLevel() - 1, 0)) -- under the art, as the game does

	self.strip:ClearAllPoints()
	self.strip:SetPoint("TOPLEFT", 0, -T_STRIP_Y)
	self.strip:SetPoint("BOTTOMRIGHT")
	self.strip:SetFrameLevel(self:GetFrameLevel())
	self.timerText:ClearAllPoints()
	self.timerText:SetPoint("TOPRIGHT", -T_PAD, -(T_STRIP_Y + 6))
	self.plan:ClearAllPoints()
	self.plan:SetPoint("TOPLEFT", T_PAD, -(T_STRIP_Y + 6))
	self.plan:SetWidth(T_PLAN_W)
	self.plan:SetWordWrap(true)
	self.plan:SetMaxLines(2)
	PlaceSummary(self.summary, true)
end

-- Modern: a flat rounded box with a tinted dice. Classic: the game's checkbox.
function RollFrame:LayoutToggle()
	local t, toast = self.toggle, Toast()
	t.check.art:SetShown(toast)
	t.check.mark:ClearAllPoints()
	if toast then
		t.check.mark:SetTexture(CHECK_MARK)
		t.check.mark:SetTexCoord(0, 1, 0, 1)
		t.check.mark:SetAllPoints()
	else
		ns.Icon(t.check.mark, "dice")
		t.check.mark:SetSize(CHECK - 5, CHECK - 5)
		t.check.mark:SetPoint("CENTER")
	end
	self.toggleW = CHECK + 5 + (t.label:GetStringWidth() or 0)
	t:SetSize(self.toggleW, CHECK)
end

function RollFrame:PaintToggle()
	local t, on = self.toggle, self.needIfAny and true or false
	local s = STYLE.need
	if not Toast() then
		if on then
			t.check.box:SetColors(s.fill, s.border)
		else
			t.check.box:SetColors(C.waitFill, C.waitBorder)
		end
		ns.TintIcon(t.check.mark, s.fg)
	end
	t.check.mark:SetShown(on)
	local c = on and C.text or C.textDim
	t.label:SetTextColor(c[1], c[2], c[3], 1)
end

-- Restyle for the current theme (boxes and fonts restyle themselves; this
-- lays out the frame's own widgets and repaints whatever roll it shows).
function RollFrame:ApplyTheme()
	local toast = Toast()
	local d = C.divider
	self.bg:SetColors(C.panel, C.panelBorder)
	self.vdivider:SetColorTexture(d[1], d[2], d[3], d[4])
	self.sep:SetColorTexture(d[1], d[2], d[3], d[4])
	for _, c in ipairs(self.cells) do c.divider:SetColorTexture(d[1], d[2], d[3], d[4]) end

	self.toastBg:SetShown(toast)
	self.toastBorder:SetShown(toast)
	self.strip:SetShown(toast)
	self.iconButton.qborder:SetShown(toast)
	self.vdivider:SetShown(not toast)
	self.subtitle:SetShown(not toast)
	for _, b in ipairs(self.buttons) do
		b.label:SetShown(not toast)
		b.glow:Hide()
	end
	if toast then self:LayoutToast() else self:LayoutModern() end
	self:LayoutToggle()

	local bar, t = self.bar, ns.theme
	local square = t.statusBar ~= nil
	bar.track:SetShown(not square)
	bar.fill:SetShown(not square)
	bar.flatTrack:SetShown(square)
	bar.flatFill:SetShown(square)
	bar.track:SetColor(C.track)
	bar.flatTrack:SetColorTexture(C.track[1], C.track[2], C.track[3], C.track[4])
	if square then bar.flatFill:SetTexture(t.statusBar) end

	self.extra = nil -- force the rows to be placed again
	self:SetPlanShown(self.plan:IsShown())
	for kind, chip in pairs(self.summary.chips) do
		chip.badge:SetStatus(kind ~= "waiting" and kind or nil)
	end

	if not self.data then return end
	self:PaintItem()
	for _, b in ipairs(self.buttons) do SetButtonKind(b, b.kind) end
	self:PaintButtons()
	self:UpdatePlan()
	self:UpdateTimer()
end

-- Item quality colours the icon border, the name and (toast) the frame border.
function RollFrame:PaintItem()
	local q = self.data.quality
	local r, g, b = ns.QualityColor(q)
	self.iconButton.box:SetColors({ 0.05, 0.06, 0.08, 1 }, { r, g, b, 1 })
	self.title:SetTextColor(r, g, b)
	self.toastBorder:SetVertexColor(r, g, b)
	self.strip.box:SetColors({ 0, 0, 0, 0.85 }, { r, g, b, 1 })
	local map = LOOT_BORDER_BY_QUALITY
	self.iconButton.qborder:SetAtlas((map and (map[q] or map[2]))
		or ("loottoast-itemborder-" .. (ITEM_BORDER[q] or "green")))
end

---------------------------------------------------------------------------
-- Setup / members
---------------------------------------------------------------------------
-- data = { rollID, name, texture, count, quality, link, duration, remaining,
--          canNeed, canGreed, canTransmog, reasonNeed, reasonGreed, isTest,
--          subtitle (optional override) }
function RollFrame:Setup(data, members)
	self.data = data
	self.rollID = data.rollID
	self.choice = nil
	self.playerRolled = false
	self.serverClosed = false
	self.finished = false
	self.expired = false
	self.graceUntil = nil
	self.releaseAt = nil
	self.winner = nil
	self.finishReason = nil
	self.resolving, self.resolved = nil, nil
	self.default, self.ruleNote, self.autoConfirm = nil, nil, nil
	self.needIfAny = nil
	self.bufferUntil, self.planCountdown = nil, nil
	self.link = data.link
	self.duration = math.max(data.duration or 60, 1)
	self.endTime = GetTime() + (data.remaining or self.duration)
	self:SetAlpha(1)

	self.iconButton.tex:SetTexture(data.texture)
	self.iconButton.count:SetText((data.count or 1) > 1 and data.count or "")
	self.title:SetText(data.name or "")
	self:PaintItem()

	if data.subtitle then
		self.subtitle:SetText(data.subtitle)
	else
		local text, ready = ns.ItemSubtitle(data.link, data.quality)
		self.subtitle:SetText(text)
		if not ready and data.link and Item and Item.CreateFromItemLink then
			local item = Item:CreateFromItemLink(data.link)
			if item and not item:IsItemEmpty() then
				item:ContinueOnItemLoad(function()
					if self.data == data then
						self.subtitle:SetText((ns.ItemSubtitle(data.link, data.quality)))
					end
				end)
			end
		end
	end

	-- buttons
	local need, greed, pass = self.buttons[1], self.buttons[2], self.buttons[3]
	SetButtonKind(need, "need")
	SetButtonKind(greed, data.canTransmog and "transmog" or "greed")
	SetButtonKind(pass, "pass")
	need.allowed = data.canNeed ~= false
	greed.allowed = (data.canGreed ~= false) or data.canTransmog or false
	pass.allowed = true
	need.reason = not need.allowed and data.reasonNeed and _G["LOOT_ROLL_INELIGIBLE_REASON" .. data.reasonNeed] or nil
	greed.reason = not greed.allowed and data.reasonGreed and _G["LOOT_ROLL_INELIGIBLE_REASON" .. data.reasonGreed] or nil
	for _, btn in ipairs(self.buttons) do btn.hover = false end
	self:PaintButtons()

	self.members, self.byKey = {}, {}
	self:SetMembers(members)
	self:UpdatePlan()
	self:UpdateTimer()
	self:Show()
	self.anim:Stop()
	self.anim:Play()
end

-- Replace the member list, carrying over anything already known by name.
function RollFrame:SetMembers(list)
	local old = self.byKey or {}
	self.members, self.byKey = {}, {}
	for _, m in ipairs(list) do
		local prev = m.key and old[m.key]
		if prev then
			m.status, m.roll, m.winner, m.marked = prev.status, prev.roll, prev.winner, prev.marked
		end
		self.members[#self.members + 1] = m
		if m.key then self.byKey[m.key] = m end
	end
	self:LayoutMembers()
end

-- The row shows everyone except you; your choice is shown by the buttons.
function RollFrame:Others()
	local list = {}
	for _, m in ipairs(self.members) do
		if not m.isPlayer then list[#list + 1] = m end
	end
	return list
end

function RollFrame:LayoutMembers()
	if not self.members then return end
	local list = self:Others()
	local n = #list
	self.useSummary = n > MAX_CELLS
	self.emptyText:SetShown(n == 0)
	if self.useSummary then
		for _, c in ipairs(self.cells) do c:Hide() end
		self.summary:Show()
		self:PaintSummary()
		return
	end
	self.summary:Hide()
	local toast = Toast()
	local extra = self.extra or 0
	local inner = W - PAD * 2
	local cw = toast and (T_INNER - T_CELL_GAP) / 2 or math.min(inner / math.max(n, 1), inner / 4)
	for i, c in ipairs(self.cells) do
		local m = list[i]
		if m then
			if toast then
				local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
				PlaceCellToast(c, T_PAD + col * (cw + T_CELL_GAP), T_ROW_Y + extra + row * (T_CELL_H + 2), cw)
			else
				PlaceCellModern(c, PAD + (i - 1) * cw, ROW_Y + extra, cw, i == 1, i == n)
			end
			PaintCell(c, m)
			c:Show()
		else
			c.member = nil
			c:Hide()
		end
	end
end

function RollFrame:PaintSummary()
	local counts = { need = 0, greed = 0, pass = 0, waiting = 0 }
	for _, m in ipairs(self:Others()) do
		local s = m.status
		if s == "transmog" or s == "disenchant" then s = "greed" end
		s = s or "waiting"
		counts[s] = counts[s] + 1
	end
	for kind, chip in pairs(self.summary.chips) do
		local label = kind == "waiting" and "waiting" or STYLE[kind].label
		chip.text:SetText(counts[kind] .. "  " .. label)
	end
end

function RollFrame:RefreshMember(m)
	if m.isPlayer then return end
	if self.useSummary then
		self:PaintSummary()
		return
	end
	for _, c in ipairs(self.cells) do
		if c.member == m then PaintCell(c, m) end
	end
end

function RollFrame:AllChosen()
	for _, m in ipairs(self.members) do
		if not m.status then return false end
	end
	return true
end

---------------------------------------------------------------------------
-- Roll state updates (from chat parsing, test mode or clicks)
---------------------------------------------------------------------------
function RollFrame:SetMemberStatus(key, status)
	local m = key and self.byKey[key]
	if not m then return end
	m.status = status
	if m.isPlayer then
		self.choice = status
		self.playerRolled = true
		self:PaintButtons()
	end
	self:RefreshMember(m)
	if self.serverClosed and not self.finished and self:AllChosen() then
		self.graceUntil = GetTime() + 2.5
	end
	if not m.isPlayer then
		self:CheckRules()
		if self:RuleMode() and not self.ruleNote then self:UpdatePlan() end
	end
end

function RollFrame:SetMemberRoll(key, value)
	local m = key and self.byKey[key]
	if not m then return end
	m.roll = value
	self:RefreshMember(m)
end

function RollFrame:SetWinner(key)
	local m = key and self.byKey[key]
	if m then
		m.winner = true
		self.winner = m
		self:RefreshMember(m)
	end
	self:Finish("won")
end

function RollFrame:IsLocked()
	return self.finished or self.serverClosed or self.playerRolled
end

function RollFrame:CanEditRules()
	return not self:IsLocked() and not self.ruleNote and not self.useSummary
end

-- "yield" while you have a pending Need or Greed roll: marks are live.
function RollFrame:RuleMode()
	return self.default and PENDING[self.default] and "yield" or nil
end

-- "Need if anyone needs" only means something while you Greed and may Need.
function RollFrame:NeedIfAnyActive()
	return self.needIfAny and self.default and self.default ~= "need"
		and self.buttons[1].allowed and true or false
end

-- The toggle shows while a pending Greed can still change.
function RollFrame:ToggleAvailable()
	return self.data and self.default and self.default ~= "need" and self.buttons[1].allowed
		and not self:IsLocked() and not self.ruleNote and true or false
end

function RollFrame:ToggleNeedIfAny()
	if not self:ToggleAvailable() then return end
	self.needIfAny = not self.needIfAny or nil
	self.bufferUntil = GetTime() + Buffer() -- like a mark, buys more time
	self:UpdatePlan()
end

function RollFrame:Marked()
	local list = {}
	for _, m in ipairs(self:Others()) do
		if m.marked then list[#list + 1] = m end
	end
	return list
end

function RollFrame:ClearMarks()
	for _, m in ipairs(self.members) do m.marked = nil end
end

function RollFrame:RefreshCells()
	for _, c in ipairs(self.cells) do
		if c.member and c:IsShown() then PaintCell(c, c.member) end
	end
end

function RollFrame:AllOthersRolled()
	for _, m in ipairs(self:Others()) do
		if not m.status then return false end
	end
	return true
end

-- Button click. Pass rolls straight away. Need/Greed become your pending
-- roll (click again to clear), which goes out once everyone else has rolled
-- or RULE_LEAD seconds before the end - leaving time to mark party members.
function RollFrame:Choose(kind)
	if self:IsLocked() or self.ruleNote then return end
	local btn
	for _, b in ipairs(self.buttons) do
		if b.kind == kind then btn = b end
	end
	if not btn or not btn.allowed then return end

	if not PENDING[kind] then
		self.default, self.needIfAny = nil, nil
		self:ClearMarks()
		self:RefreshCells()
		self:UpdatePlan()
		self:Roll(kind)
		return
	end

	self.default = (self.default ~= kind) and kind or nil
	-- marks mean "Yield to" under Need and Greed alike, so they survive a
	-- switch; cancelling the pending roll drops them
	if not self.default then
		self:ClearMarks()
		self.needIfAny = nil
	end
	self.bufferUntil = GetTime() + Buffer()
	self:RefreshCells()
	self:PaintButtons()
	self:UpdatePlan()
	self:CheckRules()
end

-- Actually roll. The choice shows straight away; chat confirmation locks it
-- in, and a cancelled bind-on-pickup confirmation leaves the buttons usable.
function RollFrame:Roll(kind)
	self.choice = kind
	self:PaintButtons()
	if self.data.isTest then
		self:SetMemberStatus(ns.playerKey, kind)
		if ns.Test then ns.Test:OnPlayerChoice(self) end
	else
		-- A rule rolling on a bind-on-pickup item would otherwise stall on
		-- Blizzard's "this will bind" popup in the last seconds.
		if self.ruleNote and self.data.bop and kind ~= "pass" then self.autoConfirm = kind end
		RollOnLoot(self.rollID, ns.ROLL_TYPE[kind])
	end
end

function RollFrame:OnRulesChanged(m)
	self.bufferUntil = GetTime() + Buffer() -- each mark buys more time
	self:RefreshMember(m)
	self:UpdatePlan()
end

-- Seconds the buffer is still holding back an otherwise-ready roll, or nil.
function RollFrame:BufferLeft()
	local now = GetTime()
	if not self.bufferUntil or now >= self.bufferUntil then return nil end
	if self.endTime - now <= RULE_LEAD or not self:AllOthersRolled() then return nil end
	return self.bufferUntil - now
end

-- What to roll right now, plus a note explaining why. Works from whatever is
-- known: a member who hasn't rolled yet hasn't needed. Yield to wins over
-- Need if anyone needs; with neither triggered, the pending roll goes out.
function RollFrame:ResolveRule()
	if not self:RuleMode() then return end
	for _, m in ipairs(self:Marked()) do
		if m.status == "need" then
			return "pass", Hex(RULE.yield.color, "Passed") .. " - yielded to " .. m.display
		end
	end
	if self:NeedIfAnyActive() then
		for _, m in ipairs(self:Others()) do
			if m.status == "need" then
				return "need", Hex(STYLE.need.border, "Needed") .. " - " .. m.display .. " needed"
			end
		end
	end
	local s = STYLE[self.default]
	return self.default, "Rolled " .. Hex(s.border, s.label)
end

-- Fire once everyone else has rolled, or RULE_LEAD seconds before the end.
-- Near the end nothing waits any more: resolve what we can and always vote.
function RollFrame:CheckRules()
	if self:IsLocked() or self.ruleNote or not self:RuleMode() then return end
	if self.endTime - GetTime() > RULE_LEAD then
		if not self:AllOthersRolled() or self:BufferLeft() then return end
	end
	local kind, note = self:ResolveRule()
	if not kind then return end
	-- a roll the item doesn't allow must never cost us the vote
	local allowed = kind == "pass"
	for _, b in ipairs(self.buttons) do
		if b.kind == kind and b.allowed then allowed = true end
	end
	if not allowed then
		kind, note = "pass", "Rolled " .. Hex(STYLE.pass.border, STYLE.pass.label)
	end
	self.ruleNote = note
	self:UpdatePlan()
	self:Roll(kind)
end

-- "Need  ·  Pass if Tharn or Moki needs". While you Greed, the "Need if
-- anyone needs" toggle sits beside (modern) or under (classic) this line.
function RollFrame:UpdatePlan()
	local text
	if self.ruleNote then
		text = self.ruleNote
	elseif self:RuleMode() then
		local s, r = STYLE[self.default], RULE.yield
		local names = {}
		for _, m in ipairs(self:Marked()) do names[#names + 1] = m.display end
		if #names == 0 then
			text = Hex(s.border, s.label) .. " once everyone has rolled"
			if not self.useSummary then
				text = text .. "  \194\183  click party members to " .. Hex(r.color, r.label) .. " them"
			end
		else
			text = Hex(s.border, s.label) .. "  \194\183  " .. Hex(r.color, "Pass") .. " if "
				.. NameList(names) .. " needs"
		end
		local left = self:BufferLeft()
		self.planCountdown = left and math.ceil(left) or nil
		if left then
			text = text .. "  \194\183  " .. Hex(C.text, "rolling in " .. math.ceil(left) .. "s")
		end
	end
	self.plan:SetText(text or "")
	self:PaintToggle()
	self:SetPlanShown(text ~= nil)
end

-- The plan line adds a row (modern), or a second line when it wraps (toast).
-- The toggle shares the modern row; the toast gives it a line of its own.
function RollFrame:SetPlanShown(shown)
	self.plan:SetShown(shown)
	local toggle = shown and self:ToggleAvailable() or false
	local t = self.toggle
	t:SetShown(toggle)
	if not toggle and GameTooltip:IsOwned(t) then GameTooltip:Hide() end
	local extra = 0
	if Toast() then
		if shown then
			local p = self.plan
			local width = p:GetUnboundedStringWidth() or p:GetStringWidth() or 0
			if width > T_PLAN_W then extra = T_LINE end
		end
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", T_PAD, -(T_STRIP_Y + 6 + T_HEAD + extra + 2))
		if toggle then extra = extra + T_TOGGLE end
	elseif shown then
		extra = PLAN_H
		self.plan:SetWidth(W - PAD * 2 - (toggle and (self.toggleW or 0) + 16 or 0))
	end
	if self.extra == extra then return end
	self.extra = extra
	self:PlaceRows()
end

function RollFrame:PlaceRows()
	local extra = self.extra or 0
	local s, e = self.summary, self.emptyText
	s:ClearAllPoints()
	e:ClearAllPoints()
	self.sep:ClearAllPoints()
	if Toast() then
		local rowY = T_ROW_Y + extra
		self:SetHeight(T_H_FULL + extra)
		self.sep:Hide()
		s:SetPoint("TOPLEFT", T_PAD, -rowY)
		s:SetPoint("TOPRIGHT", -T_PAD, -rowY)
		e:SetPoint("LEFT", self, "TOPLEFT", T_PAD, -(rowY + T_CELL_H / 2))
	else
		local rowY = ROW_Y + extra
		self:SetHeight(H + extra)
		self.sep:Show()
		self.sep:SetPoint("TOPLEFT", 1, -(SEP_Y + extra))
		self.sep:SetPoint("TOPRIGHT", -1, -(SEP_Y + extra))
		s:SetPoint("TOPLEFT", PAD, -rowY)
		s:SetPoint("TOPRIGHT", -PAD, -rowY)
		e:SetPoint("LEFT", self, "TOPLEFT", PAD, -(rowY + CELL_H / 2))
	end
	self:LayoutMembers()
end

-- CONFIRM_LOOT_ROLL for a roll a rule made: confirm it for the player.
function RollFrame:OnConfirmRequest(rollType)
	if not self.autoConfirm or ns.ROLL_TYPE[self.autoConfirm] ~= rollType then return false end
	self.autoConfirm = nil
	if ConfirmLootRoll then ConfirmLootRoll(self.rollID, rollType) end
	if StaticPopup_Hide then StaticPopup_Hide("CONFIRM_LOOT_ROLL", self.rollID) end
	return true
end

-- CANCEL_LOOT_ROLL: the server closed this roll for us. If we already chose,
-- keep the window up to watch the rest of the party.
function RollFrame:OnServerCancel()
	if self.finished then return end
	self.serverClosed = true
	if self.choice then
		self.playerRolled = true
		if self:AllChosen() then self.graceUntil = GetTime() + 2.5 end
		self:PaintButtons()
	else
		self:Finish("closed")
	end
end

function RollFrame:Finish(reason)
	if self.finished then return end
	self.finished = true
	self.finishReason = reason
	self.releaseAt = GetTime() + LINGER
	self:PaintButtons()
	self:UpdateTimer()
end

---------------------------------------------------------------------------
-- Timer
---------------------------------------------------------------------------
function RollFrame:UpdateTimer()
	local remaining = self.endTime - GetTime()
	local pct = math.max(math.min(remaining / self.duration, 1), 0)
	local color = C.timer
	local toast = Toast()

	if self.finished then
		local w = self.winner
		if self.finishReason == "won" and w then
			self.timerText:SetText(w.isPlayer and "You won!" or ("Won by " .. w.display))
			self.timerText:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			color, pct = C.gold, 1
		elseif self.finishReason == "allpassed" then
			self.timerText:SetText("Everyone passed")
			self.timerText:SetTextColor(C.textDim[1], C.textDim[2], C.textDim[3])
			color = C.timerDone
		else
			self.timerText:SetText("Roll closed")
			self.timerText:SetTextColor(C.textDim[1], C.textDim[2], C.textDim[3])
			color = C.timerDone
		end
	elseif remaining > 0 then
		-- the toast's bar already shows the time; its corner only needs the number
		self.timerText:SetText(string.format(toast and "%ds" or "%ds remaining", math.ceil(remaining)))
		self.timerText:SetTextColor(C.text[1], C.text[2], C.text[3])
		if remaining <= 5 then color = C.timerLow end
	else
		self.timerText:SetText("Waiting for results")
		self.timerText:SetTextColor(C.textDim[1], C.textDim[2], C.textDim[3])
	end

	self.bar.fill:SetColor(color)
	self.bar.flatFill:SetVertexColor(color[1], color[2], color[3], 1)
	if pct <= 0 then
		self.bar.fillFrame:Hide()
	else
		local barW = self.barW or BAR_W
		self.bar.fillFrame:SetWidth(math.max(barW * pct, toast and 1 or BAR_H))
		self.bar.fillFrame:Show()
	end
end

function RollFrame:OnUpdate(elapsed)
	self.tick = (self.tick or 0) + elapsed
	if self.tick < 0.05 then return end
	self.tick = 0

	local now = GetTime()
	if self.releaseAt then
		local left = self.releaseAt - now
		if left <= 0 then
			ns:Release(self)
			return
		elseif left < FADE then
			self:SetAlpha(left / FADE)
		end
		return
	end

	self:CheckRules()
	if not self.ruleNote and self:RuleMode() then
		local left = self:BufferLeft()
		if (left and math.ceil(left) or nil) ~= self.planCountdown then self:UpdatePlan() end
	end
	if not self.expired and now >= self.endTime then
		self.expired = true
		if self.data.isTest then
			if ns.Test then ns.Test:Resolve(self) end
		else
			self.graceUntil = math.min(self.graceUntil or math.huge, now + 3)
		end
	end
	if self.graceUntil and now >= self.graceUntil then
		self:Finish("timeout")
		return
	end
	self:UpdateTimer()
end
