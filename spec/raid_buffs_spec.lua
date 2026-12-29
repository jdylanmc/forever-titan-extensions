local Wow = require("spec.support.wow")

local function setup(saved, broker, preserve)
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
	world:load("RaidBuffs.lua")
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
		ns.AddRaidBuffTooltip({ AddLine = function(_, line) lines[#lines + 1] = line end })
		return table.concat(lines, "\n")
	end
	if broker then
		local library = {}
		function library:GetDataObjectByName(name) return world.objects[name] end
		function library:NewDataObject(name, object) world.objects[name] = object; return object end
		env.LibStub = function() return library end
		local create = env.CreateFrame
		env.CreateFrame = function(...)
			local frame = create(...)
			function frame:SetFrameStrata(value) self.strata = value end
			return frame
		end
		local function menu()
			local root = { children = {} }
			function root:CreateTitle(label) self.children[#self.children + 1] = { label = label } end
			function root:CreateButton(label, action)
				local child = menu()
				child.label, child.action = label, action
				self.children[#self.children + 1] = child
				return child
			end
			function root:CreateRadio(label, selected, action)
				local child = self:CreateButton(label, action)
				child.selected = selected
				return child
			end
			root.CreateCheckbox = root.CreateRadio
			return root
		end
		env.MenuUtil = { CreateContextMenu = function(frame, callback)
			world.menu = menu(); callback(frame, world.menu)
		end }
		world:load("RaidBuffsBroker.lua")
		world:event("PLAYER_LOGIN")
	end
	return world, ns
end

describe("Doctor's Raid Buffs", function()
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
		assert.matches("potential providers", world:tooltip())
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
		assert.matches("Role%-specific coverage unavailable", world:tooltip())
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
		world.now = 3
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

	it("rotates pending buffs, suppresses rapid repeats and permits a fresh request after expiry", function()
		local world, ns = setup()
		world.units = { player = "ROGUE", party1 = "PRIEST", party2 = "DRUID" }; world.members = 2
		ns.SetRaidBuffProfile(1, "TANK")
		assert.is_true(ns.RequestNextRaidBuff())
		assert.is_false(ns.RequestNextRaidBuff())
		world.now = 3; assert.is_true(ns.RequestNextRaidBuff())
		assert.matches("Mark of the Wild", world.chat[2].message)
		world.now = 6
		local sent, message = ns.RequestNextRaidBuff()
		assert.is_false(sent); assert.matches("pending cooldown", message)
		assert.equals(2, ns.RaidBuffSnapshot().missing)
		assert.matches("request pending", world:tooltip())
		world.now = 30
		assert.is_true(ns.RequestNextRaidBuff())
		assert.matches("Power Word: Fortitude", world.chat[3].message)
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

	it("fails closed on chat restrictions and does not retry from events or timers", function()
		local world, ns = setup(nil, true)
		world.chatRestricted = true
		local sent, message = ns.RequestNextRaidBuff()
		assert.is_false(sent); assert.matches("restricted", message)
		world.chatRestricted = false
		assert.is_false(ns.RequestNextRaidBuff())
		world.now = 4
		world:event("GROUP_ROSTER_UPDATE"); world:event("UNIT_AURA", "player"); world:tick()
		assert.equals(0, #world.chat)
		assert.is_true(ns.RequestNextRaidBuff())
		assert.equals(1, #world.chat)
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
		assert.equals("5 missing", object.text)
		world.auraSecrets[1243] = true
		world:event("UNIT_AURA", "player")
		assert.matches("aura unknown", object.text)
		ns.AddRaidBuffTooltip({ AddLine = function() end })
		object.OnClick(nil, "RightButton")
		assert.equals(0, #world.chat)
		object.OnClick(nil, "LeftButton")
		assert.equals(1, #world.chat)
		world.party = false
		object.OnClick(nil, "LeftButton")
		assert.matches("Not in a party", world.messages[#world.messages])
		assert.equals(1, #world.chat)
	end)

	it("provides per-buff edit/save/cancel/reset controls without sending chat", function()
		local world, ns = setup(nil, true)
		ns.ShowRaidBuffMenu(nil)
		local messages = world.menu.children[5]
		local fortitude = messages.children[1]
		fortitude.children[1].action()
		local editor = world.named.DoctorsRaidBuffMessageEditor
		editor.input:SetText("Exact {player} {buff} 100%")
		for _, child in ipairs(editor.children) do
			if child.text == "Save exact message" then child:Click() end
		end
		assert.equals("Exact {player} {buff} 100%", ns.RaidBuffMessage("fortitude"))
		fortitude.children[1].action(); editor.input:SetText("Discard this")
		editor.input:Fire("OnEscapePressed")
		assert.equals("Exact {player} {buff} 100%", ns.RaidBuffMessage("fortitude"))
		fortitude.children[2].action()
		assert.matches("Could I please", ns.RaidBuffMessage("fortitude"))
		assert.equals(0, #world.chat)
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

	it("offers all per-buff toggles through the shared settings menu without changing messages or sending", function()
		local world, ns = setup(nil, true)
		world.units.player = "DRUID"
		ns.SetRaidBuffMessage("mark", "Keep this")
		ns.ShowRaidBuffMenu(nil)
		local toggles
		for _, child in ipairs(world.menu.children) do
			if child.label == "Tracked buffs" then toggles = child end
		end
		assert.equals(#ns.RAID_BUFF_GOALS, #toggles.children)
		for index, goal in ipairs(ns.RAID_BUFF_GOALS) do
			local toggle = toggles.children[index]
			assert.equals(goal.name, toggle.label)
			assert.is_true(toggle.selected())
			toggle.action()
			assert.is_false(toggle.selected())
			assert.is_nil(world:row(goal.key))
			toggle.action()
			assert.is_true(toggle.selected())
		end
		assert.is_nil(world:row("mark"))
		assert.equals("Keep this", ns.RaidBuffMessage("mark"))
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
		assert.is_not.matches("Mark of the Wild:", world:tooltip())
		world.units.player = nil
		world:tick(1)
		assert.equals("Class unknown", object.text)
		assert.matches("Player class unknown", world:tooltip())
		world.units.player = "MAGE"
		world:event("PLAYER_ENTERING_WORLD")
		assert.equals("4 missing", object.text)
		assert.is_nil(world:row("intellect"))
		assert.equals(0, #world.chat)
	end)
end)
