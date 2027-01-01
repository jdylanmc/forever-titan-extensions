local _, ns = ...
local events = CreateFrame("Frame")
local config, cache
local listeners, carried, auraStates = {}, {}, {}
local bankOpen, dirty, inventoryAvailable = false, true, false
local bankDirty, bankLayoutReady = false, false
local bagFresh, bankFresh = false, false
local liveBags, liveBank = {}, {}
local bankContainers, bankEvidence, bankEvidenceComplete = {}, {}, false
local revision = 0
local presetDialog, presetText, presetPending, presetScroll, presetContent

local function public(value)
	return not issecretvalue or not issecretvalue(value)
end

local function integer(value)
	return public(value) and type(value) == "number" and value >= 0
		and value < 10000000 and value % 1 == 0
end

local function bankInteraction(kind)
	local types = Enum and Enum.PlayerInteractionType
	return integer(kind) and types and (kind == types.Banker or kind == types.CharacterBanker
		or kind == types.AccountBanker)
end

local function syncBankInteraction()
	local api, types = C_PlayerInteractionManager, Enum and Enum.PlayerInteractionType
	if not api or not api.IsInteractingWithNpcOfType or not types then return end
	local checked, complete = false, true
	for _, key in ipairs({ "Banker", "CharacterBanker", "AccountBanker" }) do
		local kind = types[key]
		if integer(kind) then
			checked = true
			local ok, interacting = pcall(api.IsInteractingWithNpcOfType, kind)
			if ok and public(interacting) and type(interacting) == "boolean" then
				if interacting then
					if not bankOpen then bankOpen, bankDirty = true, true end
					return
				end
			else complete = false end
		elseif not public(kind) or kind ~= nil then
			complete = false
		end
	end
	if checked and complete then
		bankOpen, bankFresh, bankDirty, bankLayoutReady = false, false, false, false
	end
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
	if type(config.clickToUse) ~= "boolean" then config.clickToUse = false end
	if type(config.tracked) ~= "table" then config.tracked = {} end
	for id, value in pairs(config.tracked) do
		if not integer(id) or id == 0 or value ~= true then config.tracked[id] = nil
		elseif not ns.RAID_CONSUMABLES[id] then
			ns.RAID_CONSUMABLES[id] = { name = "item:" .. id, group = "utility",
				note = "Inventory only: unsupported legacy selection; set Off to hide." }
		end
	end
	-- Legacy goals explicitly selected their items, even without a tracking entry.
	if config.checklistVersion ~= 1 and config.checklistVersion ~= 2 and type(config.goals) == "table" then
		for key, id in pairs(config.goals) do
			local item = integer(id) and ns.RAID_CONSUMABLES[id]
			if item and item.aura and (item.goal == key
				or key == "alchemy" and (item.group == "flask" or item.group == "elixir")) then
				config.tracked[id] = true
			end
		end
	end
	config.goals, config.checklistVersion = nil, 2
	if type(config.itemStates) ~= "table" then config.itemStates = {} end
	for id, value in pairs(config.itemStates) do
		if not integer(id) or id == 0 or (value ~= "PRIMARY" and value ~= "SECONDARY" and value ~= "OFF") then
			config.itemStates[id] = nil
		elseif not ns.RAID_CONSUMABLES[id] then
			ns.RAID_CONSUMABLES[id] = { name = "item:" .. id, group = "utility",
				note = "Inventory only: unsupported legacy selection; set Off to hide." }
		end
	end
	for id in pairs(config.tracked) do
		if not config.itemStates[id] then config.itemStates[id] = "PRIMARY" end
	end
	-- Keep the existing goal/action pipeline primary-only; explicit states win on reload.
	config.tracked = {}
	for id, value in pairs(config.itemStates) do
		if value == "PRIMARY" then config.tracked[id] = true end
	end
	if type(config.discovered) ~= "table" then config.discovered = {} end
	for id, value in pairs(config.discovered) do
		if not integer(id) or not ns.RAID_CONSUMABLES[id] or value ~= true then config.discovered[id] = nil end
	end
	if type(config.cache) ~= "table" then config.cache = {} end
	cache = config.cache
	for _, key in ipairs({ "bags", "bank" }) do
		if type(cache[key]) ~= "table" then cache[key] = {} end
		for id, count in pairs(cache[key]) do
			if not integer(id) or not integer(count) then cache[key][id] = nil end
		end
	end
	if not config.discoveryVersion then
		for id in pairs(cache.bags) do
			if ns.RAID_CONSUMABLES[id] then config.discovered[id] = true end
		end
		config.discoveryVersion = 1
	end
	return config
