-- Headless smoke test: loads the addon against a stubbed WoW API and drives
-- test mode plus a simulated real roll through CHAT_MSG_LOOT parsing.
--   lua tools/smoke_test.lua      (run from the repo root)

local clock, timers, objects = 100, {}, {}
local rolled = {}

---------------------------------------------------------------------------
-- Widget mock: unknown methods are no-ops; a few return useful values.
---------------------------------------------------------------------------
local Methods, MT = {}, {}
MT.__index = function(_, k)
	if Methods[k] then return Methods[k] end
	if type(k) == "string" and k:match("^%u") then return function() end end
end

local function new(kind, parent)
	local o = setmetatable({ _kind = kind, _shown = true, _scripts = {}, _parent = parent }, MT)
	objects[#objects + 1] = o
	return o
end

function Methods:SetScript(name, fn) self._scripts[name] = fn end
function Methods:GetScript(name) return self._scripts[name] end
function Methods:HookScript(name, fn)
	local old = self._scripts[name]
	self._scripts[name] = function(...) if old then old(...) end fn(...) end
end
function Methods:Show() self._shown = true end
function Methods:Hide() self._shown = false end
function Methods:SetShown(s) self._shown = not not s end
function Methods:IsShown() return self._shown end
function Methods:GetParent() return self._parent end
function Methods:CreateTexture() return new("Texture", self) end
function Methods:CreateFontString() return new("FontString", self) end
function Methods:CreateAnimationGroup() return new("AnimationGroup", self) end
function Methods:CreateAnimation() return new("Animation", self) end
function Methods:SetText(t) self._text = t end
function Methods:GetText() return self._text end
function Methods:GetStringWidth() return 40 end
function Methods:SetFont() return true end
function Methods:GetPoint() return "TOP", nil, "TOP", 0, -140 end
function Methods:IsOwned() return false end
function Methods:SetAlpha(a) self._alpha = a end

function CreateFrame(kind, name, parent)
	local f = new(kind, parent)
	if name then _G[name] = f end
	return f
end

---------------------------------------------------------------------------
-- Game API stubs
---------------------------------------------------------------------------
UIParent = new("Frame")
GameTooltip = new("GameTooltip")
SlashCmdList = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
NEED, GREED, PASS, YOU = "Need", "Greed", "Pass", "You"
ITEM_QUALITY4_DESC, ITEM_QUALITY3_DESC, ITEM_QUALITY2_DESC = "Epic", "Rare", "Uncommon"
LOOT_ROLL_INELIGIBLE_REASON1 = "Your class may not roll need on this item."
LOOT_ROLL_NEED = "%s has selected Need for: %s"
LOOT_ROLL_NEED_SELF = "You have selected Need for: %s"
LOOT_ROLL_GREED = "%s has selected Greed for: %s"
LOOT_ROLL_GREED_SELF = "You have selected Greed for: %s"
LOOT_ROLL_PASSED = "%s passed on: %s"
LOOT_ROLL_PASSED_SELF = "You passed on: %s"
LOOT_ROLL_PASSED_AUTO = "%s automatically passed on: %s because he cannot loot that item."
LOOT_ROLL_ALL_PASSED = "Everyone passed on: %s"
LOOT_ROLL_ROLLED_NEED = "Need Roll - %d for %s by %s"
LOOT_ROLL_ROLLED_GREED = "Greed Roll - %d for %s by %s"
LOOT_ROLL_WON = "%s won: %s"
LOOT_ROLL_YOU_WON = "You won: %s"

function GetTime() return clock end
function GetLocale() return "enUS" end
C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = clock + d, fn = fn } end }

local party = { player = "Finch", party1 = "Tharn", party2 = "Lirae-Stormrage", party3 = "Moki" }
local inGroup = false
function UnitName(u) if u == "player" or inGroup then return party[u] end end
function UnitExists(u) return UnitName(u) ~= nil end
function UnitClass() return "Mage", "MAGE" end
function UnitIsUnit(a, b) return a == b end
function UnitGroupRolesAssigned(u) return u == "party2" and "HEALER" or "DAMAGER" end
function IsInRaid() return false end
function SetPortraitTexture() end
function PlaySound() end
function GetNumGroupMembers() return inGroup and 4 or 0 end

local LINK = "|cffa335ee|Hitem:19019::::::::60:::::|h[Stormcaller's Blade]|h|r"
function GetLootRollItemInfo(id)
	return 135349, "Stormcaller's Blade", 1, 4, true, true, true, false, 0, 0, 0, 0, false
