local Packages = require("spec.support.packages")
local peer = os.getenv("FMM_PEER_ROOT")
-- The explicit compatibility command/workflow requires a real counterpart checkout.
if not peer then return end

local function legacy(world)
	world.env.ForeverMacroManagerDB = {
		smartConsumables = { foodPriority = "RESTORATION", waterPriority = "RESTORATION",
			extraFoods = { 13932 }, lastFood = 8952, lastWater = 18300 },
		foodBuffs = { selected = { 13932 }, preventWhileBuffed = false },
	}
	world.env.ForeverMacroManagerCharacterDB = { specGear = { [2] = 7 }, unrelated = "preserved" }
end

describe("coordinated Macro Manager transition", function()
	for _, order in ipairs({ "new-first", "old-first" }) do
		it("reconciles bandage ownership copied by the actual v0.1.0 importer: " .. order, function()
			local first = Packages.new()
			legacy(first)
			local function record(id)
				local action = "/use " .. (id == 14530 and "[@target,help,nodead,nocombat][@player,nocombat]"
					or "[@player,nocombat]") .. " item:" .. id
				return { kind = "bandage", action = action, separator = "\r\n",
					fragment = "\r\n#fmm-sc:42\r\n" .. action .. "\r\n#fmm-end:42" }
			end
			local source = first.env.ForeverMacroManagerDB.smartConsumables
			source.bandageEnabled, source.bandageTarget, source.bandageIcon = false, "SELF", "AUTO"
			source.lastBandage, source.lastBandageIcon = 1251, 101251
			source.records, source.entries = { ["42"] = record(1251) }, { bandage = "42" }
			-- Exact Runtime.lua from 929f605 (v0.1.0); downstream initialization is irrelevant to its import.
			for _, name in ipairs({ "InitializeSmartConsumables", "InitializeFoodBuffs", "InitializeSpecGear", "RegisterSettings" }) do
				first.namespace[name] = function() end
			end
			first:load("spec/support/v010_runtime.lua")
			first:login()
			local saved = first.env.DoctorsTitanExtensionsDB
			assert.is_true(saved.legacyImported)
			assert.is_nil(saved.bandageImported)
			assert.equals(record(1251).fragment, saved.smartConsumables.records["42"].fragment)
			assert.is_false(saved.smartConsumables.records == source.records)
			source.records["42"] = record(14530)
			source.bandageEnabled, source.bandageTarget, source.bandageIcon = true, "TARGET", "MACRO"
			source.lastBandage, source.lastBandageIcon = 14530, 114530
			local world = Packages.new(saved)
			world.env.ForeverMacroManagerDB = first.env.ForeverMacroManagerDB
			world.env.ForeverMacroManagerCharacterDB = first.env.ForeverMacroManagerCharacterDB
			world.bags[0][3], world.counts[1251], world.counts[14530] = 14530, nil, 3
			local original = "/fmm-smart-tooltip\r\n/fmm-best-bandage" .. record(14530).fragment .. "\r\n/say user"
			world.account[3].body = original
			local button = world:actionButton(3)
			local new
			if order == "new-first" then
				new = world:loadPackage(".", "DoctorsTitanExtensions")
				world:loadPackage(peer, "ForeverMacroManager")
			else
				world:loadPackage(peer, "ForeverMacroManager")
				new = world:loadPackage(".", "DoctorsTitanExtensions")
			end
			world:login()
			assert.is_true(saved.smartConsumables.bandageEnabled)
			assert.equals("TARGET", saved.smartConsumables.bandageTarget)
			assert.equals("MACRO", saved.smartConsumables.bandageIcon)
			assert.equals(14530, saved.smartConsumables.lastBandage)
			assert.equals(114530, saved.smartConsumables.lastBandageIcon)
			assert.equals(record(14530).fragment, saved.smartConsumables.records["42"].fragment)
			assert.equals(original, world.account[3].body)
			assert.is_nil(world.writes[3])
			assert.equals("Bandage", world.account[3].name)
			assert.equals(3, button.action)
			world.counts[14530], world.bags[0][3], world.counts[1251] = nil, 1251, 3
			new.RefreshSmartConsumables()
			assert.matches("item:1251", world.account[3].body)
			assert.matches("/use %[@target,help,nodead,nocombat%]%[@player,nocombat%]", world.account[3].body)
			assert.matches("/say user$", world.account[3].body)
			new.SetSmartConsumableSetting("bandageEnabled", false)
			assert.is_nil(world.account[3].body:find("/use", 1, true))
			assert.matches("/say user$", world.account[3].body)
			assert.equals("Bandage", world.account[3].name)
			assert.equals(3, button.action)
			assert.equals(record(14530).fragment, source.records["42"].fragment)
		end)

		it("preserves a mixed-helper macro with existing owned bandage record even on disable: " .. order, function()
			local action = "/use [@player,nocombat] item:1251"
			local record = { kind = "bandage", action = action, separator = "\n",
				fragment = "\n#fmm-sc:42\n" .. action .. "\n#fmm-end:42" }
			local world = Packages.new({ smartConsumables = { records = { ["42"] = record } } })
			legacy(world)
			local original = "/fmm-best-bandage" .. record.fragment .. "\n/fmm-best-food\n/say user"
			world.account[3].body = original
			local new
			if order == "new-first" then
				new = world:loadPackage(".", "DoctorsTitanExtensions")
				world:loadPackage(peer, "ForeverMacroManager")
			else
				world:loadPackage(peer, "ForeverMacroManager")
				new = world:loadPackage(".", "DoctorsTitanExtensions")
			end
			world:login()
			new.SetSmartConsumableSetting("bandageEnabled", false)
			assert.equals(original, world.account[3].body)
			assert.is_nil(world.writes[3])
			assert.equals(record, world.env.DoctorsTitanExtensionsDB.smartConsumables.records["42"])
			assert.matches("Use only one food/water/bandage helper", new.SmartConsumableState())
		end)

		for _, conflict in ipairs({ "edited-record", "edited-macro", "copied-token", "malformed-copy", "not-previously-imported" }) do
			it("does not reconcile genuine " .. conflict .. " ownership: " .. order, function()
				local function record(id)
					local action = "/use [@player,nocombat] item:" .. id
					return { kind = "bandage", action = action, separator = "\n",
						fragment = "\n#fmm-sc:42\n" .. action .. "\n#fmm-end:42" }
				end
				local previous, current = record(1251), record(14530)
				if conflict == "edited-record" then previous.fragment = previous.fragment .. "\n/say record edit" end
				local world = Packages.new({ legacyImported = conflict ~= "not-previously-imported" or nil,
					smartConsumables = { records = { ["42"] = previous }, bandageEnabled = false } })
				legacy(world)
				world.env.ForeverMacroManagerDB.smartConsumables.records = { ["42"] = current }
				local original = "/fmm-best-bandage" .. current.fragment .. "\n/say user"
				if conflict == "edited-macro" then original = original:gsub("@player,nocombat", "@target,nocombat") end
				world.account[3].body = original
				if conflict == "copied-token" then world.account[4].body = original end
				if conflict == "malformed-copy" then world.account[4].body = original:gsub("#fmm%-sc:42", "#fmm-sc:42 ") end
				if order == "new-first" then
					world:loadPackage(".", "DoctorsTitanExtensions")
					world:loadPackage(peer, "ForeverMacroManager")
				else
					world:loadPackage(peer, "ForeverMacroManager")
					world:loadPackage(".", "DoctorsTitanExtensions")
				end
				world:login()
				assert.equals(previous, world.env.DoctorsTitanExtensionsDB.smartConsumables.records["42"])
				assert.equals(original, world.account[3].body)
				assert.is_nil(world.writes[3])
				if conflict == "copied-token" then
					assert.equals(original, world.account[4].body)
					assert.is_nil(world.writes[4])
				end
				if conflict == "malformed-copy" then assert.is_nil(world.writes[4]) end
			end)
		end

		it("upgrades a previous import without renaming or moving owned bandage macros: " .. order, function()
			local world = Packages.new({ legacyImported = true, smartConsumables = {
				foodPriority = "RESTORATION", records = {}, entries = {}, nextToken = 2,
			} })
			legacy(world)
			local fragment = "\r\n#fmm-sc:42\r\n/use [@target,help,nodead,nocombat][@player,nocombat] item:1251\r\n#fmm-end:42"
			local source = world.env.ForeverMacroManagerDB.smartConsumables
			source.bandageEnabled, source.bandageTarget, source.bandageIcon = true, "TARGET", "MACRO"
			source.lastBandage, source.lastBandageIcon = 1251, 101251
			source.records = { ["42"] = { kind = "bandage", fragment = fragment, separator = "\r\n",
				action = "/use [@target,help,nodead,nocombat][@player,nocombat] item:1251",
				extension = { preserved = true } } }
			source.entries = { bandage = "42" }
			world.account[3].body = "/fmm-smart-tooltip\r\n/fmm-best-bandage" .. fragment .. "\r\n/say user"
			local original = world.account[3].body
			local button = world:actionButton(3)
			local new, old
			if order == "new-first" then
				new = world:loadPackage(".", "DoctorsTitanExtensions")
				old = world:loadPackage(peer, "ForeverMacroManager")
			else
				old = world:loadPackage(peer, "ForeverMacroManager")
				new = world:loadPackage(".", "DoctorsTitanExtensions")
			end
			world:login()
			local db = world.env.DoctorsTitanExtensionsDB
			assert.is_true(db.bandageImported)
			assert.equals("TARGET", db.smartConsumables.bandageTarget)
			assert.equals("MACRO", db.smartConsumables.bandageIcon)
			assert.equals("42", db.smartConsumables.entries.bandage)
			assert.equals(1251, db.smartConsumables.lastBandage)
			assert.equals(original, world.account[3].body)
			assert.is_nil(world.writes[3])
			assert.equals("Bandage", world.account[3].name)
			assert.equals(3, button.action)
			assert.equals(777, button.icon:GetTexture())
			assert.is_nil(old.RefreshSmartConsumables)
			db.smartConsumables.records["42"].extension.preserved = false
			assert.is_true(source.records["42"].extension.preserved)
			new.SetSmartConsumableSetting("bandageEnabled", false)
			assert.is_nil(world.account[3].body:find("/use", 1, true))
			assert.matches("/say user$", world.account[3].body)
			assert.is_true(source.bandageEnabled)
			assert.equals(fragment, source.records["42"].fragment)
		end)

		it("imports and gives each action/hook/broker one owner: " .. order, function()
			local world = Packages.new()
			legacy(world)
			local food, bandage, generic = world:actionButton(1), world:actionButton(3), world:actionButton(4)
			local new, old
			if order == "new-first" then
				local account, character = world.env.ForeverMacroManagerDB, world.env.ForeverMacroManagerCharacterDB
				world.env.ForeverMacroManagerDB, world.env.ForeverMacroManagerCharacterDB = nil, nil
				new = world:loadPackage(".", "DoctorsTitanExtensions")
				assert.is_nil(world.env.DoctorsTitanExtensionsDB)
				world.env.ForeverMacroManagerDB, world.env.ForeverMacroManagerCharacterDB = account, character
				old = world:loadPackage(peer, "ForeverMacroManager")
			else
				old = world:loadPackage(peer, "ForeverMacroManager")
				new = world:loadPackage(".", "DoctorsTitanExtensions")
			end
			world:login()
			local db = world.env.DoctorsTitanExtensionsDB
			assert.is_true(db.legacyImported)
			assert.same({ 13932 }, db.smartConsumables.extraFoods)
			assert.same({ 13932 }, db.foodBuffs.selected)
			assert.is_false(db.foodBuffs.preventWhileBuffed)
			assert.equals(7, world.env.DoctorsTitanExtensionsCharacterDB.specGear[2])
			assert.is_false(db.smartConsumables == world.env.ForeverMacroManagerDB.smartConsumables)
			assert.is_false(db.foodBuffs == world.env.ForeverMacroManagerDB.foodBuffs)
			assert.same({ 1, 1, 1 }, { world.writes[1], world.writes[2], world.writes[3] })
			local tokens = {}
			for index = 1, 3 do
				local token = world.account[index].body:match("#fmm%-sc:(%d+)")
				assert.is_truthy(token)
				assert.is_nil(tokens[token])
				tokens[token] = true
			end
			assert.matches("/say preserved$", world.account[1].body)
			assert.equals(new.RefreshSmartConsumables, world.env.SlashCmdList.FOREVERMACROMANAGERBESTFOOD)
			assert.equals(new.RefreshSmartConsumables, world.env.SlashCmdList.FOREVERMACROMANAGERBESTBANDAGE)
			assert.is_nil(old.RefreshSmartConsumables)
			assert.equals(new.ToggleSpecGear, world.env.SlashCmdList.FOREVERMACROMANAGERSPECSWAP)
			assert.is_nil(old.ToggleSpecGear)
			assert.is_nil(old.InitializeFoodBuffs)
			for _, button in ipairs({ food, bandage, generic }) do
				assert.equals(1, world.hooks[button].Update)
				assert.equals(1, world.hooks[button].UpdateCount)
				assert.equals(1, world.hooks[button].SetTooltip)
			end
			assert.equals("4", food.Count:GetText())
			assert.equals("3", bandage.Count:GetText())
			assert.equals("4", generic.Count:GetText())
			new.SetSmartConsumableSetting("foodIcon", "MACRO")
			assert.equals(777, food.icon:GetTexture())
			new.SetSmartConsumableSetting("bandageIcon", "MACRO")
			assert.equals(777, bandage.icon:GetTexture())
			local count = 0
			for _ in pairs(world.objects) do count = count + 1 end
			assert.equals(7, count)
			assert.is_nil(world.objects.ForeverMacroManagerRecruitment)
			assert.is_nil(world.objects.ForeverMacroManagerFoodBuffs)
			assert.equals(13932, db.smartFoodBuffs.food.selected)
			assert.is_false(db.smartFoodBuffs.food.enabled)
			new.SetSmartConsumableSetting("foodPriority", "CONJURED")
			assert.equals("RESTORATION", world.env.ForeverMacroManagerDB.smartConsumables.foodPriority)
			world.objects.ForeverMacroManagerSpecGear.OnClick(world.env.UIParent, "LeftButton")
			world:tick()
			assert.equals(1, world.switches); assert.equals(1, world.gearUses)
			assert.equals("preserved", world.env.ForeverMacroManagerCharacterDB.unrelated)
		end)

		it("preserves edited/mixed blocks and reserves identities across owners: " .. order, function()
			local world = Packages.new()
			legacy(world)
			world.account[1].body = "/fmm-best-food\n#fmm-sc:42 \n/use item:117\n#fmm-end:42\n/say keep"
			world.account[2].body = "/fmm-best-water\n/fmm-best-bandage\n/say mixed"
			local food, mixed = world.account[1].body, world.account[2].body
			if order == "new-first" then
				world:loadPackage(".", "DoctorsTitanExtensions")
				world:loadPackage(peer, "ForeverMacroManager")
			else
				world:loadPackage(peer, "ForeverMacroManager")
				world:loadPackage(".", "DoctorsTitanExtensions")
			end
			world:login()
			assert.equals(food, world.account[1].body)
			assert.equals(mixed, world.account[2].body)
			assert.is_nil(world.writes[1]); assert.is_nil(world.writes[2])
			assert.is_nil(world.account[3].body:find("#fmm-sc:42", 1, true))
		end)
	end

	it("leaves moved macros and settings intact with updated Macro Manager alone", function()
		local world = Packages.new()
		legacy(world)
		local food, water, bandage = world.account[1].body, world.account[2].body, world.account[3].body
		local old = world:loadPackage(peer, "ForeverMacroManager")
		world:login()
		assert.equals(food, world.account[1].body); assert.equals(water, world.account[2].body)
		assert.is_nil(world.writes[1]); assert.is_nil(world.writes[2])
		assert.is_nil(world.writes[3])
		assert.equals(bandage, world.account[3].body)
		assert.is_nil(old.SmartConsumableSnapshot)
		assert.is_nil(world.env.DoctorsTitanExtensionsDB)
		assert.equals(7, world.env.ForeverMacroManagerCharacterDB.specGear[2])
		assert.is_nil(world.objects.ForeverMacroManagerFood)
		assert.is_nil(world.objects.ForeverMacroManagerBandage)
	end)

	it("does not overwrite existing Doctor's tables or reimport after a persisted reload", function()
		local world = Packages.new({ smartConsumables = { enabled = false }, foodBuffs = { selected = {} } },
			{ specGear = {} })
		legacy(world)
		world:loadPackage(peer, "ForeverMacroManager")
		world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		local db = world.env.DoctorsTitanExtensionsDB
		assert.is_false(db.smartConsumables.enabled)
		assert.same({}, db.foodBuffs.selected)
		assert.same({}, world.env.DoctorsTitanExtensionsCharacterDB.specGear)
		db.foodBuffs.selected = { 249870 }
		local reload = Packages.new(db, world.env.DoctorsTitanExtensionsCharacterDB)
		legacy(reload)
		reload:loadPackage(".", "DoctorsTitanExtensions")
		reload:loadPackage(peer, "ForeverMacroManager")
		reload:login()
		assert.same({ 249870 }, reload.env.DoctorsTitanExtensionsDB.foodBuffs.selected)
	end)

	it("preserves post-ownership bandage settings, conflicting ownership and edited bytes", function()
		local world = Packages.new({ legacyImported = true, bandageImported = true, smartConsumables = {
			bandageEnabled = false, bandageTarget = "SELF", bandageIcon = "AUTO",
			records = { ["42"] = { kind = "food", fragment = "user record" } }, entries = {},
		} })
		legacy(world)
		local source = world.env.ForeverMacroManagerDB.smartConsumables
		source.bandageEnabled, source.bandageTarget = true, "TARGET"
		source.records = { ["42"] = { kind = "bandage", fragment = "legacy record" } }
		source.entries = { bandage = "42" }
		world.account[3].body = "/fmm-best-bandage\n#fmm-sc:42\n/use item:1251\n#fmm-end:42\n/say edited"
		local original = world.account[3].body
		world:loadPackage(peer, "ForeverMacroManager")
		world:loadPackage(".", "DoctorsTitanExtensions")
		world:login()
		local db = world.env.DoctorsTitanExtensionsDB
		assert.is_false(db.smartConsumables.bandageEnabled)
		assert.equals("SELF", db.smartConsumables.bandageTarget)
		assert.equals("AUTO", db.smartConsumables.bandageIcon)
		assert.equals("user record", db.smartConsumables.records["42"].fragment)
		assert.is_nil(db.smartConsumables.entries.bandage)
		assert.equals(original, world.account[3].body)
		assert.is_nil(world.writes[3])
		local reload = Packages.new(db)
		legacy(reload)
		reload:loadPackage(".", "DoctorsTitanExtensions")
		reload:login()
		assert.is_false(reload.env.DoctorsTitanExtensionsDB.smartConsumables.bandageEnabled)
	end)
end)
