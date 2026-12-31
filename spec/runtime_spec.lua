local Packages = require("spec.support.packages")

describe("standalone package and persistence", function()
	it("keeps Doctor's bandage edits when an absent legacy owner returns on the next login", function()
		local world = Packages.new({ legacyImported = true, smartConsumables = {
			bandageEnabled = true, bandageTarget = "SELF", bandageIcon = "AUTO",
		} })
		world.account[3].body = world.account[3].body .. "\n/say user"
		world:loadPackage(".", "DoctorsTitanExtensions"); world:login()
		local saved = world.env.DoctorsTitanExtensionsDB
		assert.is_nil(saved.bandageImported)
		assert.matches("/use %[@player,nocombat%] item:1251", world.account[3].body)
		world.named.DoctorsTitanExtensionsbandageEnabled:Click()
		for _, option in ipairs(world.named.DoctorsTitanExtensionsbandageTarget.menu) do
			if option.label == "Living friendly target, otherwise self" then option.action() end
		end
		assert.is_false(saved.smartConsumables.bandageEnabled)
		assert.equals("TARGET", saved.smartConsumables.bandageTarget)
		assert.is_nil(world.account[3].body:find("/use", 1, true))
		local original = world.account[3].body
		local reload = Packages.new(saved)
		for index, macro in ipairs(world.account) do
			reload.account[index] = { name = macro.name, body = macro.body }
		end
		local legacy = { bandageEnabled = true, bandageTarget = "SELF", bandageIcon = "AUTO" }
		reload.env.ForeverMacroManagerDB = { smartConsumables = legacy }
		reload:loadPackage(".", "DoctorsTitanExtensions"); reload:login()
		assert.is_false(saved.smartConsumables.bandageEnabled)
		assert.equals("TARGET", saved.smartConsumables.bandageTarget)
		assert.equals(original, reload.account[3].body)
		assert.is_nil(reload.writes[3])
		assert.matches("/say user", reload.account[3].body)
		assert.is_true(legacy.bandageEnabled); assert.equals("SELF", legacy.bandageTarget)
	end)
	for _, choice in ipairs({
		{ key = "bandageTarget", label = "Living friendly target, otherwise self", value = "TARGET",
			action = "/use %[@target,help,nodead,nocombat%]%[@player,nocombat%] item:1251" },
		{ key = "bandageIcon", label = "Custom: native macro picker choice", value = "MACRO",
			action = "/use %[@player,nocombat%] item:1251" },
		{ key = "bandageTarget", label = "Always self", value = "SELF",
			action = "/use %[@player,nocombat%] item:1251" },
	}) do
		it("keeps a lone Doctor's " .. choice.key .. "=" .. choice.value .. " choice when the legacy owner returns", function()
			local world = Packages.new({ legacyImported = true })
			world:loadPackage(".", "DoctorsTitanExtensions"); world:login()
			local saved = world.env.DoctorsTitanExtensionsDB
			assert.is_nil(saved.bandageImported)
			for _, option in ipairs(world.named["DoctorsTitanExtensions" .. choice.key].menu) do
				if option.label == choice.label then option.action() end
			end
			assert.equals(choice.value, saved.smartConsumables[choice.key])
			assert.matches(choice.action, world.account[3].body)
			local original = world.account[3].body
			local reload = Packages.new(saved)
			for index, macro in ipairs(world.account) do
				reload.account[index] = { name = macro.name, body = macro.body }
			end
			reload.env.ForeverMacroManagerDB = { smartConsumables = {
				bandageEnabled = false, bandageTarget = "SELF", bandageIcon = "AUTO",
			} }
			reload:loadPackage(".", "DoctorsTitanExtensions"); reload:login()
			assert.is_true(saved.smartConsumables.bandageEnabled)
			assert.equals(choice.value, saved.smartConsumables[choice.key])
			assert.equals(original, reload.account[3].body)
			assert.is_nil(reload.writes[3])
			assert.matches(choice.action, reload.account[3].body)
		end)
	end
	it("still imports a returning legacy owner when bandage choices were untouched", function()
		local world = Packages.new({ legacyImported = true, smartConsumables = { bandageEnabled = false } })
		local ns = world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		local saved = world.env.DoctorsTitanExtensionsDB
		assert.is_false(ns.SetSmartConsumableSetting("bandageTarget", "HOSTILE"))
		assert.is_false(ns.SetSmartConsumableSetting("bandageEnabled", 0))
		assert.is_true(ns.SetSmartConsumableSetting("foodPriority", "RESTORATION"))
		assert.is_nil(saved.bandageImported)
		local reload = Packages.new(saved)
		for index, macro in ipairs(world.account) do
			reload.account[index] = { name = macro.name, body = macro.body }
		end
		reload.env.ForeverMacroManagerDB = { smartConsumables = {
			bandageEnabled = true, bandageTarget = "TARGET", bandageIcon = "MACRO",
		} }
		reload:loadPackage(".", "DoctorsTitanExtensions"); reload:login()
		assert.is_true(saved.bandageImported)
		assert.is_true(saved.smartConsumables.bandageEnabled)
		assert.equals("TARGET", saved.smartConsumables.bandageTarget)
		assert.equals("MACRO", saved.smartConsumables.bandageIcon)
		assert.matches("/use %[@target,help,nodead,nocombat%]%[@player,nocombat%] item:1251",
			reload.account[3].body)
	end)
	it("keeps intentional bandage settings on fresh import and after ownership", function()
		for _, owned in ipairs({ false, true }) do
			local saved = { bandageImported = owned or nil, legacyImported = owned or nil,
				smartConsumables = { bandageEnabled = false, bandageTarget = "SELF", bandageIcon = "AUTO" } }
			local world = Packages.new(saved)
			world.env.ForeverMacroManagerDB = { smartConsumables = {
				bandageEnabled = true, bandageTarget = "TARGET", bandageIcon = "MACRO",
			} }
			world:loadPackage(".", "DoctorsTitanExtensions"); world:login()
			assert.is_false(saved.smartConsumables.bandageEnabled)
			assert.equals("SELF", saved.smartConsumables.bandageTarget)
			assert.equals("AUTO", saved.smartConsumables.bandageIcon)
			assert.is_nil(world.account[3].body:find("/use", 1, true))
		end
	end)
	it("runs alone with six brokers and no standalone Food Buffs registration", function()
		local world = Packages.new()
		local ns = world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		assert.is_true(ns.Ready)
		assert.is_nil(world.env.ForeverMacroManagerDB)
		assert.is_nil(world.env.ForeverMacroManagerCharacterDB)
		assert.equals(ns.RefreshSmartConsumables, world.env.SlashCmdList.FOREVERMACROMANAGERBESTBANDAGE)
		assert.matches("/use %[@player,nocombat%] item:1251", world.account[3].body)
		assert.equals(1, world.writes[1]); assert.equals(1, world.writes[2])
		local count = 0
		for _ in pairs(world.objects) do count = count + 1 end
		assert.equals(6, count)
		assert.is_truthy(world.objects.DoctorsRaidConsumables)
		assert.equals("off", world.objects.DoctorsRaidConsumables.text)
		assert.equals("off", world.objects.DoctorsRaidBuffs.text)
		assert.is_nil(world.objects.ForeverMacroManagerFoodBuffs)
		assert.is_nil(world.named.ForeverMacroManagerTitanFoodBuffs)
		assert.is_nil(world.objects.ForeverMacroManager)
		assert.is_truthy(world.objects.ForeverMacroManagerBandage)
		assert.is_nil(world.objects.ForeverMacroManagerRecruitment)
		assert.is_nil(ns.CreatePanel)
		assert.is_nil(ns.MACRO_LIBRARY)
		world.env.SlashCmdList.DOCTORSTITANEXTENSIONS()
		assert.equals(42, world.openedCategory)
	end)

	it("persists native preferences and gear controls without legacy data", function()
		local world = Packages.new()
		local ns = world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		world.named.DoctorsTitanExtensionsfoodEnabled:Click()
		assert.is_false(world.env.DoctorsTitanExtensionsDB.smartConsumables.foodEnabled)
		world.named.DoctorsTitanExtensionsGear2.menu[2].action()
		assert.equals(7, world.env.DoctorsTitanExtensionsCharacterDB.specGear[2])
		local reload = Packages.new(world.env.DoctorsTitanExtensionsDB, world.env.DoctorsTitanExtensionsCharacterDB)
		reload:loadPackage(".", "DoctorsTitanExtensions")
		reload:login()
		assert.is_false(reload.named.DoctorsTitanExtensionsfoodEnabled:GetChecked())
		assert.equals("Healing gear", reload.named.DoctorsTitanExtensionsGear2.text)
		assert.is_nil(reload.env.DoctorsTitanExtensionsDB.legacyImported)
		assert.is_true(ns.Ready)
	end)

	it("migrates compatible single choices off by default, preserving legacy settings and all macro bytes", function()
		local legacy = { selected = { 249870, 13932 }, preventWhileBuffed = false }
		local world = Packages.new({ foodBuffs = legacy })
		local ns = world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		local config = world.env.DoctorsTitanExtensionsDB.smartFoodBuffs
		assert.equals(13932, config.food.selected)
		assert.equals(249870, config.water.selected)
		assert.is_false(config.food.enabled); assert.is_false(config.water.enabled)
		assert.same({ 249870, 13932 }, legacy.selected)
		assert.is_false(legacy.preventWhileBuffed)
		local bodies, writes = {}, {}
		for index, macro in ipairs(world.account) do
			bodies[index], writes[index] = macro.body, world.writes[index]
		end
		ns.SetSmartFoodBuffEnabled("food", true)
		ns.SetSmartFoodBuffEnabled("water", true)
		ns.SetSmartFoodBuffEnabled("food", false)
		ns.RefreshSmartConsumables()
		for index, macro in ipairs(world.account) do
			assert.equals(bodies[index], macro.body)
			assert.equals(writes[index], world.writes[index])
		end
		local reload = Packages.new(world.env.DoctorsTitanExtensionsDB)
		reload:loadPackage(".", "DoctorsTitanExtensions"); reload:login()
		local restored = reload.env.DoctorsTitanExtensionsDB.smartFoodBuffs
		assert.equals(13932, restored.food.selected)
		assert.equals(249870, restored.water.selected)
		assert.is_false(restored.food.enabled); assert.is_true(restored.water.enabled)
		assert.is_nil(reload.objects.ForeverMacroManagerFoodBuffs)
	end)

	it("defaults bandages independently and persists target, icon and enable settings", function()
		local world = Packages.new({ smartConsumables = { enabled = false } })
		local ns = world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		local config = world.env.DoctorsTitanExtensionsDB.smartConsumables
		assert.is_true(config.bandageEnabled)
		assert.equals("SELF", config.bandageTarget)
		assert.equals("AUTO", config.bandageIcon)
		assert.matches("item:1251", world.account[3].body)
		world.named.DoctorsTitanExtensionsbandageEnabled:Click()
		ns.SetSmartConsumableSetting("bandageTarget", "TARGET")
		ns.SetSmartConsumableSetting("bandageIcon", "MACRO")
		local reload = Packages.new(world.env.DoctorsTitanExtensionsDB)
		reload:loadPackage(".", "DoctorsTitanExtensions")
		reload:login()
		assert.is_false(reload.named.DoctorsTitanExtensionsbandageEnabled:GetChecked())
		assert.equals("TARGET", reload.env.DoctorsTitanExtensionsDB.smartConsumables.bandageTarget)
		assert.equals("MACRO", reload.env.DoctorsTitanExtensionsDB.smartConsumables.bandageIcon)
	end)

	it("decorates only consumable macros and attaches one hook set", function()
		local world = Packages.new()
		local food, generic, bandage = world:actionButton(1), world:actionButton(4), world:actionButton(3)
		world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		assert.equals("4", food.Count:GetText())
		assert.is_nil(generic.Count:GetText())
		assert.equals("3", bandage.Count:GetText())
		assert.equals(1, world.hooks[food].Update)
		assert.equals(1, world.hooks[food].UpdateCount)
		assert.equals(1, world.hooks[food].SetTooltip)
	end)

	it("works without Titan or broker libraries", function()
		local world = Packages.new()
		world.env.LibStub = nil
		local ns = world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		assert.same({}, world.objects)
		assert.matches("item:8952", world.account[1].body)
		assert.is_true(ns.ToggleSpecGear())
		assert.equals(1, world.switches)
	end)
end)