end
function GetLootRollItemLink() return LINK end
function GetLootRollTimeLeft() return 60000 end
function RollOnLoot(id, t) rolled[#rolled + 1] = { id, t } end

---------------------------------------------------------------------------
-- Load addon
---------------------------------------------------------------------------
local ns = {}
for _, file in ipairs({ "Core.lua", "RollFrame.lua", "Events.lua", "Test.lua" }) do
	assert(loadfile(file))("etiquette", ns)
end

local eventFrame = ns.eventFrame
local function fire(event, ...) eventFrame._scripts.OnEvent(eventFrame, event, ...) end

local function advance(seconds)
	local target = clock + seconds
	while clock < target do
		clock = clock + 0.1
		local due = {}
		for i = #timers, 1, -1 do
			if timers[i].at <= clock then due[#due + 1] = table.remove(timers, i) end
		end
		for i = #due, 1, -1 do due[i].fn() end
		for _, f in ipairs({ table.unpack(ns.active) }) do
			if f._shown and f._scripts.OnUpdate then f._scripts.OnUpdate(f, 0.1) end
		end
	end
end

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

---------------------------------------------------------------------------
-- 1. login + pattern conversion
---------------------------------------------------------------------------
fire("PLAYER_LOGIN")
check(ns.db and ns.anchor, "login initialises db and anchor")
check(ns.playerKey == "finch", "player key")
check(("Tharn won: x"):match(ns.FormatToPattern("%1$s won: %2$s")) == "Tharn", "positional format")
check(ns.Key("Lirae-Stormrage") == "lirae", "realm stripped from key")

---------------------------------------------------------------------------
-- 2. test mode: three stacked windows, choose on one, all resolve + close
---------------------------------------------------------------------------
math.randomseed(4)
SlashCmdList.ETIQUETTE("test 3")
check(#ns.active == 3, "three test windows open")
local first = ns.active[1]
check(#first.members == 4, "test party has four members")
check(first.title._text == "Stormcaller's Blade", "item name shown")
check(ns.active[3].buttons[1].allowed == false, "need disabled on third test item")
first.buttons[1]._scripts.OnClick(first.buttons[1])
check(first.choice == "need" and first.playerRolled, "test click records need")
check(#rolled == 0, "test mode never calls RollOnLoot")
advance(12)
check(first.finished, "first test roll resolved once everyone chose")
advance(30)
check(#ns.active == 0 and #ns.pool == 3, "all test windows closed and pooled")

---------------------------------------------------------------------------
-- 3. real rolls: two identical items, chat-driven statuses
---------------------------------------------------------------------------
inGroup = true
fire("START_LOOT_ROLL", 7, 60000)
fire("START_LOOT_ROLL", 8, 60000)
check(#ns.active == 2, "two real windows stacked")
local a, b = ns.byRoll[7], ns.byRoll[8]
check(#a.members == 4 and a.byKey.lirae and a.byKey.lirae.role == "healer", "party built from units")

fire("CHAT_MSG_LOOT", "Tharn has selected Greed for: " .. LINK)
fire("CHAT_MSG_LOOT", "Tharn has selected Need for: " .. LINK)
check(a.byKey.tharn.status == "greed", "first chat line lands on first window")
check(b.byKey.tharn.status == "need", "duplicate item: second line lands on second window")

b.buttons[2]._scripts.OnClick(b.buttons[2])  -- greed on window 8
a.buttons[1]._scripts.OnClick(a.buttons[1])  -- need on window 7
check(rolled[1][1] == 8 and rolled[1][2] == 2 and rolled[2][1] == 7 and rolled[2][2] == 1, "RollOnLoot called with id + type")
fire("CHAT_MSG_LOOT", "You have selected Greed for: " .. LINK)
fire("CHAT_MSG_LOOT", "You have selected Need for: " .. LINK)
check(b.byKey.finch.status == "greed" and a.byKey.finch.status == "need", "self confirmations matched by choice")

fire("CANCEL_LOOT_ROLL", 7)
check(a:IsShown() and not a.finished, "window stays open after our roll is accepted")
fire("CHAT_MSG_LOOT", "Lirae-Stormrage passed on: " .. LINK)
fire("CHAT_MSG_LOOT", "Moki automatically passed on: " .. LINK .. " because he cannot loot that item.")
check(a.byKey.lirae.status == "pass" and a.byKey.moki.status == "pass", "pass + auto-pass parsed")
fire("CHAT_MSG_LOOT", "Need Roll - 87 for " .. LINK .. " by Finch")
check(a.byKey.finch.roll == 87, "roll value parsed")
fire("CHAT_MSG_LOOT", "You won: " .. LINK)
check(a.finished and a.winner and a.winner.isPlayer, "self win recorded")
check(a.timerText._text == "You won!", "winner text shown")

fire("CHAT_MSG_LOOT", "Everyone passed on: " .. LINK)
check(b.finished and b.finishReason == "allpassed", "all-passed closes the other window")

fire("START_LOOT_ROLL", 9, 60000)
fire("CANCEL_LOOT_ROLL", 9)
check(ns.byRoll[9].finished and ns.byRoll[9].finishReason == "closed", "cancel without a choice closes")

advance(6)
check(#ns.active == 0, "finished windows fade and release")

---------------------------------------------------------------------------
-- 4. timeout path
---------------------------------------------------------------------------
fire("START_LOOT_ROLL", 10, 60000)
advance(61)
check(ns.byRoll[10] and ns.byRoll[10].expired, "timer expiry noticed")
advance(8)
check(#ns.active == 0, "expired window closes after grace period")

SlashCmdList.ETIQUETTE("scale 3")
check(ns.db.scale == 2, "scale clamped")
SlashCmdList.ETIQUETTE("grow up")
check(ns.db.grow == "up", "grow direction saved")

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
