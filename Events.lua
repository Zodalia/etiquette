-- Etiquette: loot roll events, party status tracking, stacking, slash commands.
local _, ns = ...
local C = ns.C

local DEFAULTS = {
	point = "TOP", relPoint = "TOP", x = 0, y = -140,
	scale = 1, grow = "down", locked = true,
}

ns.active = {}  -- open roll windows, top to bottom
ns.byRoll = {}  -- rollID -> window
ns.pool = {}

-- Loot roll API (guarded so a renamed/moved function can't break loading).
local API = {
	GetItemInfo = (C_LootRoll and C_LootRoll.GetLootRollItemInfo) or GetLootRollItemInfo,
	GetItemLink = (C_LootRoll and C_LootRoll.GetLootRollItemLink) or GetLootRollItemLink,
	GetTimeLeft = (C_LootRoll and C_LootRoll.GetLootRollTimeLeft) or GetLootRollTimeLeft,
	GetActive   = (C_LootRoll and C_LootRoll.GetActiveLootRollIDs) or GetActiveLootRollIDs,
}

---------------------------------------------------------------------------
-- Anchor + stacking
---------------------------------------------------------------------------
local function SavePosition(self)
	local point, _, relPoint, x, y = self:GetPoint(1)
	local db = ns.db
	db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
end

function ns:CreateAnchor()
	local a = CreateFrame("Frame", "EtiquetteAnchor", UIParent)
	a:SetSize(ns.FRAME_W, 40)
	a:SetFrameStrata("HIGH")
	a:SetClampedToScreen(true)
	a:SetMovable(true)
	a:RegisterForDrag("LeftButton")
	a:SetScript("OnDragStart", a.StartMoving)
	a:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SavePosition(self)
	end)

	a.mover = CreateFrame("Frame", nil, a)
	a.mover:SetAllPoints()
	local box = ns.Box(a.mover, 10, 1)
	box:SetColors({ 0.07, 0.25, 0.40, 0.85 }, C.timer)
	a.mover.text = ns.Font(a.mover:CreateFontString(nil, "OVERLAY"), 14, C.text)
	a.mover.text:SetPoint("CENTER")
	a.mover.text:SetText("Etiquette loot rolls - drag to move, /etq lock when done")
	self.anchor = a
	self:ApplySettings()
end

function ns:ApplySettings()
	local a, db = self.anchor, self.db
	a:ClearAllPoints()
	a:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
	a:SetScale(db.scale)
	a:EnableMouse(not db.locked)
	a.mover:SetShown(not db.locked)
	self:Layout()
end

function ns:Layout()
	local up = self.db.grow == "up"
	local prev
	for _, f in ipairs(self.active) do
		f:ClearAllPoints()
		if not prev then
			if up then f:SetPoint("BOTTOM", self.anchor, "BOTTOM") else f:SetPoint("TOP", self.anchor, "TOP") end
		elseif up then
			f:SetPoint("BOTTOM", prev, "TOP", 0, 8)
		else
			f:SetPoint("TOP", prev, "BOTTOM", 0, -8)
		end
		prev = f
	end
end

function ns:Acquire()
	return table.remove(self.pool) or ns.CreateRollFrame(self.anchor)
end

