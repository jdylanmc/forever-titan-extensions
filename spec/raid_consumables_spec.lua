local Wow = require("spec.support.wow")

local function setup(saved, broker, beforeBroker, includeEndgame)
	local world = Wow.new()
	local env, ns = world.env, world.namespace
	-- Row-model scenarios use an unconstrained viewport; paging cases set real screen sizes.
	env.UIParent:SetHeight(4096)
	env._G = env
	env.DoctorsTitanExtensionsCharacterDB = saved or {}
	ns.Ready = true
	world.bags, world.items, world.auras, world.objects, world.bankCounts = { [0] = {} }, {}, {}, {}, {}
	env.C_Item.GetItemInfo = function(id)
		if not world.loading then
			return "Item " .. id, nil, nil, nil, world.minimum or 0, nil, nil,
				world.stacks and world.stacks[id], nil, world.cachedIcons and world.cachedIcons[id]
		end
	end
	env.C_Item.GetItemIconByID = function() return nil end
	env.C_Item.IsUsableItem = function() return not world.unusable end
	env.C_Container.GetContainerNumSlots = function(bag)
		return bag == 0 and math.max(16, #(world.bags[bag] or {})) or #(world.bags[bag] or {})
	end
	env.C_Container.GetContainerItemID = function(bag, slot) return (world.bags[bag] or {})[slot] end
	env.C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return world.auras[id] end }
	env.C_Secrets.ShouldSpellAuraBeSecret = function() return world.auraSecret or false end
	env.C_Container.GetContainerItemInfo = function(bag, slot)
		local id = world.bags[bag][slot]
		if id then return { itemID = id, stackCount = bag == 6 and world.bankCounts[id]
			or world.items[id] and world.items[id].count,
			isLocked = world.locked or false } end
	end
	env.C_Container.HasContainerItem = function(bag, slot) return (world.bags[bag] or {})[slot] ~= nil end
	env.C_Container.GetContainerItemCooldown = function() return 0, world.cooldown or 0, world.cooldown and 0 or 1 end
	env.C_Item.GetItemCount = function(id, includeBank, includeUses, includeReagentBank, includeAccountBank)
		assert.is_false(includeUses); assert.is_false(includeReagentBank); assert.is_false(includeAccountBank)
		local count = 0
		for bag, contents in pairs(world.bags) do
			if bag <= 5 or includeBank and bag == 6 then
				for _, item in ipairs(contents) do
					if item == id then
						local amount
						if bag == 6 then amount = world.bankCounts[id]
						else amount = world.items[id] and world.items[id].count end
						if amount == nil then return nil end
						count = count + amount
					end
				end
			end
		end
		return count
	end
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
		if key == "alchemy" then key = "flask" end
		assert.equals(key, ns.RAID_CONSUMABLES[id].goal)
		assert.is_true(ns.SetRaidConsumableTracked(id, true))
		assert.is_true(ns.SetRaidConsumableEnabled(true))
		assert.is_true(ns.SetRaidConsumableClickToUse(true))
		return ns.RaidConsumableSnapshot()
	end
	world:load("FoodBuffCatalog.lua")
	world:load("RaidConsumableCatalog.lua")
	-- Isolate existing selected/profile-row scenarios; endgame tests use the real display baseline.
	world.endgameElixirs = ns.RAID_ENDGAME_ELIXIRS
	if not includeEndgame then ns.RAID_ENDGAME_ELIXIRS = {} end
	world:load("RaidConsumablePresets.lua")
	world:load("RaidReagentCatalog.lua")
	world:load("NativeTooltipColumns.lua")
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
	if beforeBroker then beforeBroker(world) end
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

local function specialization(world, name, role)
	world.env.C_SpecializationInfo = {
		GetSpecialization = function() return 1 end,
		GetSpecializationInfo = function() return 1, name, nil, nil, role end,
	}
end

