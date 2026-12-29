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
	for _, unit in ipairs(units) do
		local class = playerClass(unit)
		if not class then unknown = true
		else
			classes[class] = classes[class] or {}
			local name = call(UnitName, unit)
			classes[class][#classes[class] + 1] = text(name) and name or unit
		end
	end
	return raid and "RAID" or "PARTY", classes, unknown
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
	return (value.expirationTime == 0 or value.expirationTime > now) and "active" or "missing"
end

local function auraState(goal)
	local unknown = false
	for _, spell in ipairs(goal.spells) do
		local state = readAura(spell)
		if state == "active" then return "active" end
		if state == "unknown" then unknown = true end
	end
	return unknown and "unknown" or "missing"
end

local function compatible(goal, selected)
	if goal.profile then return goal.profile == selected end
	if goal.mana then return selected == "CASTER" or selected == "HEALER" end
	return true
end

function ns.RaidBuffSnapshot()
	ns.InitializeRaidBuffs()
	local channel, classes, groupUnknown = composition()
	local class = playerClass("player")
	local selected, coverage, group = profile(class)
	local state = { enabled = config.enabled, channel = channel, groupUnknown = groupUnknown,
		playerClass = class, playerClassUnknown = class == nil,
		profile = selected, coverage = coverage, group = group, goals = {}, missing = 0, unknown = 0 }
	for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
		if class and goal.class ~= class and config.buffEnabled[goal.key] and compatible(goal, selected) then
			local providers = classes[goal.class] or {}
			local status = auraState(goal)
			local eligible = #providers > 0 and channel ~= nil and not groupUnknown
			local row = { goal = goal, providers = providers, status = status, eligible = eligible }
			state.goals[#state.goals + 1] = row
			if eligible and status == "missing" then state.missing = state.missing + 1 end
			if status == "unknown" then state.unknown = state.unknown + 1 end
		end
	end
	return state
end

function ns.RequestNextRaidBuff()
	local state = ns.RaidBuffSnapshot()
	if not state.enabled then return false, "Disabled; enable Doctor's Raid Buffs in settings." end
	if state.playerClassUnknown then return false, "Player class unknown; no request sent." end
	if state.groupUnknown then return false, "Group composition unknown; no request sent." end
	if not state.channel then return false, "Not in a party or raid; no request sent." end
	local now = call(GetTime)
	if not number(now) then return false, "Clock unavailable; no request sent." end
	if lastAttempt and now - lastAttempt < GLOBAL_SECONDS then return false, "Request cooldown (3 seconds)." end
	local count = #ns.RAID_BUFF_GOALS
	for offset = 0, count - 1 do
		local index = (nextIndex + offset - 1) % count + 1
		local goal = ns.RAID_BUFF_GOALS[index]
		for _, row in ipairs(state.goals) do
			if row.goal == goal and row.eligible and row.status == "missing"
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
				lastAttempt = now
				local ok = pcall(C_ChatInfo.SendChatMessage, message, state.channel)
				if not ok then return false, "Chat unavailable or restricted; no automatic retry." end
				pending[goal.key], nextIndex = now, index % count + 1
				ns.RefreshRaidBuffs()
				return true, "Requested " .. goal.name .. " in " .. state.channel .. "; pending for 30 seconds."
			end
		end
	end
	if state.missing > 0 then return false, "Missing buffs already requested; pending cooldown (30 seconds)." end
	if state.unknown > 0 then return false, "Aura status unknown; unknown buffs are never requested." end
	return false, "No eligible missing buffs; absent provider classes are not requested."
end

function ns.AddRaidBuffTooltip(tooltip)
	local state = ns.RaidBuffSnapshot()
	tooltip:AddLine("Doctor's Raid Buffs")
	tooltip:AddLine(not state.enabled and "Disabled" or state.playerClassUnknown and "Player class unknown"
		or state.groupUnknown and "Group composition unknown"
		or not state.channel and "No party or raid" or state.missing .. " eligible missing buffs")
	tooltip:AddLine("Player only; potential providers by class, not verified spell knowledge.")
	tooltip:AddLine("Disabled and own-class buffs are excluded; player class: " .. (state.playerClass or "unknown"))
	tooltip:AddLine("Profile: " .. (state.profile or "Unsupported / unknown")
		.. "; spec group: " .. tostring(state.group or "unknown"))
	if state.coverage then tooltip:AddLine(state.coverage, 1, 1, 1, true) end
	local now = call(GetTime)
	for _, row in ipairs(state.goals) do
		local requested = pending[row.goal.key]
		local waiting = requested and number(now) and now - requested < BUFF_SECONDS
		tooltip:AddLine(row.goal.name .. ": " .. row.status
			.. (waiting and " (request pending)" or "") .. " — potential providers: "
			.. (#row.providers > 0 and table.concat(row.providers, ", ") or "none observed"), 1, 1, 1, true)
	end
	tooltip:AddLine("One request per left-click: RAID in raids, otherwise PARTY. 3s global / 30s per buff.")
	tooltip:AddLine("Right-click: enable, tracked buffs, spec profiles and per-buff messages. No automatic announcements.")
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE",
	"UNIT_AURA", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "PLAYER_ROLES_ASSIGNED" }) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, unit)
	if ns.Ready and (event ~= "UNIT_AURA" or unit == "player") then ns.RefreshRaidBuffs() end
end)
