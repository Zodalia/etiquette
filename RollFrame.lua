-- Etiquette: one roll window (item, roll buttons, timer, party status row).
local _, ns = ...
local C, STYLE, ROLE = ns.C, ns.STYLE, ns.ROLE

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
local MAX_CELLS   = 5
local LINGER      = 4     -- seconds a finished window stays up
local FADE        = 0.4

ns.FRAME_W, ns.FRAME_H = W, H

local RollFrame = {}

---------------------------------------------------------------------------
-- Status badge (party row + raid summary)
---------------------------------------------------------------------------
local function CreateBadge(parent, size)
	local b = CreateFrame("Frame", nil, parent)
	b:SetSize(size, size)
	b.box = ns.Box(b, 6, 2)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(size * 0.62, size * 0.62)
	b.icon:SetPoint("CENTER")
	b.dots = ns.Font(b:CreateFontString(nil, "ARTWORK"), 14, C.textDim)
	b.dots:SetPoint("CENTER", 0, 3)
	b.dots:SetText("...")

	function b:SetStatus(status)
		local s = status and STYLE[status]
		if s then
			self.box:SetColors(s.fill, s.border)
			ns.Icon(self.icon, s.icon)
			self.icon:SetVertexColor(s.fg[1], s.fg[2], s.fg[3])
			self.icon:Show()
			self.dots:Hide()
		else
			self.box:SetColors(C.waitFill, C.waitBorder)
			self.icon:Hide()
			self.dots:Show()
		end
	end
	b:SetStatus(nil)
	return b
end

---------------------------------------------------------------------------
-- Roll buttons
---------------------------------------------------------------------------
local function ButtonOnEnter(self)
	self.hover = true
	self.owner:PaintButtons()
	if self.reason then
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.reason, 1, 0.3, 0.3, 1, true)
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
	b:SetSize(BTN_W, BTN_H)
	b.box = ns.Box(b, 7, 2)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(24, 24)
	b.label = ns.Font(b:CreateFontString(nil, "ARTWORK"), 16)
	b.label:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
	b:SetScript("OnEnter", ButtonOnEnter)
	b:SetScript("OnLeave", ButtonOnLeave)
	b:SetScript("OnClick", ButtonOnClick)
	return b
end

-- Point a button at a choice ("greed" button may become "transmog").
local function SetButtonKind(b, kind)
	b.kind = kind
	local s = STYLE[kind]
	ns.Icon(b.icon, s.icon)
	b.label:SetText(s.label)
	local total = 24 + 8 + (b.label:GetStringWidth() or 0)
	b.icon:ClearAllPoints()
	b.icon:SetPoint("LEFT", math.max((BTN_W - total) / 2, 8), 0)
end

function RollFrame:PaintButtons()
	local locked = self.finished or self.serverClosed or self.playerRolled
	for _, b in ipairs(self.buttons) do
		local s = STYLE[b.kind]
		local alpha = 1
		if not b.allowed then
			b.box:SetColors(C.disFill, C.disBorder)
			b.icon:SetVertexColor(s.fg[1], s.fg[2], s.fg[3], 0.3)
			b.label:SetTextColor(s.fg[1], s.fg[2], s.fg[3], 0.3)
		else
			local fill, border = s.fill, s.border
			local chosen = self.choice == b.kind
			if chosen then
				border = ns.Lighten(s.border, 0.45)
			elseif b.hover and not locked then
				fill = ns.Lighten(s.fill, 0.10)
				border = ns.Lighten(s.border, 0.15)
			end
			b.box:SetColors(fill, border)
			b.icon:SetVertexColor(s.fg[1], s.fg[2], s.fg[3], 1)
			b.label:SetTextColor(s.fg[1], s.fg[2], s.fg[3], 1)
			if (self.choice and not chosen) or (locked and not chosen) then alpha = 0.35 end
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
	GameTooltip:Show()
end

