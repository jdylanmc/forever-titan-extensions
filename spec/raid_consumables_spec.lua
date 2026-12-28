local Wow = require("spec.support.wow")

local function setup(saved, broker)
	local world = Wow.new()
	local env, ns = world.env, world.namespace
	env._G = env
	env.DoctorsTitanExtensionsCharacterDB = saved or {}
	ns.Ready = true
	world.bags, world.items, world.auras, world.objects, world.bankCounts = { [0] = {} }, {}, {}, {}, {}
	env.C_Item.GetItemInfo = function(id)
		if not world.loading then return "Item " .. id, nil, nil, nil, world.minimum or 0 end
	end
	env.C_Item.IsUsableItem = function() return not world.unusable end
	env.C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return world.auras[id] end }
	env.C_Secrets.ShouldSpellAuraBeSecret = function() return world.auraSecret or false end
	env.C_Container.GetContainerItemInfo = function(bag, slot)
		local id = world.bags[bag][slot]
		if id then return { itemID = id, stackCount = bag == 6 and world.bankCounts[id]
			or world.items[id] and world.items[id].count,
			isLocked = world.locked or false } end
	end
	env.C_Container.HasContainerItem = function(bag, slot) return world.bags[bag][slot] ~= nil end
	env.C_Container.GetContainerItemCooldown = function() return 0, world.cooldown or 0, world.cooldown and 0 or 1 end
	env.Enum.BankType = { Character = 0 }
	env.C_Bank = {
		CanUseBank = function() return world.bankUsable ~= false end,
		FetchPurchasedBankTabData = function() return world.tabs or { { ID = 6 } } end,
		FetchNumPurchasedBankTabs = function() return world.tabCount or 1 end,
	}
	function world:add(id, count, bag)
		bag = bag or 0
		self.bags[bag] = self.bags[bag] or {}
		self.bags[bag][#self.bags[bag] + 1] = id
		if bag == 6 then self.bankCounts[id] = count
		else self.items[id] = { count = count } end
	end
	function world:refresh() ns.RefreshRaidConsumables(); return ns.RaidConsumableSnapshot() end
	function world:goal(key, id)
		assert.is_true(ns.SetRaidConsumableGoal(key, id))
		assert.is_true(ns.SetRaidConsumableEnabled(true))
		return ns.RaidConsumableSnapshot()
	end
	world:load("FoodBuffCatalog.lua")
	world:load("RaidConsumableCatalog.lua")
	world:load("RaidConsumables.lua")
	ns.InitializeRaidConsumables()
	if not broker then return world, ns end
	local library = {}
	function library:GetDataObjectByName(name) return world.objects[name] end
	function library:NewDataObject(name, data) world.objects[name] = data; return data end
	env.LibStub = function() return library end
	env.GameTooltip.GetOwner = function(self) return self.owner end
	local create = env.CreateFrame
	env.CreateFrame = function(kind, name, parent, template)
		local frame = create(kind, name, parent, template)
		local protected = template and template:find("Secure", 1, true)
		frame.attributes = {}
		function frame:SetAttribute(key, value)
			assert.is_false(world.combat == true, "No protected attribute writes in combat")
			self.attributes[key] = value
		end
		function frame:RegisterForClicks(...) self.clicks = { ... } end
		function frame:EnableMouse(value) self.mouse = value end
		function frame:SetFrameStrata(value) self.frameStrata = value end
		function frame:SetFrameLevel(value) self.frameLevel = value end
		if protected then
			for _, method in ipairs({ "Show", "Hide", "SetPoint", "SetSize", "ClearAllPoints" }) do
				local original = frame[method]
				frame[method] = function(self, ...)
					assert.is_false(world.combat == true, "No protected geometry writes in combat")
					return original(self, ...)
				end
			end
			frame:SetScript("OnClick", function(self, mouse)
				if mouse == "LeftButton" and self.attributes.type1 == "item" then
					world.uses = (world.uses or 0) + 1
					world.used = self.attributes.item1
				end
			end)
			frame.nativeClick = frame.scripts.OnClick
		end
		return frame
	end
	env.RegisterStateDriver = function(frame, _, driver)
		assert.equals("[combat] hide; show", driver)
		frame.driver = driver
	end
	world:load("RaidConsumablesBroker.lua")
	world:event("PLAYER_LOGIN")
	local titan = env.CreateFrame("Button", "TitanPanelDoctorsRaidConsumablesButton", env.UIParent)
	titan.ldb_obj = world.objects.DoctorsRaidConsumables
	titan.left, titan.bottom = 100, 700
	titan:SetSize(160, 20)
	env.TitanPanelDoctorsRaidConsumablesButton = titan
	world.titan = titan
	world:event("PLAYER_ENTERING_WORLD")
	world:tick(0.2)
	function world:click(name, mouse)
		local button = self.named[name or "DoctorsRaidConsumablesTitanClick"]
		assert.is_truthy(button)
		if self.combat or not button:IsVisible() then return end
		button:Fire("PreClick", mouse or "LeftButton")
		button:Fire("OnClick", mouse or "LeftButton")
		button:Fire("PostClick", mouse or "LeftButton")
	end
	return world, ns
end

describe("Raid Consumables goals and character cache", function()
	it("keeps out-of-stock and bank-only goals in the denominator, with real 0 and 100", function()
		local world, ns = setup()
		world:goal("alchemy", 13512)
		world:goal("food", 13932)
		local state = world:refresh()
		assert.equals(2, state.total); assert.equals(0, state.percent)
		world.bags[6] = { 13512 }; world.items[13512] = { count = 5 }
		world:event("BANKFRAME_OPENED"); world:tick()
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		world.auras[17628] = { spellId = 17628, expirationTime = 0 }
		state = world:refresh()
		assert.equals(50, state.percent)
		world.auras[1249519] = { spellId = 1249519, expirationTime = 50 }
		assert.equals(100, world:refresh().percent)
		world.now = 51
		assert.equals(50, ns.RaidConsumableSnapshot().percent)
	end)

	it("has no false 100 with no goals or inventory-only tracking", function()
		local world, ns = setup()
		for _, id in ipairs({ 13444, 12404, 12662, 17020 }) do
			assert.is_true(ns.SetRaidConsumableTracked(id, true))
		end
		assert.is_false(ns.SetRaidConsumableGoal("weapon", 12404))
		assert.is_false(ns.SetRaidConsumableGoal("alchemy", 13444))
		local state = world:refresh()
		assert.equals(0, state.total); assert.is_nil(state.percent); assert.is_nil(state.action)
	end)

	it("satisfies equivalent foods once and chooses an actual carried equivalent", function()
		local world = setup()
		world:add(787, 3)
		local ns = world.namespace
		ns.SetRaidConsumableTracked(787, true)
		world:goal("food", 13932)
		local state = world:refresh()
		assert.equals(1, state.total); assert.equals(787, state.action.id)
		world.auras[1249519] = { spellId = 1249519, expirationTime = 50 }
		state = world:refresh()
		assert.equals(1, state.active); assert.equals(100, state.percent); assert.is_nil(state.action)
	end)

	it("allows only one alchemy goal and preserves independent food and inventory choices", function()
		local world, ns = setup()
		world:goal("alchemy", 13512)
		world:goal("food", 13932)
		world:goal("alchemy", 13452)
		local config = ns.InitializeRaidConsumables()
		assert.equals(13452, config.goals.alchemy)
		assert.equals(13932, config.goals.food)
		assert.is_true(config.tracked[13512])
		assert.equals(2, world:refresh().total)
		assert.is_false(ns.SetRaidConsumableTracked(13452, false))
	end)

	it("persists across reload, never queries closed bank and never turns cache into carried items", function()
		local world, ns = setup()
		world:add(13512, 2)
		world:add(13512, 7, 6)
		world:goal("alchemy", 13512)
		world:event("BANKFRAME_OPENED"); world:tick()
		local before = ns.RaidConsumableSnapshot()
		assert.equals(7, before.bank[13512]); assert.is_true(before.bankFresh)
		world:event("BANKFRAME_CLOSED"); world:tick()
		local saved = world.env.DoctorsTitanExtensionsCharacterDB
		local reload, nextNS = setup(saved)
		reload.env.C_Bank.CanUseBank = function() error("Never access closed bank") end
		local state = reload:refresh()
		assert.equals(0, state.bags[13512]); assert.equals(7, state.bank[13512])
		assert.is_false(state.bankFresh); assert.is_nil(state.action)
		assert.equals(1, nextNS.RaidConsumableSnapshot().total)
	end)

	it("retains cached bank on inaccessible, incomplete tabs, zero slots or partial stack data", function()
		local world, ns = setup({ raidConsumables = { tracked = { [13512] = true },
			cache = { bank = { [13512] = 9 }, bankAt = 123 } } })
		world:event("BANKFRAME_OPENED")
		for _, mode in ipairs({ "unusable", "tabs", "slots", "stack" }) do
			world.bankUsable = mode ~= "unusable"
			world.tabs = mode == "tabs" and {} or nil
			world.bags[6] = mode == "stack" and { 13512 } or {}
			local state = world:refresh()
			assert.equals(9, state.bank[13512]); assert.equals(123, state.bankAt)
			assert.is_false(state.bankFresh)
		end
		assert.equals(9, ns.InitializeRaidConsumables().cache.bank[13512])
	end)

	it("replaces previously seen bank contents with real empty counts only after a complete accessible scan", function()
		local world = setup({ raidConsumables = { tracked = { [13512] = true },
			cache = { bank = { [13512] = 9 }, bankAt = 123 } } })
		world.bags[6] = { 17020 }; world.items[17020] = { count = 1 }
		world:event("BANKFRAME_OPENED"); world:tick()
		local state = world:refresh()
		assert.equals(0, state.bank[13512]); assert.is_true(state.bankFresh)
	end)

	it("keeps partial bag caches informational and refuses locked, unloaded, unusable, low-level or cooldown items", function()
		local world = setup()
		world:add(13512, 2)
		world:goal("alchemy", 13512)
		for _, mode in ipairs({ "locked", "loading", "unusable", "minimum", "cooldown", "partial" }) do
			world.locked, world.loading, world.unusable = mode == "locked", mode == "loading", mode == "unusable"
			world.minimum, world.cooldown = mode == "minimum" and 61 or 0, mode == "cooldown" and 10 or nil
			world.items[13512].count = mode ~= "partial" and 2 or nil
			local state = world:refresh()
			assert.is_nil(state.action)
			assert.equals(2, state.bags[13512])
			if mode == "partial" then assert.is_false(state.bagFresh) end
		end
	end)

	it("detects unseen item identities without overwriting a previous bag cache", function()
		local world = setup()
		world:add(13512, 2); world:goal("alchemy", 13512)
		world.env.C_Container.GetContainerItemID = function() return nil end
		local state = world:refresh()
		assert.equals(2, state.bags[13512]); assert.is_false(state.inventoryAvailable); assert.is_nil(state.action)
	end)

	it("never silently treats restricted nil aura results, errors or partial aura data as missing", function()
		local world = setup()
		world:add(13512, 2); world:goal("alchemy", 13512)
		world.auraSecret = true
		local state = world:refresh()
		assert.equals(1, state.unknown); assert.is_nil(state.percent); assert.is_nil(state.action)
		world.auraSecret = false
		world.auras[17628] = { spellId = 17628 }
		assert.equals(1, world:refresh().unknown)
		world.env.C_UnitAuras.GetPlayerAuraBySpellID = function() error("restricted") end
		assert.equals(1, world:refresh().unknown)
		world.env.C_Secrets = nil
		assert.equals(1, world:refresh().unknown)
	end)

	it("renders grouped bags, bank and totals with unread and cached freshness honestly", function()
		local world, ns = setup()
		world:add(13512, 2); world:goal("alchemy", 13512)
		ns.SetRaidConsumableTracked(12404, true)
		local tip = { lines = {}, AddLine = function(self, line) self.lines[#self.lines + 1] = line end }
		ns.AddRaidConsumableTooltip(tip)
		local text = table.concat(tip.lines, "\n")
		assert.matches("Flasks", text); assert.matches("Weapon buffs", text)
		assert.matches("bags 2 / bank %? / total %?", text)
		assert.matches("unread / unknown", text)
		assert.matches("Inventory only", text)
		world:add(13512, 5, 6); world:event("BANKFRAME_OPENED"); world:tick()
		tip.lines = {}; ns.AddRaidConsumableTooltip(tip)
		assert.matches("bags 2 / bank 5 / total 7", table.concat(tip.lines, "\n"))
		world:event("BANKFRAME_CLOSED"); world:tick()
		tip.lines = {}; ns.AddRaidConsumableTooltip(tip)
		assert.matches("cached; closed or incomplete", table.concat(tip.lines, "\n"))
	end)
end)

describe("Raid Consumables secure click contract model (not native execution)", function()
	it("uses one non-flask item per click, preserves native OnClick and ignores broker consumption", function()
		local world = setup(nil, true)
		world:add(21151, 2); world:goal("alcohol", 21151); world:refresh()
		local overlay = world.named.DoctorsRaidConsumablesTitanClick
		assert.equals(overlay.nativeClick, overlay.scripts.OnClick)
		world.objects.DoctorsRaidConsumables.OnClick(world.titan, "LeftButton")
		assert.is_nil(world.uses)
		world:click(); assert.equals(1, world.uses); assert.equals("0 1", world.used)
		assert.is_nil(overlay.attributes.type1)
		world:tick(0.2); world:click()
		assert.equals(2, world.uses)
	end)

	it("requires a separate confirmation button hardware click for every flask", function()
		local world = setup(nil, true)
		world:add(13512, 2); world:goal("alchemy", 13512); world:refresh()
		local overlay = world.named.DoctorsRaidConsumablesTitanClick
		assert.is_nil(overlay.attributes.type1)
		world:click(); assert.is_nil(world.uses)
		local button = world.named.DoctorsRaidConsumablesConfirm
		assert.equals(button.nativeClick, button.scripts.OnClick)
		assert.is_true(world.named.DoctorsRaidConsumablesConfirmation:IsVisible())
		world:click("DoctorsRaidConsumablesConfirm")
		assert.equals(1, world.uses); assert.is_nil(button.attributes.type1)
		assert.is_false(world.named.DoctorsRaidConsumablesConfirmation:IsVisible())
		world:tick(0.2); world:click(); assert.equals(1, world.uses)
		world:click("DoctorsRaidConsumablesConfirm"); assert.equals(2, world.uses)
	end)

	it("fails confirmation closed when item count, slot, goal, aura or Titan geometry changes", function()
		for _, mode in ipairs({ "count", "slot", "goal", "aura", "geometry", "secret", "lock", "disabled" }) do
			local world, ns = setup(nil, true)
			world:add(13512, 2); world:goal("alchemy", 13512); world:refresh(); world:click()
			if mode == "count" then world.items[13512].count = 1
			elseif mode == "slot" then world.bags[0] = { 17020, 13512 }; world.items[17020] = { count = 1 }
			elseif mode == "goal" then ns.SetRaidConsumableGoal("alchemy", 13511)
			elseif mode == "aura" then world.auras[17628] = { spellId = 17628, expirationTime = 50 }
			elseif mode == "geometry" then world.titan.left = 101
			elseif mode == "secret" then world.auraSecret = true
			elseif mode == "lock" then world.locked = true
			else ns.SetRaidConsumableEnabled(false) end
			world:click("DoctorsRaidConsumablesConfirm")
			assert.is_nil(world.uses, mode)
			assert.is_nil(world.named.DoctorsRaidConsumablesConfirm.attributes.type1)
		end
	end)

	it("cancel spends nothing and a hidden or overlapping Titan target cannot confirm", function()
		local world = setup(nil, true)
		world:add(13512, 2); world:goal("alchemy", 13512); world:refresh(); world:click()
		local dialog = world.named.DoctorsRaidConsumablesConfirmation
		for _, child in ipairs(dialog.children) do if child.text == "Cancel" then child:Fire("OnClick") end end
		assert.is_false(dialog:IsVisible()); assert.is_nil(world.uses)
		world:tick(0.2); world:click()
		world.titan:Hide()
		world:click("DoctorsRaidConsumablesConfirm"); assert.is_nil(world.uses)
		world.titan:Show(); world:tick(0.2); world:click()
		local other = world.env.CreateFrame("Button", nil, world.env.UIParent)
		other.left, other.bottom = 100, 700; other:SetSize(160, 20)
		world.env.TitanPanelForeverMacroManagerFoodButton = other
		world:click("DoctorsRaidConsumablesConfirm"); assert.is_nil(world.uses)
		assert.is_nil(world.named.DoctorsRaidConsumablesConfirm.attributes.type1)
	end)

	it("cancels on combat transition with no protected mutations and requires a fresh confirmation afterward", function()
		local world = setup(nil, true)
		world:add(13512, 2); world:goal("alchemy", 13512); world:refresh(); world:click()
		world.combat = true; world:event("PLAYER_REGEN_DISABLED"); world:tick(0.2)
		world:click("DoctorsRaidConsumablesConfirm"); assert.is_nil(world.uses)
		world.combat = false; world:event("PLAYER_REGEN_ENABLED"); world:tick(0.2)
		assert.is_false(world.named.DoctorsRaidConsumablesConfirmation:IsVisible())
		assert.is_nil(world.named.DoctorsRaidConsumablesConfirm.attributes.type1)
		world:click(); world:click("DoctorsRaidConsumablesConfirm")
		assert.equals(1, world.uses)
	end)

	it("blocks changed non-flask selections before native dispatch", function()
		local world = setup(nil, true)
		world:add(21151, 2); world:goal("alcohol", 21151); world:refresh()
		world.items[21151].count = 1
		world:click(); assert.is_nil(world.uses)
		world:tick(0.2); world:click(); assert.equals(1, world.uses)
	end)

	it("offers settings and status without consuming when no goals or all goals are active", function()
		local world = setup(nil, true)
		world:goal("alchemy", 13512); world:refresh(); world:click()
		assert.is_nil(world.uses)
		world:add(13512, 2)
		world.auras[17628] = { spellId = 17628, expirationTime = 50 }
		world:refresh(); world:click()
		assert.equals("100% buffed", world.objects.DoctorsRaidConsumables.text)
		assert.is_nil(world.uses)
	end)
end)
