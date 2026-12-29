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
	it("exposes every function in a real native tab without mixing controls", function()
		local world, _, rows = setup()
		assert.equals(2, #rows)
		visible(world, "enabled")
		for _, entry in ipairs({
			{ "Best Water", "waterEnabled" },
			{ "Best Food", "foodEnabled" },
			{ "Best Bandage", "bandageEnabled" },
			{ "Raid Consumables", "RaidConsumables" },
			{ "Raid Buffs", "RaidBuffs" },
			{ "Spec Swapping", "Gear1" },
		}) do
			local tab = select(rows, entry[1])
			assert.is_true(tab:IsSelected())
			visible(world, entry[2])
			for _, name in ipairs(entry[1] == "Best Water" and { "waterPriority", "waterIcon", "WaterChoices", "water" }
				or entry[1] == "Best Food" and { "foodPriority", "foodIcon", "FoodChoices", "food" }
				or entry[1] == "Best Bandage" and { "bandageTarget", "bandageIcon", "bandage" }
				or entry[1] == "Spec Swapping" and { "Gear2" } or {}) do
				visible(world, name)
			end
			for _, name in ipairs({ "waterEnabled", "foodEnabled", "bandageEnabled",
				"RaidConsumables", "RaidBuffs", "Gear1" }) do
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
				world.named.DoctorsTitanExtensionsRaidConsumables.parent)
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

	it("uses the existing per-function menus and keeps all content scrollable", function()
		local world, ns, rows = setup()
		local called = {}
		for _, name in ipairs({ "ShowFoodChoiceMenu", "ShowWaterChoiceMenu",
			"ShowRaidConsumableMenu" }) do
			ns[name] = function(frame) called[#called + 1] = { name, frame.name } end
		end
		for _, entry in ipairs({
			{ "Best Food", "FoodChoices", "ShowFoodChoiceMenu" },
			{ "Best Water", "WaterChoices", "ShowWaterChoiceMenu" },
			{ "Raid Consumables", "RaidConsumables", "ShowRaidConsumableMenu" },
		}) do
			select(rows, entry[1])
			local control = world.named["DoctorsTitanExtensions" .. entry[2]]
			control:Click()
			assert.same({ entry[3], control.name }, called[#called])
			local scroll = control.parent.parent
			assert.equals(scroll.nativeScripts.OnMouseWheel, scroll.scripts.OnMouseWheel)
			assert.equals(scroll.nativeScripts.OnVerticalScroll, scroll.scripts.OnVerticalScroll)
		end
		world.settings.panel:SetSize(420, 240)
		select(rows, "General")
		local scroll = world.named.DoctorsTitanExtensionsenabled.parent.parent
		assert.is_true(scroll:GetVerticalScrollRange() > 0)
		scroll:Fire("OnMouseWheel", -1)
		assert.is_true(scroll:GetVerticalScroll() > 0)
		for _, row in ipairs(rows) do
			local width = 0
			for _, tab in ipairs(row.tabs) do width = width + tab:GetWidth() + 8 end
			assert.is_true(width <= 420 - 52)
		end
	end)

	it("configures raid enable, per-buff toggles and both profiles directly in the Raid Buffs tab", function()
		local world, ns, rows = setup(nil, { raidBuffs = { messages = { mark = "Custom {buff}" },
			profiles = { [1] = "CASTER", [2] = "HEALER" } } })
		world.env.MenuUtil = { CreateContextMenu = function() error("Raid Buffs must not open context menus") end }
		select(rows, "Raid Buffs")
		local function control(key) return world.named["DoctorsTitanExtensions" .. key] end
		assert.is_false(control("RaidBuffs"):GetChecked())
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