local function CellOnLeave(self)
	if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function CreateCell(parent)
	local c = CreateFrame("Frame", nil, parent)
	c:SetHeight(CELL_H)
	c:EnableMouse(true)
	c:SetScript("OnEnter", CellOnEnter)
	c:SetScript("OnLeave", CellOnLeave)

	c.divider = c:CreateTexture(nil, "BORDER")
	c.divider:SetColorTexture(C.divider[1], C.divider[2], C.divider[3], 1)
	c.divider:SetWidth(1)
	c.divider:SetPoint("TOPLEFT", 0, 0)
	c.divider:SetPoint("BOTTOMLEFT", 0, 0)

	c.holder = CreateFrame("Frame", nil, c)
	c.holder:SetSize(CELL_H, CELL_H)
	c.holderBox = ns.Box(c.holder, 6, 2)
	c.holderBox:SetColors(C.portraitBg, C.portrait)
	c.portrait = c.holder:CreateTexture(nil, "ARTWORK")
	c.portrait:SetPoint("TOPLEFT", 2, -2)
	c.portrait:SetPoint("BOTTOMRIGHT", -2, 2)

	c.badge = CreateBadge(c, BADGE)

	c.name = ns.Font(c:CreateFontString(nil, "ARTWORK"), 15, C.text)
	c.name:SetJustifyH("LEFT")
	c.name:SetWordWrap(false)
	c.name:SetPoint("TOPLEFT", c.holder, "TOPRIGHT", 9, -2)

	c.role = c:CreateTexture(nil, "ARTWORK")
	c.role:SetSize(15, 15)
	c.role:SetPoint("BOTTOMLEFT", c.holder, "BOTTOMRIGHT", 9, 2)

	c.rollText = ns.Font(c:CreateFontString(nil, "ARTWORK"), 12, C.textDim)
	c.rollText:SetPoint("LEFT", c.role, "RIGHT", 6, 0)
	return c
end

local function PaintCell(c, m)
	c.member = m
	c.name:SetText(m.display)
	if m.winner then
		c.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
		ns.Icon(c.role, "crown")
		c.role:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	else
		c.name:SetTextColor(C.text[1], C.text[2], C.text[3])
		local r = ROLE[m.role or "melee"]
		ns.Icon(c.role, r.icon)
		c.role:SetVertexColor(r.color[1], r.color[2], r.color[3])
	end
	c.rollText:SetText(m.roll and tostring(m.roll) or "")
	c.badge:SetStatus(m.status or (m.isPlayer and c:GetParent().choice) or nil)

	if m.unit and UnitExists(m.unit) then
		SetPortraitTexture(c.portrait, m.unit)
		c.portrait:SetTexCoord(0.12, 0.88, 0.12, 0.88)
	else
		c.portrait:SetTexture(m.portrait or "Interface\\Icons\\INV_Misc_QuestionMark")
		c.portrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
end

---------------------------------------------------------------------------
-- Raid summary (shown instead of portraits when the group is > 5)
---------------------------------------------------------------------------
local SUMMARY = { "need", "greed", "pass", "waiting" }

local function CreateSummary(parent)
	local s = CreateFrame("Frame", nil, parent)
	s:SetHeight(CELL_H)
	s.chips = {}
	local prev
	for i, kind in ipairs(SUMMARY) do
		local chip = CreateFrame("Frame", nil, s)
		chip:SetSize(120, CELL_H)
		if prev then chip:SetPoint("LEFT", prev, "RIGHT", 14, 0) else chip:SetPoint("LEFT") end
		chip.badge = CreateBadge(chip, BADGE)
		chip.badge:SetPoint("LEFT")
		chip.badge:SetStatus(kind ~= "waiting" and kind or nil)
		chip.text = ns.Font(chip:CreateFontString(nil, "ARTWORK"), 15, C.text)
		chip.text:SetPoint("LEFT", chip.badge, "RIGHT", 8, 0)
		s.chips[kind] = chip
		prev = chip
	end
	return s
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

