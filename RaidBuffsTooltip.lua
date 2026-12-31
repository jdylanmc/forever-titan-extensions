local _, ns = ...
local hoverTip
local events = CreateFrame("Frame")

local function icon(goal)
	for _, spell in ipairs(goal.spells) do
		if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
			local ok, value = pcall(C_Spell.GetSpellTexture, spell)
			if ok and not (issecretvalue and issecretvalue(value)) and type(value) == "number"
				and value > 0 and value < math.huge and value == math.floor(value) then return value end
		end
	end
	return 134400
end

local function colored(text, color)
	return "|cff" .. color .. text .. "|r"
end

function ns.AddRaidBuffTooltip(tip)
	local model = ns.RaidBuffAvailabilitySnapshot()
	local entries = {}
	if not model.state.enabled then entries[#entries + 1] = "Disabled" end
	if model.state.playerClassUnknown then entries[#entries + 1] = "Class: Unknown"
	elseif not model.state.profile then entries[#entries + 1] = "Role: Unknown" end
	local empty = #model.available == 0 and #model.unavailable == 0 and #model.unknown == 0
	if empty and not model.state.playerClassUnknown then entries[#entries + 1] = "No tracked buffs" end
	for _, section in ipairs({
		{ "Available", model.available }, { "Unavailable", model.unavailable }, { "Unknown", model.unknown },
	}) do
		if #section[2] > 0 or not empty and section[1] ~= "Unknown" then
			entries[#entries + 1] = section[1]
			for _, row in ipairs(section[2]) do
				local status = row.status == "active" and "Active" or row.status == "missing" and "Missing" or "Unknown"
				if row.remaining then
					local seconds = math.ceil(row.remaining)
					status = string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
				end
				if section[1] == "Unavailable" then status = ""
				elseif section[1] == "Unknown" then status = "Unknown" end
				local names = {}
				for index = 1, math.min(3, #row.providers) do names[index] = row.providers[index] end
				local providers = #names > 0 and table.concat(names, ", ")
					.. (#row.providers > 3 and " +" .. (#row.providers - 3) or "")
					or section[1] == "Unknown" and "Unknown" or "—"
				entries[#entries + 1] = {
					icon = icon(row.goal), tint = row.color,
					name = colored(row.goal.name, row.color),
					bags = section[1] == "Available" and providers or colored(providers, "808080"),
					total = colored(status, row.color),
				}
			end
		end
	end
	ns.NativeTooltipColumns(tip, "raidBuffAvailability", "Doctor's Raid Buffs", entries, true)
	hoverTip = tip
	events:SetScript("OnUpdate", function(_, delta)
		if not hoverTip or not hoverTip.raidBuffAvailabilityActive or not hoverTip:IsShown() then
			hoverTip = nil
			events:SetScript("OnUpdate", nil)
			return
		end
		events.elapsed = (events.elapsed or 0) + delta
		if events.elapsed < 1 then return end
		events.elapsed = 0
		local current = hoverTip
		ns.AddRaidBuffTooltip(current)
		current:Show()
	end)
	if not tip.raidBuffAvailabilityStop then
		tip.raidBuffAvailabilityStop = true
		local function stop()
			if hoverTip == tip then
				hoverTip = nil
				events.elapsed = 0
				events:SetScript("OnUpdate", nil)
			end
		end
		tip:HookScript("OnHide", stop)
		tip:HookScript("OnTooltipCleared", stop)
	end
end

ns.WatchRaidBuffs(function()
	local current = hoverTip
	if current and current.raidBuffAvailabilityActive and current:IsShown() then
		ns.AddRaidBuffTooltip(current)
		current:Show()
	end
end)
