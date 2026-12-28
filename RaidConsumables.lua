local _, ns = ...
local events = CreateFrame("Frame")
local config, cache
local listeners, carried, auraStates = {}, {}, {}
local bankOpen, dirty, inventoryAvailable = false, false, false
local bagFresh, bankFresh = false, false
local revision = 0

local function public(value)
	return not issecretvalue or not issecretvalue(value)
end

local function integer(value)
	return public(value) and type(value) == "number" and value >= 0
		and value < 10000000 and value % 1 == 0
end

local function notify()
	for _, listener in ipairs(listeners) do listener() end
end

function ns.WatchRaidConsumables(listener)
	listeners[#listeners + 1] = listener
end

function ns.InitializeRaidConsumables()
	if config then return config end
	if type(DoctorsTitanExtensionsCharacterDB) ~= "table" then return end
	local db = DoctorsTitanExtensionsCharacterDB
	if type(db.raidConsumables) ~= "table" then db.raidConsumables = {} end
	config = db.raidConsumables
	if type(config.enabled) ~= "boolean" then config.enabled = false end
	if type(config.tracked) ~= "table" then config.tracked = {} end
	if type(config.goals) ~= "table" then config.goals = {} end
	for id, value in pairs(config.tracked) do
		if not integer(id) or not ns.RAID_CONSUMABLES[id] or value ~= true then config.tracked[id] = nil end
	end
	local valid = {}
	for _, goal in ipairs(ns.RAID_CONSUMABLE_GOALS) do
		local id = config.goals[goal.key]
		local item = integer(id) and ns.RAID_CONSUMABLES[id]
		if item and item.goal == goal.key then valid[goal.key] = id; config.tracked[id] = true end
	end
	config.goals = valid
	if type(config.cache) ~= "table" then config.cache = {} end
	cache = config.cache
	for _, key in ipairs({ "bags", "bank" }) do
		if type(cache[key]) ~= "table" then cache[key] = {} end
		for id, count in pairs(cache[key]) do
			if not integer(id) or not integer(count) then cache[key][id] = nil end
		end
	end
	return config
end

local function loadedUsable(id)
	local name, _, _, _, minimum = C_Item.GetItemInfo(id)
	local level = UnitLevel("player")
	if not public(name) or type(name) ~= "string" or not integer(minimum) then
		if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
		return false
	end
	local usable = C_Item.IsUsableItem(id)
	return integer(level) and minimum <= level and public(usable) and usable == true
end

local function scan(bags, actionable)
	local counts, choices = {}, {}
	for id in pairs(config.tracked) do counts[id] = 0 end
	for _, bag in ipairs(bags) do
		if not integer(bag) then error("Container identity unavailable.") end
		local slots = C_Container.GetContainerNumSlots(bag)
		if not integer(slots) then error("Container slots unavailable.") end
		for slot = 1, slots do
			local id = C_Container.GetContainerItemID(bag, slot)
			if not public(id) or (id ~= nil and not integer(id)) then error("Item identity unavailable.") end
			if id == nil then
				local present = C_Container.HasContainerItem(bag, slot)
				if not public(present) or present ~= false then error("Partial container item identity.") end
			end
			if id and config.tracked[id] then
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if not public(info) or type(info) ~= "table" or not integer(info.itemID)
					or info.itemID ~= id or not integer(info.stackCount) then
					error("Partial item data; previous cache retained.")
				end
				counts[id] = counts[id] + info.stackCount
				if actionable and info.stackCount > 0 and public(info.isLocked) and info.isLocked == false
					and loadedUsable(id) and not choices[id] then
					local start, duration, enabled = C_Container.GetContainerItemCooldown(bag, slot)
					local now = GetTime()
					if public(start) and public(duration) and public(enabled) and public(now)
						and type(start) == "number" and type(duration) == "number" and type(now) == "number"
						and start >= 0 and duration >= 0 and enabled == 1
						and (start == 0 or start + duration <= now) then
						choices[id] = { id = id, bag = bag, slot = slot, count = info.stackCount }
					end
				end
			end
		end
	end
	return counts, choices
end

local function bankBags()
	if not bankOpen or not C_Bank or not Enum or not Enum.BankType then error("Bank closed or API unavailable.") end
	local kind = Enum.BankType.Character
	local accessible = C_Bank.CanUseBank(kind)
	if not public(accessible) or accessible ~= true then error("Character bank inaccessible.") end
	local tabs = C_Bank.FetchPurchasedBankTabData(kind)
	local number = C_Bank.FetchNumPurchasedBankTabs(kind)
	if not public(tabs) or type(tabs) ~= "table" or not integer(number) or #tabs ~= number or number == 0 then
		error("Character bank tabs incomplete.")
	end
	local bags, seen = {}, {}
	for _, tab in ipairs(tabs) do
		if not public(tab) or type(tab) ~= "table" or not integer(tab.ID) or seen[tab.ID] then
			error("Character bank tab identity unavailable.")
		end
		seen[tab.ID] = true
		local slots = C_Container.GetContainerNumSlots(tab.ID)
		if not integer(slots) or slots == 0 then error("Character bank tab not loaded.") end
		bags[#bags + 1] = tab.ID
	end
	return bags
end

local function aura(spell)
	if not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID then error("Aura API unavailable.") end
	if not C_Secrets or not C_Secrets.ShouldSpellAuraBeSecret then error("Aura secrecy API unavailable.") end
	local secret = C_Secrets.ShouldSpellAuraBeSecret(spell)
	if not public(secret) or secret ~= false then error("Aura restricted or secrecy unavailable.") end
	local value = C_UnitAuras.GetPlayerAuraBySpellID(spell)
	if not public(value) then error("Aura restricted.") end
	if value == nil then return "missing" end
	if type(value) ~= "table" or not integer(value.spellId) or value.spellId ~= spell
		or not public(value.expirationTime) or type(value.expirationTime) ~= "number"
		or value.expirationTime ~= value.expirationTime or value.expirationTime < 0
		or value.expirationTime == math.huge then error("Aura data unavailable.") end
	return (value.expirationTime == 0 or value.expirationTime > GetTime()) and "active" or "missing"
end

local function refreshAuras()
	auraStates = {}
	for _, goal in ipairs(ns.RAID_CONSUMABLE_GOALS) do
		local id = config.goals[goal.key]
		if id then
			local ok, state = pcall(aura, ns.RAID_CONSUMABLES[id].aura)
			auraStates[goal.key] = ok and state or "unknown"
		end
	end
end

function ns.RefreshRaidConsumables(silent)
	if not ns.InitializeRaidConsumables() then return end
	dirty = false
	carried, inventoryAvailable, bagFresh, bankFresh = {}, false, false, false
	if not InCombatLockdown() then
		local bags = {}
		local maximum = NUM_TOTAL_EQUIPPED_BAG_SLOTS
		if integer(maximum) then
			for bag = 0, maximum do bags[#bags + 1] = bag end
			local ok, counts, choices = pcall(scan, bags, true)
			if ok then
				cache.bags, cache.bagsAt = counts, time()
				carried, inventoryAvailable, bagFresh = choices, true, true
			end
		end
		if bankOpen then
			local ok, counts = pcall(function() return scan(bankBags(), false) end)
			if ok then cache.bank, cache.bankAt, bankFresh = counts, time(), true end
		end
	end
	refreshAuras()
	if not silent then notify() end
end

function ns.RaidConsumableSnapshot(immediate)
	if not config or immediate or dirty then ns.RefreshRaidConsumables(true) end
	if not config then return end
	refreshAuras()
	local state = { enabled = config.enabled, goals = {}, total = 0, active = 0, unknown = 0,
		inventoryAvailable = inventoryAvailable, bags = cache.bags, bank = cache.bank,
		bagsAt = cache.bagsAt, bankAt = cache.bankAt, bagFresh = bagFresh, bankFresh = bankFresh,
		bankOpen = bankOpen, tracked = config.tracked, revision = revision }
	for _, goal in ipairs(ns.RAID_CONSUMABLE_GOALS) do
		local id = config.goals[goal.key]
		if id then
			state.total = state.total + 1
			local status = auraStates[goal.key] or "unknown"
			state.goals[#state.goals + 1] = { key = goal.key, id = id, status = status }
			if status == "active" then state.active = state.active + 1
			elseif status == "unknown" then state.unknown = state.unknown + 1 end
		end
	end
	if state.total > 0 and state.unknown == 0 then state.percent = math.floor(state.active * 100 / state.total) end
	if state.enabled and not InCombatLockdown() and inventoryAvailable and state.unknown == 0 then
		local ids = {}
		for id in pairs(config.tracked) do ids[#ids + 1] = id end
		table.sort(ids)
		for _, goal in ipairs(state.goals) do
			if goal.status == "missing" then
				local spell = ns.RAID_CONSUMABLES[goal.id].aura
				local order = { goal.id }
				for _, id in ipairs(ids) do if id ~= goal.id then order[#order + 1] = id end end
				for _, id in ipairs(order) do
					local item, choice = ns.RAID_CONSUMABLES[id], carried[id]
					if choice and item.goal == goal.key and item.aura == spell then
						state.action = { id = id, bag = choice.bag, slot = choice.slot, count = choice.count,
							goal = goal.key, configured = goal.id, revision = revision,
							flask = item.group == "flask" }
						break
					end
				end
				if state.action then break end
			end
		end
	end
	return state
end

function ns.SameRaidConsumableAction(first, second)
	return first and second and first.id == second.id and first.bag == second.bag
		and first.slot == second.slot and first.count == second.count and first.goal == second.goal
		and first.configured == second.configured and first.revision == second.revision
end

function ns.SetRaidConsumableEnabled(value)
	if not ns.InitializeRaidConsumables() or type(value) ~= "boolean" or InCombatLockdown() then return false end
	config.enabled, revision = value, revision + 1
	ns.RefreshRaidConsumables()
	return true
end

function ns.SetRaidConsumableTracked(id, value)
	if not ns.InitializeRaidConsumables() or not integer(id) or not ns.RAID_CONSUMABLES[id]
		or type(value) ~= "boolean" or InCombatLockdown() then return false end
	if not value then
		for _, selected in pairs(config.goals) do if selected == id then return false end end
	end
	config.tracked[id], revision = value or nil, revision + 1
	ns.RefreshRaidConsumables()
	return true
end

function ns.SetRaidConsumableGoal(key, id)
	if not ns.InitializeRaidConsumables() or InCombatLockdown() then return false end
	local known = false
	for _, goal in ipairs(ns.RAID_CONSUMABLE_GOALS) do if key == goal.key then known = true end end
	if not known then return false end
	if id ~= nil then
		local item = integer(id) and ns.RAID_CONSUMABLES[id]
		if not item or item.goal ~= key or not item.aura then return false end
		config.tracked[id] = true
	end
	config.goals[key], revision = id, revision + 1
	ns.RefreshRaidConsumables()
	return true
end

local function itemName(id)
	local ok, name = pcall(C_Item.GetItemInfo, id)
	if ok and public(name) and type(name) == "string" then return name end
	return ns.RAID_CONSUMABLES[id].name
end
ns.RaidConsumableItemName = itemName

function ns.AddRaidConsumableTooltip(tip)
	local state = ns.RaidConsumableSnapshot()
	tip:AddLine("Doctor's Raid Consumables", 1, 1, 1)
	if not state then tip:AddLine("Unavailable"); return end
	local summary = state.total == 0 and "No buff goals configured"
		or state.unknown > 0 and "Aura unavailable / restricted; percentage unknown"
		or state.percent .. "% buffed (" .. state.active .. "/" .. state.total .. " goals)"
	tip:AddLine((state.enabled and "" or "Off — ") .. summary, 1, 1, 1, true)
	tip:AddLine("Bags: " .. (state.bagFresh and "current" or "cached / unread; not actionable")
		.. (state.bagsAt and ("; last read " .. state.bagsAt) or ""), 1, 1, 1, true)
	tip:AddLine("Character bank: " .. (state.bankFresh and "current"
		or state.bankAt and "cached; closed or incomplete" or "unread / unknown")
		.. (state.bankAt and ("; last read " .. state.bankAt) or ""), 1, 1, 1, true)
	for _, group in ipairs(ns.RAID_CONSUMABLE_GROUPS) do
		local ids = {}
		for id in pairs(state.tracked) do
			if ns.RAID_CONSUMABLES[id].group == group.key then ids[#ids + 1] = id end
		end
		table.sort(ids)
		if #ids > 0 then
			tip:AddLine(group.label, 1, 0.82, 0)
			for _, id in ipairs(ids) do
				local bags, bank = state.bags[id], state.bank[id]
				local total = bags ~= nil and bank ~= nil and bags + bank or "?"
				tip:AddLine(itemName(id) .. ": bags " .. (bags or "?") .. " / bank " .. (bank or "?")
					.. " / total " .. total, 1, 1, 1, true)
				local note = ns.RAID_CONSUMABLES[id].note
				if note then tip:AddLine(note, 1, 1, 1, true) end
			end
		end
	end
	for _, goal in ipairs(state.goals) do
		tip:AddLine(goal.key .. ": " .. itemName(goal.id) .. " — " .. goal.status, 1, 1, 1, true)
	end
	tip:AddLine("Left-click: one missing goal from usable bags, outside combat. Flasks always require confirmation.",
		1, 1, 1, true)
	tip:AddLine("Right-click: compatible goals and tracked inventory. Inventory-only items never count as buff goals.",
		1, 1, 1, true)
end

function ns.ShowRaidConsumableMenu(frame)
	local settings = ns.InitializeRaidConsumables()
	MenuUtil.CreateContextMenu(frame, function(_, root)
		root:CreateTitle("Doctor's Raid Consumables")
		if not settings then return end
		root:CreateCheckbox("Enable (this character)", function() return settings.enabled end,
			function() ns.SetRaidConsumableEnabled(not settings.enabled) end)
		local ids = {}
		for id in pairs(ns.RAID_CONSUMABLES) do ids[#ids + 1] = id end
		table.sort(ids)
		for _, goal in ipairs(ns.RAID_CONSUMABLE_GOALS) do
			local key = goal.key
			local row = root:CreateButton(goal.label)
			row:CreateRadio("No goal", function() return settings.goals[key] == nil end,
				function() ns.SetRaidConsumableGoal(key, nil) end)
			for _, id in ipairs(ids) do
				if ns.RAID_CONSUMABLES[id].goal == key then
					row:CreateRadio(itemName(id), function() return settings.goals[key] == id end,
						function() ns.SetRaidConsumableGoal(key, id) end)
				end
			end
		end
		for _, group in ipairs(ns.RAID_CONSUMABLE_GROUPS) do
			local row = root:CreateButton("Track inventory — " .. group.label)
			for _, id in ipairs(ids) do
				if ns.RAID_CONSUMABLES[id].group == group.key then
					row:CreateCheckbox(itemName(id), function() return settings.tracked[id] == true end,
						function() ns.SetRaidConsumableTracked(id, not settings.tracked[id]) end)
				end
			end
		end
		root:CreateTitle("Conservative alchemy: one flask OR one elixir, never both.")
		root:CreateTitle("Weapon enchants: inventory only; no guessed enchant IDs or slots.")
		if InCombatLockdown() then root:CreateTitle("Changes and consumption locked during combat.") end
	end)
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
	"BAG_UPDATE_COOLDOWN", "ITEM_LOCK_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
	"PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UNIT_AURA",
	"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED",
	"BAG_CONTAINER_UPDATE" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, unit)
	if event == "UNIT_AURA" and (not public(unit) or unit ~= "player") then return end
	if event == "BANKFRAME_OPENED" then bankOpen = true
	elseif event == "BANKFRAME_CLOSED" then bankOpen, bankFresh = false, false end
	dirty = true
	events:SetScript("OnUpdate", function()
		events:SetScript("OnUpdate", nil)
		ns.RefreshRaidConsumables()
	end)
end)
