local Packages = require("spec.support.packages")

local function copy(value)
	if type(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = copy(child) end
	return result
end

local function setup(saved, character)
	local world = Packages.new(saved, character)
	local ns = world:loadPackage(".", "DoctorsTitanExtensions")
	world:login()
	world.settings.panel:SetSize(592, 520)
	world.env.SlashCmdList.DOCTORSTITANEXTENSIONS()
	local rows = {}
	for _, frame in ipairs(world.frames) do
		if frame.parent == world.settings.panel and frame.tabs then rows[#rows + 1] = frame end
	end
	return world, ns, rows
end

local function select(rows, title)
	for _, row in ipairs(rows) do
		for _, tab in ipairs(row.tabs) do
			if tab.text == title then tab:Click(); return tab end
		end
	end
	error("Missing tab: " .. title)
end

local function visible(world, name)
	assert.is_true(world.named["DoctorsTitanExtensions" .. name]:IsVisible(), name)
end

describe("Doctor's tabbed settings", function()
	it("uses existing tracked toggles and reorders restoration blessings without replacing preferences or drafts", function()
		local world, ns, rows = setup()
		select(rows, "Raid Buffs")
		world.env.UnitClass = function() return "Druid", "DRUID" end
		world.env.C_SpecializationInfo.GetActiveSpecGroup = function() return 1 end
		local wisdom = world.named.DoctorsTitanExtensionsRaidBuffEnabledwisdom
		local kings = world.named.DoctorsTitanExtensionsRaidBuffEnabledkings
		local panel = wisdom.parent
		local input = world.named.DoctorsTitanExtensionsRaidBuffMessagewisdom
		ns.SetRaidBuffGoalEnabled("wisdom", false)
		input:SetText("Unsaved draft")
		ns.SetRaidBuffProfile(1, "HEALER")
		panel:Layout(500)
		assert.is_true(wisdom:GetTop() > kings:GetTop())
		assert.is_false(ns.InitializeRaidBuffs().buffEnabled.wisdom)
		assert.equals("Unsaved draft", input:GetText())
		local found = false
		for _, child in ipairs(panel.children) do if child.text == "Tracked buffs" then found = true end end
		assert.is_true(found)
		ns.SetRaidBuffProfile(1, "TANK")
		panel:Layout(500)
		assert.is_true(kings:GetTop() > wisdom:GetTop())
		assert.equals("Unsaved draft", input:GetText())
	end)
	it("exposes every function in a real native tab without mixing controls", function()
		local world, _, rows = setup()
		assert.is_true(#rows >= 2)
		visible(world, "enabled")
		for _, entry in ipairs({
			{ "Best Water", "waterEnabled" },
			{ "Best Food", "foodEnabled" },
			{ "Best Bandage", "bandageEnabled" },
			{ "Raid Consumables", "RaidConsumablesEnabled" },
			{ "Raid Buffs", "RaidBuffs" },
			{ "Spec Swapping", "Gear1" },
		}) do
			local tab = select(rows, entry[1])
			assert.is_true(tab:IsSelected())
			visible(world, entry[2])
			for _, name in ipairs(entry[1] == "Best Water" and { "waterPriority", "waterIcon", "waterBuffEnabled", "waterBuffChoice", "water" }
				or entry[1] == "Best Food" and { "foodPriority", "foodIcon", "foodBuffEnabled", "foodBuffChoice", "ExtraFoods", "food" }
				or entry[1] == "Best Bandage" and { "bandageTarget", "bandageIcon", "bandage" }
				or entry[1] == "Spec Swapping" and { "Gear2" } or {}) do
				visible(world, name)
			end
			for _, name in ipairs({ "waterEnabled", "foodEnabled", "bandageEnabled",
				"RaidConsumablesEnabled", "RaidBuffs", "Gear1" }) do
				if name ~= entry[2] then
					assert.is_false(world.named["DoctorsTitanExtensions" .. name]:IsVisible(), name)
				end
			end
			assert.is_false(world.named.DoctorsTitanExtensionsenabled:IsVisible())
			local count = 0
			for _, row in ipairs(rows) do
				for _, candidate in ipairs(row.tabs) do
					if candidate:IsSelected() then count = count + 1 end
				end
			end
			assert.equals(1, count)
			assert.are_not.equals(world.named.DoctorsTitanExtensionswaterEnabled.parent,
				world.named.DoctorsTitanExtensionsfoodEnabled.parent)
			assert.are_not.equals(world.named.DoctorsTitanExtensionsRaidBuffs.parent,
				world.named.DoctorsTitanExtensionsRaidConsumablesEnabled.parent)
		end
	end)

	it("keeps the chosen tab and independent scroll positions on native and slash reopen", function()
		local world, _, rows = setup()
		select(rows, "Best Bandage")
		local scroll = world.named.DoctorsTitanExtensionsbandageEnabled.parent.parent
		scroll:SetVerticalScroll(24)
		select(rows, "Best Food")
		select(rows, "Best Bandage")
		assert.equals(24, scroll:GetVerticalScroll())
		world.settings.panel:Hide()
		world.env.SlashCmdList.DOCTORSTITANEXTENSIONS()
		assert.equals("bandage", world.settings.panel.selectedTab)
		visible(world, "bandageEnabled")
		assert.equals(24, scroll:GetVerticalScroll())
		world.settings.panel:Hide()
		world.env.Settings.OpenToCategory(world.settings:GetID())
		visible(world, "bandageEnabled")
	end)

	it("preserves saved selections on navigation and updates only the edited preference", function()
		local world, ns, rows = setup({
			smartConsumables = { enabled = false, foodEnabled = true, waterEnabled = false,
				waterPriority = "RESTORATION", bandageEnabled = true, bandageTarget = "TARGET",
				bandageIcon = "MACRO", extraFoods = { 13932 } },
			smartFoodBuffs = { migrated = true, food = { enabled = true, selected = 13932 },
				water = { enabled = false, selected = 18300 } },
		}, { specGear = { [2] = 7 }, raidConsumables = { enabled = true, tracked = { [13932] = true } } })
		local config = ns.InitializeSmartConsumables()
		local before = copy(config)
		local account, character = copy(world.env.DoctorsTitanExtensionsDB),
			copy(world.env.DoctorsTitanExtensionsCharacterDB)
		for _, title in ipairs({ "Best Food", "Raid Buffs", "Spec Swapping", "General", "Best Water" }) do
			select(rows, title)
		end
		assert.same(before, config)
		assert.same(account, world.env.DoctorsTitanExtensionsDB)
		assert.same(character, world.env.DoctorsTitanExtensionsCharacterDB)
		local foodBefore = config.foodEnabled
		world.named.DoctorsTitanExtensionswaterEnabled:Click()
		assert.equals(foodBefore, config.foodEnabled)
		assert.equals(not before.waterEnabled, config.waterEnabled)
		select(rows, "General")
		world.named.DoctorsTitanExtensionsenabled:Click()
		select(rows, "Best Water")
		assert.equals(config.waterEnabled, world.named.DoctorsTitanExtensionswaterEnabled:GetChecked())
		assert.equals(not before.enabled, config.enabled)
	end)

		it("has native three-state item controls and class / spec controls, without a consumables menu", function()
		local world, ns, rows = setup()
		select(rows, "Raid Consumables")
		local enabled = world.named.DoctorsTitanExtensionsRaidConsumablesEnabled
		local flask = world.named.DoctorsTitanExtensionsRaidConsumable13512
		local unknown = world.named.DoctorsTitanExtensionsRaidConsumable249876
		assert.is_true(flask:IsVisible()); assert.is_true(unknown:IsVisible())
		assert.is_nil(world.named.DoctorsTitanExtensionsRaidConsumable787)
		assert.is_nil(world.named.DoctorsTitanExtensionsRaidConsumables)
		assert.is_truthy(unknown.children[1].text:find("inventory only", 1, true))
		local function chooseState(control, label)
			local options = {}
			control.menuGenerator(nil, { CreateRadio = function(_, name, _, action) options[name] = action end })
			options[label]()
		end
		assert.equals("Secondary", flask.text)
		enabled:Click(); chooseState(flask, "Primary")
		assert.is_true(ns.RaidConsumableSnapshot().tracked[13512])
		chooseState(flask, "Secondary")
		assert.is_nil(ns.RaidConsumableSnapshot().tracked[13512])
		chooseState(flask, "Off")
		assert.equals("Off", flask.text)
		assert.is_true(flask:IsVisible())
		ns.SetRaidConsumableTracked(787, true)
		local discovered = world.named.DoctorsTitanExtensionsRaidConsumable787
		assert.is_true(discovered:IsVisible()); assert.equals("Primary", discovered.text)
		chooseState(discovered, "Secondary")
		assert.equals("Secondary", discovered.text)
		assert.is_true(ns.InitializeRaidConsumables().discovered[787])
		local class = world.named.DoctorsTitanExtensionsRaidConsumablesClass
		local spec = world.named.DoctorsTitanExtensionsRaidConsumablesSpec
		local classOptions, specOptions = {}, {}
		class.menuGenerator(nil, { CreateRadio = function(_, name, _, choose) classOptions[name] = choose end })
		classOptions.Warrior()
		spec.menuGenerator(nil, { CreateRadio = function(_, name, _, choose) specOptions[name] = choose end })
		specOptions.Protection()
		world.named.DoctorsTitanExtensionsRaidConsumablesApply:Click()
		assert.is_true(world.named.DoctorsRaidConsumablesPresetConfirmation:IsVisible())
		world.named.DoctorsRaidConsumablesPreset2:Click()
		assert.is_nil(ns.RaidConsumableSnapshot().tracked[250329])
		world.named.DoctorsTitanExtensionsRaidConsumablesApply:Click()
		world.named.DoctorsRaidConsumablesPreset1:Click()
		assert.equals("Primary", world.named.DoctorsTitanExtensionsRaidConsumable250329.text)
		assert.equals("Secondary", flask.text)
		local scroll = enabled.parent.parent
		assert.equals(scroll.nativeScripts.OnMouseWheel, scroll.scripts.OnMouseWheel)
		world.settings.panel:SetSize(420, 240)
		assert.is_true(scroll:GetVerticalScrollRange() > 0)
		scroll:Fire("OnMouseWheel", -1)
		assert.is_true(scroll:GetVerticalScroll() > 0)
		select(rows, "Best Food")
		ns.ShowRaidConsumableMenu()
		assert.equals("raidConsumables", world.settings.panel.selectedTab)
		assert.is_true(flask:IsVisible())
	end)

	it("preserves item states and explicit consumption off through reopen and fresh login", function()
		local world, ns, rows = setup(nil, { raidConsumables = {
			enabled = true, clickToUse = false, tracked = { [13512] = true },
			itemStates = { [13512] = "OFF", [21151] = "PRIMARY", [787] = "SECONDARY" },
		} })
		select(rows, "Raid Consumables")
		assert.equals("Off", world.named.DoctorsTitanExtensionsRaidConsumable13512.text)
		assert.equals("Primary", world.named.DoctorsTitanExtensionsRaidConsumable21151.text)
		assert.equals("Secondary", world.named.DoctorsTitanExtensionsRaidConsumable787.text)
		local before = copy(ns.InitializeRaidConsumables().itemStates)
		select(rows, "Best Food")
		ns.ShowRaidConsumableMenu()
		world.settings.panel:Hide()
		world.env.SlashCmdList.DOCTORSTITANEXTENSIONS()
		assert.same(before, ns.InitializeRaidConsumables().itemStates)
		local nextWorld, nextNS, nextRows = setup(nil, copy(world.env.DoctorsTitanExtensionsCharacterDB))
		select(nextRows, "Raid Consumables")
		assert.same(before, nextNS.InitializeRaidConsumables().itemStates)
		assert.is_nil(nextNS.RaidConsumableSnapshot().tracked[13512])
		assert.is_false(nextWorld.named.DoctorsTitanExtensionsRaidConsumablesClickToUse:GetChecked())
	end)

	it("keeps full native tab labels fitted and scroll positions through responsive row changes", function()
		local world, _, rows = setup()
		select(rows, "Raid Buffs")
		local scroll = world.named.DoctorsTitanExtensionsRaidBuffs.parent.parent
		scroll:SetVerticalScroll(24)
		for _, width in ipairs({ 592, 420, 320, 592 }) do
			world.settings.panel:SetSize(width, 240)
			local titles, count = {}, 0
			for _, row in ipairs(rows) do
				local total = 0
				for index, tab in ipairs(row.tabs) do
					total = total + tab:GetWidth() + (index > 1 and row.spacing or 0)
					assert.is_true(tab:GetWidth() >= #tab.text * 7 + 20, tab.text)
					titles[#titles + 1] = tab.text
					if tab:IsSelected() then count = count + 1 end
				end
				assert.is_true(total <= width - 52)
			end
			assert.same({ "General", "Best Water", "Best Food", "Best Bandage",
				"Raid Consumables", "Raid Buffs", "Spec Swapping" }, titles)
			assert.equals(1, count)
			assert.equals("raidBuffs", world.settings.panel.selectedTab)
			assert.equals(24, scroll:GetVerticalScroll())
			assert.is_true(scroll:GetVerticalScrollRange() > 0)
			select(rows, "Best Bandage")
			visible(world, "bandageEnabled")
			select(rows, "Raid Buffs")
			visible(world, "RaidBuffs")
			assert.equals(24, scroll:GetVerticalScroll())
		end
		scroll:Fire("OnMouseWheel", -1)
		assert.is_true(scroll:GetVerticalScroll() > 24)
	end)

	it("keeps click-to-use unchecked and independent, delegates changes and watches model refreshes", function()
		local world, ns, rows = setup(nil, {
			raidConsumables = { enabled = true, clickToUse = false, tracked = { [13512] = true } },
		})
		select(rows, "Raid Consumables")
		local control = world.named.DoctorsTitanExtensionsRaidConsumablesClickToUse
		assert.is_true(control:IsVisible())
		assert.is_false(control:GetChecked())
		local config, calls = ns.InitializeRaidConsumables(), {}
		ns.SetRaidConsumableClickToUse = function(value)
			calls[#calls + 1] = value
			config.clickToUse = value
			ns.RefreshRaidConsumables()
			return true
		end
		ns.RefreshRaidConsumables()
		assert.is_true(control:IsEnabled())
		control:Click()
		assert.same({ true }, calls)
		assert.is_true(config.clickToUse)
		assert.is_true(config.enabled)
		assert.same({ [13512] = true }, config.tracked)
		ns.SetRaidConsumableEnabled(false)
		assert.is_true(control:GetChecked())
		control:Click()
		assert.same({ true, false }, calls)
		assert.is_false(config.enabled)
		assert.is_false(config.clickToUse)
		config.clickToUse = true
		ns.RefreshRaidConsumables()
		assert.is_true(control:GetChecked())
		config.clickToUse = false
		ns.RefreshRaidConsumables()
		assert.is_false(control:GetChecked())
		ns.SetRaidConsumableClickToUse = function() return false end
		control:Click()
		assert.is_false(control:GetChecked())
		ns.SetRaidConsumableClickToUse = function() error("Click-to-use setter failed") end
		assert.has_error(function() control:Click() end, "Click-to-use setter failed")
		assert.same({ [13512] = true }, config.tracked)
		assert.equals(0, #world.chat)
	end)

	it("connects the checkbox to the real default-off model without changing inventory tracking", function()
		local world, ns, rows = setup(nil, {
			raidConsumables = { enabled = true, tracked = { [13512] = true } },
		})
		select(rows, "Raid Consumables")
		local control = world.named.DoctorsTitanExtensionsRaidConsumablesClickToUse
		local config = ns.InitializeRaidConsumables()
		assert.equals("Left-click uses consumables", control.children[1].text)
		control:Fire("OnEnter")
		assert.equals("Off: inventory only. On: left-click may consume an item.", world.env.GameTooltip.text)
		control:Fire("OnLeave")
		assert.is_false(config.clickToUse)
		assert.is_false(control:GetChecked())
		control:Click()
		assert.is_true(config.clickToUse)
		assert.is_true(ns.RaidConsumableSnapshot().clickToUse)
		assert.is_true(control:GetChecked())
		assert.is_true(config.enabled)
		assert.same({ [13512] = true }, config.tracked)
		assert.is_true(ns.SetRaidConsumableClickToUse(false))
		assert.is_false(control:GetChecked())
		control:Click()
		control:Click()
		assert.is_false(config.clickToUse)
		assert.is_false(control:GetChecked())
		assert.is_true(config.enabled)
		assert.same({ [13512] = true }, config.tracked)
	end)

	it("reports unavailable click-to-use without disabling inventory controls", function()
		local world, ns, rows = setup()
		select(rows, "Raid Consumables")
		ns.SetRaidConsumableClickToUse = nil
		ns.RefreshRaidConsumables()
		local control = world.named.DoctorsTitanExtensionsRaidConsumablesClickToUse
		assert.is_false(control:GetChecked())
		assert.is_false(control:IsEnabled())
		control:Fire("OnEnter")
		assert.matches("unavailable", world.env.GameTooltip.text)
		assert.is_true(world.named.DoctorsTitanExtensionsRaidConsumablesEnabled:IsEnabled())
		assert.is_true(world.named.DoctorsTitanExtensionsRaidConsumable13512:IsEnabled())
	end)

	it("shows controls without bulk prose and keeps current ownership errors in collapsed diagnostics", function()
		local world, ns, rows = setup()
		for _, title in ipairs({ "General", "Best Water", "Best Food", "Best Bandage",
			"Raid Consumables", "Raid Buffs", "Spec Swapping" }) do
			select(rows, title)
			for _, frame in ipairs(world.frames) do
				if frame.kind == "FontString" and frame:IsVisible() and frame.text then
					assert.is_nil(frame.text:find("\n"), frame.text)
					assert.is_true(#frame.text < 150, frame.text)
				end
			end
		end
		select(rows, "General")
		local status = world.named.DoctorsTitanExtensionsDiagnosticsStatus
		local toggle = world.named.DoctorsTitanExtensionsDiagnostics
		assert.is_false(status:IsShown())
		assert.is_true(toggle:IsVisible())
		local form, before = toggle.parent, toggle.parent:GetHeight()
		local edited = world.account[1].body:gsub("item:8952", "item:4540")
		world.account[1].body = edited
		ns.SetSmartConsumableSetting("enabled", false)
		assert.equals(edited, world.account[1].body)
		assert.matches("Edited ownership block preserved", ns.SmartConsumableState(), 1, true)
		assert.is_false(status:IsShown())
		toggle:Click()
		assert.is_true(status:IsVisible())
		assert.equals(ns.SmartConsumableState(), status.text)
		assert.matches("Edited ownership block preserved", status.text, 1, true)
		toggle:Click()
		ns.SmartConsumableState = function() return "Edited ownership block preserved.\nSource item 123 unavailable." end
		form:Refresh()
		assert.is_false(status:IsShown())
		toggle:Click()
		assert.is_true(status:IsVisible())
		assert.equals(ns.SmartConsumableState(), status.text)
		assert.is_true(form:GetHeight() > before)
		ns.SmartConsumableState = function() return "Combat pending; edited macro preserved." end
		form:Refresh()
		assert.equals(ns.SmartConsumableState(), status.text)
		toggle:Click()
		assert.is_false(status:IsShown())
		assert.equals(before, form:GetHeight())
		assert.equals(0, #world.chat)
	end)

	it("keeps inventory unknowns and flask confirmation clear beside their controls", function()
		local world, _, rows = setup()
		select(rows, "Raid Consumables")
		local flask = world.named.DoctorsTitanExtensionsRaidConsumable13512
		flask:Fire("OnEnter")
		assert.matches("Every flask requires a separate consumption confirmation", world.env.GameTooltip.text, 1, true)
		flask:Fire("OnLeave")
		assert.is_false(world.env.GameTooltip.shown)
		local unknown = world.named.DoctorsTitanExtensionsRaidConsumable249876
		assert.matches("bank ?", unknown.children[1].text, 1, true)
		unknown:Fire("OnEnter")
		assert.matches("Unknown counts are not zero", world.env.GameTooltip.text, 1, true)
		assert.matches("Inventory-only", world.env.GameTooltip.text, 1, true)
	end)

	it("routes remaining brokers and compatibility aliases directly without context menus", function()
		local world, ns = setup()
		world.env.MenuUtil = { CreateContextMenu = function() error("No broker context menus") end }
		for _, entry in ipairs({
			{ "ForeverMacroManagerFood", "food", "ShowFoodChoiceMenu" },
			{ "ForeverMacroManagerWater", "water", "ShowWaterChoiceMenu" },
			{ "ForeverMacroManagerBandage", "bandage", "ShowBandageMenu" },
			{ "ForeverMacroManagerSpecGear", "spec", "ShowSpecGearMenu" },
		}) do
			ns.OpenSettingsTab("general")
			world.settings.panel:Hide()
			world.objects[entry[1]].OnClick(nil, "RightButton")
			assert.equals(entry[2], world.settings.panel.selectedTab)
			assert.is_true(world.settings.panel:IsShown())
			ns.OpenSettingsTab("general")
			ns[entry[3]](nil)
			assert.equals(entry[2], world.settings.panel.selectedTab)
		end
		ns.ShowBrokerMenu(nil)
		assert.equals("general", world.settings.panel.selectedTab)
		ns.ShowFoodBuffMenu(nil)
		assert.equals("food", world.settings.panel.selectedTab)
		assert.equals(0, #world.chat)
	end)

	it("configures independent Smart Food Buffs inline and preserves depleted choices", function()
		local world, ns, rows = setup()
		world.bags[0][#world.bags[0] + 1], world.counts[249870] = 249870, 3
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		world.env.MenuUtil = { CreateContextMenu = function() error("No settings context menus") end }
		for _, entry in ipairs({ { "food", "Best Food", 13932 }, { "water", "Best Water", 249870 } }) do
			local kind, title, id = unpack(entry)
			select(rows, title)
			local enable = world.named["DoctorsTitanExtensions" .. kind .. "BuffEnabled"]
			local choice = world.named["DoctorsTitanExtensions" .. kind .. "BuffChoice"]
			assert.is_false(enable:GetChecked())
			enable:Click()
			assert.is_true(ns.SmartFoodBuffEnabled(kind))
			choice:SetupMenu(choice.menuCallback)
			for _, option in ipairs(choice.menu) do
				if option.label == "Item " .. id .. " x" .. world.counts[id] then option.action() end
			end
			assert.equals(id, world.env.DoctorsTitanExtensionsDB.smartFoodBuffs[kind].selected)
			assert.matches("Item " .. id, choice.text, 1, true)
			world.counts[id] = 0
			world:event("BAG_UPDATE_DELAYED"); world:tick()
			assert.equals(id, world.env.DoctorsTitanExtensionsDB.smartFoodBuffs[kind].selected)
			assert.matches("x0", choice.text, 1, true)
			enable:Click()
			assert.is_false(ns.SmartFoodBuffEnabled(kind))
		end
		assert.is_nil(world.named.DoctorsTitanExtensionsFoodChoices)
		assert.is_nil(world.named.DoctorsTitanExtensionsWaterChoices)
		assert.equals(13932, world.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.selected)
		assert.equals(249870, world.env.DoctorsTitanExtensionsDB.smartFoodBuffs.water.selected)
		local reload, reloaded = setup(copy(world.env.DoctorsTitanExtensionsDB))
		assert.is_false(reloaded.SmartFoodBuffEnabled("food"))
		assert.is_false(reloaded.SmartFoodBuffEnabled("water"))
		assert.equals(13932, reload.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.selected)
		assert.equals(249870, reload.env.DoctorsTitanExtensionsDB.smartFoodBuffs.water.selected)
	end)

	it("applies native finite-option controls to real preferences without sharing bandage flags", function()
		local world, ns, rows = setup()
		for _, entry in ipairs({
			{ "General", "combined", "Exclude combined items", "NEITHER" },
			{ "Best Water", "waterPriority", "Highest total restoration first", "RESTORATION" },
			{ "Best Food", "foodPriority", "Highest total restoration first", "RESTORATION" },
			{ "Best Bandage", "bandageTarget", "Living friendly target, otherwise self", "TARGET" },
			{ "Best Bandage", "bandageIcon", "Custom: native macro picker choice", "MACRO" },
		}) do
			select(rows, entry[1])
			local control = world.named["DoctorsTitanExtensions" .. entry[2]]
			for _, option in ipairs(control.menu) do if option.label == entry[3] then option.action() end end
			assert.equals(entry[4], ns.InitializeSmartConsumables()[entry[2]])
			assert.equals(entry[3], control.text)
		end
		select(rows, "General")
		world.named.DoctorsTitanExtensionsenabled:Click()
		world.named.DoctorsTitanExtensionsbuffFood:Click()
		assert.is_false(ns.InitializeSmartConsumables().enabled)
		assert.is_true(ns.InitializeSmartConsumables().buffFood)
		assert.is_true(ns.InitializeSmartConsumables().bandageEnabled)
		select(rows, "Best Bandage")
		world.named.DoctorsTitanExtensionsbandageEnabled:Click()
		assert.is_false(ns.InitializeSmartConsumables().bandageEnabled)
		assert.is_false(ns.InitializeSmartConsumables().enabled)
	end)

	it("edits carried and saved extra foods inline, refreshes without duplicate rows and guards pending choices", function()
		local world, ns, rows = setup({ smartConsumables = { extraFoods = { 13935 } } })
		select(rows, "Best Food")
		local saved = world.named.DoctorsTitanExtensionsExtraFood13935
		local carried = world.named.DoctorsTitanExtensionsExtraFood13932
		assert.is_true(saved:IsVisible())
		assert.is_true(saved:GetChecked())
		assert.is_false(carried:GetChecked())
		carried:Click()
		assert.same({ 13935, 13932 }, ns.InitializeSmartConsumables().extraFoods)
		saved:Click()
		assert.same({ 13932 }, ns.InitializeSmartConsumables().extraFoods)
		assert.is_false(saved:IsShown())
		ns.RefreshSmartConsumables(); ns.RefreshFoodBuffs()
		assert.equals(carried, world.named.DoctorsTitanExtensionsExtraFood13932)
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED"); world:tick()
		local choice = world.named.DoctorsTitanExtensionsfoodBuffChoice
		choice:SetupMenu(choice.menuCallback)
		for _, option in ipairs(choice.menu) do
			if option.label == "Item 13932 x2" then option.action() end
		end
		assert.is_nil(world.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.selected)
		assert.matches("pending", world.named.DoctorsTitanExtensionsfoodBuffStatus.text, 1, true)
		saved:Click()
		assert.same({ 13932 }, ns.InitializeSmartConsumables().extraFoods)
		world.combat = false
		world:event("PLAYER_REGEN_ENABLED"); world:tick()
		select(rows, "General")
		for _, key in ipairs({ "enabled", "buffFood", "combined" }) do visible(world, key) end
		assert.is_false(carried:IsVisible())
		select(rows, "Best Bandage")
		assert.is_false(world.named.DoctorsTitanExtensionsenabled:IsVisible())
		assert.is_true(world.named.DoctorsTitanExtensionsbandageEnabled:IsVisible())
	end)

	it("configures raid enable, per-buff toggles and both profiles directly in the Raid Buffs tab", function()
		local world, ns, rows = setup(nil, { raidBuffs = { messages = { mark = "Custom {buff}" },
			profiles = { [1] = "CASTER", [2] = "HEALER" } } })
		world.env.MenuUtil = { CreateContextMenu = function() error("Raid Buffs must not open context menus") end }
		select(rows, "Raid Buffs")
		local function control(key) return world.named["DoctorsTitanExtensions" .. key] end
		assert.is_false(control("RaidBuffs"):GetChecked())
		assert.matches("5 seconds before requesting the same buff again", control("RaidBuffs").settingsHelp, 1, true)
		assert.matches("no delay between different buffs", control("RaidBuffs").settingsHelp, 1, true)
		assert.matches("Chat requests work in combat; druid self-casting remains outside combat",
			control("RaidBuffs").settingsHelp, 1, true)
		assert.is_not.matches("global", control("RaidBuffs").settingsHelp)
		control("RaidBuffs"):Click()
		assert.is_true(ns.InitializeRaidBuffs().enabled)
		for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
			local toggle = control("RaidBuffEnabled" .. goal.key)
			assert.is_true(toggle:IsVisible())
			assert.is_true(toggle:GetChecked())
			toggle:Click()
			assert.is_false(ns.InitializeRaidBuffs().buffEnabled[goal.key])
			toggle:Click()
			assert.is_true(ns.InitializeRaidBuffs().buffEnabled[goal.key])
			assert.is_true(control("RaidBuffMessage" .. goal.key):IsVisible())
		end
		for index, choice in ipairs({ "MELEE", "TANK" }) do
			local dropdown = control("RaidBuffProfile" .. index)
			for _, option in ipairs(dropdown.menu) do
				if option.label == choice then option.action() end
			end
			assert.equals(choice, ns.InitializeRaidBuffs().profiles[index])
			assert.equals(choice, dropdown.text)
		end
		ns.SetRaidBuffEnabled(false)
		ns.SetRaidBuffGoalEnabled("mark", false)
		ns.SetRaidBuffProfile(2, "HEALER")
		assert.is_false(control("RaidBuffs"):GetChecked())
		assert.is_false(control("RaidBuffEnabledmark"):GetChecked())
		assert.equals("HEALER", control("RaidBuffProfile2").text)
		assert.equals("Custom {buff}", ns.RaidBuffMessage("mark"))
		assert.equals(0, #world.chat)
	end)

	it("edits exact messages inline, preserves drafts on refresh and navigation, and resets without chat", function()
		local world, ns, rows = setup()
		select(rows, "Raid Buffs")
		local function control(key) return world.named["DoctorsTitanExtensions" .. key] end
		local input = control("RaidBuffMessagefortitude")
		local default = ns.RaidBuffMessage("fortitude")
		assert.equals(default, input:GetText())
		input:SetText("Exact {player}: {buff} 100%")
		ns.SetRaidBuffGoalEnabled("mark", false)
		ns.RefreshRaidBuffs()
		select(rows, "Best Food"); select(rows, "Raid Buffs")
		assert.equals("Exact {player}: {buff} 100%", input:GetText())
		assert.equals(default, ns.RaidBuffMessage("fortitude"))
		control("RaidBuffSavefortitude"):Click()
		assert.equals("Exact {player}: {buff} 100%", ns.RaidBuffMessage("fortitude"))
		input:SetText("Invalid\nmessage")
		control("RaidBuffSavefortitude"):Click()
		assert.equals("Exact {player}: {buff} 100%", ns.RaidBuffMessage("fortitude"))
		assert.equals("Invalid\nmessage", input:GetText())
		input:Fire("OnEscapePressed")
		assert.equals("Exact {player}: {buff} 100%", input:GetText())
		input:SetText("Discard draft")
		control("RaidBuffResetfortitude"):Click()
		assert.equals(default, ns.RaidBuffMessage("fortitude"))
		assert.equals(default, input:GetText())
		ns.SetRaidBuffMessage("fortitude", "Externally updated")
		assert.equals("Externally updated", input:GetText())
		assert.is_nil(world.named.DoctorsRaidBuffMessageEditor)
		assert.equals(0, #world.chat)
	end)

	it("routes Raid Buffs right-click and legacy entry directly to the selected native settings tab", function()
		local world, ns, rows = setup()
		world.env.MenuUtil = { CreateContextMenu = function() error("No Raid Buffs right-click menu") end }
		select(rows, "Best Food")
		world.settings.panel:Hide()
		world.objects.DoctorsRaidBuffs.OnClick(nil, "RightButton")
		assert.equals("raidBuffs", world.settings.panel.selectedTab)
		visible(world, "RaidBuffs")
		select(rows, "General")
		ns.ShowRaidBuffMenu(nil)
		assert.equals("raidBuffs", world.settings.panel.selectedTab)
		assert.is_false(ns.OpenSettingsTab("not-a-tab"))
		assert.equals("raidBuffs", world.settings.panel.selectedTab)
		assert.equals(0, #world.chat)
	end)
end)
