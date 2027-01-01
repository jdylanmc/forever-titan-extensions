local Wow = require("spec.support.wow")
local assert = require("luassert")
local separator = package.config:sub(1, 1)
local Packages = {}

function Packages.new(saved, character)
	local world = Wow.new()
	local env = world.env
	env._G = env
	function env.GameTooltip:GetOwner() return self.owner end
	env.DoctorsTitanExtensionsDB = saved
	env.DoctorsTitanExtensionsCharacterDB = character
	world.objects, world.writes, world.hooks, world.namespaces = {}, {}, {}, {}
	world.bags, world.counts = { [0] = { 8952, 18300, 1251, 13932 } },
		{ [8952] = 4, [18300] = 7, [1251] = 3, [13932] = 2 }
	world.account = {
		{ name = "Food", body = "/fmm-smart-tooltip\n/fmm-best-food\n/say preserved" },
		{ name = "Water", body = "/fmm-smart-tooltip\n/fmm-best-water" },
		{ name = "Bandage", body = "/fmm-smart-tooltip\n/fmm-best-bandage" },
		{ name = "Generic", body = "/fmm-smart-tooltip\n/use item:8952" },
	}
	env.GetNumMacros = function() return #world.account, 0 end
	env.GetMacroInfo = function(index)
		local macro = world.account[index]
		if macro then return macro.name, 134400, macro.body end
	end
	env.EditMacro = function(index, name, icon, body)
		assert.is_false(world.combat == true)
		assert.is_nil(name); assert.is_nil(icon)
		world.writes[index] = (world.writes[index] or 0) + 1
		assert.is_true(world.writes[index] < 5, "Owners must settle, not compete")
		world.account[index].body = body
		world:event("UPDATE_MACROS")
		return index
	end
	env.C_Macro = { GetSelectedMacroIcon = function() return 777 end }
	env.C_Item.GetItemInfo = function(id)
		id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))
		return "Item " .. id, "item:" .. id, 1, 1, 1, nil, nil, nil, nil, id + 100000, nil, 0, id == 1251 and 7 or 5
	end
	env.C_Item.GetItemInfoInstant = function(id)
		return id, nil, nil, nil, nil, 0, id == 1251 and 7 or 5
	end
	env.C_Item.GetItemCount = function(id)
		return world.counts[tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))] or 0
	end
	env.C_Item.GetItemIconByID = function(id)
		return (tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))) + 100000
	end
	env.C_Item.IsUsableItem = function() return true end
	env.C_Container.GetContainerItemInfo = function(bag, slot)
		local id = world.bags[bag][slot]
		return { itemID = id, stackCount = world.counts[id], isLocked = false }
	end
	env.C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = 300 } end }
	env.C_UnitAuras = { GetPlayerAuraBySpellID = function() end }
	world.group, world.switches, world.gearUses = 1, 0, 0
	env.GetNumSpecGroups = function() return 2 end
	env.UnitCastingInfo = function() end
	env.UnitChannelInfo = function() end
	env.C_SpecializationInfo = {
		GetActiveSpecGroup = function() return world.group end,
		SetActiveSpecGroup = function(index)
			local previous = world.group
			world.switches, world.group = world.switches + 1, index
			world:event("ACTIVE_TALENT_GROUP_CHANGED", index, previous)
		end,
	}
	env.C_EquipmentSet = {
		GetEquipmentSetIDs = function() return { 7 } end,
		GetEquipmentSetInfo = function() return "Healing gear", 1, 7, false, 10, 0, 10, 0, 0 end,
		EquipmentSetContainsLockedItems = function() return false end,
		UseEquipmentSet = function() world.gearUses = world.gearUses + 1; return true end,
	}
	local broker = {}
	function broker:GetDataObjectByName(name) return world.objects[name] end
	function broker:NewDataObject(name, object)
		assert.is_nil(world.objects[name], "Exactly one registration per broker")
		world.objects[name] = object
		return object
	end
	env.LibStub = function() return broker end
	local hook = env.hooksecurefunc
	env.hooksecurefunc = function(object, method, callback)
		if type(object) == "table" then
			world.hooks[object] = world.hooks[object] or {}
			world.hooks[object][method] = (world.hooks[object][method] or 0) + 1
		end
		return hook(object, method, callback)
	end
	env.SecureCmdOptionParse = function(expression)
		return expression:gsub("^%b[]", ""):gsub("^%b[]", ""):gsub("^%s+", "")
	end
	env.GetActionInfo = function(action) return "macro", action end
	env.C_ActionBar = { GetActionTexture = function() return 999 end }
	env.ActionBarButtonEventsFrame = { frames = {}, RegisterFrame = function() end }
	function world:actionButton(index)
		local button = env.CreateFrame("Button")
		button.action, button.icon, button.Count = index, button:CreateTexture(), button:CreateFontString()
		function button:Update() end
		function button:UpdateCount() self.Count:SetText("native") end
		function button:OnEvent() end
		function button:SetTooltip() end
		env.ActionBarButtonEventsFrame.frames[#env.ActionBarButtonEventsFrame.frames + 1] = button
		return button
	end
	for _, name in ipairs({ "UseItemByName", "UseAction", "RunMacroText", "CastSpellByName", "DeleteMacro" }) do
		env[name] = function() error("Unexpected protected/destructive API: " .. name) end
	end
	function world:loadPackage(root, name)
		local ns = {}
		self.namespaces[name] = ns
		for line in io.lines(root .. separator .. name .. ".toc") do
			if line:match("%.lua$") then
				local chunk = assert(loadfile(root .. separator .. line))
				setfenv(chunk, self.env)(name, ns)
			end
		end
		self:event("ADDON_LOADED", name)
		return ns
	end
	function world:login()
		self:event("PLAYER_LOGIN")
		self:event("PLAYER_ENTERING_WORLD")
		self:tick(); self:tick()
	end
	return world
end

return Packages