function ns.CreateRollFrame(parent)
	local f = CreateFrame("Frame", nil, parent)
	for k, v in pairs(RollFrame) do f[k] = v end
	f:SetSize(W, H)
	f:Hide()
	f:EnableMouse(true)

	f.bg = ns.Box(f, 12, 1, -8)
	f.bg:SetColors(C.panel, C.panelBorder)

	-- item icon
	local ib = CreateFrame("Button", nil, f)
	ib:SetSize(ICON, ICON)
	ib:SetPoint("TOPLEFT", PAD, -PAD)
	ib.box = ns.Box(ib, 8, 3)
	ib.tex = ib:CreateTexture(nil, "ARTWORK")
	ib.tex:SetPoint("TOPLEFT", 3, -3)
	ib.tex:SetPoint("BOTTOMRIGHT", -3, 3)
	ib.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ib.count = ns.Font(ib:CreateFontString(nil, "OVERLAY"), 13, { 1, 1, 1 })
	ib.count:SetPoint("BOTTOMRIGHT", -5, 5)
	ib:SetScript("OnEnter", IconOnEnter)
	ib:SetScript("OnLeave", IconOnLeave)
	ib:SetScript("OnClick", IconOnClick)
	f.iconButton = ib

	-- buttons, right aligned: [Need] [Greed] [Pass]
	f.buttons = {
		CreateButton(f, "need"),
		CreateButton(f, "greed"),
		CreateButton(f, "pass"),
	}
	local btnY = -(PAD + (ICON - BTN_H) / 2)
	f.buttons[3]:SetPoint("TOPRIGHT", -PAD, btnY)
	f.buttons[2]:SetPoint("TOPRIGHT", f.buttons[3], "TOPLEFT", -BTN_GAP, 0)
	f.buttons[1]:SetPoint("TOPRIGHT", f.buttons[2], "TOPLEFT", -BTN_GAP, 0)

	f.vdivider = f:CreateTexture(nil, "BORDER")
	f.vdivider:SetColorTexture(C.divider[1], C.divider[2], C.divider[3], 1)
	f.vdivider:SetSize(1, ICON - 8)
	f.vdivider:SetPoint("RIGHT", f.buttons[1], "LEFT", -16, 0)

	-- name + subtitle
	local textW = W - PAD - ICON - 14 - (BTN_W * 3 + BTN_GAP * 2 + PAD + 32)
	f.title = ns.Font(f:CreateFontString(nil, "ARTWORK"), 21)
	f.title:SetJustifyH("LEFT")
	f.title:SetWordWrap(false)
	f.title:SetWidth(textW)
	f.title:SetPoint("TOPLEFT", ib, "TOPRIGHT", 14, -6)
	f.subtitle = ns.Font(f:CreateFontString(nil, "ARTWORK"), 14, C.textDim)
	f.subtitle:SetJustifyH("LEFT")
	f.subtitle:SetWordWrap(false)
	f.subtitle:SetWidth(textW)
	f.subtitle:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -7)

	-- timer
	f.bar = CreateFrame("Frame", nil, f)
	f.bar:SetSize(BAR_W, BAR_H)
	f.bar:SetPoint("TOPLEFT", PAD, -TIMER_Y)
	f.bar.track = ns.Rounded(f.bar, "BACKGROUND", 0, BAR_H / 2, 0)
	f.bar.track:SetColor(C.track)
	f.bar.fillFrame = CreateFrame("Frame", nil, f.bar)
	f.bar.fillFrame:SetPoint("TOPLEFT")
	f.bar.fillFrame:SetPoint("BOTTOMLEFT")
	f.bar.fillFrame:SetWidth(BAR_W)
	f.bar.fill = ns.Rounded(f.bar.fillFrame, "ARTWORK", 0, BAR_H / 2, 0)
	f.timerText = ns.Font(f:CreateFontString(nil, "ARTWORK"), 15, C.text)
	f.timerText:SetJustifyH("RIGHT")
	f.timerText:SetPoint("RIGHT", f, "TOPRIGHT", -PAD, -(TIMER_Y + BAR_H / 2))

	-- full-width separator
	f.sep = f:CreateTexture(nil, "BORDER")
	f.sep:SetColorTexture(C.divider[1], C.divider[2], C.divider[3], 1)
	f.sep:SetHeight(1)
	f.sep:SetPoint("TOPLEFT", 1, -SEP_Y)
	f.sep:SetPoint("TOPRIGHT", -1, -SEP_Y)

	-- party row
	f.cells = {}
	for i = 1, MAX_CELLS do f.cells[i] = CreateCell(f) end
	f.summary = CreateSummary(f)
	f.summary:SetPoint("TOPLEFT", PAD, -ROW_Y)
	f.summary:SetPoint("TOPRIGHT", -PAD, -ROW_Y)

	-- pop-in animation
	f.anim = f:CreateAnimationGroup()
	local a = f.anim:CreateAnimation("Alpha")
	a:SetFromAlpha(0)
	a:SetToAlpha(1)
	a:SetDuration(0.2)
	a:SetSmoothing("OUT")

	f:SetScript("OnUpdate", f.OnUpdate)
	return f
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
	self.link = data.link
	self.duration = math.max(data.duration or 60, 1)
	self.endTime = GetTime() + (data.remaining or self.duration)
	self:SetAlpha(1)

	local r, g, b = ns.QualityColor(data.quality)
	self.iconButton.box:SetColors({ 0.05, 0.06, 0.08, 1 }, { r, g, b, 1 })
	self.iconButton.tex:SetTexture(data.texture)
	self.iconButton.count:SetText((data.count or 1) > 1 and data.count or "")
	self.title:SetText(data.name or "")
	self.title:SetTextColor(r, g, b)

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
			m.status, m.roll, m.winner = prev.status, prev.roll, prev.winner
		end
		self.members[#self.members + 1] = m
		if m.key then self.byKey[m.key] = m end
	end
	self:LayoutMembers()
end

function RollFrame:LayoutMembers()
	local list = self.members
	local n = #list
	if n > MAX_CELLS then
		for _, c in ipairs(self.cells) do c:Hide() end
		self.summary:Show()
		self:PaintSummary()
		return
	end
	self.summary:Hide()
	local inner = W - PAD * 2
	local cw = math.min(inner / math.max(n, 1), inner / 4)
	for i, c in ipairs(self.cells) do
		local m = list[i]
		if m then
			local left = (i == 1) and 0 or 12
			local right = (i == n) and 0 or 10
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", PAD + (i - 1) * cw, -ROW_Y)
			c:SetWidth(cw)
			c.divider:SetShown(i > 1)
			c.holder:ClearAllPoints()
			c.holder:SetPoint("LEFT", left, 0)
			c.badge:ClearAllPoints()
			c.badge:SetPoint("RIGHT", -right, 0)
			c.name:SetWidth(math.max(cw - left - CELL_H - 9 - BADGE - right - 6, 10))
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
	for _, m in ipairs(self.members) do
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
	if #self.members > MAX_CELLS then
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

function RollFrame:Choose(kind)
	if self.finished or self.serverClosed or self.playerRolled then return end
	local btn
	for _, b in ipairs(self.buttons) do
		if b.kind == kind then btn = b end
	end
	if not btn or not btn.allowed then return end

	-- Optimistic: show the choice now (PaintCell falls back to self.choice
	-- for the player). Chat confirmation locks it in; a cancelled
	-- bind-on-pickup confirmation leaves the buttons usable.
	self.choice = kind
	local me = ns.playerKey and self.byKey[ns.playerKey]
	if me then self:RefreshMember(me) end
	self:PaintButtons()

	if self.data.isTest then
		self:SetMemberStatus(ns.playerKey, kind)
		if ns.Test then ns.Test:OnPlayerChoice(self) end
	else
		RollOnLoot(self.rollID, ns.ROLL_TYPE[kind])
	end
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
		self.timerText:SetText(string.format("%ds remaining", math.ceil(remaining)))
		self.timerText:SetTextColor(C.text[1], C.text[2], C.text[3])
		if remaining <= 5 then color = C.timerLow end
	else
		self.timerText:SetText("Waiting for results")
		self.timerText:SetTextColor(C.textDim[1], C.textDim[2], C.textDim[3])
	end

	self.bar.fill:SetColor(color)
	if pct <= 0 then
		self.bar.fillFrame:Hide()
	else
		self.bar.fillFrame:SetWidth(math.max(BAR_W * pct, BAR_H))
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
