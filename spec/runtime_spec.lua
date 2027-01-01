local Packages = require("spec.support.packages")
local tooltip = require("spec.support.native_tooltip")

local function characterBankPackage(saved, prepare)
	local world = Packages.new(nil, saved)
	local env = world.env
	env.Enum.BankType = { Character = 0, Account = 2 }
	env.Enum.PlayerInteractionType = { Banker = 8, CharacterBanker = 67, AccountBanker = 68,
		Merchant = 5, GuildBanker = 10 }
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
	local slots = env.C_Container.GetContainerNumSlots
	env.C_Container.GetContainerNumSlots = function(bag)
		return bag == 0 and math.max(16, slots(bag)) or slots(bag)
	end
	env.C_Container.HasContainerItem = function(bag, slot) return (world.bags[bag] or {})[slot] ~= nil end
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
	if prepare then prepare(world) end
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
	local names = { [13511] = "Flask of Distilled Wisdom", [21151] = "Rumsey Rum Black Label",
		[13444] = "Major Mana Potion" }
	for _, row in ipairs(tip.raidReadinessRows) do
		if row.name.text:find(names[id], 1, true) or row.name.text:find("Item " .. id, 1, true) then return row end
	end
	error("Readiness row missing: " .. id)
end

describe("standalone package and persistence", function()
	for _, kind in ipairs({ "Banker", "CharacterBanker", "AccountBanker" }) do
		it("refreshes thirty potions through Forever's " .. kind .. " interaction events", function()
			local saved = { raidConsumables = { itemStates = { [13444] = "PRIMARY" },
				cache = { bank = { [13444] = 20 } } } }
			local world, ns = characterBankPackage(saved)
			world.bags[6], world.bankCounts = { 13444 }, { [13444] = 30 }
			local tip = world:hover()
			world:event("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", world.env.Enum.PlayerInteractionType[kind])
			world:tick(0.2)
			assert.is_true(ns.RaidConsumableSnapshot().bankOpen)
			assert.equals("[30]", stockRow(tip, 13444).total.text)
			world.bankCounts[13444] = 35
			world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
			assert.equals("[35]", stockRow(tip, 13444).total.text)
			world:event("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", world.env.Enum.PlayerInteractionType[kind])
			world:tick(0.2)
			assert.is_false(ns.RaidConsumableSnapshot().bankOpen)
			assert.equals("[~35]", stockRow(tip, 13444).total.text)
		end)
	end
	it("recovers an already-open bank on login without a new bank-open event", function()
		local saved = { raidConsumables = { itemStates = { [13444] = "PRIMARY" },
			cache = { bank = { [13444] = 20 } } } }
		local world, ns = characterBankPackage(saved, function(current)
			current.bags[6], current.bankCounts = { 13444 }, { [13444] = 30 }
			current.env.C_PlayerInteractionManager = {
				IsInteractingWithNpcOfType = function(kind)
					return kind == current.env.Enum.PlayerInteractionType.CharacterBanker
				end,
			}
		end)
		assert.is_true(ns.RaidConsumableSnapshot().bankOpen)
		assert.equals("[30]", stockRow(world:hover(), 13444).total.text)
	end)
	for _, trigger in ipairs({ "hover", "bag update" }) do
		it("reconciles a bank that becomes active after login through " .. trigger .. " without bank events", function()
			local saved = { raidConsumables = { itemStates = { [13444] = "PRIMARY", [21151] = "PRIMARY" },
				cache = { bank = { [13444] = 20, [21151] = 0 } } } }
			local reads = 0
			local world, ns = characterBankPackage(saved, function(current)
				current.bags, current.counts, current.bankCounts = { [0] = {}, [6] = { 13444 }, [7] = { 21151 } },
					{}, { [13444] = 30, [21151] = 20 }
				current.env.C_PlayerInteractionManager = {
					IsInteractingWithNpcOfType = function(kind)
						reads = reads + 1
						return current.nativeCharacterBank == true
							and kind == current.env.Enum.PlayerInteractionType.CharacterBanker
					end,
				}
			end)
			assert.is_false(ns.RaidConsumableSnapshot().bankOpen)
			world.nativeCharacterBank = true
			if trigger == "hover" then world:hover()
			else world:event("BAG_UPDATE_DELAYED"); world:tick(0.2) end
			assert.is_true(ns.RaidConsumableSnapshot().bankOpen)
			local tip = world:hover()
			assert.equals("[30]", stockRow(tip, 13444).total.text)
			assert.equals("[20]", stockRow(tip, 21151).total.text)
			local afterRefresh = reads
			for _ = 1, 5 do world:tick(0.2) end
			assert.equals(afterRefresh, reads)
			world.bags[0], world.counts[13444] = { 13444 }, 5
			world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
			assert.equals("[35]", stockRow(tip, 13444).total.text)
			world.bags[0], world.counts[13444], world.bankCounts[13444] = {}, 0, 35
			world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
			assert.equals("[35]", stockRow(tip, 13444).total.text)
			world.nativeCharacterBank = false
			world:hover()
			assert.is_false(ns.RaidConsumableSnapshot().bankOpen)
			assert.equals("[~35]", stockRow(tip, 13444).total.text)
		end)
	end
	it("ignores unrelated and restricted interaction events while the character bank is open", function()
		local world, ns = characterBankPackage({ raidConsumables = { itemStates = { [13444] = "PRIMARY" } } })
		world.bags[6], world.bankCounts = { 13444 }, { [13444] = 30 }
		world:event("BANKFRAME_OPENED"); world:tick(0.2)
		local secret = {}
		world.secrets[secret] = true
		for _, kind in ipairs({ world.env.Enum.PlayerInteractionType.Merchant,
			world.env.Enum.PlayerInteractionType.GuildBanker, secret }) do
			world:event("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kind); world:tick(0.2)
			assert.is_true(ns.RaidConsumableSnapshot().bankOpen)
			assert.equals(30, ns.RaidConsumableSnapshot().bank[13444])
		end
	end)
	for _, mode in ipairs({ "nil", "secret", "error" }) do
		it("retains event-derived bank state when the native character interaction is " .. mode, function()
			local world, ns = characterBankPackage({ raidConsumables = { itemStates = { [13444] = "PRIMARY" } } })
			world.bags[6], world.bankCounts = { 13444 }, { [13444] = 30 }
			local secret = {}
			world.secrets[secret] = true
			world.env.C_PlayerInteractionManager = {
				IsInteractingWithNpcOfType = function(kind)
					if kind ~= world.env.Enum.PlayerInteractionType.CharacterBanker then return false end
					if mode == "error" then error("Interaction unavailable") end
					if mode == "secret" then return secret end
				end,
			}
			world:event("BANKFRAME_OPENED"); world:tick(0.2)
			assert.is_true(ns.RaidConsumableSnapshot().bankOpen)
			assert.equals(30, ns.RaidConsumableSnapshot().bank[13444])
		end)
	end
	it("uses native quantities when bank stack metadata still reports twenty of thirty potions", function()
		local saved = { raidConsumables = { itemStates = { [13444] = "PRIMARY" },
			cache = { bank = { [13444] = 20 } } } }
		local world, ns = characterBankPackage(saved)
		world.bags[6], world.bankCounts = { 13444 }, { [13444] = 30 }
		local info = world.env.C_Container.GetContainerItemInfo
		world.env.C_Container.GetContainerItemInfo = function(bag, slot)
			if bag == 6 then return { itemID = 13444, stackCount = 20, isLocked = false } end
			return info(bag, slot)
		end
		local tip = world:hover()
		world:event("BANKFRAME_OPENED"); world:tick(0.2)
		assert.equals(30, ns.RaidConsumableSnapshot().bank[13444])
		assert.equals("[30]", stockRow(tip, 13444).total.text)
		world.bankCounts[13444] = 35
		world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
		assert.equals("[35]", stockRow(tip, 13444).total.text)
	end)
	it("keeps totals accurate while crafting potions and moving them between bags and bank", function()
		local world, ns = characterBankPackage({ raidConsumables = { itemStates = { [13444] = "PRIMARY" } } })
		world.bags[6], world.bankCounts, world.counts = { 13444 }, { [13444] = 20 }, { [13444] = 10 }
		world.bags[0] = { 13444 }
		local tip = world:hover()
		world:event("BANKFRAME_OPENED"); world:tick(0.2)
		assert.equals("[30]", stockRow(tip, 13444).total.text)
		assert.equals(10, ns.RaidConsumableSnapshot().bags[13444])
		world.counts[13444], world.bankCounts[13444] = 0, 30
		world.bags[0] = {}
		world:event("BAG_UPDATE", 0); world:tick(0.2)
		assert.equals(0, ns.RaidConsumableSnapshot().bags[13444])
		assert.equals("[30]", stockRow(tip, 13444).total.text)
		world.counts[13444] = 5
		world.bags[0] = { 13444 }
		world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
		assert.equals("[35]", stockRow(tip, 13444).total.text)
		world.counts[13444], world.bankCounts[13444] = 15, 20
		world:event("PLAYERBANKSLOTS_CHANGED"); world:tick(0.2)
		assert.equals("[35]", stockRow(tip, 13444).total.text)
		world.counts[13444], world.bankCounts[13444] = 0, 35
		world.bags[0] = {}
		world:event("UNIT_AURA", "player"); world:tick(0.2)
		assert.equals("[35]", stockRow(tip, 13444).total.text)
	end)
	it("shows unknown rather than a stale twenty when the open bank quantity is unreadable", function()
		local saved = { raidConsumables = { itemStates = { [13444] = "PRIMARY" },
			cache = { bank = { [13444] = 20 } } } }
		local world, ns = characterBankPackage(saved)
		world.bags[6], world.bankCounts = { 13444 }, { [13444] = 30 }
		local count = world.env.C_Item.GetItemCount
		world.env.C_Item.GetItemCount = function(id, includeBank, ...)
			if id == 13444 and includeBank then return nil end
			return count(id, includeBank, ...)
		end
		local tip = world:hover()
		world:event("BANKFRAME_OPENED"); world:tick(0.2)
		assert.is_nil(ns.RaidConsumableSnapshot().bank[13444])
		assert.equals("[?]", stockRow(tip, 13444).total.text)
		assert.equals(20, saved.raidConsumables.cache.bank[13444])
		world.env.C_Item.GetItemCount = count
		world:event("BAG_CONTAINER_UPDATE"); world:tick(0.2)
		assert.equals("[30]", stockRow(tip, 13444).total.text)
	end)
	it("labels closed-bank totals as last seen instead of presenting them as current", function()
		local world = characterBankPackage({ raidConsumables = { itemStates = { [13444] = "PRIMARY" },
			cache = { bank = { [13444] = 20 } } } })
		local tip = world:hover()
		assert.equals("[~20]", stockRow(tip, 13444).total.text)
	end)
	for _, native in ipairs({ 0, 20 }) do
		it("rejects native bank quantity " .. native .. " contradicted by thirty readable potions", function()
			local saved = { raidConsumables = { itemStates = { [13444] = "PRIMARY" },
				cache = { bank = { [13444] = 20 } } } }
			local world, ns = characterBankPackage(saved)
			world.bags[6], world.bankCounts = { 13444 }, { [13444] = 30 }
			local count = world.env.C_Item.GetItemCount
			world.env.C_Item.GetItemCount = function(id, includeBank, ...)
				if id == 13444 and includeBank then return native end
				return count(id, includeBank, ...)
			end
			local tip = world:hover()
			world:event("BANKFRAME_OPENED"); world:tick(0.2)
			assert.is_nil(ns.RaidConsumableSnapshot().bank[13444])
			assert.equals("[?]", stockRow(tip, 13444).total.text)
			assert.equals(20, saved.raidConsumables.cache.bank[13444])
			world.env.C_Item.GetItemCount = count
			world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
			assert.equals("[30]", stockRow(tip, 13444).total.text)
		end)
		it("rejects native bag quantity " .. native .. " contradicted by thirty readable potions", function()
			local saved = { raidConsumables = { itemStates = { [13444] = "PRIMARY" },
				cache = { bags = { [13444] = 30 } } } }
			local world, ns = characterBankPackage(saved)
			world.bags[0], world.counts = { 13444 }, { [13444] = 30 }
			saved.raidConsumables.cache.bags[13444] = 30
			local count = world.env.C_Item.GetItemCount
			world.env.C_Item.GetItemCount = function(id, includeBank, ...)
				if id == 13444 and not includeBank then return native end
				return count(id, includeBank, ...)
			end
			world:hover()
			assert.is_nil(ns.RaidConsumableSnapshot().bags[13444])
			assert.equals(30, saved.raidConsumables.cache.bags[13444])
		end)
	end
	it("refreshes seven bank flasks despite an unequipped purchased bag after reopen and reload", function()
		local saved = { raidConsumables = { enabled = false, itemStates = {
			[13511] = "PRIMARY", [21151] = "PRIMARY", [20747] = "SECONDARY", [13454] = "OFF",
		}, cache = { bank = { [13511] = 2, [21151] = 0 }, bankAt = 123 } } }
		local world = characterBankPackage(saved)
		local tip = world:hover()
		assert.equals("0", stockRow(tip, 13511).bags.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""))
		assert.equals("[~2]", stockRow(tip, 13511).total.text)
		assert.equals("10", stockRow(tip, 21151).bags.text)
		assert.equals("[~10]", stockRow(tip, 21151).total.text)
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
		assert.same({ "[7]", "[7]", "[4]", "[7]", "[~7]", "[7]" }, observed)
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
		assert.equals("[?]", stockRow(tip, 13511).total.text)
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
			assert.equals("[?]", stockRow(tip, 13511).total.text)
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
