local _, ns = ...
local events = CreateFrame("Frame")
local config, cache
local listeners, carried, auraStates = {}, {}, {}
local bankOpen, dirty, inventoryAvailable = false, false, false
local bagFresh, bankFresh = false, false
local revision = 0
local presetDialog, presetText, presetPending, presetScroll, presetContent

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
	for id, value in pairs(config.tracked) do
		if not integer(id) or id == 0 or value ~= true then config.tracked[id] = nil
		elseif not ns.RAID_CONSUMABLES[id] then
			ns.RAID_CONSUMABLES[id] = { name = "item:" .. id, group = "utility",
				note = "Inventory only: unsupported legacy selection; uncheck to remove." }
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
		if not item.goal or not item.aura then
			inventoryOnly[id] = item.note or "Inventory only: aura unverified."
		end
	end
	for _, goal in ipairs(ns.RAID_CONSUMABLE_GOALS) do
		local ids = {}
		for id in pairs(config.tracked) do
			local item = ns.RAID_CONSUMABLES[id]
			if item.goal == goal.key and item.aura then ids[#ids + 1] = id end
		end
		table.sort(ids)
		if #ids > 0 then goals[#goals + 1] = { key = goal.key, id = ids[1], ids = ids } end
	end
	local elixirs, keys = {}, {}
	for id in pairs(config.tracked) do
		local item = ns.RAID_CONSUMABLES[id]
		if overlapping[id] then
			inventoryOnly[id] = "Inventory only: overlapping elixir safety groups; stacking unverified. Uncheck alternatives."
		elseif item.group == "elixir" and item.goal and item.aura then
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

local function scan(bags, actionable)
	local counts, choices, discovered = {}, {}, {}
	for id in pairs(config.tracked) do counts[id] = 0 end
	for id in pairs(config.discovered) do counts[id] = 0 end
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
			if id and ns.RAID_CONSUMABLES[id] then
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if not public(info) or type(info) ~= "table" or not integer(info.itemID)
					or info.itemID ~= id or not integer(info.stackCount) then
					error("Partial item data; previous cache retained.")
				end
				counts[id] = (counts[id] or 0) + info.stackCount
				if actionable then discovered[id] = true end
				if actionable and config.tracked[id] and info.stackCount > 0 and public(info.isLocked) and info.isLocked == false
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
	return counts, choices, discovered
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

function ns.RefreshRaidConsumables(silent)
	if not ns.InitializeRaidConsumables() then return end
	dirty = false
	carried, inventoryAvailable, bagFresh, bankFresh = {}, false, false, false
	if not InCombatLockdown() then
		local bags = {}
		local maximum = NUM_TOTAL_EQUIPPED_BAG_SLOTS
		if integer(maximum) then
			for bag = 0, maximum do bags[#bags + 1] = bag end
			local ok, counts, choices, discovered = pcall(scan, bags, true)
			if ok then
				cache.bags, cache.bagsAt = counts, time()
				for id in pairs(discovered) do config.discovered[id] = true end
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
		bankOpen = bankOpen, tracked = config.tracked, discovered = config.discovered, revision = revision }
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
	if state.enabled and not InCombatLockdown() and inventoryAvailable and state.unknown == 0 then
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

function ns.SetRaidConsumableTracked(id, value)
	if not ns.InitializeRaidConsumables() or not integer(id) or not ns.RAID_CONSUMABLES[id]
		or type(value) ~= "boolean" or InCombatLockdown() then return false end
	config.tracked[id], revision = value or nil, revision + 1
	config.discovered[id] = true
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
	local summary = state.total == 0 and "No buff consumables selected"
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
				local note = state.inventoryOnly[id] or ns.RAID_CONSUMABLES[id].note
				if note then tip:AddLine(note, 1, 1, 1, true) end
			end
		end
	end
	for _, goal in ipairs(state.goals) do
		local names = {}
		for _, id in ipairs(goal.ids) do names[#names + 1] = itemName(id) end
		tip:AddLine(goal.key .. ": " .. table.concat(names, " OR ") .. " — " .. goal.status, 1, 1, 1, true)
	end
	tip:AddLine("Left-click: one missing goal from usable bags, outside combat. Flasks always require confirmation.",
		1, 1, 1, true)
	tip:AddLine("Choice order: usable checked non-flasks before flasks, then lowest item ID within each slot.",
		1, 1, 1, true)
	tip:AddLine("Right-click: Raid Consumables settings tab, with curated checklist + retained discoveries. Overlapping elixirs are inventory only.",
		1, 1, 1, true)
end

function ns.RaidConsumableVisibleIDs()
	if not ns.InitializeRaidConsumables() then return {} end
	local ids = {}
	for id, item in pairs(ns.RAID_CONSUMABLES) do
		if item.curated or config.discovered[id] or config.tracked[id] then ids[#ids + 1] = id end
	end
	table.sort(ids)
	return ids
end

local function findPreset(key)
	for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS or {}) do
		if preset.key == key then return preset end
	end
end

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
	-- Retain old hidden selections as visible unchecked entries after explicit replacement.
	for id in pairs(config.tracked) do config.discovered[id] = true end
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
		for index, label in ipairs({ "Replace checked items", "Cancel" }) do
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
		"REPLACES all checked items after confirmation. Does NOT enable the plugin. Editable afterward.",
		preset.note }
	for _, tier in ipairs({ "core", "optional", "situational" }) do
		local names = {}
		for _, id in ipairs(preset[tier]) do names[#names + 1] = itemName(id) end
		lines[#lines + 1] = tier .. (tier == "core" and " (CHECKED): " or " (UNCHECKED): ")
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

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED",
	"BAG_UPDATE_COOLDOWN", "ITEM_LOCK_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
	"PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UNIT_AURA",
	"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED",
	"BAG_CONTAINER_UPDATE" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_REGEN_DISABLED" then ns.ConfirmRaidConsumablePreset(false) end
	if event == "UNIT_AURA" and (not public(unit) or unit ~= "player") then return end
	if event == "BANKFRAME_OPENED" then bankOpen = true
	elseif event == "BANKFRAME_CLOSED" then bankOpen, bankFresh = false, false end
	dirty = true
	events:SetScript("OnUpdate", function()
		events:SetScript("OnUpdate", nil)
		ns.RefreshRaidConsumables()
	end)
end)