end

function ns.RaidConsumableItemState(id)
	if not ns.InitializeRaidConsumables() then return "SECONDARY" end
	return config.itemStates[id] or "SECONDARY"
end

local function selectedGoals()
	local goals, inventoryOnly, overlapping = {}, {}, {}
	for id in pairs(config.tracked) do
		local item = ns.RAID_CONSUMABLES[id]
		for other in pairs(config.tracked) do
			local second = ns.RAID_CONSUMABLES[other]
			if id ~= other and item.group == "elixir" and second.group == "elixir"
				and (not item.aura or item.aura ~= second.aura) then
				for _, firstGroup in ipairs(item.safety or {}) do
					for _, secondGroup in ipairs(second.safety or {}) do
						if firstGroup == secondGroup then overlapping[id], overlapping[other] = true, true end
					end
				end
			end
		end
		if item.reagent or not item.goal or not item.aura then
			inventoryOnly[id] = item.note or "Inventory only: aura unverified."
		end
	end
	for _, goal in ipairs(ns.RAID_CONSUMABLE_GOALS) do
		local ids = {}
		for id in pairs(config.tracked) do
			local item = ns.RAID_CONSUMABLES[id]
			if not item.reagent and item.goal == goal.key and item.aura then ids[#ids + 1] = id end
		end
		table.sort(ids)
		if #ids > 0 then goals[#goals + 1] = { key = goal.key, id = ids[1], ids = ids } end
	end
	local elixirs, keys = {}, {}
	for id in pairs(config.tracked) do
		local item = ns.RAID_CONSUMABLES[id]
		if overlapping[id] then
			inventoryOnly[id] = "Inventory only: overlapping elixir safety groups; stacking unverified. Demote alternatives."
		elseif not item.reagent and item.group == "elixir" and item.goal and item.aura then
			if not elixirs[item.goal] then elixirs[item.goal] = {}; keys[#keys + 1] = item.goal end
			local ids = elixirs[item.goal]
			ids[#ids + 1] = id
		end
	end
	table.sort(keys)
	for _, key in ipairs(keys) do
		local ids = elixirs[key]
		table.sort(ids)
		goals[#goals + 1] = { key = key, id = ids[1], ids = ids }
	end
	return goals, inventoryOnly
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

local function scan(bags, actionable, evidence)
	local counts, choices, discovered, complete = evidence or {}, {}, {}, true
	for id in pairs(ns.RAID_CONSUMABLES) do counts[id] = 0 end
	for _, bag in ipairs(bags) do
		if not public(bag) or type(bag) ~= "number" or not integer(math.abs(bag)) then
			error("Container identity unavailable.")
		end
		local slots = C_Container.GetContainerNumSlots(bag)
		if not integer(slots) then error("Container slots unavailable.") end
		if actionable and bag == 0 and slots == 0 then error("Backpack not loaded.") end
		for slot = 1, slots do
			-- Keep readable stacks as lower bounds even when another slot is unreadable.
			local ok = pcall(function()
				local id = C_Container.GetContainerItemID(bag, slot)
				if not public(id) or (id ~= nil and not integer(id)) then error("Item identity unavailable.") end
				if id == nil then
					local present = C_Container.HasContainerItem(bag, slot)
					if not public(present) or present ~= false then error("Partial container item identity.") end
				end
				if id and ns.RAID_CONSUMABLES[id] then
					local info = C_Container.GetContainerItemInfo(bag, slot)
					if not public(info) or type(info) ~= "table" or not integer(info.itemID)
						or info.itemID ~= id or not integer(info.stackCount) then
						error("Partial item data; previous cache retained.")
					end
					counts[id] = (counts[id] or 0) + info.stackCount
					if actionable or ns.RAID_CONSUMABLES[id].reagent then discovered[id] = true end
					if actionable and not ns.RAID_CONSUMABLES[id].reagent and config.tracked[id]
						and info.stackCount > 0 and public(info.isLocked) and info.isLocked == false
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
			end)
			if not ok then complete = false end
		end
	end
	return counts, choices, discovered, complete
end

local function carriedBags()
	local indexes = Enum and Enum.BagIndex
	if indexes then
		local bags, seen = {}, {}
		for _, key in ipairs({ "Backpack", "Bag_1", "Bag_2", "Bag_3", "Bag_4", "ReagentBag" }) do
			local bag = indexes[key]
			if not integer(bag) or seen[bag] then error("Carried container identity unavailable.") end
			bags[#bags + 1], seen[bag] = bag, true
		end
		return bags
	end
	if not integer(NUM_TOTAL_EQUIPPED_BAG_SLOTS) then error("Carried containers unavailable.") end
	local bags = {}
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS do bags[#bags + 1] = bag end
	return bags
end

local function bankBags()
	if not bankOpen then error("Bank closed.") end
	local indexes = Enum and Enum.BagIndex
	if indexes and indexes.Bank ~= nil then
		local bank = indexes.Bank
		if not public(bank) or type(bank) ~= "number" or not integer(math.abs(bank)) then
			error("Character bank identity unavailable.")
		end
		local slots = C_Container.GetContainerNumSlots(bank)
		if not integer(slots) or slots == 0 or not integer(NUM_BANKBAGSLOTS) then
			error("Character bank not loaded.")
		end
		local bags, seen = { bank }, { [bank] = true }
		for index = 1, NUM_BANKBAGSLOTS do
			-- Regular bank bags follow the equipped bag slots; some clients expose stale bank-bag enums.
			local bag = integer(NUM_BAG_SLOTS) and NUM_BAG_SLOTS + index or indexes["BankBag_" .. index]
			if not integer(bag) or seen[bag] then error("Character bank bag identity unavailable.") end
			if not integer(C_Container.GetContainerNumSlots(bag)) then error("Character bank bag not loaded.") end
			bags[#bags + 1], seen[bag] = bag, true
		end
		return bags
	end
	if not C_Bank or not Enum or not Enum.BankType then error("Character bank API unavailable.") end
	local kind = Enum.BankType.Character
	local accessible = C_Bank.CanUseBank(kind)
	if not public(accessible) or accessible ~= true then error("Character bank inaccessible.") end
	local tabs = C_Bank.FetchPurchasedBankTabData(kind)
	local number = C_Bank.FetchNumPurchasedBankTabs(kind)
	if not public(tabs) or type(tabs) ~= "table" or not integer(number) or #tabs ~= number or number == 0 then
		error("Character bank tabs incomplete.")
	end
	local playerBags = C_Bank.ShouldUsePlayerBagsInBank and C_Bank.ShouldUsePlayerBagsInBank()
	local allowEmptyBags = public(playerBags) and playerBags == true
	local bags, seen, totalSlots = {}, {}, 0
	for _, tab in ipairs(tabs) do
		if not public(tab) or type(tab) ~= "table" or not integer(tab.ID) or seen[tab.ID] then
			error("Character bank tab identity unavailable.")
		end
		if tab.bankType ~= nil and (not public(tab.bankType) or tab.bankType ~= kind) then
			error("Not a character bank tab.")
		end
		if indexes and indexes.CharacterBankTab_1 ~= nil then
			local matched = false
			for index = 1, 9 do
				local bag = indexes["CharacterBankTab_" .. index]
				if integer(bag) and tab.ID == bag then matched = true end
			end
			if not matched then error("Not a character bank container.") end
		end
		seen[tab.ID] = true
		local slots = C_Container.GetContainerNumSlots(tab.ID)
		-- Purchased bank-bag slots can be unequipped on Forever.
		if not integer(slots) or slots == 0 and not allowEmptyBags then
			error("Character bank tab not loaded.")
		end
		totalSlots = totalSlots + slots
		bags[#bags + 1] = tab.ID
	end
	if totalSlots == 0 then error("Character bank not loaded.") end
	return bags
end

local function itemCount(id, includeBank)
	local ok, count = pcall(C_Item.GetItemCount, id, includeBank, false, false, false)
	if ok and integer(count) then return count end
end

local function updateBags(scanned, choices, complete)
	liveBags, bagFresh = {}, false
	local ok, slots = pcall(C_Container.GetContainerNumSlots, 0)
	if not ok or not integer(slots) or slots == 0 then return end
	bagFresh = true
	for id in pairs(ns.RAID_CONSUMABLES) do
		local count = itemCount(id, false)
		if count ~= nil and (count < (scanned[id] or 0) or count == 0 and not complete) then count = nil end
		liveBags[id] = count
		if count ~= nil then
			cache.bags[id] = count
			if count > 0 then config.discovered[id] = true end
		else bagFresh = false end
		-- Slot metadata authorizes use, but never overrides the native quantity.
		if choices and (count == nil or scanned[id] ~= count) then choices[id] = nil end
	end
	if bagFresh then cache.bagsAt = time() end
end

local function updateBank(refreshEvidence)
	local complete, observed = true, {}
	for id in pairs(ns.RAID_CONSUMABLES) do
		local total, bags = itemCount(id, true), liveBags[id]
		if total ~= nil and bags ~= nil and total >= bags then observed[id] = total - bags end
		if observed[id] ~= liveBank[id] then refreshEvidence = true end
	end
	if refreshEvidence then
		bankEvidence = {}
		local ok, _, _, _, scanned = pcall(scan, bankContainers, false, bankEvidence)
		bankEvidenceComplete = ok and scanned == true
	end
	liveBank = {}
	for id, item in pairs(ns.RAID_CONSUMABLES) do
		local count = observed[id]
		if count ~= nil and count >= (bankEvidence[id] or 0)
			and (count > 0 or bankEvidenceComplete) then
			cache.bank[id] = count
			liveBank[id] = count
			if count > 0 and item.reagent then config.discovered[id] = true end
		else
			complete = false
		end
	end
	return complete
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
	for _, goal in ipairs(selectedGoals()) do
		local status, seen = "missing", {}
		for _, id in ipairs(goal.ids) do
			local spell = ns.RAID_CONSUMABLES[id].aura
			if not seen[spell] then
				seen[spell] = true
				local ok, state = pcall(aura, spell)
				if not ok then status = "unknown"
				elseif state == "active" and status ~= "unknown" then status = "active" end
			end
		end
		auraStates[goal.key] = status
	end
end

function ns.RefreshRaidConsumables(silent, eventDriven)
	if not ns.InitializeRaidConsumables() then return end
	syncBankInteraction()
	dirty = false
	carried, inventoryAvailable, bagFresh = {}, false, false
	local scanned, choices, scanComplete = {}, nil, false
	if not InCombatLockdown() then
		local ok, _, selections, _, complete = pcall(function() return scan(carriedBags(), true, scanned) end)
		if ok then
			scanComplete = complete == true
			if scanComplete then
				choices = selections
				carried, inventoryAvailable = selections, true
			end
		end
	else
		local ok, _, _, _, complete = pcall(function() return scan(carriedBags(), false, scanned) end)
		scanComplete = ok and complete == true
	end
	updateBags(scanned, choices, scanComplete)
	if not InCombatLockdown() then
		if bankOpen then
			local refreshEvidence = bankDirty or not eventDriven
			if refreshEvidence then
				bankDirty = false
				local ok, bags = pcall(bankBags)
				bankLayoutReady, bankContainers = ok, ok and bags or {}
			end
			bankFresh = false
			if bankLayoutReady then bankFresh = updateBank(refreshEvidence)
			else liveBank = {} end
			if bankFresh then cache.bankAt = time() end
		end
	else
		bankFresh, bankLayoutReady, liveBank = false, false, {}
	end
	refreshAuras()
	if not silent then notify() end
end

function ns.RaidConsumableSnapshot(immediate)
	if not config or immediate or dirty then ns.RefreshRaidConsumables(true, not immediate) end
	if not config then return end
	refreshAuras()
	local state = { enabled = config.enabled, clickToUse = config.clickToUse, goals = {}, total = 0, active = 0, unknown = 0,
		inventoryAvailable = inventoryAvailable, bags = liveBags, bank = bankOpen and liveBank or cache.bank,
		bagsAt = cache.bagsAt, bankAt = cache.bankAt, bagFresh = bagFresh, bankFresh = bankFresh,
		bankOpen = bankOpen, tracked = config.tracked, itemStates = config.itemStates,
		discovered = config.discovered, revision = revision }
	local goals, inventoryOnly = selectedGoals()
	state.inventoryOnly = inventoryOnly
	for _, goal in ipairs(goals) do
		state.total = state.total + 1
		goal.status = auraStates[goal.key] or "unknown"
		state.goals[#state.goals + 1] = goal
		if goal.status == "active" then state.active = state.active + 1
		elseif goal.status == "unknown" then state.unknown = state.unknown + 1 end
	end
	if state.total > 0 and state.unknown == 0 then state.percent = math.floor(state.active * 100 / state.total) end
	if state.enabled and state.clickToUse and not InCombatLockdown() and inventoryAvailable and state.unknown == 0 then
		local ordered = {}
		for _, goal in ipairs(state.goals) do if goal.key ~= "flask" then ordered[#ordered + 1] = goal end end
		for _, goal in ipairs(state.goals) do if goal.key == "flask" then ordered[#ordered + 1] = goal end end
		for _, goal in ipairs(ordered) do
			if goal.status == "missing" then
				for _, id in ipairs(goal.ids) do
					local item, choice = ns.RAID_CONSUMABLES[id], carried[id]
					if choice then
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

function ns.SetRaidConsumableClickToUse(value)
	if not ns.InitializeRaidConsumables() or type(value) ~= "boolean" or InCombatLockdown() then return false end
	config.clickToUse, revision = value, revision + 1
	ns.RefreshRaidConsumables()
	return true
end

function ns.SetRaidConsumableItemState(id, value)
	if not ns.InitializeRaidConsumables() or not integer(id) or not ns.RAID_CONSUMABLES[id]
		or (value ~= "PRIMARY" and value ~= "SECONDARY" and value ~= "OFF")
		or InCombatLockdown() then return false end
	config.itemStates[id] = value
	config.tracked[id], revision = value == "PRIMARY" or nil, revision + 1
	config.discovered[id] = true
	ns.RefreshRaidConsumables()
	return true
end

function ns.SetRaidConsumableTracked(id, value)
	if type(value) ~= "boolean" then return false end
	return ns.SetRaidConsumableItemState(id, value and "PRIMARY" or "SECONDARY")
end

local function itemName(id)
	local ok, name = pcall(C_Item.GetItemInfo, id)
	if ok and public(name) and type(name) == "string" then return name end
	return ns.RAID_CONSUMABLES[id].name
end
ns.RaidConsumableItemName = itemName

function ns.RaidConsumableVisibleIDs()
	if not ns.InitializeRaidConsumables() then return {} end
	local reagents = ns.CurrentRaidReagents and ns.CurrentRaidReagents() or {}
	local ids = {}
	for id, item in pairs(ns.RAID_CONSUMABLES) do
		if config.itemStates[id] or item.reagent and reagents[id]
			or not item.reagent and (item.curated or config.discovered[id]) then
			ids[#ids + 1] = id
		end
	end
	table.sort(ids)
	return ids
end

local function findPreset(key)
	for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS or {}) do
		if preset.key == key then return preset end
	end
end

local function currentPreset()
	if not UnitClass then return end
	local ok, _, class = pcall(UnitClass, "player")
	if not ok or not public(class) or type(class) ~= "string" then return end
	local api = C_SpecializationInfo
	if api and api.GetSpecialization and api.GetSpecializationInfo then
		local read, index = pcall(api.GetSpecialization)
		if read and integer(index) and index > 0 then
			local info, _, name, _, _, role = pcall(api.GetSpecializationInfo, index)
			if info and public(name) and type(name) == "string" and public(role) then
				for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS) do
					if preset.class == class and (preset.spec == name
						or class == "DRUID" and name == "Feral" and
						(role == "TANK" and preset.spec == "Feral (Tank)"
							or role == "DAMAGER" and preset.spec == "Feral (Cat)")) then
						return preset, class .. " / " .. preset.spec
					end
				end
				-- The talent spec alone cannot identify a Destruction build's damage school.
				if class == "WARLOCK" and name == "Destruction" then
					local saved = findPreset(config.preset)
					if saved and saved.class == class and saved.spec:match("^Destruction ") then
						return saved, class .. " / " .. saved.spec .. " (saved school)"
					end
					local shadow, fire = findPreset("WARLOCK:Destruction (Shadow)"),
						findPreset("WARLOCK:Destruction (Fire)")
					local shared, optional, seen = {}, {}, {}
					for _, id in ipairs(fire.core) do shared[id] = true end
					local result = { core = {}, optional = optional, situational = fire.situational }
					for _, id in ipairs(shadow.core) do
						if shared[id] then result.core[#result.core + 1] = id
						else optional[#optional + 1], seen[id] = id, true end
					end
					for _, list in ipairs({ shadow.optional, fire.optional }) do
						for _, id in ipairs(list) do
							if not seen[id] then optional[#optional + 1], seen[id] = id, true end
						end
					end
					return result, "WARLOCK / Destruction (school options)"
				end
				return nil, class .. " / " .. name .. " (no matching profile)"
			end
		end
	end
	local saved = findPreset(config.preset)
	if saved and saved.class == class then return saved, "Saved profile: " .. class .. " / " .. saved.spec end
	return nil, class .. " / spec unread — choose a profile in settings"
end

local priorities = { flask = 1, elixir = 2, food = 3, alcohol = 4,
	potion = 5, rune = 6, utility = 7, weapon = 8 }
local function canonical(id)
	return ns.RAID_CONSUMABLES[id].equivalent or id
end

local function readinessID(id)
	local base = canonical(id)
	return base == 20520 and 12662 or base
end

function ns.RaidConsumableReadiness(immediate)
	local state = ns.RaidConsumableSnapshot(immediate)
	if not state then return end
	local preset, profile = currentPreset()
	local tiers, order, rows, selected, visible, presetIDs = {}, {}, {}, {}, {}, {}
	if preset then
		local rank = 0
		for _, tier in ipairs({ "core", "optional", "situational" }) do
			for _, id in ipairs(preset[tier]) do
				presetIDs[id] = true
				id = readinessID(id)
				if not tiers[id] then
					rank = rank + 1
					tiers[id], order[id] = tier, rank
				end
			end
		end
	end
	for id, item in pairs(ns.RAID_CONSUMABLES) do
		if item.curated or state.discovered[id] or state.itemStates[id] or presetIDs[id]
			or ns.RAID_ENDGAME_ELIXIRS[id] or id == 12662 or id == 20520 then
			local base = readinessID(id)
			local value = ns.RaidConsumableItemState(id)
			if value ~= "OFF" then visible[base] = true end
			if value == "PRIMARY" then selected[base] = true end
		end
	end
	for id in pairs(ns.RAID_ENDGAME_ELIXIRS) do
		if not tiers[id] then tiers[id] = "display" end
	end
	for id in pairs(state.tracked) do
		local base = readinessID(id)
		selected[base] = true
		if not ns.RAID_CONSUMABLES[id].reagent and not tiers[base] then tiers[base] = "selected" end
	end
	for _, id in ipairs(ns.RaidConsumableVisibleIDs()) do
		local base = readinessID(id)
		if not ns.RAID_CONSUMABLES[id].reagent and not tiers[base] then tiers[base] = "display" end
	end
	for id, tier in pairs(tiers) do
		local row = { id = id, name = id == 12662 and "Runes" or itemName(id),
			tier = tier, order = order[id] or math.huge,
			group = ns.RAID_CONSUMABLES[id].group, bags = 0, bank = 0 }
		-- Readiness also accepts either verified rune; tracking and actions stay item-specific.
		for copy in pairs(ns.RAID_CONSUMABLES) do
			if readinessID(copy) == id then
				for _, location in ipairs({ "bags", "bank" }) do
					local count = state[location][copy]
					if count == nil then row[location] = nil
					elseif row[location] ~= nil then row[location] = row[location] + count end
				end
			end
		end
		row.stock = row.bags == nil and "unknown" or row.bags > 0 and "stocked"
			or row.bank == nil and "bank unknown" or row.bank > 0 and "bank only" or "missing"
		if visible[id] then rows[#rows + 1] = row end
	end
	table.sort(rows, function(a, b)
		if priorities[a.group] ~= priorities[b.group] then return priorities[a.group] < priorities[b.group] end
		if a.order ~= b.order then return a.order < b.order end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	local reagents, reagentStatus = {}, "Reagent catalogue unavailable"
	if ns.CurrentRaidReagents then reagents, reagentStatus = ns.CurrentRaidReagents() end
	for id in pairs(state.itemStates) do
		if ns.RAID_CONSUMABLES[id].reagent then reagents[id] = true end
	end
	local reagentRows = {}
	for id in pairs(reagents) do
		local bags, bank = state.bags[id], state.bank[id]
		if ns.RaidConsumableItemState(id) ~= "OFF" then
			reagentRows[#reagentRows + 1] = { id = id, name = itemName(id), group = "reagent",
				tier = state.tracked[id] and "selected" or "recommended", bags = bags, bank = bank,
				stock = bags == nil and "unknown" or bags > 0 and "stocked"
					or bank == nil and "bank unknown" or bank > 0 and "bank only" or "missing" }
		end
	end
	table.sort(reagentRows, function(a, b)
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	for _, row in ipairs(reagentRows) do rows[#rows + 1] = row end
	local raid, other = {}, {}
	for _, row in ipairs(rows) do
		row.section = selected[row.id] and "My consumables" or "Other consumables"
		local section = selected[row.id] and raid or other
		section[#section + 1] = row
	end
	for _, row in ipairs(other) do raid[#raid + 1] = row end
	return { state = state, profile = profile or "Class / spec unread — choose a profile in settings",
		rows = raid, reagentStatus = reagentStatus }
end

local function tooltipItemData(id)
	local ok, icon = pcall(C_Item.GetItemIconByID, id)
	local loaded, _, _, _, _, _, _, _, stack, _, cachedIcon = pcall(C_Item.GetItemInfo, id)
	local function validIcon(value)
		return integer(value) and value > 0
	end
	if not ok or not validIcon(icon) then
		icon = loaded and validIcon(cachedIcon) and cachedIcon or 134400
	end
	return icon, loaded and integer(stack) and stack > 0 and stack or nil
end

local function stockText(text, count, stack)
	local color
	if count == 0 then color = "ff0000"
	elseif count ~= nil and stack then
		local fraction = count / stack
		color = fraction >= 2 and "59ffff" or fraction >= 1 and "00ff00" or fraction >= 0.6 and "80ff00"
			or fraction >= 0.4 and "ffff00" or fraction >= 0.2 and "b3b300" or "ff8000"
	end
	return color and "|cff" .. color .. text .. "|r" or text
end

local hoverTip

function ns.AddRaidConsumableTooltip(tip, immediate)
	local model = ns.RaidConsumableReadiness(immediate ~= false)
	if not model then
		ns.NativeTooltipColumns(tip, "raidReadiness", "Doctor's Raid Consumables", {})
		return
	end
	local function count(value)
		return value == nil and "?" or tostring(value)
	end
	local entries = { { kind = "header", name = "My consumables" } }
	local other = false
	for _, row in ipairs(model.rows) do
		if not other and row.section == "Other consumables" then
			other = true
			entries[#entries + 1] = { kind = "divider" }
			entries[#entries + 1] = { kind = "header", name = "Other consumables" }
		end
		local icon, stack = tooltipItemData(row.id)
		if row.id == 12662 then
			for copy in pairs(ns.RAID_CONSUMABLES) do
				if readinessID(copy) == row.id then
					local _, maximum = tooltipItemData(copy)
					if not maximum then stack = nil
					elseif stack then stack = math.max(stack, maximum) end
				end
			end
		end
		local total = row.bags ~= nil and row.bank ~= nil and row.bags + row.bank or nil
		entries[#entries + 1] = {
			name = "|T" .. icon .. ":16:16|t " .. stockText(row.name, total, stack),
			bags = stockText(count(row.bags), row.bags, stack),
			total = "[" .. (total ~= nil and model.state and model.state.bankOpen == false and "~" or "")
				.. stockText(count(total), total, stack) .. "]",
		}
	end
	if not other then
		entries[#entries + 1] = { kind = "divider" }
		entries[#entries + 1] = { kind = "header", name = "Other consumables" }
	end
	ns.NativeTooltipColumns(tip, "raidReadiness", "Doctor's Raid Consumables", entries)
	hoverTip = tip
end

ns.WatchRaidConsumables(function()
	local tip = hoverTip
	if tip and tip.raidReadinessActive and tip:IsShown() then
		ns.AddRaidConsumableTooltip(tip, false)
		tip:Show()
	end
end)

function ns.ConfirmRaidConsumablePreset(accepted)
	local pending = presetPending
	presetPending = nil
	if presetDialog then presetDialog:Hide() end
	if accepted ~= true or not pending or InCombatLockdown() or pending.revision ~= revision
		or not ns.InitializeRaidConsumables() then return false end
	local tracked = {}
	for _, id in ipairs(pending.preset.core) do
		if not ns.RAID_CONSUMABLES[id] then return false end
		tracked[id] = true
	end
	-- Explicit replacement demotes previous choices, including Off, without losing inventory.
	for id in pairs(config.tracked) do config.discovered[id] = true end
	for id in pairs(config.itemStates) do config.itemStates[id] = "SECONDARY" end
	for id in pairs(tracked) do config.itemStates[id] = "PRIMARY" end
	config.tracked, config.preset, revision = tracked, pending.preset.key, revision + 1
	ns.RefreshRaidConsumables()
	return true
end

function ns.RequestRaidConsumablePreset(key)
	local preset = findPreset(key)
	if not preset or InCombatLockdown() or not ns.InitializeRaidConsumables() then return false end
	if not presetDialog then
		presetDialog = CreateFrame("Frame", "DoctorsRaidConsumablesPresetConfirmation", UIParent)
		local width = math.min(560, math.max(240, UIParent:GetWidth() - 40))
		local height = math.min(460, math.max(200, UIParent:GetHeight() - 40))
		presetDialog:SetSize(width, height)
		presetDialog:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		presetDialog:SetFrameStrata("FULLSCREEN_DIALOG")
		presetDialog:EnableMouse(true)
		local background = presetDialog:CreateTexture(nil, "BACKGROUND")
		background:SetAllPoints(presetDialog)
		background:SetColorTexture(0.05, 0.05, 0.05, 0.98)
		presetScroll = CreateFrame("ScrollFrame", nil, presetDialog, "UIPanelScrollFrameTemplate")
		presetScroll:SetPoint("TOPLEFT", presetDialog, "TOPLEFT", 16, -16)
		presetScroll:SetPoint("BOTTOMRIGHT", presetDialog, "BOTTOMRIGHT", -32, 62)
		presetContent = CreateFrame("Frame", nil, presetScroll)
		presetContent:SetWidth(width - 48)
		presetScroll:SetScrollChild(presetContent)
		presetText = presetContent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		presetText:SetPoint("TOPLEFT", presetContent, "TOPLEFT", 0, 0)
		presetText:SetWidth(width - 48)
		presetText:SetJustifyH("LEFT")
		for index, label in ipairs({ "Replace item states", "Cancel" }) do
			local button = CreateFrame("Button", "DoctorsRaidConsumablesPreset" .. index,
				presetDialog, "UIPanelButtonTemplate")
			local buttonWidth = (width - 48) / 2
			button:SetSize(buttonWidth, 30)
			button:SetPoint("BOTTOMLEFT", presetDialog, "BOTTOMLEFT", 16 + (index - 1) * (buttonWidth + 16), 16)
			button:SetText(label)
			button:SetScript("OnClick", function() ns.ConfirmRaidConsumablePreset(index == 1) end)
		end
	end
	presetPending = { preset = preset, revision = revision }
	local lines = { preset.class .. " — " .. preset.spec,
		"REPLACES item states after confirmation: core becomes Primary; all others become Secondary, including Off. Does NOT enable the plugin or click-to-use. Editable afterward.",
		preset.note }
	for _, tier in ipairs({ "core", "optional", "situational" }) do
		local names = {}
		for _, id in ipairs(preset[tier]) do names[#names + 1] = itemName(id) end
		lines[#lines + 1] = tier .. (tier == "core" and " (PRIMARY): " or " (SECONDARY): ")
			.. table.concat(names, ", ")
	end
	lines[#lines + 1] = "Inventory-only items never affect percentage or automatic use. Recommendations, not proven optimal builds."
	presetText:SetText(table.concat(lines, "\n\n"))
	presetContent:SetHeight(presetText:GetStringHeight())
	presetScroll:UpdateScrollChildRect()
	presetScroll:SetVerticalScroll(0)
	presetDialog:Show()
	return true
end

function ns.ShowRaidConsumableMenu()
	-- Compatibility entry point for existing brokers; no consumables context menu.
	if ns.OpenSettingsTab then ns.OpenSettingsTab("raidConsumables") end
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE", "BAG_UPDATE_DELAYED",
	"BAG_UPDATE_COOLDOWN", "ITEM_LOCK_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
	"PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UNIT_AURA",
	"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED",
	"BAG_CONTAINER_UPDATE", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED",
	"SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB" }) do events:RegisterEvent(event) end
if Enum and Enum.BagIndex and Enum.BagIndex.Bank ~= nil then
	events:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED")
end
if Enum and Enum.PlayerInteractionType then
	events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
	events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
end
events:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
		if not bankInteraction(unit) then return end
		event = event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and "BANKFRAME_OPENED" or "BANKFRAME_CLOSED"
	end
	if event == "PLAYER_REGEN_DISABLED" then ns.ConfirmRaidConsumablePreset(false) end
	if event == "UNIT_AURA" and (not public(unit) or unit ~= "player") then return end
	if event == "BANKFRAME_OPENED" then bankOpen, bankDirty = true, true
	elseif event == "BANKFRAME_CLOSED" then
		bankOpen, bankFresh, bankDirty, bankLayoutReady = false, false, false, false
	elseif bankOpen and (event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED"
		or event == "BANK_TABS_CHANGED" or event == "BAG_UPDATE" or event == "BAG_UPDATE_DELAYED"
		or event == "BAG_CONTAINER_UPDATE" or event == "GET_ITEM_INFO_RECEIVED"
		or event == "ITEM_DATA_LOAD_RESULT" or event == "PLAYER_REGEN_ENABLED") then bankDirty = true end
	dirty = true
	events:SetScript("OnUpdate", function()
		events:SetScript("OnUpdate", nil)
		ns.RefreshRaidConsumables(false, true)
	end)
end)
