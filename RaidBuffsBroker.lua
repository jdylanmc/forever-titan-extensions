local _, ns = ...
local events = CreateFrame("Frame")
local object
local elapsed = 0

function ns.ShowRaidBuffMenu()
	return ns.OpenSettingsTab and ns.OpenSettingsTab("raidBuffs") or false
end

local function sync()
	if not object then return end
	local state = ns.RaidBuffSnapshot()
	object.text = not state.enabled and "off" or state.playerClassUnknown and "Class unknown"
		or state.groupUnknown and "Group unknown"
		or not state.channel and "No group" or state.unknown > 0 and state.missing .. " missing / aura unknown"
		or state.missing .. " missing"
	if state.enabled and state.coverage then object.text = object.text .. " / role unknown" end
end

local function register()
	if object or not ns.Ready or not LibStub then return end
	local broker = LibStub("LibDataBroker-1.1", true)
	if not broker then return end
	object = broker:GetDataObjectByName("DoctorsRaidBuffs") or broker:NewDataObject("DoctorsRaidBuffs", {
		type = "data source", label = "Doctor's Raid Buffs", icon = 135987, text = "off",
		OnTooltipShow = ns.AddRaidBuffTooltip,
		OnClick = function(_, mouse)
			if mouse == "RightButton" then ns.ShowRaidBuffMenu()
			elseif mouse == "LeftButton" then
				local _, message = ns.RequestNextRaidBuff()
				ns.AnnouncementNotice("Raid Buffs: " .. message)
			end
		end,
	})
	sync()
end

ns.WatchRaidBuffs(sync)
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", register)
events:SetScript("OnUpdate", function(_, delta)
	elapsed = elapsed + delta
	if elapsed < 1 then return end
	elapsed = 0
	register()
	sync()
end)
