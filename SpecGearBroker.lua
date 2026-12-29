local _, ns = ...
local events = CreateFrame("Frame")
local object

local function tooltip(tip)
	local state = ns.SpecGearSnapshot()
	tip:AddLine("Doctor's Spec Swapping")
	tip:AddLine(ns.SpecGearGroupName(state.group) .. " — " .. state.gear, 1, 1, 1, true)
	tip:AddLine("Left-click: toggle Primary / Secondary. Right-click: character gear mappings.", 1, 1, 1, true)
	tip:AddLine("Only this toggle equips mapped gear. Manual talent changes never do.", 1, 1, 1, true)
	if state.pending then tip:AddLine("Switch pending.", 1, 1, 1) end
	if state.status then tip:AddLine(state.status, 1, 1, 1, true) end
end

function ns.ShowSpecGearMenu()
	return ns.OpenSettingsTab("spec")
end

local function displayText()
	local state = ns.SpecGearSnapshot()
	return ns.SpecGearGroupName(state.group) .. " — " .. state.gear .. (state.pending and " (pending)" or "")
end

local function project()
	if not object then return end
	object.text = displayText()
end

local function register()
	if not ns.Ready then return end
	if not object and LibStub then
		local broker = LibStub("LibDataBroker-1.1", true)
		if broker then
			object = broker:GetDataObjectByName("ForeverMacroManagerSpecGear")
				or broker:NewDataObject("ForeverMacroManagerSpecGear", {
					type = "data source", label = "Spec", icon = 136243, text = displayText(),
					OnTooltipShow = tooltip,
					OnClick = function(_, button)
						if button == "LeftButton" then ns.ToggleSpecGear()
						elseif button == "RightButton" then ns.OpenSettingsTab("spec") end
					end,
				})
		end
	end
	project()
end

ns.WatchSpecGear(project)
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", register)
