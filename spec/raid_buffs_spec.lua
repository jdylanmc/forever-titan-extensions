local Wow = require("spec.support.wow")
local nativeTooltip = require("spec.support.native_tooltip")

local function setup(saved, broker, preserve, initialize)
	local world = Wow.new()
	local env, ns = world.env, world.namespace
	env._G = env
	env.DoctorsTitanExtensionsCharacterDB = saved or {}
	ns.Ready = true
	world.party, world.group = true, 1
	world.units = { player = "ROGUE", party1 = "PRIEST", party2 = "MAGE", party3 = "PALADIN", party4 = "DRUID" }
	world.auras, world.auraSecrets, world.objects = {}, {}, {}
	env.GetNumSubgroupMembers = function() return world.members or 4 end
	env.GetNumGroupMembers = function() return world.members or 4 end
	env.UnitClass = function(unit) return world.units[unit], world.units[unit] end
	env.UnitName = function(unit) return unit == "player" and (world.playerName or "Doctor") or unit .. " name" end
	env.UnitGroupRolesAssigned = function() return world.role or "NONE" end
	env.C_SpecializationInfo = { GetActiveSpecGroup = function() return world.group end }
	env.C_UnitAuras = { GetPlayerAuraBySpellID = function(spell)
		if world.auraError then error("restricted") end
		return world.auras[spell]
	end }
	env.C_Secrets.ShouldSpellAuraBeSecret = function(spell) return world.auraSecrets[spell] or false end
	ns.SpecGearGroupName = function(index) return index == 1 and "Primary" or "Secondary" end
	ns.AnnouncementNotice = function(message) world.messages[#world.messages + 1] = message end
	world:load("RaidBuffCatalog.lua")
	ns.RAID_CONSUMABLES = {}
	world:load("RaidReagentCatalog.lua")
	world.known, world.counts = {}, {}
	env.C_SpellBook.IsSpellKnown = function(id) return world.known[id] == true end
	env.C_Item.GetItemCount = function(id, bank, uses, reagentBank, accountBank)
		assert.is_false(bank); assert.is_false(uses); assert.is_false(reagentBank); assert.is_false(accountBank)
		return world.counts[id] or 0
	end
	world:load("NativeTooltipColumns.lua")
	world:load("RaidBuffs.lua")
	world:load("RaidBuffsTooltip.lua")
	ns.InitializeRaidBuffs()
	if not preserve then
		ns.SetRaidBuffEnabled(true)
		ns.SetRaidBuffProfile(1, "CASTER")
	end
	function world:row(key)
		for _, row in ipairs(ns.RaidBuffSnapshot().goals) do if row.goal.key == key then return row end end
	end
	function world:aura(spell, expiry)
		self.auras[spell] = { spellId = spell, expirationTime = expiry or 0 }
	end
	function world:tooltip()
		local lines = {}
		local tip = nativeTooltip(self)
		ns.AddRaidBuffTooltip(tip)
		for _, line in ipairs(tip.lines) do lines[#lines + 1] = line.left end
		for _, row in ipairs(tip.raidBuffAvailabilityRows) do
			if row:IsShown() then
				lines[#lines + 1] = row.name.text .. " " .. row.bags.text .. " " .. row.total.text
			end
		end
		return table.concat(lines, "\n")
	end
	if initialize then initialize(world, ns) end
	if broker then
		local create = env.CreateFrame
		env.CreateFrame = function(kind, name, parent, template)
			local frame = create(kind, name, parent, template)
			if template and template:find("Secure", 1, true) then
				frame.attributes = {}
				function frame:SetAttribute(key, value)
					assert.is_false(world.combat == true, "No protected attribute writes in combat")
					self.attributes[key] = value
				end
				function frame:RegisterForClicks(...) self.clicks = { ... } end
				for _, method in ipairs({ "Show", "Hide", "SetPoint", "SetSize", "ClearAllPoints" }) do
					local original = frame[method]
					frame[method] = function(self, ...)
						assert.is_false(world.combat == true, "No protected geometry writes in combat")
						return original(self, ...)
					end
				end
				if template == "SecureActionButtonTemplate" then
					frame:SetScript("OnClick", function(self, mouse)
						if mouse == "LeftButton" and self.attributes.type1 == "spell" then
							world.casts = (world.casts or 0) + 1
							world.castSpell, world.castUnit = self.attributes.spell1, self.attributes.unit
						end
					end)
					frame.nativeClick = frame.scripts.OnClick
				end
			end
			return frame
		end
		env.RegisterStateDriver = function(frame, _, driver)
			assert.equals("[combat] hide; show", driver)
			frame.driver = driver
			local visible = frame.IsVisible
			function frame:IsVisible()
				return not world.combat and visible(self)
			end
		end
		env.SecureCmdOptionParse = function(expression)
			assert.equals("[combat] combat; safe", expression)
			return world.combat and "combat" or "safe"
		end
		env.GameTooltip = nativeTooltip(world)
		function world:attachRaidTitan(initial)
			local titan = env.CreateFrame("Button", "TitanPanelDoctorsRaidBuffsButton", env.UIParent)
			titan.ldb_obj = self.objects.DoctorsRaidBuffs
			titan.left, titan.bottom = 100, 700
			titan:SetSize(160, 20)
			env.TitanPanelDoctorsRaidBuffsButton = titan
			self.titan = titan
			titan:SetScript("OnClick", function(button, mouse)
				if env.TITAN_PANEL_MOVING == 0 and button.ldb_obj.OnClick then
					button.ldb_obj.OnClick(button, mouse)
				end
			end)
			local reference = os.getenv("DTE_TITAN_LDB")
			if reference then
				local file = assert(io.open(reference))
				local source = file:read("*a"); file:close()
				local scripts = assert(source:match("(local function GenTooltipScripts%(frame%).-)\n%-%-%-Update Titan button"),
					"Installed Titan dispatch function not found")
				env.Titan_Debug = { Out = function() end }
				env.Titan_G = { plugins = {
					OnEnter = function() error("Titan fallback must not replace the broker's own hover") end,
					OnLeave = function() error("Titan fallback must not replace the broker's own leave") end,
				} }
				titan.registry = { id = "DoctorsRaidBuffs" }
				setfenv(assert(loadstring(scripts .. "\nreturn GenTooltipScripts")), env)()(titan)
				self.nativeTitanDispatch = true
			end
			if not initial then ns.RefreshRaidBuffs() end
			return self.named.DoctorsRaidBuffsTitanClick
		end
		function world:secureClick(mouse)
			local button = self.named.DoctorsRaidBuffsTitanClick
			assert.is_truthy(button)
			if self.combat or not button:IsVisible() then return end
			button:Fire("PreClick", mouse or "LeftButton")
			button:Fire("OnClick", mouse or "LeftButton")
			button:Fire("PostClick", mouse or "LeftButton")
		end
		function world:raidClick(mouse)
			local button = self.named.DoctorsRaidBuffsTitanClick
			if button and button:IsVisible() then self:secureClick(mouse)
			elseif self.titan:IsVisible() then self.titan:Fire("OnClick", mouse or "LeftButton") end
		end
		local library = {}
		function library:GetDataObjectByName(name) return world.objects[name] end
		function library:NewDataObject(name, object)
			world.objects[name] = object
			if world.initialRaidTitan then world:attachRaidTitan(true) end
			return object
		end
		env.TITAN_PANEL_MOVING = 0
		env.LibStub = function(name)
			if name == "LibDataBroker-1.1" then return library end
		end
		ns.OpenSettingsTab = function(key) world.openedTab = key; return true end
		env.MenuUtil = { CreateContextMenu = function() error("Raid Buffs must not open context menus") end }
		world:load("RaidBuffsBroker.lua")
		world:event("PLAYER_LOGIN")
	end
	return world, ns
end

describe("Doctor's Raid Buffs", function()
	describe("druid hardware self casting", function()
		local function soloLogin(change, enabled)
			return setup({ raidBuffs = { enabled = enabled ~= false, profiles = { [1] = "HEALER" } } },
				true, true, function(world)
					world.units.player, world.party, world.role = "DRUID", false, "HEALER"
					world.initialRaidTitan = true
					world.known[9885] = true
					if change then change(world) end
				end)
		end

		it("arms solo Gift on initial broker registration for missing and expiring self buffs", function()
			for _, expiring in ipairs({ false, true }) do
				local world, ns = soloLogin(function(current)
					current.known[21849], current.known[21850] = true, true
					current.counts[17021], current.counts[17026] = 9, 1
					if expiring then
						current.auras[21850] = { spellId = 21850, duration = 3600,
							expirationTime = current.now + 599 }
					end
				end)
				local button = world.named.DoctorsRaidBuffsTitanClick
				assert.is_truthy(button)
				assert.equals(button.nativeClick, button.scripts.OnClick)
				assert.equals("spell", button.attributes.type1)
				assert.equals(21850, button.attributes.spell1)
				assert.equals("player", button.attributes.unit)
				assert.equals(world.titan:GetLeft(), button:GetLeft())
				assert.equals(world.titan:GetWidth(), button:GetWidth())
				assert.equals(expiring and "Self buff expiring" or "Self buff missing",
					world.objects.DoctorsRaidBuffs.text)
				local model = ns.RaidBuffAvailabilitySnapshot()
				assert.is_nil(model.state.channel)
				assert.equals("mark", model.available[1].goal.key)
				assert.same({ "Yourself" }, model.available[1].providers)
				assert.matches("Yourself", world:tooltip())
				world:secureClick()
				assert.equals(1, world.casts)
				assert.equals(21850, world.castSpell)
				assert.equals("player", world.castUnit)
				assert.equals(0, #world.chat)
				assert.is_nil(button.attributes.type1)
			end
		end)

		it("arms solo Mark initially and disarms reagent drift instead of substituting another cast", function()
			local world, ns = soloLogin(function(current)
				current.known[21850] = true
			end)
			local button = world.named.DoctorsRaidBuffsTitanClick
			assert.equals(9885, button.attributes.spell1)
			assert.equals("Self buff missing", world.objects.DoctorsRaidBuffs.text)
			world:secureClick()
			assert.equals(1, world.casts)
			assert.equals(9885, world.castSpell)
			world.counts[17026] = 1
			ns.RefreshRaidBuffs()
			assert.equals(21850, button.attributes.spell1)
			world.counts[17026] = 0
			world:secureClick()
			assert.equals(1, world.casts)
			assert.is_nil(button.attributes.type1)
			assert.equals(0, #world.chat)
			assert.is_false(ns.RequestNextRaidBuff())
		end)

		it("keeps initial fresh, unknown, unlearned, tracked-off and globally disabled solo clicks inert", function()
			for _, case in ipairs({
				{ change = function(world) world:aura(9885) end, text = "Self buff active" },
				{ change = function(world) world.auraSecrets[1126] = true end, text = "Self aura unknown" },
				{ change = function(world) world.known = {} end, text = "Self buff missing" },
				{ change = function(world)
					world.env.DoctorsTitanExtensionsCharacterDB.raidBuffs.buffEnabled.mark = false
				end, text = "No group" },
				{ enabled = false, text = "off" },
			}) do
				local world, ns = soloLogin(case.change, case.enabled)
				local button = world.named.DoctorsRaidBuffsTitanClick
				assert.equals(case.text, world.objects.DoctorsRaidBuffs.text)
				if button then
					assert.is_nil(button.attributes.type1)
					world:secureClick()
				end
				assert.is_nil(ns.RaidBuffClickAction())
				assert.is_nil(world.casts)
				assert.equals(0, #world.chat)
				assert.is_false(ns.RequestNextRaidBuff())
				assert.equals(case.enabled ~= false, ns.InitializeRaidBuffs().enabled)
			end
		end)

		local function druid(broker)
			local world, ns = setup(nil, broker)
			world.units.player, world.party, world.role = "DRUID", false, "HEALER"
			ns.SetRaidBuffProfile(1, "HEALER")
			world.known[9885] = true
			return world, ns
		end

		it("keeps tracked Wild available solo for a healer and excludes disabled tracking", function()
			local world, ns = druid()
			local model = ns.RaidBuffAvailabilitySnapshot()
			assert.equals("mark", model.available[1].goal.key)
			assert.same({ "Yourself" }, model.available[1].providers)
			assert.equals("ff0000", model.available[1].color)
			assert.same({ kind = "spell", key = "mark", spell = 9885 }, ns.RaidBuffClickAction())
			ns.SetRaidBuffGoalEnabled("mark", false)
			assert.equals(0, #ns.RaidBuffAvailabilitySnapshot().available)
			assert.is_nil(ns.RaidBuffClickAction())
			assert.equals(0, #world.chat)
		end)

		for _, group in ipairs({ "party", "raid" }) do
			it("puts tracked self Wild first in Available without changing " .. group .. " requests", function()
				local world, ns = druid()
				world.party, world.members = true, 2
				world.raid = group == "raid"
				world.units.party1, world.units.party2 = "PRIEST", "DRUID"
				world.units.raid1, world.units.raid2 = "PRIEST", "DRUID"
				local model = ns.RaidBuffAvailabilitySnapshot()
				assert.equals("mark", model.available[1].goal.key)
				assert.equals("fortitude", model.available[2].goal.key)
				assert.is_truthy(table.concat(model.available[1].providers, ", "):find("Yourself", 1, true))
				assert.equals("ff0000", model.available[1].color)
				world:aura(9885)
				local action = ns.RaidBuffClickAction()
				assert.equals("request", action.kind)
				assert.equals("fortitude", action.key)
				assert.is_true(ns.RequestNextRaidBuff(action))
				assert.equals(group == "raid" and "RAID" or "PARTY", world.chat[1].channel)
				assert.matches("Power Word: Fortitude", world.chat[1].message)
			end)
		end

		it("uses the highest known Gift and only its verified bag reagent, otherwise highest Mark", function()
			local world, ns = druid()
			world.known[21849], world.known[21850], world.counts[17021], world.counts[17026] = true, true, 9, 1
			assert.equals(21850, ns.RaidBuffClickAction().spell)
			world.counts[17026] = 0
			assert.equals(9885, ns.RaidBuffClickAction().spell)
			world.known[21850] = false
			assert.equals(21849, ns.RaidBuffClickAction().spell)
			world.counts[17021], world.known[9885], world.known[5232] = 0, false, true
			assert.equals(5232, ns.RaidBuffClickAction().spell)
			assert.equals(0, #world.chat)
		end)

		it("casts missing or orange self aura once without chat and skips green to a teammate request", function()
			local world, ns = druid(true)
			world.party, world.members, world.units.party1 = true, 1, "PRIEST"
			world.known[21850], world.counts[17026] = true, 1
			local button = world:attachRaidTitan()
			assert.equals(button.nativeClick, button.scripts.OnClick)
			assert.same({ "LeftButtonUp", "RightButtonUp" }, button.clicks)
			assert.equals("[combat] hide; show", button.parent.driver)
			assert.is_false(button.attributes.useOnKeyDown)
			assert.equals(21850, button.attributes.spell1)
			assert.equals("player", button.attributes.unit)
			world:secureClick()
			assert.equals(1, world.casts); assert.equals(21850, world.castSpell)
			assert.equals("player", world.castUnit); assert.equals(0, #world.chat)
			assert.is_nil(button.attributes.type1); assert.is_nil(button.attributes.spell1)
			assert.is_nil(button.attributes.unit)
			world.auras[21850] = { spellId = 21850, duration = 3600, expirationTime = world.now + 599 }
			ns.RefreshRaidBuffs()
			world:secureClick()
			assert.equals(2, world.casts); assert.equals(0, #world.chat)
			world.auras[21850].expirationTime = world.now + 600
			ns.RefreshRaidBuffs()
			world:secureClick()
			assert.equals(2, world.casts); assert.equals(1, #world.chat)
			assert.equals("PARTY", world.chat[1].channel)
			assert.matches("Power Word: Fortitude", world.chat[1].message)
			ns.RefreshRaidBuffs()
			world:secureClick()
			assert.equals(2, #world.chat); assert.matches("Divine Spirit", world.chat[2].message)
			world.auras[21850].expirationTime = world.now + 3600
			world.now = world.now + 3
			ns.RefreshRaidBuffs()
			world:secureClick()
			assert.equals(2, #world.chat)
		end)

		it("casts Mark without the highest Gift reagent and lets tracking off proceed to raid requests", function()
			local world, ns = druid(true)
			world.known[21850], world.known[21849], world.counts[17021] = true, true, 10
			world:attachRaidTitan()
			world:secureClick()
			assert.equals(1, world.casts); assert.equals(9885, world.castSpell)
			assert.equals("player", world.castUnit); assert.equals(0, #world.chat)
			world.raid, world.members = true, 2
			world.units.raid1, world.units.raid2 = "DRUID", "PRIEST"
			ns.SetRaidBuffGoalEnabled("mark", false)
			world:secureClick()
			assert.equals(1, world.casts); assert.equals(1, #world.chat)
			assert.equals("RAID", world.chat[1].channel)
			assert.matches("Power Word: Fortitude", world.chat[1].message)
		end)

		it("skips fresh self and teammate buffs but requests the next orange tracked teammate buff", function()
			local world, ns = druid(true)
			world.party, world.members, world.units.party1 = true, 1, "PRIEST"
			world:aura(1126)
			world.auras[1243] = { spellId = 1243, duration = 3600, expirationTime = world.now + 599 }
			world:attachRaidTitan()
			world:secureClick()
			assert.equals(1, #world.chat); assert.matches("Power Word: Fortitude", world.chat[1].message)
			assert.is_nil(world.casts)
			world.auras[1243].expirationTime = world.now + 3600
			world.now = world.now + 3
			ns.RefreshRaidBuffs()
			world:secureClick()
			assert.equals(2, #world.chat); assert.matches("Divine Spirit", world.chat[2].message)
			assert.is_nil(world.casts)
		end)

		it("never casts or retries from refreshes, broker fallback or combat and never chats while solo", function()
			local world, ns = druid(true)
			local button = world:attachRaidTitan()
			world:tick(1); world:event("BAG_UPDATE_DELAYED"); world:event("SPELLS_CHANGED")
			assert.is_nil(world.casts); assert.equals(0, #world.chat)
			world.objects.DoctorsRaidBuffs.OnClick(nil, "LeftButton")
			assert.is_nil(world.casts); assert.equals(0, #world.chat)
			world.combat = true
			world:event("PLAYER_REGEN_DISABLED"); ns.RefreshRaidBuffs(); world:tick(1)
			world:secureClick(); world.objects.DoctorsRaidBuffs.OnClick(nil, "LeftButton")
			local action, problem = ns.RaidBuffClickAction()
			assert.is_nil(action)
			assert.matches("Not in a party", problem)
			assert.is_nil(world.casts); assert.equals(0, #world.chat)
			world.combat = false
			world:event("PLAYER_REGEN_ENABLED")
			world:secureClick("RightButton")
			assert.equals("raidBuffs", world.openedTab)
			assert.equals(0, #world.chat); assert.is_nil(world.casts)
			ns.SetRaidBuffEnabled(false)
			assert.is_false(button:IsVisible())
			assert.is_nil(button.attributes.type1); assert.is_nil(ns.RaidBuffClickAction())
		end)

		it("fails closed for unknown aura, spell knowledge, count, combat and player class", function()
			for _, change in ipairs({
				function(world) world.auraSecrets[1126] = true end,
				function(world) world:aura(1126, world.now + 800) end,
				function(world) world.auraError = true end,
				function(world) world.env.C_SpellBook.IsSpellKnown = function() error("restricted") end end,
				function(world) world.env.C_SpellBook.IsSpellKnown = function() return "yes" end end,
				function(world) local secret = {}; world.secrets[secret] = true
					world.env.C_SpellBook.IsSpellKnown = function() return secret end end,
				function(world) world.known = {} end,
				function(world) world.known[21850] = true
					world.env.C_Item.GetItemCount = function() error("restricted") end end,
				function(world) world.known[21850] = true
					world.env.C_Item.GetItemCount = function() return -1 end end,
				function(world) world.known[21850] = true
					local secret = {}; world.secrets[secret] = true
					world.env.C_Item.GetItemCount = function() return secret end end,
				function(world) world.env.InCombatLockdown = function() return nil end end,
				function(world) world.units.player = nil end,
			}) do
				local world, ns = druid()
				change(world)
				assert.is_nil(ns.RaidBuffClickAction())
				assert.is_nil(world.casts); assert.equals(0, #world.chat)
			end
		end)

		it("does not substitute a changed aura, reagent, class, setting, target geometry or chat goal on click", function()
			for _, change in ipairs({
				function(world) world:aura(1126) end,
				function(world) world.auraSecrets[1126] = true end,
				function(world) world.counts[17026] = 0 end,
				function(world) world.units.player = "MAGE" end,
				function(_, ns) ns.InitializeRaidBuffs().buffEnabled.mark = false end,
				function(_, ns) ns.InitializeRaidBuffs().enabled = false end,
				function(world) world.titan.left = 300 end,
				function(world) world.titan:Hide() end,
				function(world) world.titan.ldb_obj = {} end,
			}) do
				local world, ns = druid(true)
				world.known[21850], world.counts[17026] = true, 1
				local button = world:attachRaidTitan()
				change(world, ns)
				world:secureClick()
				assert.is_nil(world.casts); assert.equals(0, #world.chat)
				assert.is_nil(button.attributes.type1)
			end
			local world, ns = druid(true)
			world.party, world.members, world.units.party1 = true, 1, "PRIEST"
			world:aura(1126)
			world:attachRaidTitan()
			world:aura(1243)
			world:secureClick()
			assert.is_nil(world.casts); assert.equals(0, #world.chat)
			ns.RefreshRaidBuffs()
			world:secureClick()
			assert.equals(1, #world.chat); assert.matches("Divine Spirit", world.chat[1].message)
		end)

		it("hides on hidden or overlapping known Titan targets and preserves scaled placement", function()
			local world, ns = druid(true)
			local button = world:attachRaidTitan()
			world.titan:SetScale(0.8)
			ns.RefreshRaidBuffs()
			assert.equals(80, button:GetLeft())
			assert.equals(128, button:GetWidth())
			local other = world.env.CreateFrame("Button", nil, world.env.UIParent)
			other.left, other.bottom = 80, 560
			other:SetSize(128, 16)
			world.env.TitanPanelDoctorsRaidConsumablesButton = other
			ns.RefreshRaidBuffs()
			assert.is_false(button:IsVisible()); assert.is_nil(button.attributes.type1)
			other:Hide(); ns.RefreshRaidBuffs()
			assert.is_true(button:IsVisible())
			world.titan:Hide(); ns.RefreshRaidBuffs()
			assert.is_false(button:IsVisible()); assert.equals(0, #world.chat)
		end)
	end)
	it("checks only player auras and accepts every verified single/group equivalent", function()
		local world, ns = setup()
		for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
			local profile = goal.profile or "CASTER"
			ns.SetRaidBuffProfile(1, profile)
			for _, spell in ipairs(goal.spells) do
				world.auras = {}
				assert.equals("missing", world:row(goal.key).status)
				world:aura(spell)
				assert.equals("active", world:row(goal.key).status)
			end
		end
		world.env.C_UnitAuras.GetAuraDataByIndex = function() error("Never scan group auras") end
		assert.is_truthy(ns.RaidBuffSnapshot())
	end)

	local function availability(ns, key)
		local model = ns.RaidBuffAvailabilitySnapshot()
		for _, section in ipairs({ "available", "unavailable", "unknown" }) do
			for _, row in ipairs(model[section]) do
				if row.goal.key == key then return row, section end
			end
		end
	end

	describe("Raid Buffs read-only availability hover", function()
		local function titanHover(world)
			local object, tip = world.objects.DoctorsRaidBuffs, world.env.GameTooltip
			world:attachRaidTitan()
			if not world.nativeTitanDispatch then
				world.titan:SetScript("OnEnter", function(self)
					if object.OnEnter then object.OnEnter(self)
					else object.OnTooltipShow(tip); tip:Show() end
				end)
				world.titan:SetScript("OnLeave", function(self)
					if object.OnLeave then object.OnLeave(self) else tip:Hide() end
				end)
			end
			tip.GetLeftLine = nil
			tip:Hide()
			return world.titan, tip
		end

		it("owns Titan hover explicitly and renders classic native columns even when disabled", function()
			for _, soloDruid in ipairs({ false, true }) do
				local world, ns = setup(nil, true, true, function(current)
					if soloDruid then current.units.player, current.party = "DRUID", false end
				end)
				local button, tip = titanHover(world)
				assert.is_function(world.objects.DoctorsRaidBuffs.OnEnter)
				assert.is_function(world.objects.DoctorsRaidBuffs.OnLeave)
				button:Fire("OnEnter")
				assert.equals(button, tip:GetOwner())
				assert.is_true(tip:IsShown())
				assert.equals("Doctor's Raid Buffs", tip.lines[1].left)
				assert.equals("Disabled", tip.lines[2].left)
				local model = ns.RaidBuffAvailabilitySnapshot()
				assert.equals(#model.available + #model.unavailable + #model.unknown, #tip.raidBuffAvailabilityRows)
				assert.is_true(tip.raidBuffAvailabilityRows[1]:IsShown())
				assert.is_false(ns.InitializeRaidBuffs().enabled)
				button:Fire("OnLeave")
				assert.is_false(tip:IsShown())
				for _, row in ipairs(tip.raidBuffAvailabilityRows) do assert.is_false(row:IsShown()) end
				world:tick(2)
				assert.is_false(tip:IsShown())
				assert.is_nil(world.casts)
				assert.equals(0, #world.chat)
			end
		end)

		it("shares native and secure hover through transitions, re-entry, refresh and combat", function()
			local world, ns = setup(nil, true, false, function(current)
				current.units.player, current.party, current.role = "DRUID", false, "HEALER"
				current.known[9885] = true
			end)
			local button, tip = titanHover(world)
			local overlay = world.named.DoctorsRaidBuffsTitanClick
			assert.is_truthy(overlay)
			assert.equals(overlay.nativeClick, overlay.scripts.OnClick)
			local armed = overlay.attributes.spell1
			for _, grouped in ipairs({ false, true }) do
				world.party = grouped
				ns.RefreshRaidBuffs()
				button:Fire("OnEnter")
				overlay:Fire("OnEnter")
				button:Fire("OnLeave")
				assert.equals(overlay, tip:GetOwner())
				assert.is_true(tip:IsShown())
				assert.matches("Mark of the Wild", tip.raidBuffAvailabilityRows[1].name.text)
				assert.equals(grouped and "Yourself, party4 name" or "Yourself", tip.raidBuffAvailabilityRows[1].bags.text)
				local first, count = tip.raidBuffAvailabilityRows[1], #tip.lines
				world:tick(2)
				assert.equals(first, tip.raidBuffAvailabilityRows[1])
				assert.equals(count, #tip.lines)
				assert.equals(armed, overlay.attributes.spell1)
				overlay:Fire("OnLeave")
				assert.is_false(tip:IsShown())
				overlay:Fire("OnEnter")
				assert.is_true(tip:IsShown())
				overlay:Hide()
				assert.is_false(tip:IsShown())
				ns.RefreshRaidBuffs()
				overlay:Fire("OnEnter")
				button:Fire("OnEnter")
				overlay:Fire("OnLeave")
				assert.equals(button, tip:GetOwner())
				assert.is_true(tip:IsShown())
				button:Hide()
				assert.is_false(tip:IsShown())
				button:Show()
			end
			world.combat = true
			button:Fire("OnEnter")
			world:tick(2)
			assert.is_true(tip:IsShown())
			button:Fire("OnLeave")
			assert.is_nil(world.casts)
			assert.equals(0, #world.chat)
		end)

		it("shows minimal empty or unknown status without stale rows or action effects", function()
			local world, ns = setup(nil, true)
			local button, tip = titanHover(world)
			button:Fire("OnEnter")
			local rows = tip.raidBuffAvailabilityRows
			for _, goal in ipairs(ns.RAID_BUFF_GOALS) do ns.SetRaidBuffGoalEnabled(goal.key, false) end
			assert.equals("No tracked buffs", tip.lines[#tip.lines].left)
			for _, row in ipairs(rows) do assert.is_false(row:IsShown()) end
			button:Fire("OnLeave")
			world.units.player = nil
			button:Fire("OnEnter")
			local text = {}
			for _, line in ipairs(tip.lines) do text[#text + 1] = line.left end
			assert.matches("Class: Unknown", table.concat(text, "\n"))
			tip:SetOwner(world.env.UIParent, "ANCHOR_BOTTOM")
			tip:ClearLines(); tip:AddLine("Other tooltip")
			button:Fire("OnLeave")
			world:tick(2)
			assert.is_true(tip:IsShown())
			assert.equals(1, #tip.lines)
			assert.equals("Other tooltip", tip.lines[1].left)
			assert.is_nil(world.casts)
			assert.equals(0, #world.chat)
		end)

		it("uses the short Buffs broker label without changing off status, identity, icon or branded tooltip", function()
			local world, ns = setup(nil, true, true)
			local object = world.objects.DoctorsRaidBuffs
			assert.equals("Buffs", object.label)
			assert.equals("Buffs: ", object.label .. ": ")
			assert.equals("off", object.text)
			assert.equals(135987, object.icon)
			local tip = nativeTooltip(world)
			object.OnTooltipShow(tip)
			assert.equals("Doctor's Raid Buffs", tip.lines[1].left)
			assert.is_table(tip.raidBuffAvailabilityRows[1].bags)
			assert.is_false(ns.InitializeRaidBuffs().enabled)
			assert.equals(0, #world.chat)
		end)
		it("renders concise native availability sections rather than the old narrative tooltip", function()
			local world, ns = setup()
			world.members, world.units.party1 = 1, "PRIEST"
			local tip = nativeTooltip(world)
			ns.AddRaidBuffTooltip(tip)
			local lines = {}
			for _, line in ipairs(tip.lines) do lines[#lines + 1] = line.left end
			assert.matches("Available", table.concat(lines, "\n"))
			assert.matches("Unavailable", table.concat(lines, "\n"))
			assert.is_not.matches("potential providers", table.concat(lines, "\n"))
			assert.is_not.matches("cooldown", table.concat(lines, "\n"))
			assert.equals(5, #tip.raidBuffAvailabilityRows)
		end)
		it("partitions enabled compatible goals once and refreshes provider names and group changes", function()
			local world, ns = setup()
			world.members = 2
			world.units.party1, world.units.party2 = "PRIEST", "PRIEST"
			local model = ns.RaidBuffAvailabilitySnapshot()
			assert.equals(2, #model.available)
			assert.equals(3, #model.unavailable)
			assert.same({ "party1 name", "party2 name" }, availability(ns, "fortitude").providers)
			local seen = {}
			for _, section in ipairs({ model.available, model.unavailable }) do
				for _, row in ipairs(section) do
					assert.is_nil(seen[row.goal.key]); seen[row.goal.key] = true
				end
			end
			world.env.UnitName = function(unit) return unit == "player" and "Doctor" or "Changed " .. unit end
			assert.same({ "Changed party1", "Changed party2" }, availability(ns, "spirit").providers)
			world.units.party2 = "MAGE"
			assert.equals("available", select(2, availability(ns, "intellect")))
			world.raid, world.members = true, 2
			world.units.raid1, world.units.raid2 = "DRUID", "PALADIN"
			assert.equals("unavailable", select(2, availability(ns, "fortitude")))
			assert.equals("available", select(2, availability(ns, "mark")))
			assert.equals(0, #world.chat)
		end)

		it("includes self even solo, without changing own-class counts, toggles or requests", function()
			local world, ns = setup()
			world.units.player, world.party = "PRIEST", false
			assert.same({ "Yourself" }, availability(ns, "fortitude").providers)
			assert.equals("available", select(2, availability(ns, "spirit")))
			assert.equals("unavailable", select(2, availability(ns, "intellect")))
			assert.is_nil(world:row("fortitude"))
			assert.equals(0, ns.RaidBuffSnapshot().missing)
			assert.is_false(ns.RequestNextRaidBuff())
			ns.SetRaidBuffGoalEnabled("fortitude", false)
			assert.is_nil(availability(ns, "fortitude"))
			assert.is_false(ns.InitializeRaidBuffs().buffEnabled.fortitude)
			assert.equals(0, #world.chat)
		end)

		it("labels the actual raid player once by GUID without deriving an unknown player class from the roster", function()
			local world, ns = setup()
			world.raid, world.members, world.units.player = true, 3, "PRIEST"
			world.units.raid1, world.units.raid2, world.units.raid3 = "PRIEST", "PRIEST", "PRIEST"
			world.env.UnitGUID = function(unit) return unit == "raid2" and "Other" or "Player" end
			world.env.UnitName = function(unit) return unit end
			assert.same({ "Yourself", "raid2" }, availability(ns, "fortitude").providers)
			assert.is_nil(world:row("fortitude"))
			world.units.player = nil
			assert.equals(0, #ns.RaidBuffAvailabilitySnapshot().available)
			assert.is_false(ns.RequestNextRaidBuff())
		end)

		it("never treats unreadable class or roster as proof of availability or absence", function()
			local world, ns = setup()
			world.members, world.units.party1 = 1, nil
			assert.equals("unknown", select(2, availability(ns, "fortitude")))
			assert.equals(0, #ns.RaidBuffAvailabilitySnapshot().unavailable)
			world.units.player = nil
			local model = ns.RaidBuffAvailabilitySnapshot()
			assert.equals(0, #model.available); assert.equals(0, #model.unavailable)
			assert.matches("Class: Unknown", world:tooltip())
			assert.is_false(ns.RequestNextRaidBuff())
		end)

		it("colors actual aura duration boundaries, expired, permanent and restricted states safely", function()
			local world, ns = setup()
			world.now = 100
			for _, case in ipairs({
				{ duration = 3600, remaining = 600, color = "00ff00" },
				{ duration = 3600, remaining = 599, color = "ff8000" },
				{ duration = 100, remaining = 33, color = "00ff00" },
				{ duration = 100, remaining = 32.99, color = "ff8000" },
				{ duration = 100, remaining = 0, color = "ff0000" },
			}) do
				world.auras[1243] = { spellId = 1243, duration = case.duration, expirationTime = world.now + case.remaining }
				assert.equals(case.color, availability(ns, "fortitude").color)
			end
			world:aura(1243, 0)
			assert.equals("00ff00", availability(ns, "fortitude").color)
			world:aura(1243, 700)
			assert.equals("808080", availability(ns, "fortitude").color)
			local secret = {}; world.secrets[secret] = true
			world.auras[1243].duration = secret
			assert.equals("808080", availability(ns, "fortitude").color)
			world.auras[1243].expirationTime = secret
			assert.equals("unknown", availability(ns, "fortitude").status)
			world.auras = {}; world.auraSecrets[1243] = true
			assert.equals("808080", availability(ns, "fortitude").color)
			ns.SetRaidBuffEnabled(false)
			assert.equals("unknown", availability(ns, "mark").status)
			assert.equals("808080", availability(ns, "mark").color)
		end)

		it("keeps every unavailable cell gray even for a currently active buff", function()
			local world, ns = setup()
			world.members, world.units.party1 = 1, "WARRIOR"
			world:aura(1243)
			local row, section = availability(ns, "fortitude")
			assert.equals("active", row.status); assert.equals("unavailable", section)
			assert.equals("808080", row.color)
			local tip = nativeTooltip(world)
			ns.AddRaidBuffTooltip(tip)
			for _, display in ipairs(tip.raidBuffAvailabilityRows) do
				for _, cell in ipairs({ "name", "bags", "total" }) do assert.matches("|cff808080", display[cell].text) end
				assert.same({ 128 / 255, 128 / 255, 128 / 255 }, display.icon.tint)
			end
		end)

		it("reuses native columns, updates countdown while hovered and stops on hide or foreign reuse", function()
			local world, ns = setup()
			world.auras[1243] = { spellId = 1243, duration = 3600, expirationTime = 600 }
			local tip = nativeTooltip(world)
			tip:SetOwner(world.env.UIParent, "ANCHOR_BOTTOM")
			tip:SetScale(0.8); tip:SetMinimumWidth(72, true)
			ns.AddRaidBuffTooltip(tip)
			local first, second = tip.raidBuffAvailabilityRows[1], tip.raidBuffAvailabilityRows[2]
			assert.matches("|cff00ff00", first.name.text)
			assert.same({ 0, 1, 0 }, first.icon.tint)
			assert.equals("LEFT", first.name.align); assert.equals("RIGHT", first.bags.align)
			assert.equals(first.total:GetRight(), second.total:GetRight())
			assert.equals(first.bags:GetRight(), second.bags:GetRight())
			assert.equals(12, first.total:GetLeft() - first.bags:GetRight())
			assert.equals(0.8, tip:GetEffectiveScale())
			assert.equals(world.env.UIParent, tip:GetOwner())
			world.now = 1; world:tick(1)
			assert.equals(first, tip.raidBuffAvailabilityRows[1])
			assert.matches("|cffff8000", first.name.text)
			assert.same({ 1, 128 / 255, 0 }, first.icon.tint)
			assert.matches("9:59", first.total.text)
			ns.SetRaidBuffGoalEnabled("fortitude", false)
			assert.is_not.matches("Fortitude", tip.raidBuffAvailabilityRows[1].name.text)
			ns.SetRaidBuffGoalEnabled("wisdom", false)
			for _, display in ipairs(tip.raidBuffAvailabilityRows) do
				if display:IsShown() then assert.is_not.matches("Wisdom", display.name.text) end
			end
			tip:Hide()
			assert.is_false(first:IsShown())
			assert.equals(72, tip:GetMinimumWidth())
			for _, frame in ipairs(world.frames) do assert.is_nil(frame.scripts.OnUpdate) end
			tip:Show(); ns.AddRaidBuffTooltip(tip); tip:ClearLines(); tip:AddLine("Other tooltip")
			world:tick(2)
			assert.equals(1, #tip.lines); assert.equals("Other tooltip", tip.lines[1].left)
			assert.equals(0, #world.chat)
		end)

		it("resolves icons only through verified catalog IDs and native textures with safe fallback", function()
			local world, ns = setup()
			world.env.C_Spell.GetSpellTexture = function(id) return id == 1243 and 135987 or nil end
			local tip = nativeTooltip(world)
			ns.AddRaidBuffTooltip(tip)
			assert.equals(135987, tip.raidBuffAvailabilityRows[1].icon.texture)
			local secret = {}; world.secrets[secret] = true
			world.env.C_Spell.GetSpellTexture = function() return secret end
			ns.AddRaidBuffTooltip(tip)
			assert.equals(134400, tip.raidBuffAvailabilityRows[1].icon.texture)
		end)
	end)

	describe("Restoration druid blessing capacity", function()
		it("prioritizes Wisdom then Kings using distinct paladins, not one-per-class for priests", function()
			local world, ns = setup()
			world.units.player, world.members = "DRUID", 2
			world.units.party1, world.units.party2 = "PALADIN", "PRIEST"
			ns.SetRaidBuffProfile(1, "HEALER")
			assert.equals("available", select(2, availability(ns, "wisdom")))
			assert.equals("unavailable", select(2, availability(ns, "kings")))
			assert.is_false(world:row("kings").eligible)
			assert.equals("available", select(2, availability(ns, "fortitude")))
			assert.equals("available", select(2, availability(ns, "spirit")))
			world.units.party2 = "PALADIN"
			local model = ns.RaidBuffAvailabilitySnapshot()
			assert.equals("wisdom", model.available[#model.available - 1].goal.key)
			assert.equals("kings", model.available[#model.available].goal.key)
			assert.is_true(world:row("kings").eligible)
			ns.SetRaidBuffGoalEnabled("wisdom", false)
			world.members = 1
			assert.is_nil(availability(ns, "wisdom"))
			assert.equals("available", select(2, availability(ns, "kings")))
		end)

		it("deduplicates GUIDs or names and recomputes capacity on raid roster changes", function()
			local world, ns = setup()
			world.units.player, world.raid, world.members = "DRUID", true, 3
			world.units.raid1, world.units.raid2, world.units.raid3 = "DRUID", "PALADIN", "PALADIN"
			world.env.UnitGUID = function(unit)
				return (unit == "player" or unit == "raid1") and "Druid" or "Paladin"
			end
			ns.SetRaidBuffProfile(1, "HEALER")
			assert.equals("unavailable", select(2, availability(ns, "kings")))
			world.env.UnitGUID = function(unit) return unit end
			assert.equals("available", select(2, availability(ns, "kings")))
			world.env.UnitGUID = nil
			world.env.UnitName = function(unit) return unit == "player" and "Doctor" or "Duplicate" end
			assert.equals("unavailable", select(2, availability(ns, "kings")))
			world.members = 2
			world:event("GROUP_ROSTER_UPDATE")
			assert.equals("unavailable", select(2, availability(ns, "kings")))
		end)

		it("never alternates overwriting blessings from one paladin and retains other roles and own-class exclusion", function()
			local world, ns = setup()
			world.units.player, world.members, world.units.party1 = "DRUID", 1, "PALADIN"
			ns.SetRaidBuffProfile(1, "HEALER")
			assert.is_true(ns.RequestNextRaidBuff())
			assert.matches("Wisdom", world.chat[1].message)
			world:aura(19742)
			world.now = 3
			assert.is_false(ns.RequestNextRaidBuff())
			world.units.party2, world.members = "PALADIN", 2
			assert.is_true(ns.RequestNextRaidBuff())
			assert.matches("Kings", world.chat[2].message)
			ns.SetRaidBuffProfile(1, "CASTER")
			assert.is_nil(world:row("kings"))
			ns.SetRaidBuffProfile(1, "TANK")
			assert.is_nil(world:row("wisdom"))
			assert.is_truthy(world:row("kings"))
			world.units.player = "PALADIN"; ns.SetRaidBuffProfile(1, "HEALER")
			assert.is_nil(world:row("wisdom"))
			assert.is_nil(world:row("kings"))
			assert.is_false(ns.RequestNextRaidBuff())
		end)
	end)

	it("never reports restricted, erroring, absent API or malformed auras as missing", function()
		local world = setup()
		world.auraSecrets[1243] = true
		assert.equals("unknown", world:row("fortitude").status)
		world:aura(21564)
		assert.equals("active", world:row("fortitude").status)
		world.auras = {}; world.auraSecrets = {}
		world.auras[1243] = { spellId = 1243, expirationTime = "unreadable" }
		assert.equals("unknown", world:row("fortitude").status)
		world.auras = {}; world.auraError = true
		assert.equals("unknown", world:row("fortitude").status)
		world.auraError = nil; world.env.C_Secrets = nil
		assert.equals("unknown", world:row("fortitude").status)
		world.env.C_UnitAuras = nil
		assert.equals("unknown", world:row("fortitude").status)
	end)

	it("handles secret aura records, secret expiration and silent restricted nils", function()
		local world = setup()
		local hidden = {}
		world.secrets[hidden] = true; world.auras[1243] = hidden
		assert.equals("unknown", world:row("fortitude").status)
		world.auras[1243] = { spellId = 1243, expirationTime = hidden }
		assert.equals("unknown", world:row("fortitude").status)
		world.auras = {}
		world.env.C_Secrets.ShouldSpellAuraBeSecret = function() end
		assert.equals("unknown", world:row("fortitude").status)
	end)

	it("treats expired auras as missing and permanent auras as active", function()
		local world = setup()
		world.now = 50
		world:aura(1243, 49)
		assert.equals("missing", world:row("fortitude").status)
		world:aura(1243, 0)
		assert.equals("active", world:row("fortitude").status)
	end)

	it("updates potential providers on roster/class changes without inspecting spell knowledge", function()
		local world, ns = setup()
		assert.equals(5, ns.RaidBuffSnapshot().missing)
		world.units.party1 = "ROGUE"
		world:event("GROUP_ROSTER_UPDATE")
		assert.equals(3, ns.RaidBuffSnapshot().missing)
		assert.is_false(world:row("fortitude").eligible)
		world.units.party2 = "DRUID"
		assert.equals(2, ns.RaidBuffSnapshot().missing)
		assert.same({ "party2 name", "party4 name" }, world:row("mark").providers)
		assert.matches("Available", world:tooltip())
		assert.equals(0, #world.chat)
	end)

	it("selects compatible roles and one blessing from the currently active native spec group", function()
		local world, ns = setup()
		assert.is_truthy(world:row("wisdom")); assert.is_nil(world:row("might")); assert.is_nil(world:row("kings"))
		ns.SetRaidBuffProfile(2, "MELEE"); world.group = 2
		assert.is_truthy(world:row("might")); assert.is_nil(world:row("intellect")); assert.is_nil(world:row("wisdom"))
		ns.SetRaidBuffProfile(2, "TANK")
		assert.is_truthy(world:row("kings")); assert.is_nil(world:row("might"))
		ns.SetRaidBuffProfile(2, "AUTO"); world.role = "HEALER"
		assert.equals("HEALER", ns.RaidBuffSnapshot().profile)
		assert.is_truthy(world:row("spirit"))
	end)

	it("exposes unsupported hybrid roles instead of guessing retail spec IDs or form", function()
		local world, ns = setup()
		world.units.player = "DRUID"
		ns.SetRaidBuffProfile(1, "AUTO")
		assert.is_nil(ns.RaidBuffSnapshot().profile)
		assert.equals(1, #ns.RaidBuffSnapshot().goals)
		assert.matches("Role: Unknown", world:tooltip())
		world.units.player = "MAGE"
		assert.equals("CASTER", ns.RaidBuffSnapshot().profile)
		world.units.player = "WARRIOR"
		assert.is_nil(ns.RaidBuffSnapshot().profile)
		world.role = "DAMAGER"
		assert.equals("MELEE", ns.RaidBuffSnapshot().profile)
		world.env.C_SpecializationInfo = nil
		world.units.player = "DRUID"
		assert.is_nil(ns.RaidBuffSnapshot().profile)
	end)

	it("uses exact per-buff messages with literal-safe own-player substitution", function()
		local world, ns = setup()
		world.playerName = "Doctor%One"
		world:aura(21850)
		assert.is_true(ns.SetRaidBuffMessage("fortitude", "100% {buff} for {player}! {other}"))
		assert.is_true(ns.SetRaidBuffMessage("intellect", "Please: {buff} -> {player}"))
		assert.is_true(ns.RequestNextRaidBuff())
		assert.same({ message = "100% Power Word: Fortitude for Doctor%One! {other}", channel = "PARTY" }, world.chat[1])
		assert.is_true(ns.RequestNextRaidBuff())
		assert.equals("Please: Arcane Intellect -> Doctor%One", world.chat[2].message)
	end)

	it("routes raid before party and recomputes group availability on each click", function()
		local world, ns = setup()
		world.raid = true
		world.members = 3
		world.units = { player = "DRUID", raid1 = "PRIEST", raid2 = "MAGE", raid3 = "DRUID" }
		assert.is_true(ns.RequestNextRaidBuff())
		assert.equals("RAID", world.chat[1].channel)
		world.now = 3; world.raid = false
		world.units = { player = "DRUID", party1 = "MAGE" }; world.members = 1
		world:aura(21850)
		assert.is_true(ns.RequestNextRaidBuff())
		assert.equals("PARTY", world.chat[2].channel)
		assert.matches("Arcane Intellect", world.chat[2].message)
	end)

	it("sends two buffs on ten rapid hardware clicks, without queues, and allows exactly five seconds", function()
		local world, ns = setup(nil, true)
		world.units = { player = "ROGUE", party1 = "PRIEST", party2 = "DRUID" }; world.members = 2
		ns.SetRaidBuffProfile(1, "TANK")
		local object = world.objects.DoctorsRaidBuffs
		for _ = 1, 10 do object.OnClick(nil, "LeftButton") end
		assert.equals(2, #world.chat)
		assert.matches("Power Word: Fortitude", world.chat[1].message)
		assert.matches("Mark of the Wild", world.chat[2].message)
		world.now = 4.999
		local sent, message = ns.RequestNextRaidBuff()
		assert.is_false(sent); assert.matches("same%-buff cooldown %(5 seconds%)", message)
		assert.equals(2, ns.RaidBuffSnapshot().missing)
		assert.matches("Missing", world:tooltip())
		world.now = 5
		world:event("GROUP_ROSTER_UPDATE"); world:event("UNIT_AURA", "player"); world:tick()
		assert.equals(2, #world.chat)
		object.OnClick(nil, "LeftButton")
		assert.matches("Power Word: Fortitude", world.chat[3].message)
		object.OnClick(nil, "LeftButton")
		assert.matches("Mark of the Wild", world.chat[4].message)
		assert.is_false(ns.RequestNextRaidBuff())
	end)

	it("announces five different eligible buffs immediately on separate hardware clicks", function()
		local world, ns = setup(nil, true)
		world:attachRaidTitan()
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED")
		for index, key in ipairs({ "fortitude", "mark", "intellect", "spirit", "wisdom" }) do
			assert.is_true(ns.SetRaidBuffMessage(key, key))
			world:raidClick()
			assert.equals(key, world.chat[index].message)
		end
		assert.equals(0, world.now)
		assert.is_false(ns.RequestNextRaidBuff())
		assert.equals(5, #world.chat)
	end)

	it("routes combat clicks through native Titan with the druid spell overlay hidden and independent cooldowns", function()
		local world, ns = setup(nil, true, false, function(current)
			current.units = { player = "DRUID", party1 = "PRIEST", party2 = "MAGE" }
			current.members, current.known[9885] = 2, true
		end)
		ns.SetRaidBuffGoalEnabled("spirit", false)
		local overlay = world:attachRaidTitan()
		if os.getenv("DTE_TITAN_LDB") then assert.is_true(world.nativeTitanDispatch) end
		assert.equals("spell", overlay.attributes.type1)
		local attributes = {}
		for key, value in pairs(overlay.attributes) do attributes[key] = value end
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED"); world:tick(1)
		assert.is_false(overlay:IsVisible())
		assert.is_true(world.titan:IsVisible())
		assert.equals("request", ns.RaidBuffClickAction().kind)
		assert.equals("2 missing", world.objects.DoctorsRaidBuffs.text)
		assert.matches("Power Word: Fortitude", world:tooltip())
		for _ = 1, 10 do
			local before = #world.chat
			world:raidClick()
			assert.is_true(#world.chat <= before + 1)
		end
		assert.equals(2, #world.chat)
		assert.matches("Power Word: Fortitude", world.chat[1].message)
		assert.matches("Arcane Intellect", world.chat[2].message)
		assert.is_nil(world.casts)
		assert.same(attributes, overlay.attributes)
		local combatAPI = world.env.InCombatLockdown
		world.env.InCombatLockdown = function() return nil end
		world.now = 4.999
		world:raidClick()
		assert.equals(2, #world.chat)
		world.now = 5
		world:event("UNIT_AURA", "player"); world:event("GROUP_ROSTER_UPDATE"); world:tick(1)
		assert.equals(2, #world.chat)
		assert.equals("request", ns.RaidBuffClickAction().kind)
		world:raidClick(); world:raidClick(); world:raidClick()
		assert.equals(4, #world.chat)
		assert.matches("Power Word: Fortitude", world.chat[3].message)
		assert.matches("Arcane Intellect", world.chat[4].message)
		assert.same(attributes, overlay.attributes)
		assert.is_nil(world.casts)
		world:raidClick("RightButton")
		assert.equals("raidBuffs", world.openedTab)
		assert.equals(4, #world.chat)
		world.env.InCombatLockdown = combatAPI
		world.combat = false
		world:event("PLAYER_REGEN_ENABLED"); world:tick(1)
		assert.is_true(overlay:IsVisible())
		assert.equals(overlay.nativeClick, overlay.scripts.OnClick)
		assert.is_nil(world.casts)
		assert.equals(4, #world.chat)
		world:raidClick()
		assert.equals(1, world.casts)
		assert.equals(9885, world.castSpell)
		assert.equals(4, #world.chat)
	end)

	local function unreadableCombat(world, mode)
		if mode == "nil" then world.env.InCombatLockdown = function() return nil end
		elseif mode == "error" then world.env.InCombatLockdown = function() error("unreadable") end
		elseif mode == "missing" then world.env.InCombatLockdown = nil
		else
			local secret = {}
			world.secrets[secret] = true
			world.env.InCombatLockdown = function() return secret end
		end
	end

	local function prearmedDruid()
		local world, ns = setup(nil, true, false, function(current)
			current.units = { player = "DRUID", party1 = "PRIEST" }
			current.members, current.known[9885] = 1, true
		end)
		local overlay = world:attachRaidTitan()
		assert.equals("spell", overlay.attributes.type1)
		assert.equals(9885, overlay.attributes.spell1)
		return world, ns, overlay
	end

	it("clears visible prearmed spells on unreadable lockdown outside actual combat before projecting chat", function()
		for _, mode in ipairs({ "nil", "error", "missing", "secret" }) do
			local world, ns, overlay = prearmedDruid()
			unreadableCombat(world, mode)
			ns.RefreshRaidBuffs()
			assert.is_true(overlay:IsVisible())
			assert.is_nil(overlay.attributes.type1)
			assert.is_nil(overlay.attributes.spell1)
			assert.equals("request", ns.RaidBuffClickAction().kind)
			world:raidClick()
			assert.is_nil(world.casts)
			assert.equals(1, #world.chat)
			assert.matches("Power Word: Fortitude", world.chat[1].message)
			world:raidClick()
			assert.is_nil(world.casts)
			assert.equals(2, #world.chat)
			assert.matches("Divine Spirit", world.chat[2].message)
			world:raidClick()
			assert.equals(2, #world.chat)
		end
	end)

	it("disarms an immediate unreadable-lockdown click before native casting and requires a fresh selection click", function()
		for _, mode in ipairs({ "nil", "error", "missing", "secret" }) do
			local world, ns, overlay = prearmedDruid()
			unreadableCombat(world, mode)
			assert.equals("request", ns.RaidBuffClickAction().kind)
			world:raidClick()
			assert.is_nil(world.casts)
			assert.equals(0, #world.chat)
			assert.is_nil(overlay.attributes.type1)
			assert.is_nil(overlay.attributes.spell1)
			assert.matches("Selection changed", world.messages[#world.messages])
			world:raidClick()
			assert.is_nil(world.casts)
			assert.equals(1, #world.chat)
			assert.matches("Power Word: Fortitude", world.chat[1].message)
		end
	end)

	it("routes unreadable-lockdown actual combat clicks through Titan without modifying hidden prearmed spells", function()
		for _, mode in ipairs({ "nil", "error", "missing", "secret" }) do
			local world, ns, overlay = prearmedDruid()
			local attributes = {}
			for key, value in pairs(overlay.attributes) do attributes[key] = value end
			world.combat = true
			unreadableCombat(world, mode)
			world:event("PLAYER_REGEN_DISABLED"); world:tick(1)
			assert.is_false(overlay:IsVisible())
			assert.is_true(world.titan:IsVisible())
			assert.equals("request", ns.RaidBuffClickAction().kind)
			world:raidClick()
			assert.is_nil(world.casts)
			assert.equals(1, #world.chat)
			assert.matches("Power Word: Fortitude", world.chat[1].message)
			assert.same(attributes, overlay.attributes)
		end
	end)

	it("keeps combat native chat clicks inert for disabled, unknown, fresh and own-class-only requests", function()
		for _, change in ipairs({
			function(_, ns) ns.SetRaidBuffEnabled(false) end,
			function(world) world.units.player = nil end,
			function(world) world.units.party1 = nil end,
			function(world) world.party = false end,
			function(world) world.env.C_UnitAuras = nil end,
			function(world) world.units = { player = "DRUID", party1 = "DRUID" }; world.members = 1 end,
			function(_, ns)
				for _, goal in ipairs(ns.RAID_BUFF_GOALS) do ns.SetRaidBuffGoalEnabled(goal.key, false) end
			end,
			function(world, ns)
				for _, row in ipairs(ns.RaidBuffSnapshot().goals) do world:aura(row.goal.spells[1]) end
			end,
		}) do
			local world, ns = setup(nil, true, false, function(current)
				current.units.player, current.known[9885] = "DRUID", true
			end)
			local overlay = world:attachRaidTitan()
			world.combat = true
			change(world, ns)
			world:event("PLAYER_REGEN_DISABLED"); world:tick(1)
			assert.is_false(overlay:IsVisible())
			world:raidClick()
			assert.is_nil(world.casts)
			assert.equals(0, #world.chat)
		end
	end)

	it("skips cooling candidates and expires each buff independently across role and message edits", function()
		local world, ns = setup()
		world.units = { player = "ROGUE", party1 = "PRIEST", party2 = "DRUID" }; world.members = 2
		ns.SetRaidBuffProfile(1, "TANK")
		assert.is_true(ns.RequestNextRaidBuff())
		world.now = 2
		assert.is_true(ns.RequestNextRaidBuff())
		ns.SetRaidBuffMessage("fortitude", "New Fortitude message")
		world.now = 4.999
		assert.is_false(ns.RequestNextRaidBuff())
		world.now = 5
		assert.is_true(ns.RequestNextRaidBuff())
		assert.equals("New Fortitude message", world.chat[3].message)
		ns.SetRaidBuffProfile(1, "CASTER")
		assert.is_true(ns.RequestNextRaidBuff())
		assert.matches("Divine Spirit", world.chat[4].message)
		ns.SetRaidBuffProfile(1, "TANK")
		world.now = 6.999
		assert.is_false(ns.RequestNextRaidBuff())
		world.now = 7
		assert.is_true(ns.RequestNextRaidBuff())
		assert.matches("Mark of the Wild", world.chat[5].message)
		world.now = 10
		assert.is_true(ns.RequestNextRaidBuff())
		assert.equals("New Fortitude message", world.chat[6].message)
	end)

	it("protects expiring requests with the same cooldown while skipping fresh and unavailable buffs", function()
		local world, ns = setup()
		for _, row in ipairs(ns.RaidBuffSnapshot().goals) do world:aura(row.goal.spells[1]) end
		world.auras[21564] = { spellId = 21564, duration = 3600, expirationTime = 599 }
		world.auras[1243] = nil
		assert.is_true(ns.RequestNextRaidBuff())
		world.auras[21564] = nil
		world.auras[10938] = { spellId = 10938, duration = 3600, expirationTime = 599 }
		local sent, message = ns.RequestNextRaidBuff()
		assert.is_false(sent); assert.matches("same%-buff cooldown", message)
		world.now = 5
		assert.is_true(ns.RequestNextRaidBuff())
		ns.SetRaidBuffGoalEnabled("fortitude", false)
		world.now = 10
		assert.is_false(ns.RequestNextRaidBuff())
		assert.equals(2, #world.chat)
	end)

	it("rearms druid requests for rapid clicks and self casts impose no announcement delay", function()
		local world, ns = setup(nil, true)
		world.units.player = "DRUID"
		world.known[9885] = true
		world:attachRaidTitan()
		world:secureClick()
		assert.equals(1, world.casts)
		assert.equals(0, #world.chat)
		world:aura(9885)
		ns.RefreshRaidBuffs()
		for _ = 1, 10 do world:secureClick() end
		assert.equals(4, #world.chat)
		assert.equals(1, world.casts)
		assert.equals(0, world.now)
		world.now = 5
		world:tick()
		assert.equals(4, #world.chat)
		world:secureClick()
		assert.equals(5, #world.chat)
		world.auras[9885] = nil
		ns.RefreshRaidBuffs()
		world:secureClick()
		assert.equals(2, world.casts)
		assert.equals(5, #world.chat)
	end)

	it("never sends out of group, while disabled, without eligible providers or on unknown group data", function()
		local world, ns = setup()
		world.party = false
		assert.is_false(ns.RequestNextRaidBuff())
		world.party = true; ns.SetRaidBuffEnabled(false)
		assert.is_false(ns.RequestNextRaidBuff())
		ns.SetRaidBuffEnabled(true)
		world.units = { player = "ROGUE", party1 = "WARRIOR" }; world.members = 1
		assert.is_false(ns.RequestNextRaidBuff())
		world.units.party1 = nil
		assert.is_true(ns.RaidBuffSnapshot().groupUnknown)
		assert.is_false(ns.RequestNextRaidBuff())
		world.members = 0
		assert.is_false(ns.RequestNextRaidBuff())
		world.env.IsInGroup = function() return {} end
		assert.is_false(ns.RequestNextRaidBuff())
		assert.equals(0, #world.chat)
	end)

	it("skips unknown goals, never requests already active buffs, and explains fully unknown auras", function()
		local world, ns = setup()
		world.auraSecrets[1243] = true
		world:aura(23028)
		world:aura(21850)
		assert.is_true(ns.RequestNextRaidBuff())
		assert.matches("Divine Spirit", world.chat[1].message)
		world.now = 3
		world.env.C_UnitAuras = nil
		local sent, message = ns.RequestNextRaidBuff()
		assert.is_false(sent); assert.matches("unknown", message)
		assert.equals(1, #world.chat)
	end)

	it("explains all satisfied goals and immediately drops changed provider classes while pending", function()
		local world, ns = setup()
		for _, row in ipairs(ns.RaidBuffSnapshot().goals) do world:aura(row.goal.spells[1]) end
		local sent, message = ns.RequestNextRaidBuff()
		assert.is_false(sent); assert.matches("No eligible missing", message)
		assert.equals(0, ns.RaidBuffSnapshot().missing)
		world.auras = {}
		assert.is_true(ns.RequestNextRaidBuff())
		world.now = 3
		world.party = false
		assert.is_false(ns.RequestNextRaidBuff())
		world.party = true
		world.units = { player = "ROGUE", party1 = "WARRIOR" }; world.members = 1
		assert.is_false(ns.RequestNextRaidBuff())
		assert.equals(1, #world.chat)
	end)

	it("rejects unsafe/oversized messages and unreadable names without rewriting or sending", function()
		local world, ns = setup()
		assert.is_false(ns.SetRaidBuffMessage("fortitude", ""))
		assert.is_false(ns.SetRaidBuffMessage("fortitude", "hello\nagain"))
		assert.is_false(ns.SetRaidBuffMessage("fortitude", string.rep("x", 256)))
		assert.is_true(ns.SetRaidBuffMessage("fortitude", string.rep("x", 249) .. "{buff}"))
		assert.is_false(ns.RequestNextRaidBuff())
		assert.is_true(ns.SetRaidBuffMessage("fortitude", nil))
		world.env.UnitName = function() return world.secretName end
		world.secretName = {}; world.secrets[world.secretName] = true
		assert.is_false(ns.RequestNextRaidBuff())
		assert.equals(0, #world.chat)
	end)

	it("fails closed on native combat chat restrictions without cooldown or event/timer retries", function()
		local world, ns = setup(nil, true)
		world:attachRaidTitan()
		world.combat = true
		world:event("PLAYER_REGEN_DISABLED")
		world.chatRestricted = true
		world:raidClick()
		assert.matches("restricted", world.messages[#world.messages])
		assert.equals(0, #world.chat)
		world.chatRestricted = false
		world:event("GROUP_ROSTER_UPDATE"); world:event("UNIT_AURA", "player"); world:tick()
		assert.equals(0, #world.chat)
		world:raidClick()
		assert.equals(1, #world.chat)
		assert.matches("Power Word: Fortitude", world.chat[1].message)
		assert.equals("mark", ns.RaidBuffClickAction().key)
	end)

	it("persists per-character messages and profiles but not pending requests", function()
		local world, ns = setup()
		ns.SetRaidBuffMessage("fortitude", "For {player}: {buff}")
		ns.SetRaidBuffProfile(2, "HEALER")
		assert.is_true(ns.RequestNextRaidBuff())
		local restored, other = setup(world.env.DoctorsTitanExtensionsCharacterDB)
		restored.group = 2
		assert.equals("HEALER", other.RaidBuffSnapshot().profile)
		assert.equals("For {player}: {buff}", other.RaidBuffMessage("fortitude"))
		assert.is_true(other.RequestNextRaidBuff())
		assert.is_nil(world.env.DoctorsTitanExtensionsCharacterDB.raidBuffs.pending)
	end)

	it("exposes bar/tooltip status and sends only from actual left-click dispatch", function()
		local world, ns = setup(nil, true)
		local object = world.objects.DoctorsRaidBuffs
		assert.equals("Buffs", object.label)
		assert.equals(135987, object.icon)
		assert.equals(ns.AddRaidBuffTooltip, object.OnTooltipShow)
		assert.equals("5 missing", object.text)
		world.auraSecrets[1243] = true
		world:event("UNIT_AURA", "player")
		assert.matches("aura unknown", object.text)
		ns.AddRaidBuffTooltip(nativeTooltip(world))
		object.OnClick(nil, "RightButton")
		assert.equals("raidBuffs", world.openedTab)
		assert.equals(0, #world.chat)
		object.OnClick(nil, "LeftButton")
		assert.equals(1, #world.chat)
		world.party = false
		object.OnClick(nil, "LeftButton")
		assert.matches("Not in a party", world.messages[#world.messages])
		assert.equals(1, #world.chat)
	end)

	it("excludes every own-class family including group equivalents from goals and requests", function()
		for _, case in ipairs({
			{ class = "DRUID", keys = { "mark" } },
			{ class = "PRIEST", keys = { "fortitude", "spirit" } },
			{ class = "MAGE", keys = { "intellect" } },
			{ class = "PALADIN", keys = { "kings", "might", "wisdom" } },
		}) do
			for _, role in ipairs({ "CASTER", "TANK", "MELEE" }) do
				local world, ns = setup()
				world.units.player = case.class
				ns.SetRaidBuffProfile(1, role)
				for _, key in ipairs(case.keys) do
					assert.is_nil(world:row(key))
					local goal
					for _, candidate in ipairs(ns.RAID_BUFF_GOALS) do
						if candidate.key == key then goal = candidate end
					end
					for _, spell in ipairs(goal.spells) do world.auraSecrets[spell] = true end
				end
				assert.equals(0, ns.RaidBuffSnapshot().unknown)
				for _, row in ipairs(ns.RaidBuffSnapshot().goals) do world:aura(row.goal.spells[1]) end
				assert.equals(0, ns.RaidBuffSnapshot().missing)
				assert.is_false(ns.RequestNextRaidBuff())
				assert.equals(0, #world.chat)
			end
		end
	end)

	it("defaults each buff on, excludes disabled buffs, and restores their exact messages", function()
		local world, ns = setup()
		ns.SetRaidBuffMessage("fortitude", "Exact {buff}")
		assert.is_false(ns.SetRaidBuffGoalEnabled("not-a-buff", false))
		for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
			assert.is_true(ns.InitializeRaidBuffs().buffEnabled[goal.key])
			assert.is_true(ns.SetRaidBuffGoalEnabled(goal.key, false))
		end
		assert.equals(0, #ns.RaidBuffSnapshot().goals)
		assert.equals(0, ns.RaidBuffSnapshot().missing)
		assert.equals(0, ns.RaidBuffSnapshot().unknown)
		assert.is_false(ns.RequestNextRaidBuff())
		world.auraSecrets[1243] = true
		assert.is_true(ns.SetRaidBuffGoalEnabled("fortitude", true))
		assert.equals(1, ns.RaidBuffSnapshot().unknown)
		assert.is_false(ns.RequestNextRaidBuff())
		world.auraSecrets = {}
		assert.equals(1, ns.RaidBuffSnapshot().missing)
		assert.is_true(ns.RequestNextRaidBuff())
		assert.equals("Exact Power Word: Fortitude", world.chat[1].message)
	end)

	it("migrates per-buff flags without changing global, message or profile preferences", function()
		local saved = { raidBuffs = { enabled = false, messages = { mark = "Custom {buff}" },
			profiles = { [1] = "CASTER", [2] = "HEALER" }, buffEnabled = { fortitude = false } } }
		local world, ns = setup(saved, nil, true)
		assert.is_false(ns.InitializeRaidBuffs().enabled)
		assert.is_false(ns.InitializeRaidBuffs().buffEnabled.fortitude)
		assert.is_true(ns.InitializeRaidBuffs().buffEnabled.mark)
		local config = ns.InitializeRaidBuffs()
		local restored, other = setup(world.env.DoctorsTitanExtensionsCharacterDB, nil, true)
		assert.same(config, other.InitializeRaidBuffs())
		assert.equals("Custom {buff}", other.RaidBuffMessage("mark"))
		restored.group = 2
		assert.equals("HEALER", other.RaidBuffSnapshot().profile)
		assert.equals(0, #restored.chat)
	end)

	it("rechecks class on every snapshot and click and fails closed on unknown identity even in raids", function()
		local world, ns = setup()
		assert.is_truthy(world:row("mark"))
		world.units.player = "DRUID"
		assert.is_nil(world:row("mark"))
		world.units.player = "MAGE"
		assert.is_truthy(world:row("mark"))
		assert.is_nil(world:row("intellect"))
		world.raid = true
		world.units.raid1, world.units.raid2, world.units.raid3, world.units.raid4 =
			"PRIEST", "MAGE", "PALADIN", "DRUID"
		local original = world.env.UnitClass
		for _, invalid in ipairs({ false, "NOT_A_CLASS", {} }) do
			world.units.player = invalid
			assert.is_true(ns.RaidBuffSnapshot().playerClassUnknown)
			assert.equals(0, #ns.RaidBuffSnapshot().goals)
			assert.equals(0, ns.RaidBuffSnapshot().missing)
			local sent, message = ns.RequestNextRaidBuff()
			assert.is_false(sent); assert.matches("Player class unknown", message)
		end
		world.units.player = nil
		assert.is_false(ns.RequestNextRaidBuff())
		world.units.player = {}
		world.secrets[world.units.player] = true
		assert.is_false(ns.RequestNextRaidBuff())
		world.env.UnitClass = function() error("unavailable") end
		assert.is_false(ns.RequestNextRaidBuff())
		world.env.UnitClass = nil
		assert.is_false(ns.RequestNextRaidBuff())
		world.env.UnitClass = original
		world.units.player = "DRUID"
		local reloaded, other = setup(world.env.DoctorsTitanExtensionsCharacterDB)
		reloaded.units.player = nil
		assert.is_false(other.RequestNextRaidBuff())
		assert.equals(0, #world.chat)
	end)

	it("refreshes broker counts for toggles and unknown class without cached identity", function()
		local world, ns = setup(nil, true)
		local object = world.objects.DoctorsRaidBuffs
		assert.equals("5 missing", object.text)
		ns.SetRaidBuffGoalEnabled("fortitude", false)
		assert.equals("4 missing", object.text)
		ns.SetRaidBuffGoalEnabled("fortitude", true)
		assert.equals("5 missing", object.text)
		world.units.player = "DRUID"
		world:event("GROUP_ROSTER_UPDATE")
		assert.equals("4 missing", object.text)
		assert.matches("Mark of the Wild", world:tooltip())
		world.units.player = nil
		world:tick(1)
		assert.equals("Class unknown", object.text)
		assert.matches("Class: Unknown", world:tooltip())
		world.units.player = "MAGE"
		world:event("PLAYER_ENTERING_WORLD")
		assert.equals("4 missing", object.text)
		assert.is_nil(world:row("intellect"))
		assert.equals(0, #world.chat)
	end)
end)
