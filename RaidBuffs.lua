local _, ns = ...
local events = CreateFrame("Frame")
local config, lastAttempt, nextIndex = nil, nil, 1
local pending, listeners = {}, {}
local GLOBAL_SECONDS, BUFF_SECONDS = 3, 30
local profiles = { AUTO = true, TANK = true, MELEE = true, CASTER = true, HEALER = true }
local knownClasses = { DRUID = true, HUNTER = true, MAGE = true, PALADIN = true, PRIEST = true,
	ROGUE = true, SHAMAN = true, WARLOCK = true, WARRIOR = true }

local function public(value)
	return not issecretvalue or not issecretvalue(value)
end

local function number(value)
	return public(value) and type(value) == "number" and value == value
		and value >= 0 and value < math.huge
end

local function text(value)
	return public(value) and type(value) == "string" and value ~= ""
end

local function call(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, value = pcall(fn, ...)
	if ok and public(value) then return value end
end

local function goalByKey(key)
	for _, goal in ipairs(ns.RAID_BUFF_GOALS) do if goal.key == key then return goal end end
end

function ns.InitializeRaidBuffs()
	if config then return config end
	if type(DoctorsTitanExtensionsCharacterDB) ~= "table" then DoctorsTitanExtensionsCharacterDB = {} end
	if type(DoctorsTitanExtensionsCharacterDB.raidBuffs) ~= "table" then
		DoctorsTitanExtensionsCharacterDB.raidBuffs = {}
	end
	config = DoctorsTitanExtensionsCharacterDB.raidBuffs
	config.enabled = config.enabled == true
	if type(config.messages) ~= "table" then config.messages = {} end
	if type(config.profiles) ~= "table" then config.profiles = {} end
	if type(config.buffEnabled) ~= "table" then config.buffEnabled = {} end
	for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
		config.buffEnabled[goal.key] = config.buffEnabled[goal.key] ~= false
	end
	return config
end

function ns.WatchRaidBuffs(listener)
	listeners[#listeners + 1] = listener
end

function ns.RefreshRaidBuffs()
	for _, listener in ipairs(listeners) do listener() end
end

function ns.SetRaidBuffEnabled(enabled)
	ns.InitializeRaidBuffs().enabled = enabled == true
	ns.RefreshRaidBuffs()
end

function ns.SetRaidBuffGoalEnabled(key, enabled)
	if not goalByKey(key) then return false end
	ns.InitializeRaidBuffs().buffEnabled[key] = enabled == true
	ns.RefreshRaidBuffs()
	return true
end

function ns.SetRaidBuffProfile(group, profile)
	if (group ~= 1 and group ~= 2) or not profiles[profile] then return false end
	ns.InitializeRaidBuffs().profiles[group] = profile
	ns.RefreshRaidBuffs()
	return true
end

function ns.SetRaidBuffMessage(key, message)
	if not goalByKey(key) or (message ~= nil and (not text(message) or #message > 255
		or message:find("[%c]"))) then return false end
	ns.InitializeRaidBuffs().messages[key] = message
	ns.RefreshRaidBuffs()
	return true
end

function ns.RaidBuffMessage(key)
	local goal = goalByKey(key)
	if not goal then return end
	local configured = ns.InitializeRaidBuffs().messages[key]
	if configured ~= nil then return configured end
	return "Could I please have {buff}? Thank you! - {player}"
end

local function playerClass(unit)
	if not UnitClass then return end
	local ok, _, class = pcall(UnitClass, unit)
	if ok and text(class) and knownClasses[class] then return class end
end

local function composition()
	local raid, grouped = call(IsInRaid), call(IsInGroup)
	if type(raid) ~= "boolean" or type(grouped) ~= "boolean" then return nil, {}, true end
	if not raid and not grouped then return nil, {}, false end
	local count = call(raid and GetNumGroupMembers or GetNumSubgroupMembers)
	local classes = {}
	if not number(count) or count ~= math.floor(count) or count < 1
		or count > (raid and 40 or 4) then return nil, classes, true end
	local units = {}
	if not raid then units[1] = "player" end
	for index = 1, count do units[#units + 1] = (raid and "raid" or "party") .. index end
	local unknown = false
	local seen = {}
	local selfProvider
	local playerGUID, playerName = call(UnitGUID, "player"), call(UnitName, "player")
	for _, unit in ipairs(units) do
		local class = playerClass(unit)
		if not class then unknown = true
		else
			classes[class] = classes[class] or {}
			local name = call(UnitName, unit)
			local guid = call(UnitGUID, unit)
			local identity = text(guid) and guid or text(name) and class .. ":" .. name or unit
			if not seen[identity] then
				seen[identity] = text(name) and name or unit
				classes[class][#classes[class] + 1] = seen[identity]
			end
			if unit == "player" or (text(guid) and text(playerGUID) and guid == playerGUID)
				or ((not text(guid) or not text(playerGUID))
					and text(name) and text(playerName) and name == playerName) then
				selfProvider = { class = class, name = seen[identity] }
			end
		end
	end
	return raid and "RAID" or "PARTY", classes, unknown, selfProvider
end

local function profile(class)
	local group = C_SpecializationInfo and call(C_SpecializationInfo.GetActiveSpecGroup)
	local chosen = (group == 1 or group == 2) and config.profiles[group] or nil
	if chosen and chosen ~= "AUTO" and profiles[chosen] then return chosen, nil, group end
	local role = call(UnitGroupRolesAssigned, "player")
	if role == "HEALER" then return "HEALER", nil, group end
	if role == "TANK" then return "TANK", nil, group end
	if class == "MAGE" or class == "WARLOCK" or class == "PRIEST" then return "CASTER", nil, group end
	if class == "ROGUE" or (class == "WARRIOR" and role == "DAMAGER") then return "MELEE", nil, group end
	return nil, "Role-specific coverage unavailable: choose a profile for the active spec group."
		.. " Hunters' ranged blessing preference is not inferred.", group
end

local function readAura(spell)
	if not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID
		or not C_Secrets or not C_Secrets.ShouldSpellAuraBeSecret then return "unknown" end
	if call(C_Secrets.ShouldSpellAuraBeSecret, spell) ~= false then return "unknown" end
	local ok, value = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spell)
	if not ok or not public(value) then return "unknown" end
	if value == nil then return "missing" end
	if type(value) ~= "table" or not public(value.spellId) or value.spellId ~= spell
		or not number(value.expirationTime) then return "unknown" end
	local now = call(GetTime)
	if not number(now) then return "unknown" end
	return (value.expirationTime == 0 or value.expirationTime > now) and "active" or "missing", value
end

local function auraState(goal)
	local unknown = false
	for _, spell in ipairs(goal.spells) do
		local state, aura = readAura(spell)
		if state == "active" then return "active", aura end
		if state == "unknown" then unknown = true end
	end
	return unknown and "unknown" or "missing"
end

local function compatible(goal, selected, class)
	if class == "DRUID" and selected == "HEALER" and goal.key == "kings" then return true end
	if goal.profile then return goal.profile == selected end
	if goal.mana then return selected == "CASTER" or selected == "HEALER" end
	return true
end

function ns.RaidBuffOrderedGoals(class, selected)
	local ordered = {}
	local resto = class == "DRUID" and selected == "HEALER"
	for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
		if not resto or goal.key ~= "kings" then ordered[#ordered + 1] = goal end
	end
	if resto then ordered[#ordered + 1] = goalByKey("kings") end
	return ordered
end

function ns.RaidBuffSnapshot()
	ns.InitializeRaidBuffs()
	local channel, classes, groupUnknown, selfProvider = composition()
	local class = playerClass("player")
	local selected, coverage, group = profile(class)
	local state = { enabled = config.enabled, channel = channel, groupUnknown = groupUnknown,
		playerClass = class, playerClassUnknown = class == nil,
		profile = selected, coverage = coverage, group = group, goals = {}, missing = 0, unknown = 0,
		providerClasses = classes, selfProvider = selfProvider }
	local blessings = 0
	for _, goal in ipairs(ns.RaidBuffOrderedGoals(class, selected)) do
		if class and goal.class ~= class and config.buffEnabled[goal.key] and compatible(goal, selected, class) then
			local providers = classes[goal.class] or {}
			local status = auraState(goal)
			local eligible = #providers > 0 and channel ~= nil and not groupUnknown
			if goal.class == "PALADIN" then
				blessings = blessings + 1
				eligible = eligible and blessings <= #providers
			end
			local row = { goal = goal, providers = providers, status = status, eligible = eligible }
			state.goals[#state.goals + 1] = row
			if eligible and status == "missing" then state.missing = state.missing + 1 end
			if status == "unknown" then state.unknown = state.unknown + 1 end
		end
	end
	return state
end

local function expiringGoals(model)
	local keys = {}
	for _, row in ipairs(model.available) do
		if row.color == "ff8000" then keys[row.goal.key] = true end
	end
	return keys
end

local function requestAction(state, expiring)
	if not state.enabled then return false, "Disabled; enable Doctor's Raid Buffs in settings." end
	if state.playerClassUnknown then return false, "Player class unknown; no request sent." end
	if state.groupUnknown then return false, "Group composition unknown; no request sent." end
	if not state.channel then return false, "Not in a party or raid; no request sent." end
	local now = call(GetTime)
	if not number(now) then return false, "Clock unavailable; no request sent." end
	if lastAttempt and now - lastAttempt < GLOBAL_SECONDS then return false, "Request cooldown (3 seconds)." end
	local ordered = ns.RaidBuffOrderedGoals(state.playerClass, state.profile)
	local count = #ordered
	for offset = 0, count - 1 do
		local index = (nextIndex + offset - 1) % count + 1
		local goal = ordered[index]
		for _, row in ipairs(state.goals) do
			if row.goal == goal and row.eligible
				and (row.status == "missing" or expiring and expiring[goal.key])
				and (not pending[goal.key] or now - pending[goal.key] >= BUFF_SECONDS) then
				local name = call(UnitName, "player")
				if not text(name) or name:find("[%c|{}]") then return false, "Player name unavailable; no request sent." end
				local template = ns.RaidBuffMessage(goal.key)
				if not text(template) then return false, "Configured message unavailable; no request sent." end
				local message = template:gsub("{([%a]+)}", function(key)
					if key == "buff" then return goal.name end
					if key == "player" then return name end
					return "{" .. key .. "}"
				end)
				if #message > 255 or message:find("[%c]") then return false, "Message exceeds chat limits; no request sent." end
				if not C_ChatInfo or not C_ChatInfo.SendChatMessage then return false, "Chat API unavailable." end
				return { kind = "request", key = goal.key, index = index, count = count,
					message = message, channel = state.channel, name = goal.name, now = now }
			end
		end
	end
	if state.missing > 0 then return false, "Missing buffs already requested; pending cooldown (30 seconds)." end
	if state.unknown > 0 then return false, "Aura status unknown; unknown buffs are never requested." end
	return false, "No eligible missing buffs; absent provider classes are not requested."
end

function ns.RequestNextRaidBuff(expected)
	local model = expected and ns.RaidBuffAvailabilitySnapshot()
	local state = model and model.state or ns.RaidBuffSnapshot()
	local action, problem = requestAction(state, model and state.playerClass == "DRUID" and expiringGoals(model))
	if not action then return false, problem end
	if expected and not ns.SameRaidBuffAction(expected, action) then
		return false, "Selection changed; no request sent."
	end
	lastAttempt = action.now
	local ok = pcall(C_ChatInfo.SendChatMessage, action.message, action.channel)
	if not ok then return false, "Chat unavailable or restricted; no automatic retry." end
	pending[action.key], nextIndex = action.now, action.index % action.count + 1
	ns.RefreshRaidBuffs()
	return true, "Requested " .. action.name .. " in " .. action.channel .. "; pending for 30 seconds."
end

function ns.RaidBuffAvailabilitySnapshot()
	local state = ns.RaidBuffSnapshot()
	local classes = state.providerClasses
	local model = { state = state, available = {}, unavailable = {}, unknown = {} }
	if state.playerClassUnknown then return model end
	local own = classes[state.playerClass] or {}
	classes[state.playerClass] = own
	local found = false
	for index, name in ipairs(own) do
		if state.selfProvider and state.selfProvider.class == state.playerClass
			and name == state.selfProvider.name then own[index], found = "Yourself", true end
	end
	if not found then own[#own + 1] = "Yourself" end
	local now = call(GetTime)
	local blessings = 0
	for _, goal in ipairs(ns.RaidBuffOrderedGoals(state.playerClass, state.profile)) do
		if config.buffEnabled[goal.key] and compatible(goal, state.profile, state.playerClass) then
			local providers = classes[goal.class] or {}
			local status, aura = auraState(goal)
			if not state.enabled then status, aura = "unknown", nil end
			local row = { goal = goal, providers = providers, status = status, color = "808080" }
			if status == "missing" then row.color = "ff0000"
			elseif status == "active" and aura then
				if aura.expirationTime == 0 then row.color = "00ff00"
				elseif number(now) and number(aura.duration) and aura.duration > 0 then
					row.remaining = math.max(0, aura.expirationTime - now)
					local threshold = aura.duration >= 3600 and 600 or aura.duration * 0.33
					row.color = row.remaining >= threshold and "00ff00" or "ff8000"
				end
			end
			local capacity = true
			if goal.class == "PALADIN" then
				blessings = blessings + 1
				capacity = blessings <= #providers
			end
			local section = #providers > 0 and capacity and model.available
				or state.groupUnknown and model.unknown or model.unavailable
			if section ~= model.available then row.color = "808080" end
			if section == model.available and state.playerClass == "DRUID" and goal.key == "mark" then
				table.insert(section, 1, row)
			else
				section[#section + 1] = row
			end
		end
	end
	return model
end

local function selfSpell()
	local ranks = ns.RAID_REAGENT_SPELLS and ns.RAID_REAGENT_SPELLS.DRUID
	ranks = ranks and ranks[1]
	if not ranks or not C_SpellBook or type(C_SpellBook.IsSpellKnown) ~= "function" then
		return nil, "Known spells unavailable; no action."
	end
	local gifts = {}
	for _, record in ipairs(ranks) do gifts[record[1]] = true end
	for rank = #ranks, 1, -1 do
		local spell, reagent = unpack(ranks[rank])
		local known = call(C_SpellBook.IsSpellKnown, spell)
		if type(known) ~= "boolean" then return nil, "Known spells unknown; no action." end
		if known then
			local count = C_Item and call(C_Item.GetItemCount, reagent, false, false, false, false)
			if not number(count) or count ~= math.floor(count) then return nil, "Reagent stock unknown; no action." end
			if count > 0 then return spell end
			break
		end
	end
	local spells = goalByKey("mark").spells
	for rank = #spells, 1, -1 do
		local spell = spells[rank]
		if not gifts[spell] then
			local known = call(C_SpellBook.IsSpellKnown, spell)
			if type(known) ~= "boolean" then return nil, "Known spells unknown; no action." end
			if known then return spell end
		end
	end
	return nil, "Mark/Gift of the Wild not known; no action."
end

function ns.SameRaidBuffAction(a, b)
	return a and b and a.kind == b.kind and a.key == b.key and a.spell == b.spell
		and a.message == b.message and a.channel == b.channel
end

function ns.RaidBuffClickAction()
	local model = ns.RaidBuffAvailabilitySnapshot()
	local state = model.state
	if not state.enabled then return nil, "Disabled; enable Doctor's Raid Buffs in settings." end
	if call(InCombatLockdown) ~= false then return nil, "Combat state blocked or unknown; no action." end
	if state.playerClassUnknown then return nil, "Player class unknown; no action." end
	if state.playerClass == "DRUID" then
		for _, row in ipairs(model.available) do
			if row.goal.key == "mark" then
				if row.color == "808080" then return nil, "Self aura status unknown; no action." end
				if row.color == "ff0000" or row.color == "ff8000" then
					local spell, problem = selfSpell()
					if not spell then return nil, problem end
					return { kind = "spell", key = "mark", spell = spell }
				end
			end
		end
	end
	local action, problem = requestAction(state, state.playerClass == "DRUID" and expiringGoals(model))
	return action or nil, problem
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE",
	"UNIT_AURA", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "PLAYER_ROLES_ASSIGNED",
	"SPELLS_CHANGED", "BAG_UPDATE_DELAYED" }) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, unit)
	if ns.Ready and (event ~= "UNIT_AURA" or unit == "player") then ns.RefreshRaidBuffs() end
end)