function ns:Release(f)
	f:Hide()
	f:ClearAllPoints()
	if f.rollID and self.byRoll[f.rollID] == f then self.byRoll[f.rollID] = nil end
	for i, g in ipairs(self.active) do
		if g == f then table.remove(self.active, i) break end
	end
	f.data, f.rollID = nil, nil
	self.pool[#self.pool + 1] = f
	self:Layout()
end

function ns:Open(data, members)
	local f = self:Acquire()
	self.byRoll[data.rollID] = f
	self.active[#self.active + 1] = f
	f:Setup(data, members)
	self:Layout()
	if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end
	return f
end

---------------------------------------------------------------------------
-- Group members
---------------------------------------------------------------------------
local CASTER = { MAGE = true, WARLOCK = true, PRIEST = true, EVOKER = true }
local INTELLECT = LE_UNIT_STAT_INTELLECT or 4

function ns.RoleKind(unit, class)
	local role = UnitGroupRolesAssigned and ns.Safe(UnitGroupRolesAssigned(unit))
	if role == "TANK" then return "tank" end
	if role == "HEALER" then return "healer" end
	if UnitIsUnit(unit, "player") and GetSpecialization and GetSpecializationInfo then
		local spec = GetSpecialization()
		if spec then
			local _, _, _, _, specRole, primaryStat = GetSpecializationInfo(spec)
			if role ~= "DAMAGER" then
				if specRole == "TANK" then return "tank" end
				if specRole == "HEALER" then return "healer" end
			end
			if primaryStat then return primaryStat == INTELLECT and "caster" or "melee" end
		end
	end
	return CASTER[class or ""] and "caster" or "melee"
end

function ns:BuildMembers()
	local list = {}
	local function add(unit)
		if not UnitExists(unit) then return end
		local name = ns.Safe(UnitName(unit))
		local _, class = UnitClass(unit)
		local isPlayer = UnitIsUnit(unit, "player")
		list[#list + 1] = {
			unit = unit,
			key = name and ns.Key(name) or nil,
			display = isPlayer and (YOU or "You") or name or "?",
			class = class,
			role = ns.RoleKind(unit, class),
			isPlayer = isPlayer,
		}
	end
	if IsInRaid and IsInRaid() then
		for i = 1, GetNumGroupMembers() do add("raid" .. i) end
	else
		add("player")
		for i = 1, 4 do add("party" .. i) end
	end
	return list
end

function ns:RefreshMembers()
	for _, f in ipairs(self.active) do
		if not f.data.isTest and not f.finished then f:SetMembers(self:BuildMembers()) end
	end
end

---------------------------------------------------------------------------
-- Rolls
---------------------------------------------------------------------------
function ns:StartRoll(rollID, rollTime)
	if self.byRoll[rollID] or not API.GetItemInfo then return end
	local texture, name, count, quality, bop, canNeed, canGreed, canDisenchant,
		reasonNeed, reasonGreed, reasonDisenchant, deSkillRequired, canTransmog = API.GetItemInfo(rollID)
	if not name then return end

	local duration = (rollTime or 60000) / 1000
	local left = API.GetTimeLeft and API.GetTimeLeft(rollID)
	self:Open({
		rollID = rollID,
		texture = texture, name = name, count = count, quality = quality, bop = bop,
		canNeed = canNeed, canGreed = canGreed, canTransmog = canTransmog,
		reasonNeed = reasonNeed, reasonGreed = reasonGreed,
		link = API.GetItemLink and API.GetItemLink(rollID),
		duration = duration,
		remaining = left and left > 0 and math.min(left / 1000, duration) or duration,
	}, self:BuildMembers())
end

-- Pick up rolls that were already open (e.g. after /reload).
function ns:ScanActiveRolls()
	if not API.GetActive then return end
	local ids = API.GetActive()
	if type(ids) ~= "table" then return end
	for _, id in ipairs(ids) do
		local left = API.GetTimeLeft and API.GetTimeLeft(id)
		if left and left > 0 then self:StartRoll(id, left) end
	end
end

---------------------------------------------------------------------------
-- Chat parsing: turns CHAT_MSG_LOOT lines into party roll statuses.
---------------------------------------------------------------------------
-- { global string, kind, isSelf } -- order matters: more specific first.
local RULE_DEFS = {
	{ "LOOT_ROLL_PASSED_SELF_AUTO",       "pass",       true },
	{ "LOOT_ROLL_NEED_SELF",              "need",       true },
	{ "LOOT_ROLL_GREED_SELF",             "greed",      true },
	{ "LOOT_ROLL_TRANSMOG_SELF",          "transmog",   true },
	{ "LOOT_ROLL_DISENCHANT_SELF",        "disenchant", true },
	{ "LOOT_ROLL_PASSED_SELF",            "pass",       true },
	{ "LOOT_ROLL_YOU_WON",                "won",        true },
	{ "LOOT_ROLL_PASSED_AUTO",            "pass" },
	{ "LOOT_ROLL_PASSED_AUTO_FEMALE",     "pass" },
	{ "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "need" },
	{ "LOOT_ROLL_ROLLED_NEED",            "need" },
	{ "LOOT_ROLL_ROLLED_GREED",           "greed" },
	{ "LOOT_ROLL_ROLLED_TRANSMOG",        "transmog" },
	{ "LOOT_ROLL_ROLLED_DE",              "disenchant" },
	{ "LOOT_ROLL_NEED",                   "need" },
	{ "LOOT_ROLL_GREED",                  "greed" },
	{ "LOOT_ROLL_TRANSMOG",               "transmog" },
	{ "LOOT_ROLL_DISENCHANT",             "disenchant" },
	{ "LOOT_ROLL_ALL_PASSED",             "allpassed" },
	{ "LOOT_ROLL_PASSED",                 "pass" },
	{ "LOOT_ROLL_WON",                    "won" },
}

-- "%s has selected Need for: %s" -> "^(.+) has selected Need for: (.+)$"
function ns.FormatToPattern(fmt)
	local p = fmt:gsub("%%%d+%$", "%%")
	p = p:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
	p = p:gsub("%%s", "(.+)")
	p = p:gsub("%%d", "(%%d+)")
	return "^" .. p .. "$"
end

function ns:BuildRules()
	self.rules = {}
	for _, def in ipairs(RULE_DEFS) do
		local fmt = _G[def[1]]
		if type(fmt) == "string" and fmt ~= "" then
			self.rules[#self.rules + 1] = { pattern = ns.FormatToPattern(fmt), kind = def[2], isSelf = def[3] }
		end
	end
end

local function ItemID(link)
	return link and tonumber(link:match("item:(%d+)"))
end

-- Find the open roll window a chat line refers to. Identical items can be up
-- for roll at once, so prefer a window where this player is still undecided
-- (and, for our own confirmations, the window where we clicked that choice).
function ns:FindRoll(link, key, kind, isResult, isSelf)
	local id = ItemID(link)
	local first, fallback
	for _, f in ipairs(self.active) do
		if not f.data.isTest and (f.link == link or (id and ItemID(f.link) == id)) then
			first = first or f
			local m = key and f.byKey[key]
			if kind == "won" or kind == "allpassed" then
				if not f.winner and f.finishReason ~= "allpassed" then return f end
			elseif m and isResult then
				if not m.roll then return f end
			elseif m and not m.status then
				if not isSelf or f.choice == kind then return f end
				fallback = fallback or f
			end
		end
	end
	return fallback or first
end

function ns:OnLootMessage(msg)
	msg = ns.Safe(msg)
	if type(msg) ~= "string" or not next(self.byRoll) then return end
	for _, rule in ipairs(self.rules) do
		local caps = { msg:match(rule.pattern) }
		if caps[1] then
			local link, name, roll
			for _, c in ipairs(caps) do
				if c:find("|H", 1, true) then link = c
				elseif tonumber(c) then roll = tonumber(c)
				else name = c end
			end
			if rule.isSelf then name = UnitName("player") end
			if not link then return end
			local key = ns.Key(name)
			local f = self:FindRoll(link, key, rule.kind, roll ~= nil, rule.isSelf)
			if not f then return end

			if rule.kind == "allpassed" then
				f:Finish("allpassed")
			elseif rule.kind == "won" then
				f:SetWinner(key)
			elseif roll then
				f:SetMemberRoll(key, roll)
			else
				f:SetMemberStatus(key, rule.kind)
			end
			return
		end
	end
end

---------------------------------------------------------------------------
-- Hide Blizzard's own group loot frames
---------------------------------------------------------------------------
function ns:SuppressBlizzard()
	if UIParent then UIParent:UnregisterEvent("START_LOOT_ROLL") end
	for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
		local f = _G["GroupLootFrame" .. i]
		if f then
			f:UnregisterEvent("START_LOOT_ROLL")
			f:Hide()
			f:HookScript("OnShow", f.Hide)
		end
	end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
ns.eventFrame = events

local handlers = {}

function handlers.PLAYER_LOGIN()
	EtiquetteDB = EtiquetteDB or {}
	for k, v in pairs(DEFAULTS) do
		if EtiquetteDB[k] == nil then EtiquetteDB[k] = v end
	end
	ns.db = EtiquetteDB
	ns.playerKey = ns.Key(UnitName("player"))
	ns:BuildRules()
	ns:CreateAnchor()
	ns:SuppressBlizzard()
	ns:ScanActiveRolls()
end

function handlers.START_LOOT_ROLL(rollID, rollTime)
	ns:StartRoll(rollID, rollTime)
end

function handlers.CANCEL_LOOT_ROLL(rollID)
	local f = ns.byRoll[rollID]
	if f then f:OnServerCancel() end
end

function handlers.CANCEL_ALL_LOOT_ROLLS()
	for _, f in ipairs(ns.active) do
		if not f.data.isTest then f:Finish("closed") end
	end
end

function handlers.CHAT_MSG_LOOT(msg)
	local ok, err = pcall(ns.OnLootMessage, ns, msg)
	if not ok and ns.db and ns.db.debug then ns.Print(err) end
end

function handlers.GROUP_ROSTER_UPDATE()
	ns:RefreshMembers()
end
handlers.PLAYER_ROLES_ASSIGNED = handlers.GROUP_ROSTER_UPDATE

for event in pairs(handlers) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local HELP = {
	"/etq test [n] - show n sample roll windows (default 3)",
	"/etq unlock | lock - move the roll windows",
	"/etq scale <0.5-2> - window scale",
	"/etq grow up | down - stack direction",
	"/etq reset - reset position and settings",
}

SLASH_ETIQUETTE1 = "/etiquette"
SLASH_ETIQUETTE2 = "/etq"
SlashCmdList.ETIQUETTE = function(input)
	local cmd, arg = (input or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
	local db = ns.db
	if cmd == "test" then
		ns.Test:Start(tonumber(arg) or 3)
	elseif cmd == "unlock" or cmd == "lock" then
		db.locked = cmd == "lock"
		ns:ApplySettings()
		ns.Print(db.locked and "Locked." or "Unlocked - drag the blue bar.")
	elseif cmd == "scale" and tonumber(arg) then
		db.scale = math.max(0.5, math.min(2, tonumber(arg)))
		ns:ApplySettings()
		ns.Print("Scale set to " .. db.scale)
	elseif cmd == "grow" and (arg == "up" or arg == "down") then
		db.grow = arg
		ns:ApplySettings()
		ns.Print("Windows now stack " .. arg .. ".")
	elseif cmd == "reset" then
		for k, v in pairs(DEFAULTS) do db[k] = v end
		ns:ApplySettings()
		ns.Print("Settings reset.")
	else
		for _, line in ipairs(HELP) do ns.Print(line) end
	end
end
