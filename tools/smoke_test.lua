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
function Methods:SetFont(path, size) self._font, self._size = path, size return true end
function Methods:SetTexture(t) self._tex, self._atlas = t, nil end
function Methods:SetAtlas(a) self._atlas, self._tex = a, nil end
function Methods:SetDesaturated(d) self._desat = d end
function Methods:SetSize(w, h) self._w, self._h = w, h end
function Methods:SetWidth(w) self._w = w end
function Methods:SetHeight(h) self._h = h end
function Methods:GetPoint() return "TOP", nil, "TOP", 0, -140 end
function Methods:IsOwned() return false end
function Methods:GetFrameLevel() return 1 end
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
LOOT_ROLL_NEED = "|HlootHistory:%d|h[Loot]|h: %s has selected Need for: %s"
LOOT_ROLL_NEED_SELF = "|HlootHistory:%d|h[Loot]|h: You have selected Need for: %s"
LOOT_ROLL_GREED = "|HlootHistory:%d|h[Loot]|h: %s has selected Greed for: %s"
LOOT_ROLL_GREED_SELF = "|HlootHistory:%d|h[Loot]|h: You have selected Greed for: %s"
LOOT_ROLL_PASSED = "|HlootHistory:%d|h[Loot]|h: %s passed on: %s"
LOOT_ROLL_PASSED_SELF = "|HlootHistory:%d|h[Loot]|h: You passed on: %s"
LOOT_ROLL_PASSED_AUTO = "%s automatically passed on: %s because he cannot loot that item."
LOOT_ROLL_ALL_PASSED = "|HlootHistory:%d|h[Loot]|h: Everyone passed on: %s"
LOOT_ROLL_ROLLED_NEED = "Need Roll - %d for %s by %s"
LOOT_ROLL_ROLLED_GREED = "Greed Roll - %d for %s by %s"
LOOT_ROLL_WON = "%s won: %s"
LOOT_ROLL_YOU_WON = "You won: %s"
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
LOOT_ITEM_SELF = "You receive loot: %s."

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

-- Real clients prefix choice lines with a loot history link (its number is not a roll).
local H = "|HlootHistory:12|h[Loot]|h: "
local LINK = "|cffa335ee|Hitem:19019::::::::60:::::|h[Stormcaller's Blade]|h|r"
function GetLootRollItemInfo(id)
	return 135349, "Stormcaller's Blade", 1, 4, true, true, true, false, 0, 0, 0, 0, false
