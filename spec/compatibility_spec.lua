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
		it("imports and gives each action/hook/broker one owner: " .. order, function()
			local world = Packages.new()
			legacy(world)
			local food, bandage, generic = world:actionButton(1), world:actionButton(3), world:actionButton(4)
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
			assert.equals(old.RefreshSmartConsumables, world.env.SlashCmdList.FOREVERMACROMANAGERBESTBANDAGE)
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
			old.SetSmartConsumableSetting("bandageIcon", "MACRO")
			assert.equals(777, bandage.icon:GetTexture())
			local count = 0
			for _ in pairs(world.objects) do count = count + 1 end
			assert.equals(7, count)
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
		local food, water = world.account[1].body, world.account[2].body
		local old = world:loadPackage(peer, "ForeverMacroManager")
		world:login()
		assert.equals(food, world.account[1].body); assert.equals(water, world.account[2].body)
		assert.is_nil(world.writes[1]); assert.is_nil(world.writes[2])
		assert.equals(1, world.writes[3])
		assert.is_nil(old.SmartConsumableSnapshot("food"))
		assert.is_nil(world.env.DoctorsTitanExtensionsDB)
		assert.equals(7, world.env.ForeverMacroManagerCharacterDB.specGear[2])
		assert.is_nil(world.objects.ForeverMacroManagerFood)
		assert.is_truthy(world.objects.ForeverMacroManagerBandage)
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
end)
