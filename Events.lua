-- Etiquette: loot roll events, party status tracking, stacking, slash commands.
local _, ns = ...
local C = ns.C

local DEFAULTS = {
	point = "TOP", relPoint = "TOP", x = 0, y = -140,
	scale = 1, grow = "down", locked = true,
	buffer = 4,
	theme = "modern",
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
	a:SetSize((ns.FrameSize()), 40)
	a:SetFrameStrata("HIGH")
	a:SetClampedToScreen(true)
	a:SetMovable(true)

	-- Drag handle. Shown by /etq unlock (a 40px bar) and in the game's Edit
	-- Mode (the full footprint of one roll window, like Blizzard's frames).
	local m = CreateFrame("Frame", nil, a)
	m:SetFrameLevel(a:GetFrameLevel() + 50)
	m:EnableMouse(true)
	m:RegisterForDrag("LeftButton")
	m:SetScript("OnDragStart", function() a:StartMoving() a.moving = true end)
	m:SetScript("OnDragStop", function() ns:StopMoving() end)
	m.box = ns.Box(m, 10, 1)
	m.text = ns.Font(m:CreateFontString(nil, "OVERLAY"), 14, C.text, "mover")
	m.text:SetPoint("CENTER")
	a.mover = m
	self.anchor = a
	self:ApplySettings()
	self:HookEditMode()
end

function ns:StopMoving()
	local a = self.anchor
	if not a.moving then return end
	a.moving = nil
	a:StopMovingOrSizing()
	SavePosition(a)
end

function ns:ApplySettings()
	local a, db = self.anchor, self.db
	a:ClearAllPoints()
	a:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
	a:SetScale(db.scale)
	local frameW, frameH = ns.FrameSize() -- depends on the theme
	a:SetWidth(frameW)

	local m = a.mover
	m:ClearAllPoints()
	if self.editMode then
		-- Cover where the first window will appear.
		m:SetSize(frameW, frameH)
		m:SetPoint(db.grow == "up" and "BOTTOM" or "TOP")
		m.box:SetColors({ 0.04, 0.30, 0.55, 0.45 }, { 0.30, 0.65, 1.00, 1 })
		m.text:SetText("Etiquette Loot Rolls")
	else
		m:SetAllPoints()
		m.box:SetColors({ 0.07, 0.25, 0.40, 0.85 }, C.timer)
		m.text:SetText("Etiquette loot rolls - drag to move, /etq lock when done")
	end
	local show = self.editMode or not db.locked
	if not show then self:StopMoving() end
	m:SetShown(show)
	self:Layout()
end

-- Follow the game's Edit Mode: show the drag handle while it is open.
function ns:SetEditMode(active)
	active = not not active
	if self.editMode == active then return end
	self.editMode = active
	self:ApplySettings()
end

function ns:HookEditMode()
	local emf = EditModeManagerFrame
	local function enter() ns:SetEditMode(true) end
	local function exit() ns:SetEditMode(false) end
	if EventRegistry and EventRegistry.RegisterCallback then
		EventRegistry:RegisterCallback("EditMode.Enter", enter, ns)
		EventRegistry:RegisterCallback("EditMode.Exit", exit, ns)
	elseif emf and hooksecurefunc then
		if emf.EnterEditMode then hooksecurefunc(emf, "EnterEditMode", enter) end
		if emf.ExitEditMode then hooksecurefunc(emf, "ExitEditMode", exit) end
	end
	if emf and emf.IsEditModeActive and emf:IsEditModeActive() then enter() end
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
function ns.RoleKind(unit)
	local role = UnitGroupRolesAssigned and ns.Safe(UnitGroupRolesAssigned(unit))
	if role == "TANK" then return "tank" end
	if role == "HEALER" then return "healer" end
	if role ~= "DAMAGER" and UnitIsUnit(unit, "player") and GetSpecialization and GetSpecializationInfo then
		local spec = GetSpecialization()
		if spec then
			local _, _, _, _, specRole = GetSpecializationInfo(spec)
			if specRole == "TANK" then return "tank" end
			if specRole == "HEALER" then return "healer" end
		end
	end
	return "dps"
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
			role = ns.RoleKind(unit),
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
-- Chat text with escape codes made visible, for debug output.
local function Plain(s)
	return (tostring(s):gsub("|", "||"))
end

local function MemberKeys(f)
	local keys = {}
	for _, m in ipairs(f.members or {}) do keys[#keys + 1] = tostring(m.key) end
	return table.concat(keys, ", ")
end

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
	local f = self.byRoll[rollID]
	self:Trace("roll " .. rollID .. " started: " .. Plain(f.link or "no link") .. " - members: " .. MemberKeys(f))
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

-- Ordinary loot lines ("X receives loot: ...") that share CHAT_MSG_LOOT with
-- roll lines. They carry nothing about rolls, so they are skipped quietly
-- instead of being reported as unmatched in debug mode.
local IGNORE_DEFS = {
	"LOOT_ITEM", "LOOT_ITEM_MULTIPLE",
	"LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE",
	"LOOT_ITEM_PUSHED", "LOOT_ITEM_PUSHED_MULTIPLE",
	"LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
	"LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
	"LOOT_ITEM_BONUS_ROLL", "LOOT_ITEM_BONUS_ROLL_MULTIPLE",
	"LOOT_ITEM_BONUS_ROLL_SELF", "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE",
	"LOOT_ITEM_REFUND", "LOOT_ITEM_REFUND_MULTIPLE",
	"CREATED_ITEM", "CREATED_ITEM_MULTIPLE",
	"LOOT_DISENCHANT_CREDIT",
}

-- Modern clients prefix many LOOT_ROLL_* strings with a loot history link:
-- "|HlootHistory:%d|h[Loot]|h: %s has selected Need for: %s". Its number is a
-- history index, not a roll value, so it is stripped from formats and chat
-- lines alike before matching.
local HISTORY_LINK = "|HlootHistory:[^|]*|h.-|h:?%s*"

function ns.StripHistoryLink(s)
	return (s:gsub(HISTORY_LINK, ""))
end

-- "%s has selected Need for: %s" -> "^(.+) has selected Need for: (.+)$"
function ns.FormatToPattern(fmt)
	local p = ns.StripHistoryLink(fmt):gsub("%%%d+%$", "%%")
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
	self.ignore = {}
	for _, name in ipairs(IGNORE_DEFS) do
		local fmt = _G[name]
		if type(fmt) == "string" and fmt ~= "" then
			self.ignore[#self.ignore + 1] = ns.FormatToPattern(fmt)
		end
	end
end

function ns:IsIgnoredLootLine(msg)
	for _, p in ipairs(self.ignore or {}) do
		if msg:match(p) then return true end
	end
	return false
end

local function ItemID(link)
	return link and tonumber(link:match("item:(%d+)"))
end

local function ItemName(link)
	return link and link:match("|h%[(.-)%]|h")
end

-- Debug trace of the roll parser; silent unless /etq debug is on.
function ns:Trace(text)
	if self.db and self.db.debug then ns.Print(text) end
end

-- The open roll window's item link, fetched again if the client had none
-- ready when the roll started.
function ns:RollLink(f)
	if not f.link and f.rollID and API.GetItemLink then
		f.link = ns.Safe(API.GetItemLink(f.rollID))
	end
	return f.link
end

-- Does this window hold the item in a chat link? Match the link itself, then
-- the item ID, then the item name (some clients print links that differ from
-- the roll API's, and the API link can be missing).
function ns:RollHasItem(f, link)
	if f.data.isTest then return false end
	local own = self:RollLink(f)
	if own and own == link then return true end
	local id = ItemID(link)
	if id and own and ItemID(own) == id then return true end
	local name = ItemName(link)
	return name ~= nil and name == f.data.name
end

-- Every roll line names the item being rolled, so a line that mentions no
-- open roll's item (other people's pickups, money, crafting) can't be one.
function ns:RefersToActiveRoll(msg)
	for link in msg:gmatch("|Hitem:.-|h.-|h") do
		for _, f in ipairs(self.active) do
			if self:RollHasItem(f, link) then return true end
		end
	end
	return false
end

-- Find the open roll window a chat line refers to. Identical items can be up
-- for roll at once, so prefer a window where this player is still undecided
-- (and, for our own confirmations, the window where we clicked that choice).
function ns:FindRoll(link, key, kind, isResult, isSelf)
	local first, fallback
	for _, f in ipairs(self.active) do
		if self:RollHasItem(f, link) then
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
	if not next(self.byRoll) then return end
	local safe = ns.Safe(msg)
	if type(safe) ~= "string" then
		self:Trace("loot line hidden by the game (" .. type(msg) .. ", secret: " .. tostring(safe == nil and msg ~= nil) .. ")")
		return
	end
	local raw = safe
	msg = ns.StripHistoryLink(safe)
	for _, rule in ipairs(self.rules) do
		local caps = { msg:match(rule.pattern) }
		if caps[1] then
			local link, name, roll
			for _, c in ipairs(caps) do
				if c:find("|H", 1, true) and not c:find("|Hplayer", 1, true) then link = c
				elseif tonumber(c) then roll = tonumber(c)
				else name = c end
			end
			if rule.isSelf then name = UnitName("player") end
			local key = ns.Key(name)
			local what = rule.kind .. (roll and (" " .. roll) or "") .. " by " .. tostring(key)
			if not link then
				self:Trace(what .. ": no item link in " .. Plain(raw))
				return
			end
			local f = self:FindRoll(link, key, rule.kind, roll ~= nil, rule.isSelf)
			if not f then
				local open = {}
				for _, g in ipairs(self.active) do
					if not g.data.isTest then open[#open + 1] = Plain(g.link or g.data.name) end
				end
				self:Trace(what .. ": no open roll for " .. Plain(link) .. " (open: " .. table.concat(open, ", ") .. ")")
				return
			end
			if rule.kind ~= "allpassed" and not (key and f.byKey[key]) then
				self:Trace(what .. ": not in this group (members: " .. MemberKeys(f) .. ")")
			else
				self:Trace(what .. " -> " .. tostring(f.data.name))
			end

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
	if self.db and self.db.debug and self:RefersToActiveRoll(msg) and not self:IsIgnoredLootLine(msg) then
		ns.Print("unmatched loot line: " .. Plain(raw))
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
	ns:SetTheme(ns.db.theme)
	ns:CreateOptions()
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

function handlers.CONFIRM_LOOT_ROLL(rollID, rollType)
	local f = ns.byRoll[rollID]
	if f then f:OnConfirmRequest(rollType) end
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
	"/etq buffer <0-15> - seconds to mark party members after choosing Need/Greed",
	"/etq theme modern | classic - window style (also in the AddOns options)",
	"/etq options - open the options panel",
	"/etq reset - reset position and settings",
	"/etq debug - trace how Etiquette reads loot roll chat lines",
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
		ns.Print(db.locked and "Locked." or "Unlocked - drag the blue bar. You can also move it in Edit Mode.")
	elseif cmd == "scale" and tonumber(arg) then
		db.scale = math.max(0.5, math.min(2, tonumber(arg)))
		ns:ApplySettings()
		ns.Print("Scale set to " .. db.scale)
	elseif cmd == "buffer" and tonumber(arg) then
		db.buffer = math.max(0, math.min(15, tonumber(arg)))
		ns.Print("Roll buffer set to " .. db.buffer .. "s.")
	elseif cmd == "grow" and (arg == "up" or arg == "down") then
		db.grow = arg
		ns:ApplySettings()
		ns.Print("Windows now stack " .. arg .. ".")
	elseif cmd == "theme" and ns.THEMES[arg] then
		ns:SetTheme(arg)
		ns.Print("Theme set to " .. ns.theme.label .. ".")
	elseif cmd == "options" or cmd == "config" then
		ns:OpenOptions()
	elseif cmd == "debug" then
		db.debug = not db.debug
		if db.debug then
			ns.Print("Debug on - roll chat lines will be traced (" .. #ns.rules .. " roll patterns, " .. #ns.ignore .. " pickup patterns loaded).")
		else
			ns.Print("Debug off.")
		end
	elseif cmd == "reset" then
		for k, v in pairs(DEFAULTS) do db[k] = v end
		ns:SetTheme(db.theme) -- also re-applies position and scale
		ns.Print("Settings reset.")
	else
		for _, line in ipairs(HELP) do ns.Print(line) end
	end
end
