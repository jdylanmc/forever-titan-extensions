local Wow = require("spec.support.wow")

-- Native dispatch/lockdown contract model, not WoW's secure execution engine.
local function setup(withTitan, withLibrary, saved)
	local world = Wow.new()
	local env, ns = world.env, world.namespace
	env._G = env
	local listeners = {}
	env.DoctorsTitanExtensionsDB = saved or {}
	world.bags, world.counts, world.auras = { [0] = {} }, {}, {}
	world.objects, world.titanFrames, world.titanIcons = {}, {}, {}
	world.items = {
		food = { enabled = true, id = 117, name = "Tough Jerky", count = 2, totalCount = 12 },
		water = { enabled = true, id = 159, name = "Refreshing Spring Water", count = 25, totalCount = 40 },
		bandage = { enabled = true, id = 14530, name = "Heavy Runecloth Bandage", count = 4, totalCount = 9,
			action = "/use [@player,nocombat] item:14530" },
	}
	local suffixes = { food = "Food", water = "Water", foodBuffs = "FoodBuffs", bandage = "Bandage" }
	local function name(kind) return "ForeverMacroManager" .. suffixes[kind] end
	env.C_Item.GetItemInfo = function(id)
		local item = world.items[id]
		if item and not item.loading then return item.name, nil, nil, nil, item.level or 0 end
	end
	env.C_Item.GetItemCount = function(id, bank, uses, reagentBank, accountBank)
		assert.is_false(bank); assert.is_false(uses); assert.is_false(reagentBank); assert.is_false(accountBank)
		return world.counts[id] or 0
	end
	env.C_Item.IsUsableItem = function(id) return not world.items[id].unusable end
	env.C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
		world.auraReads = (world.auraReads or 0) + 1
		return world.auras[id]
	end }
	ns.SmartConsumableSnapshot = function(kind)
		world.snapshots = (world.snapshots or 0) + 1
		local copy = {}
		for key, value in pairs(world.items[kind]) do copy[key] = value end
		copy.pending = world.combat == true
		return copy
	end
	ns.WatchSmartConsumables = function(listener) listeners[#listeners + 1] = listener end
	ns.OpenSettingsTab = function(key) world.settingsTab = key; return true end
	ns.AnnouncementConfig = { enabled = true, output = "AUTO" }
	ns.AnnouncementNotice = function(message) world.messages[#world.messages + 1] = message end
	env.C_Item.GetItemIconByID = function(id) return id + 100000 end
	local broker = {}
	function broker:GetDataObjectByName(key) return world.objects[key] end
	function broker:NewDataObject(key, value)
		assert.is_nil(world.objects[key])
		-- Model Titan's creation-time icon copy and pre-ready callback gate,
		-- with LDB's changed-value-only notifications (not native execution).
		world.titanIcons[key] = value.icon
		local object = setmetatable({}, {
			__index = value,
			__newindex = function(_, attribute, nextValue)
				local previous = value[attribute]
				value[attribute] = nextValue
				if attribute == "icon" and previous ~= nextValue and world.titanReady then
					world.titanIcons[key] = nextValue
				end
			end,
		})
		world.objects[key] = object
		return object
	end
	function world:library(available)
		env.LibStub = available and function() return broker end or nil
	end
	world:library(withLibrary ~= false)
	local tick = world.tick
	function world:tick(elapsed) tick(self, elapsed or 0.2) end
	env.MenuUtil = { CreateContextMenu = function() error("Titan right-click must open settings, not a menu") end }
	env.ShowMacroFrame = function() world.macroOpens = (world.macroOpens or 0) + 1 end
	env.GameTooltip.SetItemByID = function(self, id) self.item = id end
	env.GameTooltip.GetOwner = function(self) return self.owner end
	env.GameTooltip.lines = {}
	env.GameTooltip.AddLine = function(self, line) self.lines[#self.lines + 1], self.line = line, line end
	for _, key in ipairs({ "UseItemByName", "UseAction", "RunMacroText", "CastSpellByName",
		"GetNumMacros", "GetMacroInfo", "CreateMacro", "EditMacro", "DeleteMacro" }) do
		env[key] = function() error("Titan actions must not call " .. key) end
	end
	local create = env.CreateFrame
	env.CreateFrame = function(kind, key, parent, template)
		local frame = create(kind, key, parent, template)
		frame.attributes = {}
		function frame:SetFrameStrata(value) self.frameStrata = value end
		function frame:SetFrameLevel(value) self.frameLevel = value end
		function frame:EnableMouse(value) self.mouseEnabled = value end
		function frame:SetAttribute(attribute, value)
			assert.is_false(world.combat == true, "No combat attribute mutation")
			self.attributes[attribute] = value
			world.mutations = (world.mutations or 0) + 1
		end
		function frame:RegisterForClicks(...) self.clicks = { ... } end
		if template and template:find("Secure", 1, true) then
			assert.is_false(world.combat == true, "No combat protected creation")
			for _, method in ipairs({ "SetSize", "SetPoint", "ClearAllPoints", "Show", "Hide",
				"SetFrameStrata", "SetFrameLevel", "SetScript", "HookScript", "RegisterForClicks", "EnableMouse" }) do
				local original = frame[method]
				frame[method] = function(self, ...)
					assert.is_false(world.combat == true, "No combat protected mutation: " .. method)
					world.mutations = (world.mutations or 0) + 1
					return original(self, ...)
				end
			end
		end
		if template == "SecureActionButtonTemplate" then
			frame.scripts.OnClick = function(self, mouse)
				if mouse == "LeftButton" and self.attributes.type1 == "item" then
					world.used = self.attributes.item1
				elseif mouse == "LeftButton" and self.attributes.type1 == "macro" and not world.combat then
					-- Contract model only; does not prove secure execution, taint or native parsing.
					world.usedMacro = self.attributes.macrotext1
				end
			end
			frame.nativeClick = frame.scripts.OnClick
		end
		local visible = frame.IsVisible
		function frame:IsVisible()
			if self.driver and world.combat then return false end
			return visible(self)
		end
		return frame
	end
	env.RegisterStateDriver = function(frame, state, driver)
		assert.is_false(world.combat == true)
		assert.equals("visibility", state)
		assert.equals("[combat] hide; show", driver)
		frame.driver = driver
	end
	world:load("FoodBuffCatalog.lua")
	world:load("FoodBuffs.lua")
	world:load("TitanConsumables.lua")
	world.titanEvents = world.frames[#world.frames]
	world:event("PLAYER_LOGIN")
	world.titanReady = true
	function world:changed()
		for _, listener in ipairs(listeners) do listener() end
	end
	function world:object(kind) return self.objects[kind and name(kind) or "ForeverMacroManager"] end
	function world:titan(kind)
		local key = "TitanPanel" .. name(kind) .. "Button"
		local frame = env.CreateFrame("Button", key, env.UIParent)
		frame.ldb_obj = self:object(kind)
		frame.left, frame.bottom = ({ food = 100, water = 300, foodBuffs = 500, bandage = 700 })[kind], 800
		frame:SetSize(110, 20)
		local getLeft = frame.GetLeft
		function frame:GetLeft()
			world.geometryReads = (world.geometryReads or 0) + 1
			return getLeft(self)
		end
		env[key], self.titanFrames[kind] = frame, frame
		self:event("PLAYER_ENTERING_WORLD")
		self:tick()
		return frame
	end
	function world:remove(kind)
		env["TitanPanel" .. name(kind) .. "Button"] = nil
	end
	function world:button(kind)
		return self.named["ForeverMacroManagerTitan" .. suffixes[kind]]
	end
	function world:click(kind, mouse)
		local button = self:button(kind)
		if not button or not button:IsVisible() then return end
		mouse = mouse or "LeftButton"
		button:Fire("PreClick", mouse)
		button:Fire("OnClick", mouse)
	end
	function world:buffFoods(counts, order)
		self.bags[0], self.counts = {}, counts
		for id in pairs(counts) do
			self.bags[0][#self.bags[0] + 1] = id
			self.items[id] = self.items[id] or { name = "Food " .. id }
		end
		self:event("BAG_UPDATE_DELAYED")
		self:tick(0)
		if order then
			for _, id in ipairs(order) do ns.SetFoodBuffSelected(id, true) end
		end
	end
	if withTitan ~= false then world:titan("food"); world:titan("water") end
	return world
end

local function titanLabelPreferences(world, showLabel, character)
	local env = world.env
	world.namespace.Ready = true
	env.DoctorsTitanExtensionsCharacterDB = character or {}
	world.labelPreferences = showLabel ~= nil and {
		ForeverMacroManagerWater = { ShowLabelText = showLabel, ShowIcon = false, DisplayOnRightSide = true },
		ForeverMacroManagerFood = { ShowLabelText = false },
		ForeverMacroManagerBandage = { ShowLabelText = false },
	} or nil
	world.labelWrites, world.labelRefreshes = {}, {}
	env.Titan_G = { InitializedPEW = false, plugins = {
		IsRegistered = function() return world.labelRegistered == true end,
		GetVar = function(id, key)
			return world.labelPreferences and world.labelPreferences[id] and world.labelPreferences[id][key]
		end,
		SetVar = function(id, key, value)
			world.labelWrites[#world.labelWrites + 1] = { id, key, value }
			if world.labelPreferences and world.labelPreferences[id] then
				world.labelPreferences[id][key] = value
			end
		end,
		UpdateButton = function(id)
			world.labelRefreshes[#world.labelRefreshes + 1] = id
			local object = world.objects[id]
			world.renderedLabel = world.labelPreferences[id].ShowLabelText and (object.label .. ": ") or ""
		end,
	} }
end

describe("Titan Drinks label visibility", function()
	it("enables a hidden legacy label after Titan finishes entering world, even with active overlays", function()
		local world = setup()
		titanLabelPreferences(world, false)
		world:event("PLAYER_LOGIN")
		assert.equals(0, #world.labelWrites)
		assert.is_nil(world.env.DoctorsTitanExtensionsCharacterDB.drinksLabelShown)
		world:event("PLAYER_ENTERING_WORLD")
		world.env.Titan_G.InitializedPEW, world.labelRegistered = true, true
		world:tick(0)
		assert.is_true(world.labelPreferences.ForeverMacroManagerWater.ShowLabelText)
		assert.same({ { "ForeverMacroManagerWater", "ShowLabelText", true } }, world.labelWrites)
		assert.same({ "ForeverMacroManagerWater" }, world.labelRefreshes)
		assert.equals("Drinks: ", world.renderedLabel)
		assert.is_true(world.env.DoctorsTitanExtensionsCharacterDB.drinksLabelShown)
		assert.is_false(world.labelPreferences.ForeverMacroManagerWater.ShowIcon)
		assert.is_true(world.labelPreferences.ForeverMacroManagerWater.DisplayOnRightSide)
		assert.is_false(world.labelPreferences.ForeverMacroManagerFood.ShowLabelText)
		assert.is_false(world.labelPreferences.ForeverMacroManagerBandage.ShowLabelText)
		world:click("water")
		assert.equals("item:159", world.used)
	end)

	it("keeps a fresh visible label and preserves a later user hide across reload", function()
		local world = setup()
		titanLabelPreferences(world, true)
		world.env.Titan_G.InitializedPEW, world.labelRegistered = true, true
		world:event("PLAYER_ENTERING_WORLD")
		assert.equals("Drinks: ", world.renderedLabel)
		assert.equals(0, #world.labelWrites)
		local character = world.env.DoctorsTitanExtensionsCharacterDB
		assert.is_true(character.drinksLabelShown)
		world.labelPreferences.ForeverMacroManagerWater.ShowLabelText = false
		world:event("PLAYER_ENTERING_WORLD")
		world:event("PLAYER_REGEN_ENABLED")
		world:tick()
		assert.is_false(world.labelPreferences.ForeverMacroManagerWater.ShowLabelText)
		assert.equals(0, #world.labelWrites)
		assert.equals(1, #world.labelRefreshes)
		local reloaded = setup()
		titanLabelPreferences(reloaded, false, character)
		reloaded.env.Titan_G.InitializedPEW, reloaded.labelRegistered = true, true
		reloaded:event("PLAYER_ENTERING_WORLD")
		reloaded:tick()
		assert.is_false(reloaded.labelPreferences.ForeverMacroManagerWater.ShowLabelText)
		assert.equals(0, #reloaded.labelWrites)
		assert.equals(0, #reloaded.labelRefreshes)
	end)

	it("leaves no success marker or ongoing discovery when Titan is absent", function()
		local world = setup(false)
		world.namespace.Ready = true
		world.env.DoctorsTitanExtensionsCharacterDB = {}
		world:event("PLAYER_ENTERING_WORLD")
		world:tick(0)
		local snapshots = world.snapshots
		for _ = 1, 5 do world:tick(10) end
		assert.is_nil(world.env.DoctorsTitanExtensionsCharacterDB.drinksLabelShown)
		assert.is_nil(world.titanEvents.scripts.OnUpdate)
		assert.is_nil(world.timers)
		assert.equals(snapshots, world.snapshots)
		assert.equals("Drinks", world:object("water").label)
	end)

	it("waits for addon data, Titan registration and profile settings before recording success", function()
		local world = setup()
		titanLabelPreferences(world, false)
		world.env.Titan_G.InitializedPEW = true
		world:event("PLAYER_ENTERING_WORLD")
		world:tick()
		assert.equals(0, #world.labelWrites)
		world.labelRegistered, world.namespace.Ready = true, false
		world:event("PLAYER_ENTERING_WORLD")
		world:tick()
		assert.equals(0, #world.labelWrites)
		world.namespace.Ready, world.labelPreferences = true, nil
		world:event("PLAYER_ENTERING_WORLD")
		world:tick()
		assert.equals(0, #world.labelWrites)
		assert.is_nil(world.env.DoctorsTitanExtensionsCharacterDB.drinksLabelShown)
		world.labelPreferences = { ForeverMacroManagerWater = { ShowLabelText = false } }
		world:event("PLAYER_ENTERING_WORLD")
		assert.is_true(world.labelPreferences.ForeverMacroManagerWater.ShowLabelText)
		assert.is_true(world.env.DoctorsTitanExtensionsCharacterDB.drinksLabelShown)
	end)

	it("does not claim success when Titan's setter cannot persist the preference", function()
		local world = setup()
		titanLabelPreferences(world, false)
		world.env.Titan_G.InitializedPEW, world.labelRegistered = true, true
		world.env.Titan_G.plugins.SetVar = function() end
		world:event("PLAYER_ENTERING_WORLD")
		world:tick()
		assert.is_false(world.labelPreferences.ForeverMacroManagerWater.ShowLabelText)
		assert.equals(0, #world.labelRefreshes)
		assert.is_nil(world.env.DoctorsTitanExtensionsCharacterDB.drinksLabelShown)
	end)
end)

describe("Titan consumable startup icons", function()
	it("uses the short Drinks label while retaining water tooltip branding and other entry labels", function()
		local world = setup()
		local object = world:object("water")
		assert.equals("Drinks", object.label)
		assert.equals("Drinks: ", object.label .. ": ")
		assert.equals("Doctor's Best Food", world:object("food").label)
		assert.equals("Doctor's Best Bandage", world:object("bandage").label)
		object.OnTooltipShow(world.env.GameTooltip)
		assert.equals("Doctor's Best Water: selected x25", world.env.GameTooltip.lines[1])
		assert.equals(159, world.env.GameTooltip.item)
	end)

	it("uses level-55 mage water artwork at cold registration without creating a consume selection", function()
		local world = setup(false, false)
		world.items.water = { enabled = true, count = 0, totalCount = 0 }
		world.titanReady = false
		world:library(true)
		world:event("PLAYER_LOGIN")
		assert.equals("Interface\\Icons\\INV_Drink_18", world.titanIcons.ForeverMacroManagerWater)
		world:titan("water")
		assert.equals("x0", world:object("water").text)
		local button = world:button("water")
		assert.is_nil(button and button.attributes.item1)
		world:click("water")
		assert.is_nil(world.used)
		for _, change in ipairs({
			function() world.items.water.enabled = false end,
			function() world.items.water.enabled = true; world.items.water.problem = "Unreadable inventory" end,
			function() world.combat = true; world:event("PLAYER_REGEN_DISABLED") end,
		}) do
			change()
			world:changed()
			assert.equals("Interface\\Icons\\INV_Drink_18", world:object("water").icon)
			world:click("water")
			assert.is_nil(world.used)
		end
	end)

	it("changes only unknown water artwork, never the selected item or other plugin fallbacks", function()
		local world = setup()
		for _, response in ipairs({
			function() return nil end, function() return 134400 end,
			function() return "unreadable" end, function() return -1 end,
			function() error("cold artwork") end,
		}) do
			world.env.C_Item.GetItemIconByID = response
			world:changed()
			assert.equals("Interface\\Icons\\INV_Drink_18", world:object("water").icon)
			assert.equals(134400, world:object("food").icon)
			assert.equals(134400, world:object("bandage").icon)
			world:click("water")
			assert.equals("item:159", world.used)
			assert.equals(159, world.items.water.id)
			assert.equals(25, world.items.water.count)
		end
		world.items.water.displayIcon = 100159
		world:changed()
		assert.equals(100159, world:object("water").icon, "Matching cached artwork wins")
		world.items.water.displayIcon = nil
		world.env.C_Item.GetItemIconByID = function(id) return id + 100000 end
		world:changed()
		assert.equals(100159, world:object("water").icon, "Current item artwork wins")
	end)

	it("seeds Titan's creation-time copy before callbacks are ready, without a bag event", function()
		local world = setup(false)
		for _, kind in ipairs({ "food", "water", "bandage" }) do
			local key = "ForeverMacroManager" .. kind:gsub("^%l", string.upper)
			assert.equals(world.items[kind].id + 100000, world.titanIcons[key])
		end
		-- Reassigning the same LDB value after readiness emits no callback.
		world:event("PLAYER_ENTERING_WORLD")
		assert.equals(100159, world.titanIcons.ForeverMacroManagerWater)
		world.items.water.id = 8079
		world:changed()
		assert.equals(108079, world.titanIcons.ForeverMacroManagerWater)
	end)
end)

describe("Titan Best Bandage", function()
	it("arms the preserved broker identity with native target conditions and actionless right-click", function()
		local world = setup(false)
		world:titan("bandage")
		assert.equals("Doctor's Best Bandage", world:object("bandage").label)
		local button = world:button("bandage")
		assert.equals(button.nativeClick, button.scripts.OnClick)
		assert.equals("macro", button.attributes.type1)
		assert.equals("/use [@player,nocombat] item:14530", button.attributes.macrotext1)
		assert.equals("x4 (9)", world:object("bandage").text)
		world:click("bandage", "RightButton")
		assert.equals("bandage", world.settingsTab)
		assert.is_nil(world.usedMacro)
		world:click("bandage")
		assert.equals("/use [@player,nocombat] item:14530", world.usedMacro)
	end)

	it("disarms a changed target mode before dispatch and rearms on the next tick", function()
		local world = setup(false)
		world:titan("bandage")
		world.items.bandage.action = "/use [@target,help,nodead,nocombat][@player,nocombat] item:14530"
		world:click("bandage")
		assert.is_nil(world.usedMacro)
		assert.is_nil(world:button("bandage").attributes.macrotext1)
		world:tick()
		world:click("bandage")
		assert.equals(world.items.bandage.action, world.usedMacro)
	end)

	it("hides in combat without protected changes and rearms current selection afterwards", function()
		local world = setup(false)
		world:titan("bandage")
		local mutations = world.mutations
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED")
		world.items.bandage.id = 1251
		world.items.bandage.action = "/use [@player,nocombat] item:1251"
		world:tick()
		world:click("bandage")
		assert.is_nil(world.usedMacro)
		assert.equals(mutations, world.mutations)
		assert.equals("pending (combat)", world:object("bandage").text)
		world.combat = false
		world:event("PLAYER_REGEN_ENABLED")
		world:click("bandage")
		assert.equals("/use [@player,nocombat] item:1251", world.usedMacro)
	end)

	it("rejects depleted, hidden and overlapping targets before dispatch", function()
		for _, change in ipairs({
			function(world) world.items.bandage.count = 0 end,
			function(world) world.titanFrames.bandage:Hide() end,
			function(world) world:titan("food").left = world.titanFrames.bandage.left end,
		}) do
			local world = setup(false)
			world:titan("bandage")
			change(world)
			world:click("bandage")
			assert.is_nil(world.usedMacro)
			assert.is_nil(world:button("bandage").attributes.macrotext1)
		end
	end)
end)

local function managedFood(world)
	world.env.GetNumMacros = function() return 0, 0 end
	world.env.C_Item.GetItemInfoInstant = function(id)
		return id, nil, nil, nil, nil, 0, world.namespace.BANDAGES and world.namespace.BANDAGES[id] and 7 or 5
	end
	world.env.C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = 300 } end }
	world.env.C_Container.GetContainerItemInfo = function(bag, slot)
		local id = world.bags[bag][slot]
		return { itemID = id, stackCount = world.counts[id] or 0, isLocked = false }
	end
	world:load("ConsumableCatalog.lua")
	world:load("SmartConsumables.lua")
	world.namespace.InitializeSmartConsumables()
	world.namespace.WatchSmartConsumables(function() world:changed() end)
	world.namespace.RefreshSmartConsumables()
end

local function smartWorld()
	local world = setup(false)
	managedFood(world)
	world:buffFoods({ [117] = 2, [159] = 5, [13932] = 4, [249870] = 3 })
	world.namespace.RefreshSmartConsumables()
	return world, world.namespace
end

local function enableBuff(world, kind, id)
	assert.is_true(world.namespace.SetSmartFoodBuffChoice(kind, id))
	assert.is_true(world.namespace.SetSmartFoodBuffEnabled(kind, true))
	world:titan(kind)
end

describe("Titan Smart Food Buffs", function()
	for _, example in ipairs({ { kind = "food", buff = 13932, normal = 117 },
		{ kind = "water", buff = 249870, normal = 159 } }) do
		for _, mode in ipairs({ "true", "nil", "missing", "method-missing", "error", "secret" }) do
			it("retains normal " .. example.kind .. " when aura secrecy is " .. mode, function()
				local world = smartWorld()
				enableBuff(world, example.kind, example.buff)
				local api = world.env.C_Secrets
				if mode == "missing" then world.env.C_Secrets = nil
				elseif mode == "method-missing" then api.ShouldSpellAuraBeSecret = nil
				else api.ShouldSpellAuraBeSecret = function()
					if mode == "error" then error("restricted") end
					if mode == "nil" then return end
					if mode == "secret" then world.secrets[api] = true; return api end
					return true
				end end
				world:click(example.kind)
				assert.is_nil(world.used, "Changed selection must disarm before refreshing")
				world:tick()
				world:click(example.kind)
				assert.equals("item:" .. example.normal, world.used)
				world.used = nil
				world:buffFoods({ [example.buff] = 4 })
				world.namespace.RefreshSmartConsumables()
				world:click(example.kind)
				assert.is_nil(world.used, "Unknown aura cannot dispatch the same buff as normal fallback")
			end)
		end
	end
	it("uses food and mage-water fallbacks for saved placeholders without reviving consume actions", function()
		for _, response in ipairs({
			function() return nil end, function() error("cold artwork") end,
		}) do
			local world = setup(false, false, { smartConsumables = {
				lastFood = 117, lastFoodIcon = 134400, lastWater = 159, lastWaterIcon = 134400,
			} })
			world.env.C_Item.GetItemIconByID = response
			managedFood(world)
			world:library(true)
			world:event("PLAYER_LOGIN")
			assert.equals(133970, world:object("food").icon)
			assert.equals("Interface\\Icons\\INV_Drink_18", world:object("water").icon)
			for _, kind in ipairs({ "food", "water" }) do
				world:titan(kind)
				world:click(kind)
				assert.is_nil(world.used)
			end
			world:buffFoods({ [117] = 2, [159] = 5 })
			world.namespace.RefreshSmartConsumables()
			for _, example in ipairs({ { kind = "food", id = 117 }, { kind = "water", id = 159 } }) do
				world:click(example.kind)
				assert.equals("item:" .. example.id, world.used)
			end
		end
	end)

	it("reads carried stock before first registration instead of waiting for a deferred inventory pass", function()
		local world = setup(false, false)
		managedFood(world)
		world.bags[0], world.counts = { 159 }, { [159] = 13 }
		world.items[159] = { name = "Spring Water" }
		world.titanReady = false
		world:library(true)
		world:event("PLAYER_LOGIN")
		assert.equals(100159, world.titanIcons.ForeverMacroManagerWater)
		assert.equals("x13 (13)", world:object("water").text)
	end)

	it("keeps only matching chosen-buff artwork through transient data gaps and refreshes late artwork", function()
		local world, ns = smartWorld()
		enableBuff(world, "food", 13932)
		world.secrets[987654] = true
		for _, response in ipairs({
			function() return nil end, function() return 134400 end,
			function() return "unreadable" end, function() return 987654 end,
			function() error("cold artwork") end,
		}) do
			world.env.C_Item.GetItemIconByID = response
			world:event("ITEM_DATA_LOAD_RESULT", 13932, true); world:tick()
			assert.equals(113932, world:object("food").icon)
			world:click("food")
			assert.equals("item:13932", world.used)
		end
		world:buffFoods({ [117] = 2, [13932] = 4, [13935] = 3 })
		assert.is_true(ns.SetSmartFoodBuffChoice("food", 13935))
		assert.equals(134400, world:object("food").icon, "Never reuse another chosen item's artwork")
		world:tick(); world:click("food")
		assert.equals("item:13935", world.used)
		world.env.C_Item.GetItemIconByID = function(id) return id + 100000 end
		world:event("ITEM_DATA_LOAD_RESULT", 13935, true); world:tick()
		assert.equals(113935, world:object("food").icon)
		assert.equals(113935, world.titanIcons.ForeverMacroManagerFood)
		ns.SetSmartFoodBuffEnabled("food", false)
		assert.equals(100117, world:object("food").icon)
	end)

	for _, example in ipairs({
		{ kind = "food", buff = 13932, normal = 117, spell = 1249519 },
		{ kind = "water", buff = 249870, normal = 159, spell = 1249927 },
	}) do
		it("uses only the chosen missing " .. example.kind .. " buff and returns to normal when active", function()
			local world = smartWorld()
			enableBuff(world, example.kind, example.buff)
			world.auras[19705] = { spellId = 19705, expirationTime = 900 }
			world:event("UNIT_AURA", "player")
			world:tick()
			local button = world:button(example.kind)
			assert.equals(button.nativeClick, button.scripts.OnClick)
			world:click(example.kind)
			assert.equals("item:" .. example.buff, world.used)
			assert.equals(example.buff + 100000, world:object(example.kind).icon)
			world.used = nil
			world.auras[example.spell] = { spellId = example.spell, expirationTime = 120 }
			world:event("UNIT_AURA", "player")
			world:tick()
			world:click(example.kind)
			assert.equals("item:" .. example.normal, world.used)
			assert.equals(example.normal + 100000, world:object(example.kind).icon)
			world:object(example.kind).OnTooltipShow(world.env.GameTooltip)
			assert.equals(example.normal, world.env.GameTooltip.item)
			assert.matches("chosen buff active", table.concat(world.env.GameTooltip.lines, "\n"))
			world.now = 120
			world:tick()
			world:click(example.kind)
			assert.equals("item:" .. example.buff, world.used)
		end)
	end

	local fallbacks = {
		{ "not in bags", function(w) w.counts[13932] = 0; w.bags[0] = { 117, 159, 249870 } end },
		{ "unusable", function(w) w.items[13932].unusable = true end },
		{ "item data unavailable", function(w) w.items[13932].loading = true end },
		{ "unusable", function(w) w.items[13932].level = 80 end },
		{ "ineligible", function(w) w.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.selected = 249870 end },
		{ "aura unavailable", function(w) w.env.C_UnitAuras = nil end },
		{ "aura unavailable", function(w) w.env.C_UnitAuras.GetPlayerAuraBySpellID = function() error("restricted") end end },
		{ "aura unavailable", function(w)
			w.auras[1249519] = { spellId = 1249519, expirationTime = 120 }
			w.secrets[w.auras[1249519]] = true
		end },
		{ "aura unavailable", function(w) w.auras[1249519] = { spellId = 19705, expirationTime = 120 } end },
		{ "aura unavailable", function(w) w.auras[1249519] = { spellId = 1249519, expirationTime = math.huge } end },
		{ "aura unavailable", function(w) w.auras[1249519] = { spellId = 1249519 } end },
		{ "aura unavailable", function(w) w.auras[1249519] = { spellId = 1249519, expirationTime = 0 } end },
		{ "aura unavailable", function(w)
			w.auras[1249519] = { spellId = 1249519, expirationTime = 120 }; w.secrets[120] = true
		end },
		{ "aura unavailable", function(w) w.env.C_UnitAuras.GetPlayerAuraBySpellID = function() return false end end },
	}
	for index, scenario in ipairs(fallbacks) do
		it("falls back explicitly for " .. scenario[1] .. " (" .. index .. ") without a blind buff click", function()
			local world = smartWorld()
			enableBuff(world, "food", 13932)
			scenario[2](world)
			world:click("food")
			assert.is_nil(world.used, "Changed projected item disarms before native dispatch")
			world:tick()
			world:click("food")
			assert.equals("item:117", world.used)
			world:object("food").OnTooltipShow(world.env.GameTooltip)
			local lines = table.concat(world.env.GameTooltip.lines, "\n")
			assert.matches(scenario[1], lines)
			assert.equals(117, world.env.GameTooltip.item)
			if scenario[1] == "aura unavailable" then
				assert.matches("Unavailable", world:object("food").text)
				assert.is_nil(lines:find("Chosen buff missing", 1, true))
			end
		end)
	end

	it("keeps independent choices, normal metrics, defaults and reversible enable switches", function()
		local world, ns = smartWorld()
		assert.is_false(world.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.enabled)
		assert.is_false(world.env.DoctorsTitanExtensionsDB.smartFoodBuffs.water.enabled)
		enableBuff(world, "food", 13932)
		enableBuff(world, "water", 249870)
		assert.equals("x2 (2) [No buff x4]", world:object("food").text)
		assert.equals("x5 (5) [No buff x3]", world:object("water").text)
		world.auras[1249519] = { spellId = 1249519, expirationTime = 120 }
		world:event("UNIT_AURA", "player"); world:tick()
		world:click("water")
		assert.equals("item:249870", world.used, "Unrelated food choice's aura cannot block water")
		ns.SetSmartFoodBuffEnabled("food", false)
		assert.equals("x2 (2)", world:object("food").text)
		assert.equals("item:249870", world:button("water").attributes.item1)
		world:buffFoods({ [117] = 2, [159] = 5 })
		assert.equals(13932, world.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.selected)
		assert.equals(249870, world.env.DoctorsTitanExtensionsDB.smartFoodBuffs.water.selected)
		local reload = setup(false, true, world.env.DoctorsTitanExtensionsDB)
		managedFood(reload)
		assert.is_false(reload.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.enabled)
		assert.is_true(reload.env.DoctorsTitanExtensionsDB.smartFoodBuffs.water.enabled)
		assert.equals(13932, reload.env.DoctorsTitanExtensionsDB.smartFoodBuffs.food.selected)
	end)

	it("isolates a different selected item's restricted aura and fails closed when normal food is also a buff", function()
		local world, ns = smartWorld()
		enableBuff(world, "food", 13932)
		enableBuff(world, "water", 249870)
		world.auras[1249519] = { spellId = 1249519, expirationTime = 120 }
		world.secrets[world.auras[1249519]] = true
		world:event("UNIT_AURA", "player"); world:tick()
		world:click("water")
		assert.equals("item:249870", world.used)
		world.used = nil
		ns.SetExtraFoodSelected(13932, true)
		assert.equals(13932, ns.SmartConsumableSnapshot("food").id)
		world:tick(); world:click("food")
		assert.is_nil(world.used)
		assert.is_nil(world:button("food").attributes.item1)
		world:object("food").OnTooltipShow(world.env.GameTooltip)
		assert.matches("no safe consume action", table.concat(world.env.GameTooltip.lines, "\n"))
		ns.SetSmartFoodBuffEnabled("food", false)
		world:click("food")
		assert.equals("item:13932", world.used, "Disabled policy fully restores normal food")
	end)

	it("shows no-choice and failed inventory fallbacks without claiming a missing buff", function()
		local world, ns = smartWorld()
		ns.SetSmartFoodBuffEnabled("food", true); world:titan("food")
		world:click("food")
		assert.equals("item:117", world.used)
		world:object("food").OnTooltipShow(world.env.GameTooltip)
		assert.matches("no buff consumable chosen", table.concat(world.env.GameTooltip.lines, "\n"))
		world.used = nil
		ns.SetSmartFoodBuffChoice("food", 13932)
		world.env.C_Container.GetContainerNumSlots = function() error("inventory unavailable") end
		world:click("food")
		assert.is_nil(world.used)
		assert.is_nil(world:button("food").attributes.item1)
		world:object("food").OnTooltipShow(world.env.GameTooltip)
		assert.matches("inventory unavailable", table.concat(world.env.GameTooltip.lines, "\n"))
	end)

	it("exposes bag-only eligible choices to settings and routes both secure right-clicks", function()
		local world = smartWorld()
		world.items[13935], world.counts[13935] = { name = "Unusable Salmon", unusable = true }, 1
		world.bags[0][#world.bags[0] + 1] = 13935
		world:titan("food"); world:titan("water")
		for _, kind in ipairs({ "food", "water" }) do
			world:click(kind, "RightButton")
			assert.equals(kind, world.settingsTab)
			local state = world.namespace.SmartFoodBuffSettingsSnapshot(kind, true)
			assert.is_false(state.enabled)
			assert.equals(1, #state.choices)
			local choice = state.choices[1]
			assert.equals(kind == "food" and 13932 or 249870, choice.id)
			assert.is_true(world.namespace.SetSmartFoodBuffChoice(kind, choice.id))
			assert.is_true(world.namespace.SetSmartFoodBuffEnabled(kind, true))
			assert.is_nil(world.used, "Right-click never consumes")
		end
	end)

	it("recovers loaded metadata through the existing item-data event and ignores obsolete ghost geometry", function()
		local world = smartWorld()
		enableBuff(world, "water", 249870)
		world.items[249870].loading = true
		world:event("ITEM_DATA_LOAD_RESULT", 249870, false); world:tick()
		assert.equals("item:159", world:button("water").attributes.item1)
		world.items[249870].loading = false
		world:event("ITEM_DATA_LOAD_RESULT", 249870, true); world:tick()
		assert.equals("item:249870", world:button("water").attributes.item1)
		world:titan("foodBuffs").left = world.titanFrames.water.left
		world:tick(); world:click("water")
		assert.equals("item:249870", world.used)
		assert.is_nil(world:object("foodBuffs"))
		assert.is_nil(world:button("foodBuffs"))
	end)

	it("resolves queued bag changes before click and keeps combat fail-closed with cached expiry", function()
		local world = smartWorld()
		enableBuff(world, "water", 249870)
		world.counts[249870], world.bags[0] = 0, { 117, 159, 13932 }
		world:event("BAG_UPDATE_DELAYED")
		world:click("water")
		assert.is_nil(world.used)
		world:tick(); world:click("water")
		assert.equals("item:159", world.used)
		world.used = nil
		world.auras[1249927] = { spellId = 1249927, expirationTime = 120 }
		world:event("UNIT_AURA", "player"); world:tick()
		local mutations, bags = world.mutations, world.bagScans
		world.combat = true; world:event("PLAYER_REGEN_DISABLED")
		world:tick(0)
		local reads = world.auraReads
		world.now = 60; world:tick()
		assert.matches("1:00 x0", world:object("water").text)
		world.now = 120; world:tick(); world:click("water")
		assert.matches("No buff x0", world:object("water").text)
		assert.is_nil(world.used)
		assert.equals(mutations, world.mutations)
		assert.equals(bags, world.bagScans)
		assert.equals(reads, world.auraReads)
	end)
end)

describe("independent Titan secure consumables", function()
	for _, kind in ipairs({ "food", "water", "bandage" }) do
		for _, raid in ipairs({ "DoctorsRaidBuffs", "DoctorsRaidConsumables" }) do
			it("disarms " .. kind .. " over visible " .. raid .. " and restores separated scaled targets", function()
				local world = setup(false)
				local titan = world:titan(kind)
				local other = world.env.CreateFrame("Button", "TitanPanel" .. raid .. "Button", world.env.UIParent)
				world.env["TitanPanel" .. raid .. "Button"] = other
				other:SetScale(0.5)
				other.left, other.bottom = titan.left * 2, titan.bottom * 2
				other:SetSize(220, 40)
				local button = world:button(kind)
				assert.is_true(button:IsVisible())
				world:click(kind)
				assert.is_nil(world.used); assert.is_nil(world.usedMacro)
				assert.is_nil(button.attributes.type1); assert.is_nil(button.attributes.item1)
				assert.is_nil(button.attributes.macrotext1); assert.is_false(button:IsVisible())
				other.left = other.left + 600
				world:tick()
				assert.is_true(button:IsVisible())
				titan:SetScale(0.5)
				other.left, other.bottom = titan.left, titan.bottom
				world:click(kind, "RightButton")
				assert.is_nil(world.settingsTab)
				assert.is_nil(button.attributes.type1)
				other:Hide(); world:tick()
				world:click(kind)
				assert.is_truthy(world.used or world.usedMacro)
			end)
		end
	end
	for _, example in ipairs({
		{ kind = "water", id = 159, restock = 18300 },
	}) do
		it("keeps depleted " .. example.kind .. " display across reload without secure item or macro actions", function()
			local kind, id = example.kind, example.id
			local world = setup(false)
			managedFood(world)
			world.bags[0], world.counts[id], world.items[id] = { id }, 3, { name = "Carried item" }
			world.namespace.RefreshSmartConsumables()
			world:titan(kind)
			assert.equals(id + 100000, world:object(kind).icon)
			assert.equals("x3 (3)", world:object(kind).text)
			world:click(kind)
			if kind == "water" then assert.equals("item:" .. id, world.used)
			else assert.equals("/use [@player,nocombat] item:" .. id, world.usedMacro) end
			world.used, world.usedMacro, world.counts[id] = nil, nil, 0
			world:click(kind)
			assert.is_nil(world.used)
			assert.is_nil(world.usedMacro)
			local button = world:button(kind)
			assert.is_nil(button.attributes.type1)
			assert.is_nil(button.attributes.item1)
			assert.is_nil(button.attributes.macrotext1)
			world.namespace.RefreshSmartConsumables()
			assert.equals("x0", world:object(kind).text)
			assert.equals(id + 100000, world:object(kind).icon)
			local reload = setup(false, true, world.env.DoctorsTitanExtensionsDB)
			reload.env.C_Item.GetItemIconByID = function() error("cold artwork") end
			managedFood(reload)
			reload:titan(kind)
			assert.equals("x0", reload:object(kind).text)
			assert.equals(id + 100000, reload:object(kind).icon)
			assert.is_nil(reload:button(kind))
			reload:object(kind).OnTooltipShow(reload.env.GameTooltip)
			assert.equals(id, reload.env.GameTooltip.item)
			reload.env.C_Item.GetItemIconByID = function(item) return item + 100000 end
			reload.bags[0], reload.counts[example.restock], reload.items[example.restock] =
				{ example.restock }, 2, { name = "Better restock" }
			reload.namespace.RefreshSmartConsumables()
			assert.equals("x2 (2)", reload:object(kind).text)
			assert.equals(example.restock + 100000, reload:object(kind).icon)
			reload.namespace.SetSmartConsumableSetting(kind .. "Enabled", false)
			assert.equals("off", reload:object(kind).text)
			reload.namespace.SetSmartConsumableSetting(kind .. "Enabled", true)
			reload.env.C_Container.GetContainerNumSlots = function() error("bags unavailable") end
			reload.namespace.RefreshSmartConsumables()
			assert.equals("unavailable", reload:object(kind).text)
			assert.equals(example.restock + 100000, reload:object(kind).icon)
			assert.is_nil(reload:button(kind).attributes.type1)
		end)
	end

	it("keeps last-food x0 across reload entirely separate from native consume targets", function()
		local world = setup(false)
		managedFood(world)
		world:titan("food")
		assert.equals("x0", world:object("food").text)
		assert.equals(100117, world:object("food").icon)
		assert.is_nil(world:button("food"))
		world.bags[0], world.counts, world.items[13932] = { 13932 }, { [13932] = 2 }, { name = "Salmon" }
		world.namespace.SetExtraFoodSelected(13932, true)
		assert.equals("x2 (2)", world:object("food").text)
		world:click("food", "RightButton")
		assert.equals("food", world.settingsTab)
		assert.is_nil(world.used)
		world:click("food")
		assert.equals("item:13932", world.used)
		world.used, world.counts[13932] = nil, 0
		world:click("food")
		assert.is_nil(world.used)
		assert.is_nil(world:button("food").attributes.item1)
		world.namespace.RefreshSmartConsumables()
		assert.equals("x0", world:object("food").text)
		assert.equals(113932, world:object("food").icon)
		local reload = setup(false, true, world.env.DoctorsTitanExtensionsDB)
		managedFood(reload)
		reload:titan("food")
		assert.equals("x0", reload:object("food").text)
		assert.equals(113932, reload:object("food").icon)
		assert.is_nil(reload:button("food"))
		reload:object("food").OnClick(reload.titanFrames.food, "LeftButton")
		assert.is_nil(reload.used)
	end)

	it("distinguishes food stockout, off, combat and inventory failure while retaining display identity", function()
		local world = setup(false)
		managedFood(world)
		world.bags[0], world.counts, world.items[117] = { 117 }, { [117] = 3 }, { name = "Jerky" }
		world.namespace.RefreshSmartConsumables()
		world:titan("food")
		world.env.C_Container.GetContainerNumSlots = function() error("bags unavailable") end
		world:click("food")
		assert.is_nil(world.used)
		assert.is_nil(world:button("food").attributes.item1)
		world.namespace.RefreshSmartConsumables()
		assert.equals("unavailable", world:object("food").text)
		assert.equals(100117, world:object("food").icon)
		world.namespace.SetSmartConsumableSetting("foodEnabled", false)
		assert.equals("off", world:object("food").text)
		world.namespace.SetSmartConsumableSetting("foodEnabled", true)
		world.combat = true
		world.namespace.RefreshSmartConsumables()
		assert.equals("pending (combat)", world:object("food").text)
		assert.is_nil(world.used)
	end)

	it("does no idle frame or snapshot work without Titan, with or without the optional library", function()
		for _, library in ipairs({ false, true }) do
			local world = setup(false, library)
			world:tick(0)
			assert.is_nil(world.titanEvents.scripts.OnUpdate)
			local snapshots = world.snapshots or 0
			for _ = 1, 144 do world:tick(1 / 144) end
			assert.equals(snapshots, world.snapshots or 0)
			assert.is_nil(world.geometryReads)
			assert.is_nil(world.timers)
			assert.is_nil(world:button("food"))
			if not library then
				world:changed()
				assert.equals(snapshots, world.snapshots or 0)
			end
		end
	end)

	it("limits active geometry/snapshot tracking to five passes per second", function()
		local world = setup()
		local snapshots, geometry = world.snapshots, world.geometryReads
		for _ = 1, 3 do world:tick(0.05) end
		assert.equals(snapshots, world.snapshots)
		assert.equals(geometry, world.geometryReads)
		world:tick(0.05)
		assert.equals(snapshots + 2, world.snapshots)
		assert.equals(geometry + 2, world.geometryReads)
		for _ = 1, 16 do world:tick(0.05) end
		assert.equals(snapshots + 10, world.snapshots)
		assert.equals(geometry + 10, world.geometryReads)
	end)

	it("discovers late library/entry creation after lifecycle handlers with one coalesced deferred check", function()
		local world = setup(false, false)
		world:tick()
		world:library(true)
		world:event("ADDON_LOADED", "LibDataBroker")
		world:event("PLAYER_LOGIN")
		assert.equals(1, #world.timers)
		assert.is_nil(world.titanEvents.scripts.OnUpdate)
		-- Titan's login handler creates this frame after our handler has already run.
		world:titan("water")
		assert.is_nil(world.timers)
		assert.is_not_nil(world.titanEvents.scripts.OnUpdate)
		assert.is_true(world:button("water"):IsVisible())
		assert.is_false(world:button("food"):IsVisible())
		world:click("water")
		assert.equals("item:159", world.used)
	end)

	it("stops without snapshots when both frames disappear and resumes on lifecycle discovery", function()
		local world = setup()
		world:remove("food")
		world:remove("water")
		local snapshots = world.snapshots
		world:tick()
		assert.equals(snapshots, world.snapshots)
		assert.is_nil(world.titanEvents.scripts.OnUpdate)
		assert.is_false(world:button("food"):IsVisible())
		assert.is_false(world:button("water"):IsVisible())
		assert.is_nil(world:button("food").attributes.item1)
		assert.is_nil(world:button("water").attributes.item1)
		for _ = 1, 144 do world:tick(1 / 144) end
		assert.equals(snapshots, world.snapshots)
		assert.is_nil(world.timers)
		world:titan("water")
		world:event("PLAYER_ENTERING_WORLD")
		assert.is_not_nil(world.titanEvents.scripts.OnUpdate)
		assert.is_true(world:button("water"):IsVisible())
		assert.is_false(world:button("food"):IsVisible())
		world:click("water")
		assert.equals("item:159", world.used)
	end)

	it("reserves each whole entry for its own native item action with independent UIParent anchors", function()
		local world = setup()
		for _, kind in ipairs({ "food", "water" }) do
			local button, frame = world:button(kind), world.titanFrames[kind]
			assert.same({ "LeftButtonUp", "RightButtonUp" }, button.clicks)
			assert.is_false(button.attributes.useOnKeyDown)
			assert.is_true(button.mouseEnabled)
			assert.equals(world.env.UIParent, button.parent.parent)
			assert.equals(world.env.UIParent, button.parent.anchorRelative)
			assert.is_false(button.parent.mouseEnabled)
			assert.equals("FULLSCREEN_DIALOG", button.parent:GetFrameStrata())
			assert.equals(button.parent:GetFrameStrata(), button:GetFrameStrata())
			assert.is_nil(button.frameStrata)
			assert.is_nil(button.frameLevel)
			assert.equals(world.env.UIParent, button.anchorRelative)
			assert.equals(frame:GetLeft(), button:GetLeft())
			assert.equals(110, button:GetWidth())
			assert.equals(20, button:GetHeight())
			world:click(kind)
			assert.equals("item:" .. world.items[kind].id, world.used)
		end
	end)

	it("shows each selected-item icon/count and native item tooltip; right-click never consumes or opens macros", function()
		local world = setup()
		for _, kind in ipairs({ "food", "water" }) do
			local item, button, object = world.items[kind], world:button(kind), world:object(kind)
			assert.equals(item.id + 100000, object.icon)
			assert.equals("x" .. item.count .. " (" .. item.totalCount .. ")", object.text)
			button:Fire("OnEnter")
			assert.equals(item.id, world.env.GameTooltip.item)
			assert.equals(button, world.env.GameTooltip.owner)
			assert.is_true(world.env.GameTooltip.shown)
			object.OnTooltipShow(world.env.GameTooltip)
			assert.equals(item.id, world.env.GameTooltip.item)
			button:Fire("OnLeave")
			assert.is_false(world.env.GameTooltip.shown)
			local errors = #world.errors
			world:click(kind, "RightButton")
			assert.equals(kind, world.settingsTab)
			world.settingsTab = nil
			object.OnClick(world.titanFrames[kind], "RightButton")
			assert.equals(kind, world.settingsTab)
			assert.equals(errors, #world.errors)
		end
		assert.is_nil(world.used)
		assert.is_nil(world.macroOpens)
		assert.is_nil(world:object())
	end)

	it("explains an unavailable secure click target without consuming or changing protected state", function()
		local world = setup()
		local mutations = world.mutations
		world:object("water").OnClick(world.titanFrames.water, "LeftButton")
		assert.equals(1, #world.errors)
		assert.matches("Doctor's Best Water: Consume target unavailable: secure click target did not receive this click.",
			world.errors[1], 1, true)
		assert.equals(world.errors[1], world.messages[#world.messages])
		assert.equals(mutations, world.mutations)
		assert.is_nil(world.used)
		assert.is_nil(world.macroOpens)
		assert.same({}, world.chat)
	end)

	it("preserves native OnClick item dispatch without addon success messages", function()
		local world = setup()
		for _, kind in ipairs({ "food", "water" }) do
			local button = world:button(kind)
			assert.equals(button.nativeClick, button.scripts.OnClick)
			world:click(kind)
			assert.equals("item:" .. world.items[kind].id, world.used)
		end
		assert.same({}, world.errors)
		assert.same({}, world.messages)
		assert.same({}, world.chat)
	end)

	it("reports a PreClick layer rejection and cleared attributes rather than a silent ignored click", function()
		local world = setup()
		world.titanFrames.food:SetFrameLevel(30)
		world:click("food")
		assert.equals(1, #world.errors)
		assert.matches("Doctor's Best Food: Consume target changed; try again once it settles.", world.errors[1], 1, true)
		assert.is_false(world:button("food"):IsVisible())
		assert.is_nil(world:button("food").attributes.type1)
		assert.is_nil(world:button("food").attributes.item1)
		assert.is_nil(world.used)
		world:object("food").OnTooltipShow(world.env.GameTooltip)
		assert.matches("Consume target changed; try again once it settles.", world.env.GameTooltip.line, 1, true)
	end)

	it("explains absent/hidden or disabled consume targets when the display receives the click", function()
		local world = setup(false)
		world:object("food").OnClick(world.env.UIParent, "LeftButton")
		assert.matches("Doctor's Best Food: Consume target unavailable: Titan entry absent or hidden.", world.errors[1], 1, true)
		assert.is_nil(world:button("food"))
		world:titan("food")
		world.items.food.enabled = false
		world:changed()
		world:object("food").OnClick(world.titanFrames.food, "LeftButton")
		assert.equals(2, #world.errors)
		assert.matches("no enabled selection", world.errors[2], 1, true)
		world:object("food").OnTooltipShow(world.env.GameTooltip)
		assert.matches("no enabled selection", world.env.GameTooltip.line, 1, true)
		assert.is_nil(world.used)
	end)

	it("explains combat unavailability without mutating protected state", function()
		local world = setup()
		local mutations = world.mutations
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED")
		world:object("water").OnClick(world.titanFrames.water, "LeftButton")
		assert.equals(1, #world.errors)
		assert.matches("Doctor's Best Water: Consume target unavailable during combat.", world.errors[1], 1, true)
		assert.equals(mutations, world.mutations)
		assert.is_nil(world.used)
	end)

	it("does not need a main Titan frame or either other consumable frame", function()
		for _, kind in ipairs({ "food", "water" }) do
			local world = setup(false)
			assert.is_nil(world:button(kind))
			world:titan(kind)
			assert.is_true(world:button(kind):IsVisible())
			world:click(kind)
			assert.equals("item:" .. world.items[kind].id, world.used)
		end
	end)

	it("refreshes a hovered native tooltip with selection changes and hides only its own unavailable tooltip", function()
		local world = setup()
		local tip = world.env.GameTooltip
		world:button("food"):Fire("OnEnter")
		world.items.food.id, world.items.food.count = 1113, 5
		world:changed()
		assert.equals(1113, tip.item)
		assert.is_true(tip.shown)
		world:click("food")
		assert.equals("item:1113", world.used)
		world:button("water"):Fire("OnEnter")
		world:button("food"):Fire("OnLeave")
		assert.is_true(tip.shown)
		assert.equals(159, tip.item)
		world.items.water.enabled = false
		world:changed()
		assert.is_false(tip.shown)
		world:button("food"):Fire("OnEnter")
		world.combat = true
		world:changed()
		assert.is_false(tip.shown)
	end)

	it("keeps the other item usable when main and either consumable are hidden or absent", function()
		for _, kind in ipairs({ "food", "water" }) do
			for _, absent in ipairs({ false, true }) do
				local world = setup()
				local main = world.env.CreateFrame("Button", nil, world.env.UIParent)
				main.ldb_obj = world:object()
				world.env.TitanPanelForeverMacroManagerButton = main
				main:Hide()
				if absent then world:remove(kind) else world.titanFrames[kind]:Hide() end
				world:tick()
				local other = kind == "food" and "water" or "food"
				assert.is_false(world:button(kind):IsVisible())
				assert.is_nil(world:button(kind).attributes.item1)
				assert.is_true(world:button(other):IsVisible())
				world:click(other)
				assert.equals("item:" .. world.items[other].id, world.used)
				if absent then world:titan(kind) else world.titanFrames[kind]:Show() end
				world:tick()
				assert.is_true(world:button(kind):IsVisible())
			end
		end
	end)

	it("tracks scaled full bounds but keeps the independent overlay layer when Titan changes its layer", function()
		local world = setup()
		world.env.UIParent:SetScale(0.8)
		local frame = world.titanFrames.food
		frame:SetScale(0.75)
		frame.left, frame.bottom = 420, 600
		frame:SetSize(175, 28)
		frame:SetFrameStrata("HIGH")
		frame:SetFrameLevel(20)
		frame.GetText = function() error("No text parsing or measurement") end
		world.env.TitanPanelForeverMacroManagerFoodButtonText = nil
		world.env.Titan_G = nil
		world:object("food").label = "|cffff0000Custom |T999:16|t label|r"
		world:tick()
		local food = world:button("food")
		assert.near(315, food:GetLeft(), 0.00001)
		assert.near(450, food:GetBottom(), 0.00001)
		assert.near(131.25, food:GetWidth(), 0.00001)
		assert.near(21, food:GetHeight(), 0.00001)
		assert.equals("HIGH", frame:GetFrameStrata())
		assert.equals(20, frame:GetFrameLevel())
		assert.equals("FULLSCREEN_DIALOG", food:GetFrameStrata())
		assert.equals(2, food:GetFrameLevel())
		assert.equals("FULLSCREEN_DIALOG", world:button("water"):GetFrameStrata())
		local mutations = world.mutations
		world:tick()
		assert.equals(mutations, world.mutations)
		world:click("food")
		assert.equals("item:117", world.used)
	end)

	it("disarms only the entry with mismatched identity or invalid/unpositioned geometry", function()
		for _, change in ipairs({
			function(w) w.titanFrames.food.ldb_obj = {} end,
			function(w) w.titanFrames.food.unpositioned = true end,
			function(w) w.titanFrames.food:SetWidth(0) end,
			function(w) w.titanFrames.food:SetHeight(-1) end,
			function(w) w.titanFrames.food:SetScale(0) end,
			function(w) w.titanFrames.food:SetScale(math.huge) end,
			function(w) w.titanFrames.food.left = 0 / 0 end,
			function(w) w.titanFrames.food.bottom = math.huge end,
			function(w) w.secrets[w.titanFrames.food.left] = true end,
		}) do
			local world = setup()
			change(world)
			world:tick()
			assert.is_false(world:button("food"):IsVisible())
			assert.is_nil(world:button("food").attributes.type1)
			assert.is_true(world:button("water"):IsVisible())
			world:click("food")
			assert.is_nil(world.used)
		end
	end)

	it("rejects overflowing converted bounds rather than mutating protected geometry", function()
		local world = setup()
		world.env.UIParent:SetScale(1e-310)
		world.titanFrames.food.GetEffectiveScale = function() return 1 end
		world:tick()
		assert.is_false(world:button("food"):IsVisible())
		assert.is_nil(world:button("food").attributes.item1)
		assert.is_true(world:button("water"):IsVisible())
	end)

	it("disarms overlapping whole-entry targets, recovering independently when one is hidden", function()
		local world = setup()
		world.titanFrames.water.left = 150
		world:click("food")
		assert.is_nil(world.used)
		world:tick()
		assert.is_false(world:button("food"):IsVisible())
		assert.is_false(world:button("water"):IsVisible())
		world.titanFrames.food:Hide()
		world:tick()
		world:click("water")
		assert.equals("item:159", world.used)
	end)

	it("disarms disabled/empty entries without disabling the other and restores the current item/icon/count", function()
		local world = setup()
		world.items.food.enabled = false
		world:changed()
		assert.equals("off", world:object("food").text)
		assert.is_false(world:button("food"):IsVisible())
		assert.is_true(world:button("water"):IsVisible())
		world.items.water.id, world.items.water.count = nil, 0
		world:changed()
		assert.equals("x0", world:object("water").text)
		assert.equals("Interface\\Icons\\INV_Drink_18", world:object("water").icon)
		assert.is_false(world:button("water"):IsVisible())
		world.items.food.enabled, world.items.food.id, world.items.food.count = true, 1113, 5
		world:changed()
		assert.equals(101113, world:object("food").icon)
		assert.equals("x5 (12)", world:object("food").text)
		world:click("food")
		assert.equals("item:1113", world.used)
	end)

	it("rejects stale movement, resizing, hiding, identity and selection immediately between tracking ticks", function()
		for _, change in ipairs({
			function(w) w.titanFrames.food.left = 450 end,
			function(w) w.titanFrames.food:SetWidth(125) end,
			function(w) w.titanFrames.food:Hide() end,
			function(w) w.titanFrames.food.ldb_obj = {} end,
			function(w) w.items.food.id = 1113 end,
			function(w) w.items.food.count = 0 end,
		}) do
			local world = setup()
			change(world)
			local snapshots = world.snapshots
			world:tick(0.01)
			assert.equals(snapshots, world.snapshots)
			world:click("food")
			assert.is_nil(world.used)
			assert.is_nil(world:button("food").attributes.item1)
			world:click("water")
			assert.equals("item:159", world.used)
		end
	end)

	it("never leaves an old visible target when Titan replaces or removes its frame", function()
		local world = setup()
		local old = world.titanFrames.food
		world:remove("food")
		world:click("food")
		assert.is_nil(world.used)
		local replacement = world:titan("food")
		assert.is_not.equals(old, replacement)
		world:click("food")
		assert.equals("item:117", world.used)
	end)

	it("makes no protected mutations in combat and refreshes current selection/geometry after combat", function()
		local world = setup()
		local mutations = world.mutations
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED")
		assert.is_nil(world.titanEvents.scripts.OnUpdate)
		world.items.food.id, world.items.food.count = 1113, 5
		world.titanFrames.food.left = 500
		world.titanFrames.water:Hide()
		world:changed()
		world:tick()
		world:click("food")
		assert.equals("pending (combat)", world:object("food").text)
		assert.equals(mutations, world.mutations)
		assert.is_nil(world.used)
		assert.is_false(world:button("food"):IsVisible())
		world.combat = false
		world:event("PLAYER_REGEN_ENABLED")
		assert.is_not_nil(world.titanEvents.scripts.OnUpdate)
		world:changed()
		world:tick()
		assert.equals(500, world:button("food"):GetLeft())
		assert.is_false(world:button("water"):IsVisible())
		world:click("food")
		assert.equals("item:1113", world.used)
	end)

	it("defers first secure creation when a lone Water entry arrives during combat", function()
		local world = setup(false)
		world.combat = true
		world:titan("water")
		assert.is_nil(world:button("water"))
		world.combat = false
		world:event("PLAYER_REGEN_ENABLED")
		assert.is_true(world:button("water"):IsVisible())
		assert.is_false(world:button("food"):IsVisible())
		world:click("water")
		assert.equals("item:159", world.used)
	end)
end)