local function tooltip(world)
	local create = world.env.CreateFrame
	world.env.CreateFrame = function(...)
		local frame = create(...)
		local createFont = frame.CreateFontString
		function frame:CreateFontString(...)
			local font = createFont(self, ...)
			function font:SetWordWrap(wrap) self.wrap = wrap end
			function font:SetJustifyH(align) self.align = align end
			function font:GetStringWidth()
				local text = self.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
				local _, icons = text:gsub("|T.-|t", "")
				return #text:gsub("|T.-|t", "") * 7 + icons * 16
			end
			function font:GetStringHeight() return 16 end
			return font
		end
		return frame
	end
	local tip = world.env.CreateFrame("GameTooltip", "ReadinessTestTooltip", world.env.UIParent)
	tip.lines = {}
	function tip:GetName() return self.name end
	function tip:GetLeftLine(line) return world.env[self.name .. "TextLeft" .. line] end
	function tip:GetRightLine(line) return world.env[self.name .. "TextRight" .. line] end
	function tip:NumLines() return #self.lines end
	function tip:GetHeight() return 20 + #self.lines * 18 end
	function tip:SetMinimumWidth(width, force) self.minimumWidth, self.forcedWidth = width, force or false end
	function tip:GetMinimumWidth() return self.minimumWidth or 0, self.forcedWidth or false end
	function tip:AddDoubleLine(left, right, ...)
		self.lines[#self.lines + 1] = { left = left, right = right, colors = { ... } }
		for side, text in pairs({ Left = left, Right = right }) do
			local font = world.env[self.name .. "Text" .. side .. #self.lines] or self:CreateFontString()
			font:SetText(text)
			font:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -10 - (#self.lines - 1) * 18)
			world.env[self.name .. "Text" .. side .. #self.lines] = font
		end
	end
	function tip:AddLine(text, ...)
		self:AddDoubleLine(text, "", ...)
	end
	function tip:ClearLines() self.lines = {}; self:Fire("OnTooltipCleared") end
	function tip:SetOwner(owner, anchor) self.owner, self.ownerAnchor = owner, anchor end
	function tip:GetOwner() return self.owner end
	return tip
end

local function assertCounts(tip, index, bags, total)
	assert.is_table(tip.raidReadinessRows)
	local row = tip.raidReadinessRows[index - 1]
	assert.is_truthy(row)
	assert.equals(bags, row.bags.text)
	assert.equals(total, row.total.text:gsub("^%[~", "["))
end

describe("Raid Consumables three-state choices", function()
	local function row(ns, id)
		for _, entry in ipairs(ns.RaidConsumableReadiness(false).rows) do
			if entry.id == id then return entry end
		end
	end

	it("migrates selected, visible and discovered choices without changing enable, use or inventory", function()
		local world, ns = setup({ raidConsumables = {
			enabled = true, clickToUse = false, preset = "DRUID:Restoration",
			tracked = { [21151] = true, [999123] = true },
			discovered = { [787] = true }, cache = { bank = { [21151] = 9 } },
		} })
		world:refresh()
		assert.equals("PRIMARY", ns.RaidConsumableItemState(21151))
		assert.equals("PRIMARY", ns.RaidConsumableItemState(999123))
		assert.equals("SECONDARY", ns.RaidConsumableItemState(787))
		assert.equals("SECONDARY", ns.RaidConsumableItemState(13511))
		assert.equals("My consumables", row(ns, 999123).section)
		assert.equals("Other consumables", row(ns, 787).section)
		assert.equals(9, row(ns, 21151).bank)
		ns.SetRaidConsumableItemState(21151, "OFF")
		local reopened, nextNS = setup(world.env.DoctorsTitanExtensionsCharacterDB)
		reopened:refresh()
		assert.equals("OFF", nextNS.RaidConsumableItemState(21151))
		assert.is_nil(nextNS.RaidConsumableSnapshot().tracked[21151])
		assert.is_nil(row(nextNS, 21151))
		assert.equals("DRUID:Restoration", nextNS.InitializeRaidConsumables().preset)
		assert.is_true(nextNS.RaidConsumableSnapshot().enabled)
		assert.is_false(nextNS.RaidConsumableSnapshot().clickToUse)
		assert.equals(9, nextNS.RaidConsumableSnapshot().bank[21151])
	end)

	it("demotes a primary goal to inventory and hides Off across live discovery while disabled", function()
		local world, ns = setup(nil, true)
		world:add(21151, 3); world:goal("alcohol", 21151); world:refresh()
		assert.equals(1, ns.RaidConsumableSnapshot().total)
		assert.equals("item", world.named.DoctorsRaidConsumablesTitanClick.attributes.type1)
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip); tip:Show()
		ns.SetRaidConsumableItemState(21151, "SECONDARY")
		assert.equals("Other consumables", row(ns, 21151).section)
		assert.equals("Other consumables", tip.lines[4].left)
		assert.equals(0, ns.RaidConsumableSnapshot().total)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		assert.is_nil(world.named.DoctorsRaidConsumablesTitanClick.attributes.type1)
		ns.SetRaidConsumableEnabled(false)
		ns.SetRaidConsumableItemState(21151, "OFF")
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assert.is_nil(row(ns, 21151))
		for _, entry in ipairs(tip.raidReadinessRows) do
			assert.is_nil(entry.name.text:find("Item 21151", 1, true))
		end
		assert.is_true(ns.InitializeRaidConsumables().discovered[21151])
		assert.equals("OFF", ns.RaidConsumableItemState(21151))
		ns.SetRaidConsumableItemState(21151, "PRIMARY")
		assert.equals("My consumables", row(ns, 21151).section)
		assert.equals(3, row(ns, 21151).bags)
		assert.is_false(ns.RaidConsumableSnapshot().enabled)
	end)

	it("does not let an undiscovered equivalent revive Off, but retains a chosen equivalent row", function()
		local world, ns = setup()
		ns.SetRaidConsumableItemState(13928, "OFF")
		assert.is_nil(row(ns, 13928))
		world:add(287974, 2); world:refresh()
		assert.equals("Other consumables", row(ns, 13928).section)
		ns.SetRaidConsumableItemState(287974, "PRIMARY")
		assert.equals("My consumables", row(ns, 13928).section)
		ns.SetRaidConsumableItemState(287974, "OFF")
		assert.is_nil(row(ns, 13928))
	end)

	it("pools both rune counts by highest state and hides only when both are Off", function()
		local world, ns = setup({ raidConsumables = {
			cache = { bank = { [20520] = 4, [12662] = 5 } },
		} })
		world:add(20520, 2); world:add(12662, 3); world:refresh()
		ns.SetRaidConsumableItemState(20520, "OFF")
		assert.equals("Other consumables", row(ns, 12662).section)
		ns.SetRaidConsumableItemState(12662, "PRIMARY")
		assert.equals("My consumables", row(ns, 12662).section)
		assert.equals(5, row(ns, 12662).bags); assert.equals(9, row(ns, 12662).bank)
		assert.equals(0, ns.RaidConsumableSnapshot().total)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		ns.SetRaidConsumableItemState(12662, "OFF")
		assert.is_nil(row(ns, 12662))
		ns.SetRaidConsumableItemState(20520, "PRIMARY")
		assert.equals("My consumables", row(ns, 12662).section)
		assert.equals(5, row(ns, 12662).bags)
	end)

	it("keeps reagent states inventory-only and hides explicit Off through spell refresh", function()
		local world, ns = setup()
		world.env.UnitClass = function() return "Druid", "DRUID" end
		world.env.C_SpellBook = { IsSpellKnown = function(id) return id == 20748 end }
		world:add(17038, 2); world:refresh()
		assert.equals("Other consumables", row(ns, 17038).section)
		ns.SetRaidConsumableItemState(17038, "PRIMARY")
		assert.equals("My consumables", row(ns, 17038).section)
		assert.equals(0, ns.RaidConsumableSnapshot().total)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		ns.SetRaidConsumableItemState(17038, "SECONDARY")
		assert.equals("Other consumables", row(ns, 17038).section)
		ns.SetRaidConsumableItemState(17038, "OFF")
		world:event("SPELLS_CHANGED"); world:tick()
		assert.is_nil(row(ns, 17038))
		local visible = {}
		for _, id in ipairs(ns.RaidConsumableVisibleIDs()) do visible[id] = true end
		assert.is_true(visible[17038])
	end)

	it("replaces states only after valid preset confirmation without enabling consumption", function()
		local _, ns = setup({ raidConsumables = {
			enabled = false, clickToUse = false,
			itemStates = { [13511] = "OFF", [787] = "PRIMARY", [13444] = "OFF" },
		} })
		ns.RequestRaidConsumablePreset("DRUID:Restoration")
		assert.is_false(ns.ConfirmRaidConsumablePreset(false))
		assert.equals("OFF", ns.RaidConsumableItemState(13511))
		ns.RequestRaidConsumablePreset("DRUID:Restoration")
		ns.SetRaidConsumableItemState(787, "SECONDARY")
		assert.is_false(ns.ConfirmRaidConsumablePreset(true))
		assert.equals("OFF", ns.RaidConsumableItemState(13444))
		ns.RequestRaidConsumablePreset("DRUID:Restoration")
		assert.is_true(ns.ConfirmRaidConsumablePreset(true))
		assert.equals("PRIMARY", ns.RaidConsumableItemState(13511))
		assert.equals("SECONDARY", ns.RaidConsumableItemState(787))
		assert.equals("SECONDARY", ns.RaidConsumableItemState(13444))
		assert.is_false(ns.RaidConsumableSnapshot().enabled)
		assert.is_false(ns.RaidConsumableSnapshot().clickToUse)
	end)

	it("cancels a pending secure flask confirmation immediately on Secondary or Off", function()
		for _, value in ipairs({ "SECONDARY", "OFF" }) do
			local world, ns = setup(nil, true)
			world:add(13512, 2); world:goal("alchemy", 13512); world:refresh(); world:click()
			assert.is_true(world.named.DoctorsRaidConsumablesConfirmation:IsVisible())
			ns.SetRaidConsumableItemState(13512, value)
			assert.is_false(world.named.DoctorsRaidConsumablesConfirmation:IsVisible())
			assert.is_nil(world.named.DoctorsRaidConsumablesConfirm.attributes.type1)
			assert.is_nil(ns.RaidConsumableSnapshot().action)
			world:click("DoctorsRaidConsumablesConfirm")
			assert.is_nil(world.uses)
		end
	end)
end)

describe("Raid Consumables hover sections", function()
	it("keeps unchecked high-end elixirs below an empty personal selection", function()
		local world, ns = setup({ raidConsumables = {
			tracked = {}, cache = { bank = { [13452] = 8, [250351] = 7 } },
		} }, nil, nil, true)
		world.class = "DRUID"
		specialization(world, "Restoration", "HEALER")
		local before = world:refresh()
		local model = ns.RaidConsumableReadiness(false)
		local seen, mongoose, grizzly = {}
		for _, row in ipairs(model.rows) do
			assert.is_nil(seen[row.id]); seen[row.id] = true
			if row.id == 13452 then mongoose = row end
			if row.id == 250351 then grizzly = row end
		end
		for id in pairs(ns.RAID_ENDGAME_ELIXIRS) do assert.is_true(seen[id]) end
		assert.equals("Other consumables", mongoose.section); assert.equals("Other consumables", grizzly.section)
		assert.equals(0, mongoose.bags); assert.equals(8, mongoose.bank)
		assert.equals(0, grizzly.bags); assert.equals(7, grizzly.bank)
		assert.is_nil(seen[9187]); assert.is_nil(seen[9206]); assert.is_true(seen[9179])
		assert.is_true(seen[13933])
		assert.is_nil(seen[787]) -- No full low-level food catalogue.
		assert.same(before, ns.RaidConsumableSnapshot())
		assert.same({}, ns.InitializeRaidConsumables().tracked)
		assert.equals(0, before.total); assert.is_nil(before.action)
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip, false)
		assert.equals("My consumables", tip.lines[2].left)
		assert.equals("Other consumables", tip.lines[4].left)
		assert.is_true(tip.raidReadinessDivider:IsShown())
		for index, row in ipairs(model.rows) do
			if row.id == 13452 then
				assert.equals("|cffff00000|r", tip.raidReadinessRows[index].bags.text)
				assert.equals("[~8]", tip.raidReadinessRows[index].total.text)
			elseif row.id == 250351 then
				assert.equals("[~7]", tip.raidReadinessRows[index].total.text)
			end
		end
		world:add(13452, 3); world:add(13452, 8, 6); world:add(250351, 5, 6)
		world:event("BANKFRAME_OPENED"); world:tick()
		model = ns.RaidConsumableReadiness()
		for _, row in ipairs(model.rows) do
			if row.id == 13452 then assert.equals(3, row.bags); assert.equals(8, row.bank)
			elseif row.id == 250351 then assert.equals(0, row.bags); assert.equals(5, row.bank) end
		end
		assert.same({}, ns.InitializeRaidConsumables().tracked)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
	end)

	it("keeps checked weaker and overlapping elixirs above other stock and retains unchecked discoveries", function()
		local world, ns = setup({ raidConsumables = {
			tracked = { [9187] = true, [9206] = true, [9179] = true },
			discovered = { [9187] = true, [9206] = true },
			cache = { bank = { [9187] = 4, [9206] = 6 } },
		} }, nil, nil, true)
		world.class = "DRUID"
		specialization(world, "Restoration", "HEALER")
		world:add(9187, 2)
		local model = ns.RaidConsumableReadiness(true)
		local bottom, seen = false, {}
		for _, row in ipairs(model.rows) do
			assert.is_nil(seen[row.id]); seen[row.id] = true
			if row.section == "Other consumables" then bottom = true
			else assert.is_false(bottom) end
			if row.id == 9187 then
				assert.equals("My consumables", row.section)
				assert.equals(2, row.bags); assert.equals(4, row.bank)
			elseif row.id == 9206 or row.id == 9179 then
				assert.equals("My consumables", row.section)
			end
		end
		assert.is_true(seen[9187]); assert.is_true(seen[9206]); assert.is_true(seen[9179])
		assert.is_true(seen[13452]); assert.is_true(seen[250351])
		assert.same({ [9187] = true, [9206] = true, [9179] = true }, ns.InitializeRaidConsumables().tracked)
		ns.SetRaidConsumableTracked(9187, false); ns.SetRaidConsumableTracked(9206, false)
		local retained = {}
		for _, row in ipairs(ns.RaidConsumableReadiness(false).rows) do
			if row.id == 9187 or row.id == 9206 then
				retained[row.id] = true
				assert.equals("Other consumables", row.section)
			end
		end
		assert.same({ [9187] = true, [9206] = true }, retained)
		assert.equals(4, ns.RaidConsumableSnapshot().bank[9187])
	end)

	it("puts every checked healer item above unchecked recommendations including unsupported selections", function()
		local world, ns = setup({ raidConsumables = { tracked = {
			[9179] = true, [13511] = true, [13933] = true, [13444] = true,
			[20520] = true, [12662] = true, [250338] = true, [250347] = true,
			[250328] = true, [250337] = true, [999999] = true,
		} } })
		ns.CurrentRaidReagents = function() return { [17020] = true }, "Known" end
		world:add(9179, 7)
		local before = world:refresh()
		local model = ns.RaidConsumableReadiness(false)
		local seen = {}
		assert.equals(13511, model.rows[1].id)
		for _, row in ipairs(model.rows) do
			assert.is_nil(seen[row.id])
			seen[row.id] = true
			local checked = before.tracked[row.id] or row.id == 12662 and before.tracked[20520]
			assert.equals(checked and "My consumables" or "Other consumables", row.section)
			if row.id == 9179 then assert.equals(7, row.bags) end
		end
		assert.equals("Other consumables", model.rows[#model.rows].section)
		assert.is_true(seen[12662]); assert.is_nil(seen[20520])
		assert.is_true(seen[17020]); assert.is_true(seen[999999])
		assert.is_table(ns.RAID_CONSUMABLES[9179].classBuffOverlap)
		for _, row in ipairs(model.rows) do
			if row.id == 13452 or row.id == 250351 or row.id == 17020 then
				assert.equals("Other consumables", row.section)
			end
		end
		assert.same(before, ns.RaidConsumableSnapshot())
	end)

	it("preserves icons and independently colored three-column counts across native section headers", function()
		local world, ns = setup({ raidConsumables = {
			tracked = { [13511] = true, [9179] = true },
			cache = { bank = { [13511] = 0, [9179] = 35 } },
		} })
		world.stacks = { [13511] = 20, [9179] = 20 }
		world.cachedIcons = { [13511] = 133970, [9179] = 134721 }
		world:add(13511, 20); world:add(9179, 5)
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("My consumables", tip.lines[2].left)
		assert.equals("Other consumables", tip.lines[6].left)
		local divider = tip.raidReadinessDivider
		assert.is_true(divider:IsShown()); assert.is_false(divider.mouse)
		assert.equals(8, divider:GetHeight()); assert.equals(1, divider.line:GetHeight())
		assert.equals(tip.raidReadinessRows[1]:GetWidth(), divider:GetWidth())
		assert.equals(0, divider.spacer.alpha)
		assert.is_nil(divider.name); assert.is_nil(divider.bags); assert.is_nil(divider.total)
		local raid, other = tip.raidReadinessRows[1], tip.raidReadinessRows[2]
		assert.equals("|T133970:16:16|t |cff00ff00Item 13511|r", raid.name.text)
		assert.equals("|cff00ff0020|r", raid.bags.text)
		assert.equals("[~|cff00ff0020|r]", raid.total.text)
		assert.equals("|T134721:16:16|t |cff59ffffItem 9179|r", other.name.text)
		assert.equals("|cffb3b3005|r", other.bags.text)
		assert.equals("[~|cff59ffff40|r]", other.total.text)
		assert.equals(raid.name:GetLeft(), other.name:GetLeft())
		assert.equals(raid.bags:GetRight(), other.bags:GetRight())
		assert.equals(raid.total:GetRight(), other.total:GetRight())
		assert.is_true(raid:GetTop() > other:GetTop())
		assert.equals(16, raid:GetHeight()); assert.equals(16, other:GetHeight())
		local frames = #world.frames
		local lines = #tip.lines
		for _ = 1, 3 do ns.AddRaidConsumableTooltip(tip, false) end
		assert.equals(frames, #world.frames); assert.equals(lines, #tip.lines)
		tip:Show()
		ns.SetRaidConsumableTracked(9179, false)
		assert.equals("Other consumables", tip.lines[5].left)
		assert.is_true(other:IsShown())
		local moved
		for _, row in ipairs(tip.raidReadinessRows) do
			if row.name.text:find("Item 9179", 1, true) then moved = row end
		end
		assert.equals("|cffb3b3005|r", moved.bags.text)
		assert.equals("[~|cff59ffff40|r]", moved.total.text)
		assert.is_true(ns.InitializeRaidConsumables().tracked[13511])
		assert.is_nil(ns.InitializeRaidConsumables().tracked[9179])
		tip:ClearLines()
		assert.is_false(raid:IsShown())
		assert.equals(1, raid.spacer.alpha)
		assert.is_false(divider:IsShown()); assert.equals(1, divider.spacer.alpha)
	end)

	it("keeps Greater Intellect checked above the divider without a provider and updates reagent toggles", function()
		local world, ns = setup({ raidConsumables = { tracked = { [9179] = true } } })
		world.class = "WARRIOR"
		local model = ns.RaidConsumableReadiness()
		assert.equals("My consumables", model.rows[1].section)
		assert.equals(9179, model.rows[1].id)
		ns.CurrentRaidReagents = function() return { [17020] = true }, "Known" end
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("My consumables", tip.lines[2].left)
		tip:Show()
		assert.is_true(ns.SetRaidConsumableTracked(17020, true))
		local top = {}
		for _, row in ipairs(ns.RaidConsumableReadiness(false).rows) do
			if row.section == "My consumables" then top[row.id] = true end
		end
		assert.same({ [9179] = true, [17020] = true }, top)
		ns.SetRaidConsumableTracked(17020, false)
		ns.SetRaidConsumableTracked(9179, false)
		assert.equals("Other consumables", tip.lines[4].left)
		assert.is_true(tip.raidReadinessDivider:IsShown())
		for _, row in ipairs(ns.RaidConsumableReadiness(false).rows) do
			assert.equals("Other consumables", row.section)
		end
		local visible = {}
		for _, id in ipairs(ns.RaidConsumableVisibleIDs()) do visible[id] = true end
		assert.is_true(visible[17020])
	end)

	it("uses only confirmed healer preset checks on top and preserves category rank and complete unique inventory", function()
		local world, ns = setup(nil, nil, nil, true)
		specialization(world, "Restoration", "HEALER")
		assert.is_true(ns.RequestRaidConsumablePreset("DRUID:Restoration"))
		assert.is_true(ns.ConfirmRaidConsumablePreset(true))
		world:add(787, 2)
		local before = world:refresh()
		local model = ns.RaidConsumableReadiness(false)
		local seen, top, bottom, prior = {}, {}, false, 0
		local ranks = { flask = 1, elixir = 2, food = 3, alcohol = 4,
			potion = 5, rune = 6, utility = 7, weapon = 8, reagent = 9 }
		for _, row in ipairs(model.rows) do
			assert.is_nil(seen[row.id]); seen[row.id] = true
			if row.section == "My consumables" then
				assert.is_false(bottom)
				top[row.id] = true
			elseif not bottom then bottom, prior = true, 0 end
			assert.is_true(ranks[row.group] >= prior)
			prior = ranks[row.group]
		end
		assert.same(before.tracked, top)
		assert.equals(13511, model.rows[1].id)
		assert.is_nil(top[13452]); assert.is_nil(top[250351])
		assert.is_true(seen[787]); assert.is_true(seen[13452]); assert.is_true(seen[250351])
		for _, id in ipairs(ns.RaidConsumableVisibleIDs()) do
			local item = ns.RAID_CONSUMABLES[id]
			local base = item.equivalent or (id == 20520 and 12662 or id)
			assert.is_true(seen[base])
		end
		assert.same(before, ns.RaidConsumableSnapshot())
		assert.is_false(before.enabled); assert.is_nil(before.action)
	end)
end)

describe("Raid Consumables goals and character cache", function()
	it("keeps out-of-stock and bank-only goals in the denominator, with real 0 and 100", function()
		local world, ns = setup()
		world:goal("flask", 13512)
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

	it("separates flask and elixir goals and permits unchecking any item", function()
		local world, ns = setup()
		world:goal("flask", 13512)
		world:goal("food", 13932)
		world:goal("elixir:17538", 13452)
		local config = ns.InitializeRaidConsumables()
		assert.is_nil(config.goals)
		assert.is_true(config.tracked[13512])
		assert.equals(3, world:refresh().total)
		world.auras[17628] = { spellId = 17628, expirationTime = 0 }
		world:add(13452, 2)
		local state = world:refresh()
		assert.equals(33, state.percent); assert.equals(13452, state.action.id)
		assert.is_true(ns.SetRaidConsumableTracked(13452, false))
		assert.is_true(ns.SetRaidConsumableTracked(13512, false))
		state = world:refresh()
		assert.equals(1, state.total); assert.equals(0, state.percent)
		assert.is_nil(config.tracked[13452]); assert.is_nil(config.tracked[13512])
	end)

	it("uses deterministic checked alternatives without requiring incompatible effects or hidden items", function()
		local world, ns = setup()
		world:add(13512, 2); world:add(13452, 3); world:add(13510, 4)
		world:goal("flask", 13512); world:goal("elixir:17538", 13452)
		local state = world:refresh()
		assert.equals(2, state.total); assert.equals(13452, state.action.id)
		assert.equals(0, state.percent); assert.equals(4, state.bags[13510])
		ns.SetRaidConsumableTracked(13452, false)
		assert.equals(13512, world:refresh().action.id)
		world.auras[17538] = { spellId = 17538, expirationTime = 0 }
		assert.equals(0, world:refresh().percent)
		world.auras[17628] = { spellId = 17628, expirationTime = 0 }
		assert.equals(100, world:refresh().percent)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
	end)

	it("treats different food buffs as alternatives and fails closed for every unknown checked aura", function()
		local world, ns = setup()
		world:goal("food", 13932)
		local other
		for id, item in pairs(ns.RAID_CONSUMABLES) do
			if item.goal == "food" and item.aura ~= ns.RAID_CONSUMABLES[13932].aura then other = id; break end
		end
		assert.is_truthy(other)
		ns.SetRaidConsumableTracked(other, true)
		world:add(other, 2)
		assert.equals(1, world:refresh().total)
		assert.equals(other, ns.RaidConsumableSnapshot().action.id)
		world.env.C_UnitAuras.GetPlayerAuraBySpellID = function(spell)
			if spell == ns.RAID_CONSUMABLES[other].aura then error("restricted") end
			return world.auras[spell]
		end
		assert.equals(1, world:refresh().unknown)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		world.auras[1249519] = { spellId = 1249519, expirationTime = 0 }
		world:goal("alcohol", 21151); world:add(21151, 2)
		assert.is_nil(world:refresh().percent)
		assert.equals(1, ns.RaidConsumableSnapshot().unknown)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
	end)

	it("migrates only valid legacy selections once and never restores an unchecked goal after reload", function()
		local saved = { raidConsumables = { enabled = true,
			tracked = { [787] = true, [13444] = true, [13511] = false, [999999] = true },
			goals = { alchemy = 13512, food = 13932, alcohol = 13444, weapon = 12404 },
			cache = { bank = { [13512] = 7 }, bankAt = 123 } } }
		local world, ns = setup(saved)
		local config = ns.InitializeRaidConsumables()
		for _, id in ipairs({ 787, 13444, 13512, 13932, 999999 }) do assert.is_true(config.tracked[id]) end
		for _, id in ipairs({ 13511, 12404 }) do assert.is_nil(config.tracked[id]) end
		assert.is_nil(config.goals); assert.equals(2, config.checklistVersion)
		assert.equals(2, world:refresh().total)
		assert.is_true(ns.SetRaidConsumableTracked(13512, false))
		-- Stale legacy data must not override the versioned checklist.
		config.goals = { alchemy = 13512 }
		local reload, nextNS = setup(saved)
		assert.is_nil(nextNS.InitializeRaidConsumables().tracked[13512])
		assert.equals(1, reload:refresh().total)
		assert.equals(7, nextNS.InitializeRaidConsumables().cache.bank[13512])
	end)

	it("shows only curated choices initially and retains supported bag discoveries, even unchecked across reload", function()
		local world, ns = setup()
		local visible = {}
		for _, id in ipairs(ns.RaidConsumableVisibleIDs()) do visible[id] = true end
		assert.is_true(visible[250071]); assert.is_true(visible[20750])
		assert.is_nil(visible[787]); assert.is_nil(visible[17020])
		assert.is_nil(ns.RAID_CONSUMABLES[223913]); assert.is_nil(ns.RAID_CONSUMABLES[223912])
		world:add(787, 3); world:add(999123, 5)
		world:refresh()
		assert.is_true(ns.InitializeRaidConsumables().discovered[787])
		assert.is_nil(ns.InitializeRaidConsumables().discovered[999123])
		ns.SetRaidConsumableTracked(787, true)
		assert.equals(3, ns.RaidConsumableSnapshot().bags[787])
		ns.SetRaidConsumableTracked(787, false)
		local saved = world.env.DoctorsTitanExtensionsCharacterDB
		local reload, nextNS = setup(saved)
		assert.is_true(nextNS.InitializeRaidConsumables().discovered[787])
		assert.is_nil(nextNS.InitializeRaidConsumables().tracked[787])
		assert.equals(0, reload:refresh().bags[787])
		local found
		for _, id in ipairs(nextNS.RaidConsumableVisibleIDs()) do if id == 787 then found = true end end
		assert.is_true(found)
		local _, other = setup()
		assert.is_nil(other.InitializeRaidConsumables().discovered[787])
	end)

	it("keeps readable native quantities independent of another item's incomplete metadata", function()
		local world, ns = setup()
		world:add(787, 3); world:add(13512, 2)
		world.items[13512].count = nil
		world:refresh()
		assert.is_true(ns.InitializeRaidConsumables().discovered[787])
		world.items[13512].count = 2
		world:refresh()
		assert.equals(3, ns.RaidConsumableSnapshot().bags[787])
		world.items[787].count = nil
		world:refresh()
		assert.is_nil(ns.RaidConsumableSnapshot().bags[787])
		assert.equals(3, ns.InitializeRaidConsumables().cache.bags[787])
	end)

	it("retains old cached choices and unsupported selected legacy items without inferring effects", function()
		local world, ns = setup({ raidConsumables = { checklistVersion = 1,
			tracked = { [999123] = true, [13932] = true },
			cache = { bags = { [787] = 3 }, bank = { [999123] = 7 } } } })
		local state = world:refresh()
		assert.is_true(state.discovered[787])
		assert.is_true(state.tracked[13932]); assert.is_true(state.tracked[999123])
		assert.equals(7, state.bank[999123])
		assert.is_truthy(state.inventoryOnly[999123]); assert.equals(1, state.total)
		assert.is_true(ns.SetRaidConsumableTracked(999123, false))
		assert.is_nil(ns.RaidConsumableSnapshot().tracked[999123])
	end)

	it("shares verified new-food grant chains and leaves class-buff-overlapping elixirs inventory only", function()
		local world, ns = setup()
		for _, id in ipairs({ 250068, 250081, 250066, 250067, 250337, 250338, 250328 }) do
			ns.SetRaidConsumableTracked(id, true)
		end
		local state = world:refresh()
		assert.equals(1, state.total)
		for _, id in ipairs({ 250337, 250338, 250328 }) do assert.is_truthy(state.inventoryOnly[id]) end
		world.auras[1248406] = { spellId = 1248406, expirationTime = 0 }
		assert.equals(100, world:refresh().percent)
		ns.SetRaidConsumableTracked(250068, false); ns.SetRaidConsumableTracked(250081, false)
		world.auras[1248421] = { spellId = 1248421, expirationTime = 0 }
		assert.equals(100, world:refresh().percent)
	end)

	it("confirms replacement only, preserves quantities and enable flag, cancels and remains editable", function()
		local world, ns = setup({ raidConsumables = { enabled = false, checklistVersion = 1,
			tracked = { [787] = true }, cache = { bank = { [787] = 9 }, bankAt = 123 } } })
		world:add(787, 3)
		world:refresh()
		local key = "WARRIOR:Fury"
		assert.is_true(ns.RequestRaidConsumablePreset(key))
		assert.is_true(ns.InitializeRaidConsumables().tracked[787])
		assert.is_false(ns.ConfirmRaidConsumablePreset(false))
		assert.is_true(ns.InitializeRaidConsumables().tracked[787])
		ns.RequestRaidConsumablePreset(key)
		world.named.DoctorsRaidConsumablesPreset1:Click()
		local state = ns.RaidConsumableSnapshot()
		assert.is_false(state.enabled); assert.is_nil(state.tracked[787])
		for _, id in ipairs({ 250351, 250071, 21151 }) do assert.is_true(state.tracked[id]) end
		assert.is_nil(state.tracked[13452]); assert.is_nil(state.tracked[274275])
		assert.equals(3, state.bags[787]); assert.equals(9, state.bank[787])
		assert.is_true(state.discovered[787])
		assert.is_false(world.named.DoctorsRaidConsumablesPresetConfirmation:IsVisible())
		ns.SetRaidConsumableTracked(250351, false)
		assert.is_nil(ns.RaidConsumableSnapshot().tracked[250351])
		local _, nextNS = setup(world.env.DoctorsTitanExtensionsCharacterDB)
		assert.is_nil(nextNS.InitializeRaidConsumables().tracked[250351])
		assert.equals(key, nextNS.InitializeRaidConsumables().preset)
	end)

	it("invalidates preset confirmation on edits and combat, without touching selections", function()
		local world, ns = setup()
		assert.is_false(ns.RequestRaidConsumablePreset("BAD"))
		ns.RequestRaidConsumablePreset("WARRIOR:Fury")
		ns.SetRaidConsumableTracked(13444, true)
		assert.is_false(ns.ConfirmRaidConsumablePreset(true))
		assert.is_true(ns.InitializeRaidConsumables().tracked[13444])
		ns.RequestRaidConsumablePreset("WARRIOR:Protection")
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED")
		assert.is_false(ns.ConfirmRaidConsumablePreset(true))
		assert.is_false(ns.RequestRaidConsumablePreset("WARRIOR:Fury"))
		assert.is_true(ns.InitializeRaidConsumables().tracked[13444])
	end)

	it("has conservative core-only recommendations for all nine classes and distinct spec / school variants", function()
		local _, ns = setup()
		local classes, cores = {}, {}
		for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS) do
			classes[preset.class] = true
			assert.is_true(ns.RequestRaidConsumablePreset(preset.key))
			assert.is_true(ns.ConfirmRaidConsumablePreset(true))
			local state = ns.RaidConsumableSnapshot()
			local expected = {}
			for _, id in ipairs(preset.core) do expected[id] = true end
			assert.same(expected, state.tracked)
			assert.same({}, state.inventoryOnly)
			assert.is_nil(state.action)
			cores[preset.key] = expected
		end
		local count = 0
		for _ in pairs(classes) do count = count + 1 end
		assert.equals(9, count)
		assert.is_true(cores["WARRIOR:Fury"][250351])
		assert.is_true(cores["WARRIOR:Protection"][250329])
		assert.is_nil(cores["WARRIOR:Protection"][250351])
		assert.is_true(cores["WARLOCK:Destruction (Shadow)"][9264])
		assert.is_nil(cores["WARLOCK:Destruction (Fire)"][9264])
		assert.is_nil(cores["WARLOCK:Demonology"][9264])
		local mage = {}
		for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS) do
			if preset.class == "MAGE" then mage[preset.spec] = preset.optional end
		end
		local function has(list, id)
			for _, value in ipairs(list) do if value == id then return true end end
			return false
		end
		assert.is_true(has(mage.Fire, 6373)); assert.is_false(has(mage.Fire, 21546))
		assert.is_true(has(mage.Frost, 17708)); assert.is_false(has(mage.Arcane, 6373))
	end)

	it("counts separate flask and safe elixir goals but pauses overlapping and unverified combinations", function()
		local world, ns = setup()
		for _, id in ipairs({ 13510, 250335, 13445, 250068 }) do ns.SetRaidConsumableTracked(id, true) end
		ns.SetRaidConsumableEnabled(true)
		ns.SetRaidConsumableClickToUse(true)
		world:add(250335, 2)
		assert.equals(4, world:refresh().total)
		assert.equals(250335, ns.RaidConsumableSnapshot().action.id)
		world.auras[17626] = { spellId = 17626, expirationTime = 0 }
		assert.equals(25, world:refresh().percent)
		ns.SetRaidConsumableTracked(250329, true)
		local state = world:refresh()
		assert.equals(2, state.total)
		for _, id in ipairs({ 250329, 250335, 13445 }) do assert.is_truthy(state.inventoryOnly[id]) end
		assert.is_nil(state.action)
		ns.SetRaidConsumableTracked(250351, true)
		ns.SetRaidConsumableTracked(13452, true)
		state = world:refresh()
		assert.equals(2, state.total)
		assert.is_truthy(state.inventoryOnly[250351]); assert.is_truthy(state.inventoryOnly[13452])
		ns.SetRaidConsumableTracked(13452, false)
		ns.SetRaidConsumableTracked(12451, true)
		assert.is_truthy(world:refresh().inventoryOnly[250351])
		ns.SetRaidConsumableTracked(249876, true)
		ns.SetRaidConsumableTracked(12217, true)
		ns.SetRaidConsumableTracked(20749, true)
		state = world:refresh()
		for _, id in ipairs({ 249876, 12217, 20749 }) do assert.is_truthy(state.inventoryOnly[id]) end
		assert.equals(2, state.total); assert.is_nil(state.action)
	end)

	it("uses exact Natural Swiftness spell ID despite the misleading aura name", function()
		local world, ns = setup()
		ns.SetRaidConsumableTracked(274276, true)
		world.auras[1293740] = { spellId = 1293740, name = "Flask of Natural Swiftness", expirationTime = 0 }
		assert.equals(0, world:refresh().percent)
		world.auras[1293743] = { spellId = 1293743, name = "Flask of Natural Accuracy", expirationTime = 0 }
		assert.equals(100, world:refresh().percent)
	end)

	it("counts verified account-bound equivalents as one aura goal with distinct item quantities", function()
		local world, ns = setup()
		world:add(13928, 2); world:add(287974, 3); world:add(287980, 5)
		for _, id in ipairs({ 13928, 287974, 287980 }) do ns.SetRaidConsumableTracked(id, true) end
		local state = world:refresh()
		assert.equals(1, state.total); assert.equals(2, state.bags[13928]); assert.equals(3, state.bags[287974])
		assert.equals(5, state.bags[287980]); assert.is_truthy(state.inventoryOnly[287980])
		world.auras[1249523] = { spellId = 1249523, expirationTime = 0 }
		assert.equals(100, world:refresh().percent)
	end)

	it("routes existing right-click entry points straight to the dedicated tab without a menu", function()
		local world, ns = setup()
		local selected
		ns.OpenSettingsTab = function(key) selected = key end
		world.env.MenuUtil = { CreateContextMenu = function() error("No consumables menu") end }
		ns.ShowRaidConsumableMenu({})
		assert.equals("raidConsumables", selected)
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
			assert.is_nil(state.bank[13512]); assert.equals(123, state.bankAt)
			assert.is_false(state.bankFresh)
		end
		assert.equals(9, ns.InitializeRaidConsumables().cache.bank[13512])
	end)

	it("replaces previously seen bank contents with real empty counts only after a complete accessible scan", function()
		local world = setup({ raidConsumables = { tracked = { [13512] = true },
			cache = { bank = { [13512] = 9 }, bankAt = 123 } } })
		world.bags[6] = { 17020 }; world.bankCounts[17020] = 1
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
			if mode == "partial" then assert.is_nil(state.bags[13512])
			else assert.equals(2, state.bags[13512]) end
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

end)

describe("Raid Consumables read-only readiness hover", function()
	local function rumRow(tip)
		for _, row in ipairs(tip.raidReadinessRows) do
			if row.name.text:find("Rumsey Rum Black Label", 1, true) then return row end
		end
		error("Rumsey readiness row missing")
	end

		local function regularBank(world)
			local env = world.env
			env.C_Item.GetItemInfo = function() return nil end
			env.Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4,
				ReagentBag = 5, Bank = -1, BankBag_1 = 6, BankBag_2 = 7, AccountBankTab_1 = 15 }
			env.NUM_BANKBAGSLOTS, env.NUM_BAG_SLOTS = 2, 5
			env.C_Bank = nil
			world.characterBank = { [-1] = {}, [6] = {}, [7] = {} }
			local slots, id, info, present = env.C_Container.GetContainerNumSlots,
				env.C_Container.GetContainerItemID, env.C_Container.GetContainerItemInfo,
				env.C_Container.HasContainerItem
			env.C_Container.GetContainerNumSlots = function(bag)
				if world.characterBank[bag] then
					if world.bankIncomplete and bag == 7 then return nil end
					return bag == -1 and 28 or 8
				end
				return slots(bag)
			end
			env.C_Container.GetContainerItemID = function(bag, slot)
				if world.characterBank[bag] then
					local item = world.characterBank[bag][slot]
					return item and item.id
				end
				return id(bag, slot)
			end
			env.C_Container.GetContainerItemInfo = function(bag, slot)
				if world.characterBank[bag] then
					local item = world.characterBank[bag][slot]
					return item and { itemID = item.id, stackCount = item.count, isLocked = false }
				end
				return info(bag, slot)
			end
			env.C_Container.HasContainerItem = function(bag, slot)
				if world.characterBank[bag] then return world.characterBank[bag][slot] ~= nil end
				return present(bag, slot)
			end
			env.C_Item.GetItemCount = function(itemID, includeBank, includeUses, includeReagentBank, includeAccountBank)
				assert.is_false(includeUses); assert.is_false(includeReagentBank); assert.is_false(includeAccountBank)
				local count = 0
				for bag, contents in pairs(world.bags) do
					if bag >= 0 and bag <= 5 then
						for _, item in ipairs(contents) do
							if item == itemID then
								local amount = world.items[itemID] and world.items[itemID].count
								if amount == nil then return nil end
								count = count + amount
							end
						end
					end
				end
				if includeBank then
					for _, contents in pairs(world.characterBank) do
						for _, item in ipairs(contents) do
							if item.id == itemID then count = count + item.count end
						end
					end
				end
				return count
			end
		end

		it("refreshes a regular character bank deposit from zero on an open off broker tooltip", function()
			local world, ns = setup({ raidConsumables = { tracked = { [21151] = true, [13512] = true },
				cache = { bank = { [21151] = 0, [13512] = 6 } } } }, true)
			regularBank(world)
			world.env.DoctorsTitanExtensionsDB = { enabled = false }
			world.env.Enum.BagIndex.BankBag_1 = 9
			world.characterBank[6] = { { id = 13512, count = 6 } }
			world:event("BANKFRAME_OPENED"); world:tick()
			local tip = tooltip(world)
			world.objects.DoctorsRaidConsumables.OnTooltipShow(tip); tip:Show()
			assert.equals("[|cffff00000|r]", rumRow(tip).total.text)
			world.characterBank[-1] = { { id = 21151, count = 10 }, { id = 21151, count = 7 } }
			world:event("BAG_UPDATE", -1); world:event("PLAYERBANKSLOTS_CHANGED", 1); world:tick()
			assert.equals("0", rumRow(tip).bags.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
			assert.equals("[17]", rumRow(tip).total.text)
			assert.equals(6, ns.RaidConsumableSnapshot().bank[13512])
			assert.is_true(ns.RaidConsumableSnapshot().bankFresh)
			assert.equals("off", world.objects.DoctorsRaidConsumables.text)
			assert.is_nil(ns.RaidConsumableSnapshot().action)
			local reads, bankReads, read = 0, 0, world.env.C_Container.GetContainerItemID
			world.env.C_Container.GetContainerItemID = function(bag, slot)
				reads = reads + 1
				if world.characterBank[bag] then bankReads = bankReads + 1 end
				return read(bag, slot)
			end
			for _ = 1, 5 do world:tick(0.2) end
			assert.equals(0, reads)
			world:event("UNIT_AURA", "player"); world:tick()
			assert.equals(0, bankReads)
		end)

		it("preserves character totals when moving bags to bank and updates withdrawals and reopen", function()
			local world, ns = setup({ raidConsumables = { tracked = { [21151] = true } } }, true)
			regularBank(world)
			world:add(21151, 7)
			world.characterBank[-1] = { { id = 21151, count = 10 } }
			world:event("BANKFRAME_OPENED"); world:tick()
			local tip = tooltip(world)
			world.objects.DoctorsRaidConsumables.OnTooltipShow(tip); tip:Show()
			assert.equals("[17]", rumRow(tip).total.text)
			world.bags[0], world.items = {}, {}
			world.characterBank[7] = { { id = 21151, count = 7 } }
			world:event("BAG_UPDATE", 0); world:tick()
			assert.equals(17, ns.RaidConsumableSnapshot().bank[21151])
			assert.equals("[17]", rumRow(tip).total.text)
			world.characterBank[7] = {}
			world:add(21151, 7)
			world:event("PLAYERBANKSLOTS_CHANGED"); world:tick()
			assert.equals(10, ns.RaidConsumableSnapshot().bank[21151])
			assert.equals("[17]", rumRow(tip).total.text)
			world:event("BANKFRAME_CLOSED"); world:tick()
			world.characterBank[-1] = { { id = 21151, count = 8 } }
			world:event("BANKFRAME_OPENED"); world:tick()
			assert.equals(8, ns.RaidConsumableSnapshot().bank[21151])
			assert.equals("[15]", rumRow(tip).total.text)
		end)

		it("retains regular bank counts across close reload and unread containers without querying closed bank", function()
			local world, ns = setup({ raidConsumables = { tracked = { [21151] = true } } })
			regularBank(world)
			world.characterBank[-1] = { { id = 21151, count = 10 }, { id = 21151, count = 7 } }
			world:event("BANKFRAME_OPENED"); world:tick()
			assert.equals(17, ns.RaidConsumableSnapshot().bank[21151])
			world.bankIncomplete = true
			world.characterBank[-1] = {}
			world:event("PLAYERBANKSLOTS_CHANGED"); world:tick()
			assert.is_nil(ns.RaidConsumableSnapshot().bank[21151])
			assert.is_false(ns.RaidConsumableSnapshot().bankFresh)
			world:event("BANKFRAME_CLOSED"); world:tick()
			local reload, nextNS = setup(world.env.DoctorsTitanExtensionsCharacterDB)
			local read = reload.env.C_Container.GetContainerNumSlots
			reload.env.C_Container.GetContainerNumSlots = function(bag)
				assert.is_true(bag >= 0 and bag <= 5, "Never read a closed bank")
				return read(bag)
			end
			reload:event("PLAYERBANKSLOTS_CHANGED"); reload:tick()
			assert.equals(17, nextNS.RaidConsumableSnapshot(true).bank[21151])
			assert.is_false(nextNS.RaidConsumableSnapshot().bankFresh)
		end)

		it("counts a newly tracked bank-only item while off without account bank pooling", function()
			local world, ns = setup({}, true)
			regularBank(world)
			world.characterBank[6] = { { id = 21151, count = 10 }, { id = 21151, count = 7 } }
			world:add(21151, 90, 15)
			world:event("BANKFRAME_OPENED"); world:tick()
			assert.is_true(ns.SetRaidConsumableTracked(21151, true))
			local tip = tooltip(world)
			world.objects.DoctorsRaidConsumables.OnTooltipShow(tip)
			assert.equals("[17]", rumRow(tip).total.text)
			assert.is_false(ns.RaidConsumableSnapshot().enabled)
		end)

		it("does not publish a known bank zero when native includeBank contradicts a complete tab scan", function()
			local world, ns = setup({ raidConsumables = { tracked = { [21151] = true },
				cache = { bank = { [21151] = 17, [13512] = 6 } } } })
			world:add(13512, 8, 6)
			local count = world.env.C_Item.GetItemCount
			world.env.C_Item.GetItemCount = function(id, includeBank, ...)
				if id == 21151 then return includeBank and 17 or 0 end
				return count(id, includeBank, ...)
			end
			world:event("BANKFRAME_OPENED"); world:tick()
			assert.equals(17, ns.RaidConsumableSnapshot().bank[21151])
			assert.equals(8, ns.RaidConsumableSnapshot().bank[13512])
			assert.is_true(ns.RaidConsumableSnapshot().bankFresh)
			ns.InitializeRaidConsumables().cache.bank[21151] = 0
			world:event("PLAYERBANKSLOTS_CHANGED"); world:tick()
			assert.equals(17, ns.RaidConsumableSnapshot().bank[21151])
		end)

		it("retains individual bank quantities for restricted native counts without blocking other item updates", function()
			local world, ns = setup({ raidConsumables = { tracked = { [21151] = true },
				cache = { bank = { [21151] = 17 } } } })
			world:add(13512, 8, 6)
			local count = world.env.C_Item.GetItemCount
			world.env.C_Item.GetItemCount = function(id, ...)
				if id == 21151 then error("restricted") end
				return count(id, ...)
			end
			world:event("BANKFRAME_OPENED"); world:tick()
			assert.is_nil(ns.RaidConsumableSnapshot().bank[21151])
			assert.equals(17, ns.InitializeRaidConsumables().cache.bank[21151])
			assert.equals(8, ns.RaidConsumableSnapshot().bank[13512])
			assert.is_false(ns.RaidConsumableSnapshot().bankFresh)
		end)

	it("waits for regular bank slots to load and never clears other cached items on partial stack reads", function()
		local world, ns = setup({ raidConsumables = { tracked = { [21151] = true },
			cache = { bank = { [13512] = 6 } } } })
		regularBank(world)
		local slots = world.env.C_Container.GetContainerNumSlots
		world.env.C_Container.GetContainerNumSlots = function(bag)
			if bag == -1 then return 0 end
			return slots(bag)
		end
		world:event("BANKFRAME_OPENED"); world:tick()
		assert.is_nil(ns.RaidConsumableSnapshot().bank[21151])
		assert.is_nil(ns.RaidConsumableSnapshot().bank[13512])
		assert.equals(6, ns.InitializeRaidConsumables().cache.bank[13512])
		assert.is_false(ns.RaidConsumableSnapshot().bankFresh)
		world.env.C_Container.GetContainerNumSlots = slots
		world.characterBank[-1] = { { id = 21151, count = 10 }, { id = 21151, count = 7 } }
		world.characterBank[6] = { { id = 13512, count = 6 } }
		world:event("BAG_UPDATE", -1); world:tick()
		assert.equals(17, ns.RaidConsumableSnapshot().bank[21151])
		local info = world.env.C_Container.GetContainerItemInfo
		world.env.C_Container.GetContainerItemInfo = function(bag, slot)
			if bag == 6 then return { itemID = 13512 } end
			return info(bag, slot)
		end
		world.characterBank[-1] = {}
		world:event("PLAYERBANKSLOTS_CHANGED"); world:tick()
		assert.is_nil(ns.RaidConsumableSnapshot().bank[21151])
		assert.equals(6, ns.RaidConsumableSnapshot().bank[13512])
		assert.is_false(ns.RaidConsumableSnapshot().bankFresh)
	end)

	it("rejects purchased tab metadata pointing at account-bank containers", function()
		local world, ns = setup({ raidConsumables = { tracked = { [21151] = true },
			cache = { bank = { [21151] = 17 } } } })
		world.env.Enum.BagIndex = { CharacterBankTab_1 = 6, AccountBankTab_1 = 15 }
		world.tabs = { { ID = 15 } }
		world:add(21151, 90, 15)
		world:event("BANKFRAME_OPENED"); world:tick()
		assert.is_nil(ns.RaidConsumableSnapshot().bank[21151])
		assert.equals(17, ns.InitializeRaidConsumables().cache.bank[21151])
		assert.is_false(ns.RaidConsumableSnapshot().bankFresh)
	end)

	it("keeps secure broker hover fresh without rescanning 192 slots on idle ticks", function()
		local world, ns = setup({ raidConsumables = {
			enabled = true, clickToUse = true, tracked = { [21151] = true },
			cache = { bank = { [21151] = 7 } },
		} }, true)
		world.env.DoctorsTitanExtensionsDB = { enabled = false }
		world.env.C_Item.GetItemInfo = function() return nil end
		world.env.C_Container.GetContainerNumSlots = function() return 32 end
		local reads, read = 0, world.env.C_Container.GetContainerItemID
		world.env.C_Container.GetContainerItemID = function(...)
			reads = reads + 1
			return read(...)
		end
		world:add(21151, 10, 0); world:add(21151, 10, 4)
		local tip = tooltip(world)
		world.env.GameTooltip = tip
		local overlay = world.named.DoctorsRaidConsumablesTitanClick
		overlay:Fire("OnEnter")
		assert.equals(192, reads)
		assert.equals("20", rumRow(tip).bags.text)
		assert.equals("[~27]", rumRow(tip).total.text)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		reads = 0
		world.auras[25804] = { spellId = 25804, expirationTime = 50 }
		for _ = 1, 5 do world:tick(0.2) end
		assert.equals(0, reads)
		assert.equals("100% buffed", world.objects.DoctorsRaidConsumables.text)
		overlay:Fire("OnLeave")
		world.items[21151].count = 5
		overlay:Fire("OnEnter", false)
		assert.equals(192, reads)
		assert.equals("10", rumRow(tip).bags.text)
		assert.equals("[~17]", rumRow(tip).total.text)
		reads = 0
		world.items[21151].count = 10
		world:event("BAG_UPDATE", 0); world:tick(0.2)
		assert.equals(192, reads)
		assert.equals("20", rumRow(tip).bags.text)
		assert.equals("[~27]", rumRow(tip).total.text)
		reads = 0
		world.items[21151].count = 4
		world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
		assert.equals(192, reads)
		assert.equals("8", rumRow(tip).bags.text)
		assert.equals("[~15]", rumRow(tip).total.text)
		reads = 0
		for _ = 1, 5 do world:tick(0.2) end
		assert.equals(0, reads)
	end)

	it("keeps unread secure hover counts unknown until complete bag events arrive", function()
		local world, ns = setup({ raidConsumables = {
			enabled = true, clickToUse = true, tracked = { [21151] = true },
		} }, true, function(initial)
			initial:add(21151, 4)
			initial.env.C_Item.GetItemInfo = function() return nil end
			initial.items[21151].count = nil
		end)
		local tip = tooltip(world)
		world.env.GameTooltip = tip
		local overlay = world.named.DoctorsRaidConsumablesTitanClick
		overlay:Fire("OnEnter", false)
		assert.equals("?", rumRow(tip).bags.text)
		assert.equals("[?]", rumRow(tip).total.text)
		assert.is_false(ns.RaidConsumableSnapshot().bagFresh)
		local reads, read = 0, world.env.C_Container.GetContainerItemID
		world.env.C_Container.GetContainerItemID = function(...)
			reads = reads + 1
			return read(...)
		end
		for _ = 1, 5 do world:tick(0.2) end
		assert.equals(0, reads)
		assert.equals("?", rumRow(tip).bags.text)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		world.items[21151].count = 4
		world:event("ITEM_DATA_LOAD_RESULT", 21151, true); world:tick(0.2)
		assert.equals(16, reads)
		assert.equals("4", rumRow(tip).bags.text)
		assert.is_true(ns.RaidConsumableSnapshot().bagFresh)
		world.items[21151].count = nil
		world:event("BAG_UPDATE_DELAYED"); world:tick(0.2)
		assert.equals("?", rumRow(tip).bags.text)
		assert.is_false(ns.RaidConsumableSnapshot().bagFresh)
		reads = 0
		for _ = 1, 5 do world:tick(0.2) end
		assert.equals(0, reads)
		assert.equals("?", rumRow(tip).bags.text)
	end)

	it("redraws accessible bank events from the single refreshed scan on an off broker hover", function()
		local world, ns = setup({ raidConsumables = { tracked = { [21151] = true } } }, true)
		world:add(21151, 2); world:add(21151, 3, 6)
		world.env.C_Item.GetItemInfo = function() return nil end
		world:event("BANKFRAME_OPENED"); world:tick(0.2)
		local tip = tooltip(world)
		world.objects.DoctorsRaidConsumables.OnTooltipShow(tip)
		tip:Show()
		assert.equals("2", rumRow(tip).bags.text)
		assert.equals("[5]", rumRow(tip).total.text)
		local reads, read = 0, world.env.C_Container.GetContainerItemID
		world.env.C_Container.GetContainerItemID = function(...)
			reads = reads + 1
			return read(...)
		end
		world.bankCounts[21151] = 8
		world:event("PLAYERBANKSLOTS_CHANGED"); world:tick(0.2)
		assert.equals(17, reads)
		assert.equals("2", rumRow(tip).bags.text)
		assert.equals("[10]", rumRow(tip).total.text)
		assert.is_true(ns.RaidConsumableSnapshot().bankFresh)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		reads = 0
		for _ = 1, 5 do world:tick(0.2) end
		assert.equals(0, reads)
	end)

	it("requeries two acquired rum stacks on native broker hover even with both plugins off", function()
		local world, ns = setup({ raidConsumables = {
			tracked = { [21151] = true }, cache = { bank = { [21151] = 7 } },
		} }, true)
		world.env.DoctorsTitanExtensionsDB = { enabled = false }
		world.env.C_Item.GetItemInfo = function() return nil end
		local tip = tooltip(world)
		local broker = world.objects.DoctorsRaidConsumables
		broker.OnTooltipShow(tip)
		assert.equals("|cffff00000|r", rumRow(tip).bags.text)
		world:add(21151, 10, 0); world:add(21151, 10, 4)
		broker.OnTooltipShow(tip)
		assert.equals("20", rumRow(tip).bags.text)
		assert.equals("[~27]", rumRow(tip).total.text)
		assert.equals("off", broker.text)
		assert.is_false(ns.RaidConsumableSnapshot().enabled)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		assert.is_true(ns.InitializeRaidConsumables().tracked[21151])
		assert.is_nil(world.named.DoctorsRaidConsumablesTitanClick)
	end)

	it("refreshes an already open off broker tooltip on BAG_UPDATE without guessing an unread bank", function()
		local world, ns = setup({ raidConsumables = { tracked = { [21151] = true } } }, true)
		world.env.C_Item.GetItemInfo = function() return nil end
		local tip = tooltip(world)
		world.objects.DoctorsRaidConsumables.OnTooltipShow(tip)
		tip:Show()
		world:add(21151, 10); world:add(21151, 10)
		world:event("BAG_UPDATE", 0); world:tick()
		assert.equals("20", rumRow(tip).bags.text)
		assert.equals("[?]", rumRow(tip).total.text)
		assert.is_nil(ns.RaidConsumableSnapshot().bank[21151])
		assert.is_nil(world.named.DoctorsRaidConsumablesTitanClick)
	end)

	it("reads the Forever carried enum including reagent bag without treating character or account bank as bags", function()
		local world, ns = setup({ raidConsumables = {
			tracked = { [21151] = true }, cache = { bank = { [21151] = 5 } },
		} }, true)
		world.env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = nil
		world.env.Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3,
			Bag_4 = 4, ReagentBag = 5, CharacterBankTab_1 = 6, AccountBankTab_1 = 15 }
		world:add(21151, 10, 4); world:add(21151, 10, 5)
		world:add(21151, 90, 6); world:add(21151, 90, 15)
		world.items[21151].count = 10
		world.env.C_Item.GetItemInfo = function() return nil end
		local tip = tooltip(world)
		world.objects.DoctorsRaidConsumables.OnTooltipShow(tip)
		assert.equals("20", rumRow(tip).bags.text)
		assert.equals("[~25]", rumRow(tip).total.text)
		assert.is_true(ns.RaidConsumableSnapshot().bagFresh)
	end)

	it("retains cached rum through backpack warmup and partial item data until the finite load event", function()
		local world, ns = setup({ raidConsumables = {
			tracked = { [21151] = true }, cache = { bags = { [21151] = 20 }, bank = { [21151] = 5 } },
		} }, true)
		world:add(21151, 10); world:add(21151, 10)
		world:refresh()
		local slots = world.env.C_Container.GetContainerNumSlots
		world.env.C_Container.GetContainerNumSlots = function() return 0 end
		world.env.C_Item.GetItemInfo = function() return nil end
		local tip = tooltip(world)
		world.objects.DoctorsRaidConsumables.OnTooltipShow(tip)
		tip:Show()
		assert.equals("?", rumRow(tip).bags.text)
		assert.equals("[?]", rumRow(tip).total.text)
		assert.is_false(ns.RaidConsumableSnapshot().bagFresh)
		world.env.C_Container.GetContainerNumSlots = slots
		world.items[21151].count = nil
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assert.equals("?", rumRow(tip).bags.text)
		assert.is_false(ns.RaidConsumableSnapshot().bagFresh)
		world.items[21151].count = 10
		world:event("ITEM_DATA_LOAD_RESULT", 21151, true); world:tick()
		assert.equals("20", rumRow(tip).bags.text)
		assert.equals("[~25]", rumRow(tip).total.text)
		assert.is_true(ns.RaidConsumableSnapshot().bagFresh)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
	end)

	it("shows Lesser Mana Oil as its own default Restoration inventory row while off", function()
		local world, ns = setup({}, true)
		world.playerClassID = "DRUID"
		specialization(world, "Restoration", "HEALER")
		world.env.C_Item.GetItemInfo = function(id)
			return id == 20747 and "Lesser Mana Oil" or "Item " .. id,
				nil, nil, nil, 40, nil, nil, 1
		end
		world.env.C_Item.GetItemIconByID = function(id) return id == 20747 and 7654 or nil end
		world:add(20747, 2); world:add(20748, 4); world:add(20747, 3, 6)
		local tip = tooltip(world)
		local broker = world.objects.DoctorsRaidConsumables
		broker.OnTooltipShow(tip)
		local function oilRow()
			for _, row in ipairs(tip.raidReadinessRows) do
				if row.name.text:find("Lesser Mana Oil", 1, true) then return row end
			end
			error("Default Restoration Lesser Mana Oil missing")
		end
		assert.equals("|cff59ffff2|r", oilRow().bags.text)
		assert.equals("[?]", oilRow().total.text)
		world:event("BANKFRAME_OPENED"); world:tick()
		assert.equals("|T7654:16:16|t |cff59ffffLesser Mana Oil|r", oilRow().name.text)
		assert.equals("|cff59ffff2|r", oilRow().bags.text)
		assert.equals("[|cff59ffff5|r]", oilRow().total.text)
		local state = ns.RaidConsumableSnapshot()
		assert.equals(2, state.bags[20747]); assert.equals(4, state.bags[20748])
		assert.equals(0, state.total); assert.is_nil(state.action)
		assert.is_false(state.enabled); assert.same({}, state.tracked)
	end)

	it("discovers and retains selected Lesser Mana Oil without adding a weapon aura goal or action", function()
		local world, ns = setup({}, true)
		world.env.C_Item.GetItemInfo = function() return nil end
		world:add(20747, 1)
		world:event("BAG_UPDATE", 0); world:tick()
		assert.is_true(ns.InitializeRaidConsumables().discovered[20747])
		assert.is_true(ns.SetRaidConsumableTracked(20747, true))
		ns.SetRaidConsumableEnabled(true); ns.SetRaidConsumableClickToUse(true)
		local tip = tooltip(world)
		world.objects.DoctorsRaidConsumables.OnTooltipShow(tip)
		assert.equals(20747, ns.RaidConsumableReadiness().rows[1].id)
		assert.matches("Lesser Mana Oil", tip.raidReadinessRows[1].name.text)
		local state = ns.RaidConsumableSnapshot()
		assert.equals(0, state.total); assert.is_nil(state.action)
		assert.is_truthy(state.inventoryOnly[20747])
		assert.is_true(ns.InitializeRaidConsumables().tracked[20747])
	end)

	it("aligns three independent cells across variable names and digit counts without padded strings", function()
		local world, ns = setup()
		ns.RaidConsumableReadiness = function()
			return { rows = {
				{ id = 13511, name = "Short", bags = 1, bank = 1 },
				{ id = 13444, name = "A considerably longer potion name", bags = 123, bank = 9876 },
				{ id = 12662, name = "Runes", bags = 0 },
			} }
		end
		local tip = tooltip(world)
		tip:SetScale(1.5)
		tip:SetOwner(world.env.UIParent, "ANCHOR_BOTTOM")
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "1", "[2]")
		assertCounts(tip, 3, "123", "[9999]")
		assertCounts(tip, 4, "|cffff00000|r", "[?]")
		local first = tip.raidReadinessRows[1]
		for _, row in ipairs(tip.raidReadinessRows) do
			assert.is_not.equals(row.name, row.bags)
			assert.is_not.equals(row.bags, row.total)
			assert.equals(first.name:GetLeft(), row.name:GetLeft())
			assert.equals(first.bags:GetRight(), row.bags:GetRight())
			assert.equals(first.total:GetRight(), row.total:GetRight())
			assert.equals(12, row.bags:GetLeft() - row.name:GetRight())
			assert.equals(12, row.total:GetLeft() - row.bags:GetRight())
			assert.equals(row.name:GetTop(), row.bags:GetTop())
			assert.equals(row.name:GetTop(), row.total:GetTop())
			assert.equals("LEFT", row.name.align)
			assert.equals("RIGHT", row.bags.align); assert.equals("RIGHT", row.total.align)
			assert.is_false(row.name.wrap)
			assert.is_false(row.mouse)
			assert.equals(tip:GetEffectiveScale(), row:GetEffectiveScale())
			assert.equals(0, row.spacer.alpha)
		end
		assert.is_true(tip.clamped)
		assert.equals(world.env.UIParent, tip:GetOwner())
		assert.equals("ANCHOR_BOTTOM", tip.ownerAnchor)
		assert.equals(first:GetWidth() + 20, tip.minimumWidth)
	end)

	it("bounds long single-line names without shifting either count column on narrow screens", function()
		local world, ns = setup()
		world.env.UIParent:SetWidth(300)
		local name = string.rep("Long item name ", 30)
		ns.RaidConsumableReadiness = function()
			return { rows = { { id = 13511, name = name, bags = 1, bank = 1 } } }
		end
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assert.is_table(tip.raidReadinessRows)
		local row = tip.raidReadinessRows[1]
		assert.is_true(row.name:GetWidth() < row.name:GetStringWidth())
		assert.is_false(row.name.wrap)
		assert.equals("|T134400:16:16|t " .. name, row.name.text)
		assert.is_true(tip.minimumWidth <= 300)
		assert.equals(12, row.bags:GetLeft() - row.name:GetRight())
		assert.equals(12, row.total:GetLeft() - row.bags:GetRight())
		assertCounts(tip, 2, "1", "[2]")
	end)

	for _, screen in ipairs({ { 768, 1 }, { 384, 1 }, { 768, 1.5 }, { 384, 0.8 } }) do
		it("pages the real default catalogue within " .. screen[1] .. " height at scale " .. screen[2], function()
			local world, ns = setup({}, false, nil, true)
			world.env.UIParent:SetSize(320, screen[1])
			assert.is_true(ns.SetRaidConsumableTracked(13511, true))
			local expected = ns.RaidConsumableReadiness().rows
			assert.is_true(#expected > 70)
			local saved = ns.InitializeRaidConsumables()
			local before = { tracked = {}, itemStates = {} }
			for key, value in pairs(saved.tracked) do before.tracked[key] = value end
			for key, value in pairs(saved.itemStates) do before.itemStates[key] = value end
			local tip = tooltip(world)
			tip:SetScale(screen[2])
			local owner = world.env.CreateFrame("Button", nil, world.env.UIParent)
			local oldWheel = function() end
			owner:SetScript("OnMouseWheel", oldWheel)
			tip:SetOwner(owner, "ANCHOR_BOTTOM")
			tip:Show()
			ns.AddRaidConsumableTooltip(tip)
			local paging = tip.nativeColumnPaging
			assert.is_truthy(paging)
			local seen = {}
			for page = 1, paging.pages do
				assert.equals(page, paging.page)
				assert.is_true(tip:GetHeight() * tip:GetEffectiveScale() <= screen[1])
				assert.is_true(tip.minimumWidth * tip:GetEffectiveScale() <= 320)
				for _, row in ipairs(tip.raidReadinessRows) do
					if row:IsShown() then
						local name = row.name.text:gsub("|T.-|t ", ""):gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
						seen[#seen + 1] = name
					end
				end
				if page > 1 then assert.is_true(tip.raidReadinessDivider:IsShown()) end
				owner:Fire("OnMouseWheel", -1)
			end
			assert.equals(#expected, #seen)
			for index, row in ipairs(expected) do assert.equals(row.name, seen[index]) end
			assert.same(before.tracked, saved.tracked); assert.same(before.itemStates, saved.itemStates)
			ns.AddRaidConsumableTooltip(tip)
			assert.equals(paging.pages, paging.page, "Live redraw retains navigation")
			tip:Hide()
			assert.equals(oldWheel, owner:GetScript("OnMouseWheel")); assert.is_false(owner:IsMouseWheelEnabled())
			assert.is_nil(tip.nativeColumnPaging)
			tip:Show(); ns.AddRaidConsumableTooltip(tip)
			assert.equals(1, tip.nativeColumnPaging.page)
			ns.NativeTooltipColumns(tip, "raidBuffAvailability", "Buffs", { { name = "Yourself" } }, true)
			assert.equals(oldWheel, owner:GetScript("OnMouseWheel"))
			assert.is_nil(tip.nativeColumnPaging)
			for _, row in ipairs(tip.raidReadinessRows) do assert.is_false(row:IsShown()) end
			ns.AddRaidConsumableTooltip(tip)
			ns.RaidConsumableReadiness = function() return { rows = {} } end
			ns.AddRaidConsumableTooltip(tip)
			assert.is_nil(tip.nativeColumnPaging)
			assert.equals(oldWheel, owner:GetScript("OnMouseWheel"))
		end)
	end

	it("reuses rows on redraw and hides stale cells on shrink, clear, hide and unrelated tooltip reuse", function()
		local world, ns = setup()
		local rows = {
			{ id = 13511, name = "Flask", bags = 1, bank = 2 },
			{ id = 13444, name = "Potion", bags = 2, bank = 3 },
		}
		ns.RaidConsumableReadiness = function() return { rows = rows } end
		local tip = tooltip(world)
		tip:SetMinimumWidth(200, true)
		ns.AddRaidConsumableTooltip(tip)
		assert.is_table(tip.raidReadinessRows)
		local first, second, frames = tip.raidReadinessRows[1], tip.raidReadinessRows[2], #world.frames
		for _ = 1, 10 do ns.AddRaidConsumableTooltip(tip) end
		assert.equals(frames, #world.frames)
		assert.equals(1, #tip.hooks.OnHide); assert.equals(1, #tip.hooks.OnTooltipCleared)
		assert.equals(first, tip.raidReadinessRows[1]); assert.equals(second, tip.raidReadinessRows[2])
		local oldBagWidth = first.bags:GetWidth()
		rows[1].bags, rows[1].bank = 10000, 20000
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "10000", "[30000]")
		assert.is_true(first.bags:GetWidth() > oldBagWidth)
		assert.equals(first.bags:GetRight(), second.bags:GetRight())
		assert.equals(first.total:GetRight(), second.total:GetRight())
		assert.equals(12, first.bags:GetLeft() - first.name:GetRight())
		rows[2] = nil
		ns.AddRaidConsumableTooltip(tip)
		assert.is_true(first:IsShown()); assert.is_false(second:IsShown())
		assert.equals(5, #tip.lines)
		tip:ClearLines()
		assert.is_false(first:IsShown()); assert.is_false(second:IsShown())
		assert.equals(1, first.spacer.alpha); assert.equals(200, tip.minimumWidth)
		assert.is_true(tip.forcedWidth)
		tip:AddLine("An unrelated item tooltip")
		tip:Show()
		world:refresh()
		assert.equals("An unrelated item tooltip", tip.lines[1].left)
		assert.is_false(first:IsShown())
		ns.AddRaidConsumableTooltip(tip)
		tip:Hide()
		assert.is_false(first:IsShown()); assert.is_nil(tip.raidReadinessActive)
		tip:Show()
		assert.is_false(first:IsShown())
	end)

	it("keeps native hover ownership and hides its columns when the secure overlay leaves or hides", function()
		local world = setup(nil, true)
		world:goal("alcohol", 21151); world:add(21151, 2); world:refresh()
		local tip = tooltip(world)
		world.env.GameTooltip = tip
		local overlay = world.named.DoctorsRaidConsumablesTitanClick
		overlay:Fire("OnEnter")
		assert.equals(overlay, tip:GetOwner()); assert.is_true(tip:IsShown())
		assertCounts(tip, 2, "2", "[?]")
		world.items[21151].count = 4
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assertCounts(tip, 2, "4", "[?]")
		overlay:Fire("OnLeave")
		assert.is_false(tip:IsShown()); assert.is_false(tip.raidReadinessRows[1]:IsShown())
		overlay:Fire("OnEnter")
		overlay:Hide()
		assert.is_false(tip:IsShown()); assert.is_nil(tip.raidReadinessActive)
		overlay:Show(); overlay:Fire("OnEnter")
		tip:SetOwner(world.titan, "ANCHOR_RIGHT")
		overlay:Fire("OnLeave"); overlay:Hide()
		assert.is_true(tip:IsShown())
		assert.equals(world.titan, tip:GetOwner())
		assert.is_nil(world.uses)
	end)

	it("combines rune stock once for either selected choice without changing tracking or actions", function()
		for _, selected in ipairs({ { 20520 }, { 12662 }, { 20520, 12662 } }) do
			local world, ns = setup(nil, true)
			world:add(20520, 3); world:add(12662, 2)
			world:add(20520, 7, 6); world:add(12662, 8, 6)
			world.stacks = { [20520] = 20, [12662] = 20 }
			world.cachedIcons = { [12662] = 134423 }
			for _, id in ipairs(selected) do ns.SetRaidConsumableTracked(id, true) end
			world:goal("alcohol", 21151); world:add(21151, 1)
			world:event("BANKFRAME_OPENED"); world:tick()
			local before = ns.RaidConsumableSnapshot()
			local tracked = {}
			for id in pairs(before.tracked) do tracked[id] = true end
			local tip = tooltip(world)
			ns.AddRaidConsumableTooltip(tip)
			local rows = ns.RaidConsumableReadiness().rows
			assert.equals(21151, rows[1].id)
			assert.equals("Runes", rows[2].name); assert.equals("rune", rows[2].group)
			assert.equals("My consumables", rows[2].section)
			local runeRows = 0
			for _, row in ipairs(rows) do if row.group == "rune" then runeRows = runeRows + 1 end end
			assert.equals(1, runeRows)
			assert.equals(5, rows[2].bags); assert.equals(15, rows[2].bank)
			assert.equals("|T134423:16:16|t |cff00ff00Runes|r", tip.raidReadinessRows[2].name.text)
			assertCounts(tip, 3, "|cffb3b3005|r", "[|cff00ff0020|r]")
			assert.equals(#rows + 4, #tip.lines)
			local after = ns.RaidConsumableSnapshot()
			assert.same(tracked, after.tracked)
			assert.equals(3, after.bags[20520]); assert.equals(2, after.bags[12662])
			assert.equals(before.total, after.total); assert.equals(before.percent, after.percent)
			assert.is_true(ns.SameRaidConsumableAction(before.action, after.action))
			assert.equals(21151, after.action.id)
			world:click()
			assert.equals(1, world.uses); assert.is_nil(world.used:match("12662"))
			assert.is_nil(world.used:match("20520"))
		end
	end)

	it("combines rune stock from a preset without enabling either choice", function()
		local world, ns = setup()
		specialization(world, "Restoration", "HEALER")
		world:add(20520, 3); world:add(12662, 2); world:refresh()
		local found = 0
		for _, row in ipairs(ns.RaidConsumableReadiness().rows) do
			if row.group == "rune" then
				found = found + 1
				assert.equals("Runes", row.name); assert.equals(5, row.bags)
				assert.equals("optional", row.tier)
			end
		end
		assert.equals(1, found)
		assert.same({}, ns.InitializeRaidConsumables().tracked)
		assert.is_false(ns.InitializeRaidConsumables().enabled)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
	end)

	it("keeps combined rune bank totals unknown for either missing represented cache entry", function()
		for _, missing in ipairs({ 20520, 12662 }) do
			local bank = { [20520] = 17, [12662] = 18 }
			bank[missing] = nil
			local world, ns = setup({ raidConsumables = { tracked = { [12662] = true },
				cache = { bags = { [20520] = 3, [12662] = 2 }, bank = bank } } })
			world.combat = true
			world.stacks = { [20520] = 20, [12662] = 20 }
			local tip = tooltip(world)
			ns.AddRaidConsumableTooltip(tip)
			assert.equals("|T134400:16:16|t Runes", tip.raidReadinessRows[1].name.text)
			assertCounts(tip, 2, "|cffff00000|r", "[?]")
			assert.is_nil(ns.RaidConsumableReadiness().rows[1].bank)
		end
	end)

	it("shows combined rune missing stock as known zero only after complete scans", function()
		local world, ns = setup()
		ns.SetRaidConsumableTracked(20520, true)
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "|cffff00000|r", "[?]")
		world.bags[6] = { 999 }
		world:event("BANKFRAME_OPENED"); world:tick()
		assertCounts(tip, 2, "|cffff00000|r", "[|cffff00000|r]")
		assert.equals("missing", ns.RaidConsumableReadiness().rows[1].stock)
		world:add(12662, 2)
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assertCounts(tip, 2, "2", "[2]")
		assert.is_nil(ns.InitializeRaidConsumables().tracked[12662])
		ns.SetRaidConsumableTracked(20520, false)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("My consumables", tip.lines[2].left)
		assert.equals("Other consumables", tip.lines[4].left)
	end)

	it("uses the conservative native combined rune stack threshold and neutral unread metadata", function()
		local world, ns = setup()
		ns.SetRaidConsumableTracked(12662, true)
		world:add(20520, 3); world:add(12662, 2)
		world.bags[6] = { 999 }
		world:event("BANKFRAME_OPENED"); world:tick()
		local tip = tooltip(world)
		world.stacks = { [20520] = 20, [12662] = 5 }
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "|cffb3b3005|r", "[|cffb3b3005|r]")
		world.stacks[20520] = nil
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "5", "[5]")
		world.loading = true
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("|T134400:16:16|t Runes", tip.raidReadinessRows[1].name.text)
	end)

	it("colors excess bags independently from character totals at two native stacks", function()
		for _, example in ipairs({
			{ 20, 39, 1, "|cff00ff0039|r", "|cff59ffff40|r" },
			{ 20, 40, 0, "|cff59ffff40|r", "|cff59ffff40|r" },
			{ 20, 41, 0, "|cff59ffff41|r", "|cff59ffff41|r" },
			{ 5, 9, 1, "|cff00ff009|r", "|cff59ffff10|r" },
			{ 5, 10, 0, "|cff59ffff10|r", "|cff59ffff10|r" },
			{ 5, 11, 0, "|cff59ffff11|r", "|cff59ffff11|r" },
			{ 1, 1, 0, "|cff00ff001|r", "|cff00ff001|r" },
			{ 1, 1, 1, "|cff00ff001|r", "|cff59ffff2|r" },
			{ 1, 2, 0, "|cff59ffff2|r", "|cff59ffff2|r" },
			{ 1, 3, 0, "|cff59ffff3|r", "|cff59ffff3|r" },
		}) do
			local world, ns = setup()
			ns.SetRaidConsumableTracked(13511, true)
			world.stacks = { [13511] = example[1] }
			world:add(13511, example[2]); world:add(13511, example[3], 6)
			world:event("BANKFRAME_OPENED"); world:tick()
			local tip = tooltip(world)
			ns.AddRaidConsumableTooltip(tip)
			assertCounts(tip, 2, example[4], "[" .. example[5] .. "]")
			assert.equals("|T134400:16:16|t " .. example[5]:sub(1, 10) .. "Item 13511|r",
				tip.raidReadinessRows[1].name.text)
		end
	end)

	it("colors bags independently from bracketed character totals against each item's native stack size", function()
		local world, ns = setup()
		specialization(world, "Restoration", "HEALER")
		world.stacks = { [13511] = 20, [274273] = 5, [274274] = 1 }
		world:add(13511, 4); world:add(13511, 20, 6)
		world:add(274273, 4); world:add(274273, 0, 6)
		world:add(274274, 2)
		world:event("BANKFRAME_OPENED"); world:tick()
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "|cffb3b3004|r", "[|cff00ff0024|r]")
		assert.equals("|T134400:16:16|t |cff00ff00Item 13511|r", tip.raidReadinessRows[1].name.text)
		assertCounts(tip, 3, "|cff80ff004|r", "[|cff80ff004|r]")
		assertCounts(tip, 4, "|cff59ffff2|r", "[|cff59ffff2|r]")
		world.items[13511].count, world.bankCounts[13511] = 0, 20
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assertCounts(tip, 2, "|cffff00000|r", "[|cff00ff0020|r]")
		assert.equals("|T134400:16:16|t |cff00ff00Item 13511|r", tip.raidReadinessRows[1].name.text)
		world.items[13511].count, world.bankCounts[13511] = 12, 8
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assertCounts(tip, 2, "|cff80ff0012|r", "[|cff00ff0020|r]")
		assert.equals("|T134400:16:16|t |cff00ff00Item 13511|r", tip.raidReadinessRows[1].name.text)
		world.items[13511].count, world.bankCounts[13511] = 0, 0
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assert.equals("|T134400:16:16|t |cffff0000Item 13511|r", tip.raidReadinessRows[1].name.text)
		assertCounts(tip, 2, "|cffff00000|r", "[|cffff00000|r]")
	end)

	it("keeps excess rune stock on the largest common native stack threshold", function()
		local world, ns = setup()
		ns.SetRaidConsumableTracked(12662, true)
		world.stacks = { [20520] = 20, [12662] = 5 }
		world:add(20520, 39); world:add(12662, 1, 6)
		world:event("BANKFRAME_OPENED"); world:tick()
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "|cff00ff0039|r", "[|cff59ffff40|r]")
		assert.equals("|T134400:16:16|t |cff59ffffRunes|r", tip.raidReadinessRows[1].name.text)
		world.stacks[20520] = nil
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "39", "[40]")
		assert.equals("|T134400:16:16|t Runes", tip.raidReadinessRows[1].name.text)
	end)

	it("keeps large known stock neutral without readable native stack metadata", function()
		local world, ns = setup()
		ns.SetRaidConsumableTracked(13511, true)
		world:add(13511, 40); world:add(13511, 40, 6)
		world:event("BANKFRAME_OPENED"); world:tick()
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "40", "[80]")
		assert.equals("|T134400:16:16|t Item 13511", tip.raidReadinessRows[1].name.text)
	end)

	it("uses exact stack fraction boundaries without coloring unknown positive stock or unread bank", function()
		for _, example in ipairs({
			{ 0, "|cffff00000|r" }, { 1, "|cffff80001|r" }, { 3, "|cffff80003|r" },
			{ 4, "|cffb3b3004|r" }, { 7, "|cffb3b3007|r" }, { 8, "|cffffff008|r" },
			{ 11, "|cffffff0011|r" }, { 12, "|cff80ff0012|r" }, { 19, "|cff80ff0019|r" },
			{ 20, "|cff00ff0020|r" }, { 21, "|cff00ff0021|r" },
		}) do
			local world, ns = setup()
			specialization(world, "Restoration", "HEALER")
			world.stacks = { [13511] = 20 }
			world:add(13511, example[1]); world:refresh()
			local tip = tooltip(world)
			ns.AddRaidConsumableTooltip(tip)
			assertCounts(tip, 2, example[2], "[?]")
			assert.equals("|T134400:16:16|t Item 13511", tip.raidReadinessRows[1].name.text)
		end
		local world, ns = setup({ raidConsumables = { cache = { bags = { [13511] = 3 }, bank = {} } } })
		specialization(world, "Restoration", "HEALER")
		world.combat = true
		local tip = tooltip(world)
		local secret = {}
		world.secrets[secret] = true
		for _, stack in ipairs({ 0, -1, 1.5, "20", secret }) do
			world.stacks = { [13511] = stack }
			ns.AddRaidConsumableTooltip(tip)
			assertCounts(tip, 2, "|cffff00000|r", "[?]")
			assertCounts(tip, 3, "|cffff00000|r", "[?]")
		end
	end)

	it("uses cached native artwork or a valid placeholder when item data is partial and refreshes artwork on item events", function()
		local world, ns = setup()
		specialization(world, "Restoration", "HEALER")
		world.cachedIcons = { [13511] = 133970 }
		world:refresh()
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("|T133970:16:16|t Item 13511", tip.raidReadinessRows[1].name.text)
		world.loading = true
		local secret = {}
		world.secrets[secret] = true
		for _, response in ipairs({
			function() return nil end, function() return 0 end, function() return -1 end,
			function() return 1.5 end, function() return {} end,
			function() return secret end, function() error("unread icon") end,
		}) do
			world.env.C_Item.GetItemIconByID = response
			ns.AddRaidConsumableTooltip(tip)
			assert.equals("|T134400:16:16|t Flask of Distilled Wisdom", tip.raidReadinessRows[1].name.text)
			assertCounts(tip, 2, "|cffff00000|r", "[?]")
			assert.equals(#ns.RaidConsumableReadiness().rows + 4, #tip.lines)
		end
		world.env.C_Item.GetItemIconByID = nil
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("|T134400:16:16|t Flask of Distilled Wisdom", tip.raidReadinessRows[1].name.text)
		world.env.C_Item.GetItemInfo = function() error("unread item cache") end
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("|T134400:16:16|t Flask of Distilled Wisdom", tip.raidReadinessRows[1].name.text)
		world.env.C_Item.GetItemIconByID = function() return 133970 end
		world.env.C_Item.GetItemInfo = function() return nil end
		world:event("ITEM_DATA_LOAD_RESULT", 13511, true); world:tick()
		assert.equals("|T133970:16:16|t Flask of Distilled Wisdom", tip.raidReadinessRows[1].name.text)
	end)

	it("adds each item's native icon inline with personal section headings without changing stock and actions", function()
		local world, ns = setup()
		specialization(world, "Restoration", "HEALER")
		world.env.C_Item.GetItemIconByID = function(id) return id + 100000 end
		world:add(13511, 2); world:add(13511, 5, 6)
		world:event("BANKFRAME_OPENED"); world:tick()
		local before = ns.RaidConsumableSnapshot()
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("Doctor's Raid Consumables", tip.lines[1].left)
		assert.equals("|T113511:16:16|t Item 13511", tip.raidReadinessRows[1].name.text)
		assertCounts(tip, 2, "2", "[7]")
		local model = ns.RaidConsumableReadiness()
		assert.equals(#model.rows + 4, #tip.lines)
		for index, row in ipairs(model.rows) do
			local label = tip.raidReadinessRows[index].name.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
			assert.equals("|T" .. (row.id + 100000) .. ":16:16|t " .. row.name, label)
			assert.is_nil(tip.raidReadinessRows[index].name.text:match("[%[%]\n]"))
		end
		assert.equals(before.total, ns.RaidConsumableSnapshot().total)
		assert.equals(before.percent, ns.RaidConsumableSnapshot().percent)
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		assert.same({}, ns.InitializeRaidConsumables().tracked)
		assert.is_false(ns.InitializeRaidConsumables().enabled)
	end)

	it("shows the complete Restoration healer baseline while off with no selections and zero stock", function()
		local world, ns = setup()
		specialization(world, "Restoration", "HEALER")
		world:event("PLAYER_LOGIN"); world:tick()
		local model = ns.RaidConsumableReadiness()
		assert.equals("DRUID / Restoration", model.profile)
		assert.is_false(model.state.enabled); assert.same({}, model.state.tracked)
		assert.equals(0, model.state.total); assert.is_nil(model.state.percent); assert.is_nil(model.state.action)
		local expected, found = {}, {}
		for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS) do
			if preset.key == "DRUID:Restoration" then
				for _, tier in ipairs({ "core", "optional", "situational" }) do
					for _, id in ipairs(preset[tier]) do
						local base = id == 20520 and 12662 or id
						if not expected[base] then expected[base] = tier end
					end
				end
			end
		end
		for _, row in ipairs(model.rows) do
			assert.is_nil(found[row.id]); found[row.id] = row.tier
			assert.equals(0, row.bags); assert.is_nil(row.bank); assert.equals("bank unknown", row.stock)
		end
		for id, tier in pairs(expected) do assert.equals(tier, found[id]) end
		assert.equals(13511, model.rows[1].id)
		for _, row in ipairs(model.rows) do assert.equals("Other consumables", row.section) end
		assert.equals("display", found[13512]); assert.equals("display", found[250351]); assert.is_nil(found[17020])
	end)

	it("keeps other class roles and ambiguous school choices honest and follows spec changes without replacing choices", function()
		local world, ns = setup()
		world.playerClassID = "WARRIOR"
		specialization(world, "Protection", "TANK")
		local tank = ns.RaidConsumableReadiness()
		assert.equals(13510, tank.rows[1].id)
		local function has(model, id)
			for _, row in ipairs(model.rows) do if row.id == id then return row.tier end end
		end
		assert.equals("core", has(tank, 250329)); assert.equals("optional", has(tank, 250351))
		specialization(world, "Fury", "DAMAGER")
		local fury = ns.RaidConsumableReadiness()
		assert.equals("core", has(fury, 250351)); assert.equals("display", has(fury, 250329))
		world.playerClassID = "DRUID"
		specialization(world, "Feral", "TANK")
		assert.equals("core", has(ns.RaidConsumableReadiness(), 250329))
		specialization(world, "Feral", "DAMAGER")
		assert.equals("core", has(ns.RaidConsumableReadiness(), 13928))
		world.playerClassID = "WARLOCK"
		specialization(world, "Destruction", "DAMAGER")
		assert.equals("optional", has(ns.RaidConsumableReadiness(), 9264))
		assert.equals("optional", has(ns.RaidConsumableReadiness(), 6373))
		world.env.C_SpecializationInfo.GetSpecialization = function() error("unread") end
		for _, row in ipairs(ns.RaidConsumableReadiness().rows) do
			assert.equals("Other consumables", row.section)
		end
		world.env.UnitClass = nil
		assert.matches("Class / spec unread", ns.RaidConsumableReadiness().profile)
		assert.same({}, ns.InitializeRaidConsumables().tracked)
		assert.is_false(ns.InitializeRaidConsumables().enabled)
	end)

	it("retains explicit selected extras without calling them recommendations and combines only verified copies once", function()
		local world, ns = setup()
		world.playerClassID = "ROGUE"
		specialization(world, "Combat", "DAMAGER")
		world:add(13928, 2); world:add(287974, 3); world:add(18253, 4); world:add(13511, 8)
		for _, id in ipairs({ 287974, 18253, 13511 }) do ns.SetRaidConsumableTracked(id, true) end
		local model = ns.RaidConsumableReadiness()
		local rows = {}
		for _, row in ipairs(model.rows) do rows[row.id] = row end
		assert.equals(5, rows[13928].bags); assert.is_nil(rows[287974])
		assert.equals("selected", rows[18253].tier)
		assert.equals("selected", rows[13511].tier); assert.equals(8, rows[13511].bags)
		assert.is_nil(rows[787]); assert.equals("Other consumables", rows[250333].section)
		assert.is_true(model.state.tracked[13511]); assert.is_nil(model.state.action)
		assert.is_false(model.state.enabled)
	end)

	it("renders personal sections with marked last-seen totals and live off updates", function()
		local world, ns = setup()
		specialization(world, "Restoration", "HEALER")
		world.loading = true
		world:add(13511, 5, 6); world:add(17020, 1, 6)
		world:refresh()
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("Doctor's Raid Consumables", tip.lines[1].left)
		assert.equals("|T134400:16:16|t Flask of Distilled Wisdom", tip.raidReadinessRows[1].name.text)
		assertCounts(tip, 2, "|cffff00000|r", "[?]")
		world:event("BANKFRAME_OPENED"); world:tick()
		assert.equals("|T134400:16:16|t Flask of Distilled Wisdom", tip.raidReadinessRows[1].name.text)
		assertCounts(tip, 2, "|cffff00000|r", "[5]")
		assertCounts(tip, 8, "|cffff00000|r", "[|cffff00000|r]")
		world:event("BANKFRAME_CLOSED"); world:tick()
		world.now = 7200
		world:add(13511, 2)
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assertCounts(tip, 2, "2", "[7]")
		local model = ns.RaidConsumableReadiness()
		assert.equals(#model.rows + 4, #tip.lines)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals(#model.rows + 4, #tip.lines)
		for index, row in ipairs(tip.raidReadinessRows) do
			assert.is_false(row.name.wrap); assert.equals("LEFT", row.name.align)
			assert.is_false(row.bags.wrap); assert.equals("RIGHT", row.bags.align)
			assert.is_false(row.total.wrap); assert.equals("RIGHT", row.total.align)
			local label = row.name.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
			assert.equals("|T134400:16:16|t " .. model.rows[index].name, label)
			local bags = row.bags.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
			local total = row.total.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
			assert.matches("^%d+$", bags); assert.matches("^%[~%d+%]$", total)
			assert.is_nil(row.name.text:match("[%[%]\n]"))
		end
		world.items[13511].count = nil
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assertCounts(tip, 2, "?", "[?]")
		assert.is_nil(ns.RaidConsumableSnapshot().action)
		assert.same({}, ns.InitializeRaidConsumables().tracked)
		tip:Hide()
		world.items[13511].count = 7
		world:event("BAG_UPDATE_DELAYED"); world:tick()
		assertCounts(tip, 2, "?", "[?]")
		tip.minimumWidth = 200
		tip:Show(); tip:ClearLines(); tip:Hide()
		assert.equals(200, tip.minimumWidth)
	end)

	it("shows retained selections without tags and keeps unread-spec inventory while an unavailable model stays title-only", function()
		local world, ns = setup()
		world.playerClassID = "ROGUE"
		specialization(world, "Combat", "DAMAGER")
		world:add(18253, 4)
		ns.SetRaidConsumableTracked(18253, true)
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		local found
		for index, row in ipairs(ns.RaidConsumableReadiness().rows) do
			assert.equals("|T134400:16:16|t " .. row.name, tip.raidReadinessRows[index].name.text)
			if row.id == 18253 then found = tip.raidReadinessRows[index] end
		end
		assert.is_truthy(found); assert.equals("4", found.bags.text); assert.equals("[?]", found.total.text)
		world.env.C_SpecializationInfo.GetSpecialization = function() error("unread") end
		ns.SetRaidConsumableTracked(18253, false)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("Other consumables", tip.lines[4].left)
		ns.RaidConsumableReadiness = function() return nil end
		ns.AddRaidConsumableTooltip(tip)
		assert.equals(1, #tip.lines)
		assert.equals("Doctor's Raid Consumables", tip.lines[1].left)
	end)

	it("does not manufacture absent counts from old partial caches or let readiness alter a checked action", function()
		local world, ns = setup({ raidConsumables = { enabled = true, tracked = { [21151] = true },
			cache = { bags = { [13511] = 3 }, bank = {}, bagsAt = 123, bankAt = 123 } } })
		specialization(world, "Restoration", "HEALER")
		world.combat = true
		local model = ns.RaidConsumableReadiness()
		assert.equals(21151, model.rows[1].id)
		assert.equals(0, model.rows[1].bags); assert.equals("bank unknown", model.rows[1].stock)
		assert.equals(13511, model.rows[2].id)
		assert.equals(0, model.rows[2].bags); assert.is_nil(model.rows[2].bank)
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assertCounts(tip, 2, "|cffff00000|r", "[?]")
		assertCounts(tip, 3, "|cffff00000|r", "[?]")
		world.combat = false
		world:add(21151, 2)
		ns.SetRaidConsumableClickToUse(true)
		local before = world:refresh()
		local action = before.action
		ns.RaidConsumableReadiness()
		ns.AddRaidConsumableTooltip(tooltip(world))
		assert.is_true(ns.SameRaidConsumableAction(action, ns.RaidConsumableSnapshot().action))
		assert.equals(before.total, ns.RaidConsumableSnapshot().total)
		assert.equals(before.percent, ns.RaidConsumableSnapshot().percent)
		assert.same({ [21151] = true }, ns.InitializeRaidConsumables().tracked)
	end)
end)

describe("Current-class raid reagent inventory", function()
	local function spells(world, class, known)
		world.env.UnitClass = function() return class, class end
		world.env.C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
	end

	local function reagentIDs(ns)
		local ids = {}
		for _, row in ipairs(ns.RaidConsumableReadiness().rows) do
			if row.group == "reagent" then ids[#ids + 1] = row.id end
		end
		table.sort(ids)
		return ids
	end

	it("recommends Gift roots and only the highest known Rebirth seed for a Restoration druid", function()
		local world, ns = setup()
		spells(world, "DRUID", { [21849] = true, [21850] = true, [20484] = true, [20747] = true, [20748] = true })
		specialization(world, "Restoration", "HEALER")
		world:refresh()
		assert.same({ 17026, 17038 }, reagentIDs(ns))
		local rows = ns.RaidConsumableReadiness().rows
		assert.equals("reagent", rows[#rows].group)
		assert.equals("reagent", rows[#rows - 1].group)
		assert.equals(0, rows[#rows].bags); assert.is_nil(rows[#rows].bank)
		assert.is_nil(ns.InitializeRaidConsumables().tracked[17038])
		spells(world, "DRUID", { [21849] = true, [20742] = true })
		assert.same({ 17021, 17036 }, reagentIDs(ns))
	end)

	it("rechecks class and exact known spells without showing irrelevant or obsolete discovered items", function()
		local world, ns = setup()
		world:add(17034, 2); world:add(17020, 3)
		spells(world, "DRUID", { [20748] = true })
		world:refresh()
		assert.same({ 17038 }, reagentIDs(ns))
		local visible = {}
		for _, id in ipairs(ns.RaidConsumableVisibleIDs()) do visible[id] = true end
		assert.is_nil(visible[17034]); assert.is_nil(visible[17020])
		ns.SetRaidConsumableTracked(17034, true)
		spells(world, "MAGE", { [23028] = true })
		assert.same({ 17020, 17034 }, reagentIDs(ns))
		spells(world, "WARRIOR", {})
		assert.same({ 17034 }, reagentIDs(ns))
		ns.SetRaidConsumableTracked(17034, false)
		spells(world, "HUNTER", {})
		assert.same({ 17034 }, reagentIDs(ns))
		ns.SetRaidConsumableItemState(17034, "OFF")
		assert.same({}, reagentIDs(ns))
	end)

	it("fails unknown class or rank knowledge closed, preserving only explicit inventory selections", function()
		local world, ns = setup()
		spells(world, "DRUID", { [20747] = true })
		world.env.C_SpellBook.IsSpellKnown = function(id)
			if id == 20748 then return nil end
			return id == 20747
		end
		assert.same({}, reagentIDs(ns))
		assert.equals("Some known spells unknown", ns.RaidConsumableReadiness().reagentStatus)
		world.env.C_SpellBook.IsSpellKnown = function() error("unread") end
		assert.same({}, reagentIDs(ns))
		world.secrets[true] = true
		world.env.C_SpellBook.IsSpellKnown = function() return true end
		assert.same({}, reagentIDs(ns))
		world.secrets[true] = nil
		world.env.C_SpellBook = nil
		assert.same({}, reagentIDs(ns))
		assert.equals("Known spells unknown", ns.RaidConsumableReadiness().reagentStatus)
		ns.SetRaidConsumableTracked(17038, true)
		world.env.UnitClass = function() error("unread") end
		assert.same({ 17038 }, reagentIDs(ns))
		assert.equals("Player class unknown", ns.RaidConsumableReadiness().reagentStatus)
	end)

	it("shares transactional bag/bank discovery and persistent cache without catalog selections", function()
		local world, ns = setup()
		spells(world, "DRUID", { [21850] = true, [20748] = true })
		world:add(17038, 3); world:add(17026, 4, 6); world:add(17038, 17, 6)
		world:refresh()
		assert.is_nil(ns.RaidConsumableSnapshot().bank[17038])
		world:event("BANKFRAME_OPENED"); world:tick()
		local config = ns.InitializeRaidConsumables()
		assert.equals(3, config.cache.bags[17038])
		assert.equals(17, config.cache.bank[17038])
		assert.is_true(config.discovered[17026]); assert.is_true(config.discovered[17038])
		assert.same({}, config.tracked)
		world:event("BANKFRAME_CLOSED"); world:tick()
		local reopened, nextNS = setup(world.env.DoctorsTitanExtensionsCharacterDB)
		spells(reopened, "DRUID", { [21850] = true, [20748] = true })
		reopened.combat = true
		local rows = nextNS.RaidConsumableReadiness().rows
		local seed
		for _, row in ipairs(rows) do if row.id == 17038 then seed = row end end
		assert.equals(0, seed.bags); assert.equals(17, seed.bank)
		assert.equals("Other consumables", seed.section)
		assert.is_false(nextNS.RaidConsumableSnapshot().bankFresh)
	end)

	it("uses native reagent icons and stack maximum with independent source colors and unknown totals", function()
		local world, ns = setup()
		spells(world, "DRUID", { [20748] = true })
		ns.SetRaidConsumableTracked(17038, true)
		world.stacks, world.cachedIcons = { [17038] = 20 }, { [17038] = 123456 }
		world:add(17038, 4); world:add(17038, 16, 6); world:refresh()
		local tip = tooltip(world)
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("|T123456:16:16|t Item 17038", tip.raidReadinessRows[1].name.text)
		assertCounts(tip, 2, "|cffb3b3004|r", "[?]")
		world:event("BANKFRAME_OPENED"); world:tick()
		ns.AddRaidConsumableTooltip(tip)
		assert.equals("|T123456:16:16|t |cff00ff00Item 17038|r", tip.raidReadinessRows[1].name.text)
		assertCounts(tip, 2, "|cffb3b3004|r", "[|cff00ff0020|r]")
	end)

	it("never changes goals, percentage, use choices or enabled state even for selected reagents", function()
		local world, ns = setup()
		spells(world, "DRUID", { [21850] = true, [20748] = true })
		world:add(17038, 20); world:add(21151, 2)
		world:goal("alcohol", 21151)
		local before = world:refresh()
		ns.SetRaidConsumableTracked(17038, true)
		local after = world:refresh()
		assert.equals(before.total, after.total); assert.equals(before.percent, after.percent)
		assert.equals(21151, after.action.id); assert.is_true(after.enabled)
		ns.SetRaidConsumableTracked(21151, false)
		after = world:refresh()
		assert.equals(0, after.total); assert.is_nil(after.percent); assert.is_nil(after.action)
		assert.is_truthy(after.inventoryOnly[17038])
	end)

	it("maps verified buff, resurrection and utility records across other supported classes", function()
		local world, ns = setup()
		for _, sample in ipairs({
			{ "PRIEST", { [21562] = true, [21564] = true, [27681] = true, [27683] = true }, { 17029 } },
			{ "PALADIN", { [25916] = true, [25898] = true, [19752] = true }, { 17033, 21177 } },
			{ "MAGE", { [23028] = true, [3561] = true, [10059] = true, [11416] = true }, { 17020, 17031, 17032 } },
			{ "WARLOCK", { [698] = true, [20757] = true, [18540] = true }, { 6265, 16583 } },
			{ "SHAMAN", { [20608] = true, [131] = true, [546] = true }, { 17030, 17057, 17058 } },
			{ "ROGUE", { [2094] = true, [1856] = true, [1857] = true }, { 5140, 5530 } },
		}) do
			spells(world, sample[1], sample[2])
			assert.same(sample[3], reagentIDs(ns))
		end
	end)
end)

describe("Raid Consumables secure click contract model (not native execution)", function()
	it("uses the short Consumables label while retaining broker identity and tooltip branding", function()
		local world = setup(nil, true)
		local object = world.objects.DoctorsRaidConsumables
		assert.equals("Consumables", object.label)
		assert.equals("Consumables: ", object.label .. ": ")
		assert.equals("off", object.text)
		assert.equals(134744, object.icon)
		local tip = tooltip(world)
		object.OnTooltipShow(tip)
		assert.equals("Doctor's Raid Consumables", tip.lines[1].left)
	end)

	it("defaults new and existing characters to read-only without disabling tracking", function()
		for _, saved in ipairs({ {}, { raidConsumables = { enabled = true, tracked = { [21151] = true } } } }) do
			local world, ns = setup(saved, true)
			world:add(21151, 2)
			ns.SetRaidConsumableTracked(21151, true)
			ns.SetRaidConsumableEnabled(true)
			local state = world:refresh()
			assert.is_false(state.clickToUse)
			assert.is_true(state.enabled)
			assert.equals(1, state.total)
			assert.is_nil(state.action)
			assert.is_nil(world.named.DoctorsRaidConsumablesTitanClick)
			world.objects.DoctorsRaidConsumables.OnClick(world.titan, "LeftButton")
			assert.is_nil(world.uses)
			assert.is_nil(world.named.DoctorsRaidConsumablesConfirmation)
		end
	end)

	it("turning off disarms an item and cancels pending flask confirmation immediately", function()
		for _, id in ipairs({ 21151, 13512 }) do
			local world, ns = setup(nil, true)
			world:add(id, 2); world:goal(id == 13512 and "flask" or "alcohol", id)
			if id == 13512 then world:click() end
			assert.is_true(ns.SetRaidConsumableClickToUse(false))
			local overlay = world.named.DoctorsRaidConsumablesTitanClick
			assert.is_false(overlay:IsVisible())
			assert.is_nil(overlay.attributes.type1)
			assert.is_false(world.named.DoctorsRaidConsumablesConfirmation:IsVisible())
			assert.is_nil(world.named.DoctorsRaidConsumablesConfirm.attributes.type1)
			overlay:Fire("PreClick", "LeftButton"); overlay:Fire("OnClick", "LeftButton")
			local confirm = world.named.DoctorsRaidConsumablesConfirm
			confirm:Fire("PreClick", "LeftButton"); confirm:Fire("OnClick", "LeftButton")
			assert.is_nil(world.uses)
			assert.is_true(ns.RaidConsumableSnapshot().enabled)
			assert.equals(1, ns.RaidConsumableSnapshot().total)
		end
	end)

	it("persists explicit opt-in and revalidates the flag before item and confirmation dispatch", function()
		for _, id in ipairs({ 21151, 13512 }) do
			local saved = { raidConsumables = { enabled = true, clickToUse = true, tracked = { [id] = true } } }
			local world, ns = setup(saved, true)
			assert.is_true(ns.InitializeRaidConsumables().clickToUse)
			world:add(id, 2); world:refresh()
			if id == 13512 then world:click() end
			ns.InitializeRaidConsumables().clickToUse = false
			world:click(id == 13512 and "DoctorsRaidConsumablesConfirm" or nil)
			assert.is_nil(world.uses)
			assert.is_nil(world.named.DoctorsRaidConsumablesTitanClick.attributes.type1)
			if id == 13512 then
				assert.is_false(world.named.DoctorsRaidConsumablesConfirmation:IsVisible())
			end
			world:event("BAG_UPDATE_DELAYED"); world:tick()
			assert.is_false(world.named.DoctorsRaidConsumablesTitanClick:IsVisible())
		end
	end)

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

	it("invalidates flask confirmation after checklist off/on even when the same item is selected again", function()
		local world, ns = setup(nil, true)
		world:add(13512, 2); world:goal("alchemy", 13512); world:refresh(); world:click()
		ns.SetRaidConsumableTracked(13512, false)
		ns.SetRaidConsumableTracked(13512, true)
		world:click("DoctorsRaidConsumablesConfirm")
		assert.is_nil(world.uses)
		assert.is_nil(world.named.DoctorsRaidConsumablesConfirm.attributes.type1)
		world:tick(0.2); world:click()
		assert.is_nil(world.uses)
		world:click("DoctorsRaidConsumablesConfirm")
		assert.equals(1, world.uses)
	end)

	it("fails confirmation closed when item count, slot, goal, aura or Titan geometry changes", function()
		for _, mode in ipairs({ "count", "slot", "goal", "aura", "geometry", "secret", "lock", "disabled" }) do
			local world, ns = setup(nil, true)
			world:add(13512, 2); world:goal("alchemy", 13512); world:refresh(); world:click()
			if mode == "count" then world.items[13512].count = 1
			elseif mode == "slot" then world.bags[0] = { 17020, 13512 }; world.items[17020] = { count = 1 }
			elseif mode == "goal" then ns.SetRaidConsumableTracked(13512, false); ns.SetRaidConsumableTracked(13511, true)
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

	it("does not let its secure overlay intercept an overlapping Raid Buffs hover target", function()
		local world = setup(nil, true)
		world:add(13512, 2); world:goal("alchemy", 13512); world:refresh()
		local overlay = world.named.DoctorsRaidConsumablesTitanClick
		assert.is_true(overlay:IsVisible())
		local other = world.env.CreateFrame("Button", nil, world.env.UIParent)
		other.left, other.bottom = 100, 700; other:SetSize(160, 20)
		world.env.TitanPanelDoctorsRaidBuffsButton = other
		world:refresh()
		assert.is_false(overlay:IsVisible())
		assert.is_nil(overlay.attributes.type1)
		world:click(); assert.is_nil(world.uses)
		other.left = 400
		world:refresh()
		assert.is_true(overlay:IsVisible())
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