end
local rollLink = function() return LINK end
function GetLootRollItemLink(id) return rollLink(id) end
function GetLootRollTimeLeft() return 60000 end
function RollOnLoot(id, t) rolled[#rolled + 1] = { id, t } end
confirmed = {}
function ConfirmLootRoll(id, t) confirmed[#confirmed + 1] = { id, t } end
function StaticPopup_Hide() end
local callbacks = {}
EventRegistry = {
	RegisterCallback = function(_, event, fn, owner) callbacks[event] = { fn, owner } end,
	TriggerEvent = function(_, event, ...)
		local cb = callbacks[event]
		if cb then cb[1](cb[2], ...) end
	end,
}

function Mixin(o, ...)
	for _, mixin in ipairs({ ... }) do
		for k, v in pairs(mixin) do o[k] = v end
	end
	return o
end
BackdropTemplateMixin = {
	SetBackdrop = function(self, bd) self._backdrop = bd end,
	OnBackdropSizeChanged = function() end,
	SetBackdropColor = function(self, ...) self._bdFill = { ... } end,
	SetBackdropBorderColor = function(self, ...) self._bdBorder = { ... } end,
}

local settingsReg = {}
Settings = {
	VarType = { String = "string" },
	RegisterVerticalLayoutCategory = function(name)
		settingsReg.category = { name = name, GetID = function() return 42 end }
		return settingsReg.category
	end,
	RegisterProxySetting = function(_, variable, _, name, default, get, set)
		settingsReg.setting = { variable = variable, name = name, default = default, get = get, set = set }
		return settingsReg.setting
	end,
	CreateControlTextContainer = function()
		local data = {}
		return {
			Add = function(_, value, label) data[#data + 1] = { value = value, label = label } end,
			GetData = function() return data end,
		}
	end,
	CreateDropdown = function(_, setting, options) settingsReg.dropdown = { setting = setting, options = options } end,
	RegisterAddOnCategory = function(c) settingsReg.registered = c end,
	OpenToCategory = function(id) settingsReg.opened = id end,
}

---------------------------------------------------------------------------
-- Load addon
---------------------------------------------------------------------------
local ns = {}
for _, file in ipairs({ "Core.lua", "Themes.lua", "RollFrame.lua", "Events.lua", "Options.lua", "Test.lua" }) do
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

-- Members currently drawn in a window's party row.
local function shownCells(f)
	local list = {}
	for _, c in ipairs(f.cells) do
		if c._shown and c.member then list[#list + 1] = c.member end
	end
	return list
end

local function anyPlayer(list)
	for _, m in ipairs(list) do if m.isPlayer then return true end end
	return false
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
check(ns.FormatToPattern(LOOT_ROLL_NEED) == "^(.+) has selected Need for: (.+)$", "loot history link stripped from format")
check(ns.Key("Lirae-Stormrage") == "lirae", "realm stripped from key")

---------------------------------------------------------------------------
-- 2. test mode: three stacked windows, choose on one, all resolve + close
---------------------------------------------------------------------------
math.randomseed(4)
SlashCmdList.ETIQUETTE("test 3")
check(#ns.active == 3, "three test windows open")
local first = ns.active[1]
check(#first.members == 5, "test party tracks you plus four others")
local cells = shownCells(first)
check(#cells == 4 and not anyPlayer(cells), "party row shows only the four other members")
check(not first.emptyText._shown, "no empty-party label with members present")
check(first.title._text == "Stormcaller's Blade", "item name shown")
check(ns.active[3].buttons[1].allowed == false, "need disabled on third test item")
first.buttons[1]._scripts.OnClick(first.buttons[1])
check(first.default == "need" and not first.playerRolled, "test click sets a pending need")
advance(12)
check(first.choice == "need" and first.playerRolled, "pending need rolled once the party chose")
check(#rolled == 0, "test mode never calls RollOnLoot")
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
cells = shownCells(a)
check(#cells == 3 and not anyPlayer(cells), "real party row excludes you")

fire("CHAT_MSG_LOOT", H .. "Tharn has selected Greed for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Tharn has selected Need for: " .. LINK)
check(a.byKey.tharn.status == "greed", "first chat line lands on first window")
check(b.byKey.tharn.status == "need", "duplicate item: second line lands on second window")

local WATERMELON = "|cnIQ1:|Hitem:4538::::::::33:1491::::::::|h[Snapvine Watermelon]|h|r"
local CLOTH = "|cnIQ1:|Hitem:4306::::::::33:1491::::::::|h[Silk Cloth]|h|r"
check(ns:IsIgnoredLootLine("Shock Norriss receives loot: " .. WATERMELON .. "."), "party loot receipt ignored")
check(ns:IsIgnoredLootLine("Shock Norriss receives loot: " .. CLOTH .. "x3."), "stacked party loot receipt ignored")
check(ns:IsIgnoredLootLine("You receive loot: " .. CLOTH .. "."), "own loot receipt ignored")
check(not ns:IsIgnoredLootLine("Tharn rolled something odd on: " .. LINK), "unknown roll line still reported")
fire("CHAT_MSG_LOOT", "Tharn receives loot: " .. LINK .. ".")
check(a.byKey.tharn.status == "greed" and not a.finished, "loot receipt leaves roll state alone")

do -- debug mode only reports unmatched lines that name an open roll's item
	local printed, oldPrint = {}, ns.Print
	ns.Print = function(m) printed[#printed + 1] = m end
	ns.db.debug = true
	local CRATE = "|cnIQ1:|Hitem:248688::::::::33:1491::::::::|h[Waylaid Crate: Journeyman Textiles]|h|r"
	fire("CHAT_MSG_LOOT", "Gromd9587r Ogrebane receives loot: " .. CRATE .. ".")
	fire("CHAT_MSG_LOOT", "Gromd9587r Ogrebane fumbles: " .. CRATE .. ".")
	check(#printed == 0, "unmatched lines about other items stay quiet in debug")
	fire("CHAT_MSG_LOOT", "Tharn rolled something odd on: " .. LINK)
	check(#printed == 1 and printed[1]:find("unmatched loot line", 1, true), "unmatched line about a rolled item is reported")
	ns.db.debug = false
	ns.Print = oldPrint
end

b:Roll("greed")  -- (button + rule timing is covered in section 4)
a:Roll("need")
check(rolled[1][1] == 8 and rolled[1][2] == 2 and rolled[2][1] == 7 and rolled[2][2] == 1, "RollOnLoot called with id + type")
fire("CHAT_MSG_LOOT", H .. "You have selected Greed for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "You have selected Need for: " .. LINK)
check(b.byKey.finch.status == "greed" and a.byKey.finch.status == "need", "self confirmations matched by choice")

fire("CANCEL_LOOT_ROLL", 7)
check(a:IsShown() and not a.finished, "window stays open after our roll is accepted")
fire("CHAT_MSG_LOOT", H .. "Lirae-Stormrage passed on: " .. LINK)
fire("CHAT_MSG_LOOT", "Moki automatically passed on: " .. LINK .. " because he cannot loot that item.")
check(a.byKey.lirae.status == "pass" and a.byKey.moki.status == "pass", "pass + auto-pass parsed")
fire("CHAT_MSG_LOOT", "Need Roll - 87 for " .. LINK .. " by Finch")
check(a.byKey.finch.roll == 87, "roll value parsed")
fire("CHAT_MSG_LOOT", "You won: " .. LINK)
check(a.finished and a.winner and a.winner.isPlayer, "self win recorded")
check(a.timerText._text == "You won!", "winner text shown")

fire("CHAT_MSG_LOOT", H .. "Everyone passed on: " .. LINK)
check(b.finished and b.finishReason == "allpassed", "all-passed closes the other window")

fire("START_LOOT_ROLL", 9, 60000)
fire("CANCEL_LOOT_ROLL", 9)
check(ns.byRoll[9].finished and ns.byRoll[9].finishReason == "closed", "cancel without a choice closes")

advance(6)
check(#ns.active == 0, "finished windows fade and release")

---------------------------------------------------------------------------
-- 4. rules: Yield to / Need if anyone needs with a default roll
---------------------------------------------------------------------------
local function cellFor(f, key)
	for _, c in ipairs(f.cells) do
		if c._shown and c.member and c.member.key == key then return c end
	end
end
local function click(c, button) c._scripts.OnMouseUp(c, button or "LeftButton") end
local function lastRoll() return rolled[#rolled] end

local function press(f, i) f.buttons[i]._scripts.OnClick(f.buttons[i]) end -- 1 Need, 2 Greed, 3 Pass

local function toggle(f) f.toggle._scripts.OnClick(f.toggle) end

-- 4a. Greed + "Need if anyone needs": fires once everyone has rolled
fire("START_LOOT_ROLL", 11, 60000)
local r = ns.byRoll[11]
click(cellFor(r, "moki"))
check(not r.byKey.moki.marked, "portraits do nothing before Need or Greed is chosen")
check(not r.toggle._shown, "Need if anyone needs hidden before choosing")
toggle(r)
check(not r.needIfAny, "toggle does nothing before Greed is chosen")
local before = #rolled
press(r, 2)
check(#rolled == before and r.default == "greed" and not r.choice, "Greed waits instead of rolling")
check(r.plan._shown and r.extra > 0, "plan line shown while a roll is pending")
check(r.toggle._shown and r.toggle.label._text == "Need if anyone needs", "Greed shows the Need if anyone needs toggle")
toggle(r)
check(r.needIfAny and r.toggle.check.mark._shown, "toggle turns on and shows its tick")
fire("CHAT_MSG_LOOT", H .. "Moki has selected Need for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Lirae-Stormrage passed on: " .. LINK)
check(#rolled == before, "rule waits until everyone has rolled")
fire("CHAT_MSG_LOOT", H .. "Tharn has selected Greed for: " .. LINK)
check(#rolled == before, "buffer holds the roll right after the last click")
check(r.plan._text:find("rolling in 4s", 1, true), "plan line counts down the buffer")
advance(4.2)
check(#rolled == before + 1 and lastRoll()[1] == 11 and lastRoll()[2] == 1, "Need if anyone needs: Moki needed, so we need")
check(r.ruleNote and r.ruleNote:find("Moki", 1, true), "rule note names who triggered it")
check(not r:CanEditRules() and not r.toggle._shown, "rules and toggle locked once applied")
fire("CONFIRM_LOOT_ROLL", 11, 1)
check(confirmed[1] and confirmed[1][1] == 11 and confirmed[1][2] == 1, "bind-on-pickup confirm handled for rule rolls")

-- 4b. Need: a click means Yield to
fire("START_LOOT_ROLL", 12, 60000)
r = ns.byRoll[12]
press(r, 1)
check(not r.toggle._shown, "no Need if anyone needs toggle under Need")
click(cellFor(r, "tharn"))
check(r:RuleMode() == "yield" and cellFor(r, "tharn").rollText._text:find("YIELD", 1, true),
	"under Need a click means Yield to")
check(r.plan._text:find("if Tharn needs", 1, true), "plan line names the member you yield to")
fire("CHAT_MSG_LOOT", H .. "Tharn has selected Need for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Moki has selected Need for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Lirae-Stormrage passed on: " .. LINK)
advance(4.2)
check(r.choice == "pass" and lastRoll()[1] == 12 and lastRoll()[2] == 0, "Yield to: Tharn needed, so we pass")
check(r.ruleNote:find("yielded to Tharn", 1, true), "rule note says who we yielded to")

-- 4c. marks survive Need <-> Greed; cancelling drops them; timer path rolls the pending need
fire("START_LOOT_ROLL", 13, 60000)
r = ns.byRoll[13]
press(r, 1)
click(cellFor(r, "tharn"))
press(r, 2)
check(r.default == "greed" and r.byKey.tharn.marked and r:RuleMode() == "yield", "Yield to marks survive switching Need to Greed")
toggle(r)
press(r, 2)
check(r.default == nil and not r.plan._shown, "clicking the pending roll again clears it")
check(not r.byKey.tharn.marked and not r.needIfAny and not r.toggle._shown, "cancelling drops marks and the toggle")
press(r, 1)
click(cellFor(r, "tharn"))
fire("CHAT_MSG_LOOT", H .. "Moki passed on: " .. LINK)
before = #rolled
advance(55)
check(#rolled == before, "nothing rolled with time to spare")
advance(3)
check(lastRoll()[1] == 13 and lastRoll()[2] == 1, "pending need rolled just before the timer ends")

-- 4d. right-click clears a mark; Pass rolls immediately and drops marks
fire("START_LOOT_ROLL", 14, 60000)
r = ns.byRoll[14]
press(r, 1)
click(cellFor(r, "lirae"))
click(cellFor(r, "lirae"), "RightButton")
check(not r.byKey.lirae.marked, "right-click clears the mark")
click(cellFor(r, "lirae"))
press(r, 3)
check(lastRoll()[1] == 14 and lastRoll()[2] == 0, "Pass rolls immediately")
check(not r.byKey.lirae.marked and r.default == nil, "Pass drops marks and the pending roll")

for _, id in ipairs({ 11, 12, 13, 14 }) do
	if ns.byRoll[id] then ns.byRoll[id]:Finish("closed") end
end
advance(6)
check(#ns.active == 0, "rule windows close")

-- 4e. party already rolled before you choose: the buffer still gives time to mark
fire("START_LOOT_ROLL", 15, 60000)
r = ns.byRoll[15]
fire("CHAT_MSG_LOOT", H .. "Tharn has selected Need for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Lirae-Stormrage passed on: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Moki has selected Greed for: " .. LINK)
before = #rolled
press(r, 2)
check(#rolled == before, "choosing after the party rolled doesn't roll instantly")
advance(2)
toggle(r)
advance(3)
check(#rolled == before, "the toggle restarts the buffer")
advance(1.2)
check(#rolled == before + 1 and lastRoll()[1] == 15 and lastRoll()[2] == 1, "buffer ends, Tharn needed so we need")
r:Finish("closed")
advance(6)

-- 4f. Yield to wins over Need if anyone needs
fire("START_LOOT_ROLL", 16, 60000)
r = ns.byRoll[16]
press(r, 2)
toggle(r)
click(cellFor(r, "tharn"))
fire("CHAT_MSG_LOOT", H .. "Moki has selected Need for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Tharn has selected Need for: " .. LINK)
fire("CHAT_MSG_LOOT", H .. "Lirae-Stormrage passed on: " .. LINK)
before = #rolled
advance(4.2)
check(#rolled == before + 1 and lastRoll()[1] == 16 and lastRoll()[2] == 0, "Yield to beats Need if anyone needs: we pass")

-- 4g. near the deadline, resolve what is known and always vote
fire("START_LOOT_ROLL", 17, 60000)
r = ns.byRoll[17]
press(r, 2)
toggle(r)
click(cellFor(r, "tharn")) -- Tharn never rolls
fire("CHAT_MSG_LOOT", H .. "Moki has selected Need for: " .. LINK)
before = #rolled
advance(55)
check(#rolled == before, "undecided members hold the roll while there's time")
advance(3)
check(#rolled == before + 1 and lastRoll()[1] == 17 and lastRoll()[2] == 1, "deadline: Moki needed, Tharn undecided, so we need")
-- close open windows so chat lines for the same item land on the next one
for _, id in ipairs({ 16, 17 }) do ns.byRoll[id]:Finish("closed") end
advance(6)

fire("START_LOOT_ROLL", 18, 60000)
r = ns.byRoll[18]
press(r, 2)
click(cellFor(r, "lirae"))
fire("CHAT_MSG_LOOT", H .. "Lirae-Stormrage has selected Need for: " .. LINK)
before = #rolled
advance(58)
check(#rolled == before + 1 and lastRoll()[1] == 18 and lastRoll()[2] == 0, "deadline: yielded-to Lirae needed, so we pass")
r:Finish("closed")
advance(6)

fire("START_LOOT_ROLL", 19, 60000)
r = ns.byRoll[19]
press(r, 2)
toggle(r)
r.buttons[1].allowed = false -- e.g. Need became unusable
r:UpdatePlan()
check(not r.toggle._shown and not r:NeedIfAnyActive(), "toggle hidden and inert when Need isn't allowed")
fire("CHAT_MSG_LOOT", H .. "Moki has selected Need for: " .. LINK)
check(r.byKey.moki.status == "need", "Moki's need lands on this window")
before = #rolled
advance(58)
check(#rolled == before + 1 and lastRoll()[1] == 19 and lastRoll()[2] == 2, "can't Need: the pending Greed still goes out")
r:Finish("closed")
advance(6)

---------------------------------------------------------------------------
-- 5. timeout path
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

---------------------------------------------------------------------------
-- 6. Edit Mode shows the drag handle and restores the lock afterwards
---------------------------------------------------------------------------
SlashCmdList.ETIQUETTE("lock")
local mover = ns.anchor.mover
check(not mover._shown, "drag handle hidden while locked")
EventRegistry:TriggerEvent("EditMode.Enter")
check(ns.editMode and mover._shown, "entering Edit Mode shows the drag handle")
check(mover.text._text == "Etiquette Loot Rolls", "Edit Mode label")
mover._scripts.OnDragStart(mover)
mover._scripts.OnDragStop(mover)
check(ns.db.point == "TOP" and not ns.anchor.moving, "dragging in Edit Mode saves the position")
mover._scripts.OnDragStart(mover)
EventRegistry:TriggerEvent("EditMode.Exit")
check(not ns.editMode and not mover._shown, "leaving Edit Mode hides the drag handle")
check(not ns.anchor.moving, "leaving Edit Mode mid-drag stops the drag")
check(ns.db.locked, "Edit Mode doesn't change the lock setting")
SlashCmdList.ETIQUETTE("unlock")
EventRegistry:TriggerEvent("EditMode.Enter")
EventRegistry:TriggerEvent("EditMode.Exit")
check(mover._shown, "unlocked handle stays after leaving Edit Mode")

---------------------------------------------------------------------------
-- 7. Robust roll matching + debug trace
---------------------------------------------------------------------------
do
	for _, f in ipairs(ns.active) do f:Finish("closed") end
	advance(6)
	local printed, oldPrint = {}, ns.Print
	ns.Print = function(m) printed[#printed + 1] = m end
	ns.db.debug = true

	rollLink = function() return nil end -- client had no link ready
	fire("START_LOOT_ROLL", 30, 60000)
	local r = ns.byRoll[30]
	check(printed[1] and printed[1]:find("roll 30 started", 1, true) and printed[1]:find("tharn", 1, true), "debug traces roll start with member keys")
	-- chat link built differently from the API's (other ID format) still lands by name
	local CHATLINK = "|cnIQ4:|Hitem:19019:7:::::::80:::::|h[Stormcaller's Blade]|h|r"
	fire("CHAT_MSG_LOOT", H .. "Tharn has selected Need for: " .. CHATLINK)
	check(r.byKey.tharn.status == "need", "roll without an API link matched by item name")
	check(printed[#printed]:find("need by tharn -> Stormcaller's Blade", 1, true), "debug traces a matched line")
	fire("CHAT_MSG_LOOT", H .. "Stranger has selected Greed for: " .. CHATLINK)
	check(printed[#printed]:find("not in this group", 1, true), "debug traces a name outside the group")
	fire("CHAT_MSG_LOOT", H .. "Lirae Dawnsong has selected Greed for: " .. CHATLINK)
	check(r.byKey.lirae.status == "greed", "chat name with a surname matches the party member")
	check(ns.Key("Gromd9587r Ogrebane") == "gromd9587r" and ns.Key("Lirae-Stormrage") == "lirae", "Key keeps the first word and drops the realm")
	fire("CHAT_MSG_LOOT", H .. "Moki has selected Greed for: |cnIQ4:|Hitem:1::::|h[Other Thing]|h|r")
	check(printed[#printed]:find("no open roll", 1, true), "debug traces a line for an item with no window")

	rollLink = function() return LINK end
	fire("START_LOOT_ROLL", 31, 60000)
	fire("CHAT_MSG_LOOT", H .. "Moki has selected Greed for: " .. CHATLINK) -- lands on 30 (same item, undecided)
	fire("CHAT_MSG_LOOT", H .. "Moki has selected Need for: " .. CHATLINK)
	check(r.byKey.moki.status == "greed" and ns.byRoll[31].byKey.moki.status == "need", "different link text, same item ID still matches")

	ns.db.debug = false
	ns.Print = oldPrint
end

---------------------------------------------------------------------------
-- 8. Themes + options panel
---------------------------------------------------------------------------
do
	for _, f in ipairs(ns.active) do f:Finish("closed") end
	advance(6)
	check(ns.themeKey == "modern" and ns.db.theme == "modern", "modern theme by default")
	check(settingsReg.registered and settingsReg.registered.name == "Etiquette", "options category registered")
	local dd = settingsReg.dropdown
	local choices = dd and dd.options() or {}
	check(#choices == 2 and choices[1].value == "modern" and choices[2].value == "classic"
		and choices[2].label == "Classic", "theme dropdown lists Modern and Classic")
	check(dd and dd.setting.get() == "modern", "dropdown reads the current theme")

	SlashCmdList.ETIQUETTE("test 2")
	local f = ns.active[1]
	local modernPanel = { ns.C.panel[1], ns.C.panel[2], ns.C.panel[3] }
	check(f.buttons[1].icon._tex:find("media\\dice", 1, true), "modern theme uses the addon's icons")
	check(f.title._font == "Fonts\\ARIALN.TTF" and f.title._size == 21, "modern font")

	dd.setting.set("classic")
	check(ns.themeKey == "classic" and ns.db.theme == "classic" and dd.setting.get() == "classic",
		"dropdown switches to classic and saves it")
	-- the game's own GroupLootFrame toast
	check(f._w == 277 and f.toastBg._shown and f.toastBg._tex == "Interface\\LootFrame\\LootToast"
		and f.toastBorder._shown, "classic draws the game's 277px loot toast")
	check(not f.bg.fill[1]._shown and not f.bg.border[1]._shown, "flat panel hidden under classic")
	check(f.iconButton.qborder._shown and f.iconButton.qborder._atlas == "loottoast-itemborder-purple", "epic item gets the purple toast border")
	check(f.title._font == STANDARD_TEXT_FONT and f.title._size == 12 and f.title._w == 125, "item name sized like the game's")
	check(f.buttons[1].icon._atlas == "lootroll-toast-icon-need-up"
		and f.buttons[2].icon._atlas == "lootroll-toast-icon-greed-up"
		and f.buttons[3].icon._atlas == "lootroll-toast-icon-pass-up", "classic buttons use the game's roll button art")
	check(f.buttons[1]._w == 32 and not f.buttons[1].label._shown and not f.buttons[1].box.fill[1]._shown,
		"classic buttons are bare 32px icons")
	check(f.bar._w == 190 and f.bar.flatFill._shown and not f.bar.fill[1]._shown
		and f.bar.flatFill._tex:find("UI-Character-Skills-Bar", 1, true), "classic timer is the game's 190px skills bar")
	check(ns.C.timer[1] == 1 and ns.C.timer[2] == 1 and ns.C.timer[3] == 0, "classic timer is yellow")
	check(f.strip._shown and f.strip._backdrop and f.strip._backdrop.edgeFile:find("UI-Tooltip-Border", 1, true),
		"party strip under the toast uses a tooltip border")
	local cell = f.cells[1]
	check(cell._shown and not cell.holder._shown and cell._h == 20, "party members listed compactly under the toast")
	check(cell.role._tex:find("UI-LFG-ICON-PORTRAITROLES", 1, true), "classic role icons come from the game")
	check(f.timerText._text and f.timerText._text:match("^%d+s$"), "toast timer text is just the seconds")
	check(ns.anchor.mover._backdrop ~= nil and ns.anchor._w == 277, "drag handle restyled and resized too")

	SlashCmdList.ETIQUETTE("test 3")
	local third = ns.active[#ns.active] -- "Band of Quiet Embers": Need not allowed
	check(third.buttons[1].icon._desat == true and third.buttons[1]._alpha == 0.35, "unusable Need is desaturated at 35%, like the game's")
	check(third.toastBg._shown and third.buttons[3].icon._atlas == "lootroll-toast-icon-pass-up", "new windows open in the classic theme")

	third.buttons[2]._scripts.OnClick(third.buttons[2])
	check(third.buttons[2].icon._atlas == "lootroll-toast-icon-greed-down" and third.buttons[2].glow._shown,
		"pending Greed shows the pressed, highlighted art")
	local tcell
	for _, c in ipairs(third.cells) do if c._shown and c.member then tcell = c break end end
	tcell._scripts.OnMouseUp(tcell, "LeftButton")
	check(tcell.mark._shown and not tcell.rollText._text:find("YIELD", 1, true), "classic shows a mark as a tinted row")

	f.buttons[2]._scripts.OnClick(f.buttons[2])
	check(f.toggle._shown and f.toggle.check.art._shown and f.extra >= 16,
		"classic gives the Need if anyone needs checkbox its own line")
	f.toggle._scripts.OnClick(f.toggle)
	check(f.toggle.check.mark._shown and f.toggle.check.mark._tex:find("UI-CheckBox-Check", 1, true),
		"classic ticks the game's checkbox")

	SlashCmdList.ETIQUETTE("theme modern")
	check(ns.themeKey == "modern" and f._w == 640 and not f.toastBg._shown and f.bg.fill[1]._shown, "switching back restores the modern window")
	check(f.buttons[1].icon._tex:find("media\\dice", 1, true) and f.title._font == "Fonts\\ARIALN.TTF"
		and f.buttons[1].label._shown and f.cells[1].holder._shown, "modern icons, labels, portraits and font restored")
	check(tcell.rollText._text:find("YIELD", 1, true) and not tcell.mark._shown, "modern shows the mark as a tag again")
	check(f.toggle._shown and not f.toggle.check.art._shown and f.toggle.check.mark._tex:find("media\\dice", 1, true)
		and f.extra == 22, "modern puts the toggle on the plan row with a flat box")
	check(ns.C.panel[1] == modernPanel[1] and ns.C.panel[3] == modernPanel[3], "modern palette restored")

	SlashCmdList.ETIQUETTE("theme classic")
	SlashCmdList.ETIQUETTE("reset")
	check(ns.themeKey == "modern", "reset returns to the modern theme")
	SlashCmdList.ETIQUETTE("options")
	check(settingsReg.opened == 42, "/etq options opens the panel")
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
