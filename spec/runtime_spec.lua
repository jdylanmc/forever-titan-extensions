local Packages = require("spec.support.packages")
local tooltip = require("spec.support.native_tooltip")

local function characterBankPackage(saved)
	local world = Packages.new(nil, saved)
	local env = world.env
	env.Enum.BankType = { Character = 0, Account = 2 }
	env.Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4,
		ReagentBag = 5, Characterbanktab = -2 }
	for index = 1, 9 do env.Enum.BagIndex["CharacterBankTab_" .. index] = index + 5 end
	world.bags, world.counts, world.bankCounts = { [0] = { 21151 }, [6] = { 13511 }, [7] = {} },
		{ [21151] = 10 }, { [13511] = 7 }
	env.C_Bank = {
		CanUseBank = function(kind) assert.equals(0, kind); return world.bankUsable ~= false end,
		FetchPurchasedBankTabData = function(kind)
			assert.equals(0, kind)
			return { { ID = 6, bankType = 0 }, { ID = 7, bankType = 0 } }
		end,
		FetchNumPurchasedBankTabs = function(kind) assert.equals(0, kind); return 2 end,
		ShouldUsePlayerBagsInBank = function() return world.playerBankBags end,
	}
	world.playerBankBags = true
	env.C_Container.GetContainerItemCooldown = function() return 0, 0, 1 end
	local info = env.C_Container.GetContainerItemInfo
	env.C_Container.GetContainerItemInfo = function(bag, slot)
		if bag >= 6 then
			return { itemID = world.bags[bag][slot], stackCount = world.bankCounts[world.bags[bag][slot]],
				isLocked = false }
		end
		return info(bag, slot)
	end
	env.C_Item.GetItemCount = function(id, includeBank, includeUses, includeReagents, includeAccount)
		if includeBank then
			assert.is_false(includeUses); assert.is_false(includeReagents); assert.is_false(includeAccount)
		end
		return (world.counts[id] or 0) + (includeBank and world.bankCounts[id] or 0)
	end
	local tip = tooltip(world)
	local ns = world:loadPackage(".", "DoctorsTitanExtensions")
	world:login()
	tip:SetOwner(env.UIParent, "ANCHOR_BOTTOM")
	tip:Show()
	function world:hover()
		tip:ClearLines()
		self.objects.DoctorsRaidConsumables.OnTooltipShow(tip)
		return tip
	end
	return world, ns
end

local function stockRow(tip, id)
	local names = { [13511] = "Flask of Distilled Wisdom", [21151] = "Rumsey Rum Black Label" }
	for _, row in ipairs(tip.raidReadinessRows) do
		if row.name.text:find(names[id], 1, true) or row.name.text:find("Item " .. id, 1, true) then return row end
	end
	error("Readiness row missing: " .. id)
end

describe("standalone package and persistence", function()
	it("refreshes seven bank flasks despite an unequipped purchased bag after reopen and reload", function()
		local saved = { raidConsumables = { enabled = false, itemStates = {
			[13511] = "PRIMARY", [21151] = "PRIMARY", [20747] = "SECONDARY", [13454] = "OFF",
		}, cache = { bank = { [13511] = 2, [21151] = 0 }, bankAt = 123 } } }
		local world = characterBankPackage(saved)
		local tip = world:hover()
		assert.equals("0", stockRow(tip, 13511).bags.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""))
		assert.equals("[2]", stockRow(tip, 13511).total.text)
		assert.equals("10", stockRow(tip, 21151).bags.text)
		assert.equals("[10]", stockRow(tip, 21151).total.text)
		world:event("BANKFRAME_OPENED"); world:tick(0.2)
		local observed = { stockRow(tip, 13511).total.text }
		world:hover()
		observed[#observed + 1] = stockRow(tip, 13511).total.text
		world.bankCounts[13511] = 4
		world:event("PLAYERBANKSLOTS_CHANGED"); world:tick(0.2)
		observed[#observed + 1] = stockRow(tip, 13511).total.text
		world.bankCounts[13511] = 7
		world:event("BAG_CONTAINER_UPDATE"); world:tick(0.2)
		observed[#observed + 1] = stockRow(tip, 13511).total.text
		world:event("BANKFRAME_CLOSED"); world:tick(0.2)
		local reload, nextNS = characterBankPackage(saved)
		local nextTip = reload:hover()
		observed[#observed + 1] = stockRow(nextTip, 13511).total.text
		assert.is_false(nextNS.RaidConsumableSnapshot().bankFresh)
		reload:event("BANKFRAME_OPENED"); reload:tick(0.2)
		observed[#observed + 1] = stockRow(nextTip, 13511).total.text
		assert.same({ "[7]", "[7]", "[4]", "[7]", "[7]", "[7]" }, observed)
		assert.equals(7, saved.raidConsumables.cache.bank[13511])
		assert.is_true(nextNS.RaidConsumableSnapshot().bankFresh)
		assert.is_false(saved.raidConsumables.enabled)
		assert.same({ [13511] = "PRIMARY", [21151] = "PRIMARY", [20747] = "SECONDARY", [13454] = "OFF" },
			saved.raidConsumables.itemStates)
		assert.is_nil(nextNS.RaidConsumableSnapshot().action)
		local reads, slots = 0, reload.env.C_Container.GetContainerNumSlots
		reload.env.C_Container.GetContainerNumSlots = function(bag)
			reads = reads + 1
			return slots(bag)
		end
		for _ = 1, 5 do reload:tick(0.2) end
		assert.equals(0, reads)
	end)
	it("waits for player-bank bags to load before replacing a stale bank count", function()
		local saved = { raidConsumables = { itemStates = { [13511] = "PRIMARY" },
			cache = { bank = { [13511] = 2 }, bankAt = 123 } } }
		local world, ns = characterBankPackage(saved)
		world.bags[6] = {}
		local tip = world:hover()
		world:event("BANKFRAME_OPENED"); world:tick(0.2)
		assert.equals("[2]", stockRow(tip, 13511).total.text)
		assert.equals(123, saved.raidConsumables.cache.bankAt)
		assert.is_false(ns.RaidConsumableSnapshot().bankFresh)
		world.bags[6] = { 13511 }
		world:event("BAG_CONTAINER_UPDATE"); world:tick(0.2)
		assert.equals("[7]", stockRow(tip, 13511).total.text)
		assert.is_true(ns.RaidConsumableSnapshot().bankFresh)
	end)
	for _, mode in ipairs({ "false", "nil", "secret", "error", "absent" }) do
		it("retains bank cache when zero-slot purchased bags have " .. mode .. " player-bag support", function()
			local saved = { raidConsumables = { itemStates = { [13511] = "PRIMARY" },
				cache = { bank = { [13511] = 2 }, bankAt = 123 } } }
			local world, ns = characterBankPackage(saved)
			local tip = world:hover()
			world.playerBankBags = nil
			if mode == "false" then
				world.playerBankBags = false
			elseif mode == "secret" then
				world.playerBankBags = {}
				world.secrets[world.playerBankBags] = true
			elseif mode == "error" then
				world.env.C_Bank.ShouldUsePlayerBagsInBank = function() error("Unavailable bank layout") end
			elseif mode == "absent" then
				world.env.C_Bank.ShouldUsePlayerBagsInBank = nil
			end
			world:event("BANKFRAME_OPENED"); world:tick(0.2)
			assert.equals("[2]", stockRow(tip, 13511).total.text)
			assert.equals(123, saved.raidConsumables.cache.bankAt)
			assert.is_false(ns.RaidConsumableSnapshot().bankFresh)
		end)
	end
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
