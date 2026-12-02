-- Etiquette: options panel (Esc > Options > AddOns > Etiquette).
local _, ns = ...

local THEME_TOOLTIP = "Modern: flat dark windows with Etiquette's own icons.\n"
	.. "Classic: looks like the game's default loot roll window, with your party listed underneath."

local function Build()
	local category = Settings.RegisterVerticalLayoutCategory("Etiquette")
	local varType = Settings.VarType and Settings.VarType.String or "string"
	local setting = Settings.RegisterProxySetting(category, "ETIQUETTE_THEME", varType, "Theme", "modern",
		function() return ns.themeKey or "modern" end,
		function(value) ns:SetTheme(value) end)

	local function Choices()
		local container = Settings.CreateControlTextContainer()
		for _, key in ipairs(ns.THEME_ORDER) do container:Add(key, ns.THEMES[key].label) end
		return container:GetData()
	end
	local CreateDropdown = Settings.CreateDropdown or Settings.CreateDropDown
	CreateDropdown(category, setting, Choices, THEME_TOOLTIP)

	Settings.RegisterAddOnCategory(category)
	return category
end

function ns:CreateOptions()
	if self.optionsCategory or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
	local ok, result = pcall(Build)
	if ok then
		self.optionsCategory = result
	elseif self.db and self.db.debug then
		ns.Print("options panel unavailable: " .. tostring(result))
	end
end

function ns:OpenOptions()
	local category = self.optionsCategory
	if category and Settings.OpenToCategory then
		Settings.OpenToCategory(category:GetID())
	else
		ns.Print("The options panel isn't available in this client - use /etq theme modern | classic.")
	end
end
