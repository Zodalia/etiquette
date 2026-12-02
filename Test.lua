-- Etiquette: /etq test - sample roll windows with a simulated party.
local _, ns = ...

local Test = {}
ns.Test = Test

local ITEMS = {
	{ name = "Stormcaller's Blade", quality = 4, texture = "Interface\\Icons\\INV_Sword_39",
	  subtitle = "Two-Handed Sword" },
	{ name = "Helm of the Gathering Tide", quality = 3, texture = "Interface\\Icons\\INV_Helmet_08",
	  subtitle = "Plate Head" },
	{ name = "Band of Quiet Embers", quality = 2, texture = "Interface\\Icons\\INV_Jewelry_Ring_15",
	  subtitle = "Finger", canNeed = false, reasonNeed = 1 },
	{ name = "Satchel of Starlight", quality = 2, texture = "Interface\\Icons\\INV_Misc_Bag_10",
	  subtitle = "Bag", count = 1 },
	{ name = "Runed Arcanite Rod", quality = 3, texture = "Interface\\Icons\\INV_Staff_19",
	  subtitle = "Staff" },
}

local PARTY = {
	{ name = "Brannoc", class = "PALADIN", role = "tank", portrait = "Interface\\Icons\\ClassIcon_Paladin" },
	{ name = "Tharn", class = "WARRIOR", role = "dps",    portrait = "Interface\\Icons\\ClassIcon_Warrior" },
	{ name = "Lirae", class = "PRIEST",  role = "healer", portrait = "Interface\\Icons\\ClassIcon_Priest" },
	{ name = "Moki",  class = "MAGE",    role = "dps",    portrait = "Interface\\Icons\\ClassIcon_Mage" },
}

local CHOICES = { "need", "greed", "greed", "pass" }
local DURATION = 25
local nextID = 0

local function Members()
	local _, class = UnitClass("player")
	local list = {
		{ unit = "player", key = ns.playerKey, display = YOU or "You", class = class,
		  role = ns.RoleKind("player"), isPlayer = true },
	}
	for _, p in ipairs(PARTY) do
		list[#list + 1] = { key = "test:" .. p.name:lower(), display = p.name, class = p.class,
			role = p.role, portrait = p.portrait }
	end
	return list
end

-- Run fn later, but only if the window still shows this test roll.
local function Later(f, data, delay, fn)
	C_Timer.After(delay, function()
		if f.data == data and not f.finished then fn() end
	end)
end

function Test:Start(count)
	count = math.max(1, math.min(count or 3, #ITEMS))
	for i = 1, count do
		local item = ITEMS[i]
		nextID = nextID - 1
		local data = {
			rollID = nextID, isTest = true,
			name = item.name, quality = item.quality, texture = item.texture,
			subtitle = (_G["ITEM_QUALITY" .. item.quality .. "_DESC"] or "") .. "  \226\128\162  " .. item.subtitle,
			count = item.count or 1,
			canNeed = item.canNeed ~= false, canGreed = true, reasonNeed = item.reasonNeed,
			duration = DURATION, remaining = DURATION - (i - 1) * 3,
		}
		local f = ns:Open(data, Members())
		-- the rest of the party makes up their minds over the next few seconds
		for _, m in ipairs(f.members) do
			if not m.isPlayer then
				local key = m.key
				Later(f, data, 1 + math.random() * 8, function()
					f:SetMemberStatus(key, CHOICES[math.random(#CHOICES)])
					Test:Check(f)
				end)
			end
		end
	end
	ns.Print("Showing " .. count .. " test roll" .. (count > 1 and "s" or "") .. ".")
end

function Test:OnPlayerChoice(f)
	self:Check(f)
end

function Test:Check(f)
	if f:AllChosen() and not f.resolving then
		f.resolving = true
		local data = f.data
		Later(f, data, 0.8, function() Test:Resolve(f) end)
	end
end

-- Roll for everyone on the highest tier anyone picked, then name a winner.
function Test:Resolve(f)
	if f.resolved or f.finished then return end
	f.resolved = true
	local data = f.data
	for _, m in ipairs(f.members) do
		if not m.status then f:SetMemberStatus(m.key, "pass") end
	end
	local tier
	for _, m in ipairs(f.members) do
		if m.status == "need" then tier = "need" end
	end
	if not tier then
		for _, m in ipairs(f.members) do
			if m.status == "greed" then tier = "greed" end
		end
	end
	if not tier then
		f:Finish("allpassed")
		return
	end

	local best, bestRoll, delay = nil, -1, 0
	for _, m in ipairs(f.members) do
		if m.status == tier then
			local roll, key = math.random(1, 100), m.key
			if roll > bestRoll then best, bestRoll = key, roll end
			delay = delay + 0.35
			Later(f, data, delay, function() f:SetMemberRoll(key, roll) end)
		end
	end
	Later(f, data, delay + 0.6, function() f:SetWinner(best) end)
end
