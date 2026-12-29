local _, ns = ...
local events = CreateFrame("Frame")
local object, editor
local elapsed = 0

local function editMessage(goal)
	if not editor then
		editor = CreateFrame("Frame", "DoctorsRaidBuffMessageEditor", UIParent)
		editor:SetSize(440, 150)
		editor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		editor:SetFrameStrata("DIALOG")
		editor:EnableMouse(true)
		local background = editor:CreateTexture(nil, "BACKGROUND")
		background:SetAllPoints(editor)
		background:SetColorTexture(0.05, 0.05, 0.05, 0.98)
		editor.title = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		editor.title:SetPoint("TOPLEFT", editor, "TOPLEFT", 16, -16)
		editor.title:SetWidth(408)
		editor.title:SetJustifyH("LEFT")
		editor.input = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
		editor.input:SetSize(400, 28)
		editor.input:SetPoint("TOPLEFT", editor, "TOPLEFT", 20, -50)
		editor.input:SetAutoFocus(false)
		editor.input:SetMaxLetters(255)
		local save = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
		save:SetSize(190, 28)
		save:SetPoint("BOTTOMLEFT", editor, "BOTTOMLEFT", 16, 16)
		save:SetText("Save exact message")
		save:SetScript("OnClick", function()
			if ns.SetRaidBuffMessage(editor.key, editor.input:GetText()) then editor:Hide()
			else ns.AnnouncementNotice("Raid Buffs: message must be nonempty, one line, at most 255 bytes.") end
		end)
		local cancel = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
		cancel:SetSize(190, 28)
		cancel:SetPoint("BOTTOMRIGHT", editor, "BOTTOMRIGHT", -16, 16)
		cancel:SetText("Cancel")
		cancel:SetScript("OnClick", function() editor:Hide() end)
		editor.input:SetScript("OnEscapePressed", function() editor:Hide() end)
	end
	editor.key = goal.key
	editor.title:SetText(goal.name .. " — {buff}, {player} (your name)")
	editor.input:SetText(ns.RaidBuffMessage(goal.key))
	editor:Show()
	editor.input:SetFocus()
end

function ns.ShowRaidBuffMenu(frame)
	local config = ns.InitializeRaidBuffs()
	MenuUtil.CreateContextMenu(frame, function(_, root)
		root:CreateTitle("Doctor's Raid Buffs")
		root:CreateCheckbox("Enable Doctor's Raid Buffs", function() return config.enabled end,
			function() ns.SetRaidBuffEnabled(not config.enabled) end)
		for index = 1, 2 do
			local group = index
			local submenu = root:CreateButton(ns.SpecGearGroupName(group) .. " — role profile")
			for _, profile in ipairs({ "AUTO", "TANK", "MELEE", "CASTER", "HEALER" }) do
				local choice = profile
				submenu:CreateRadio(choice, function() return (config.profiles[group] or "AUTO") == choice end,
					function() ns.SetRaidBuffProfile(group, choice) end)
			end
		end
		local messages = root:CreateButton("Per-buff request messages")
		for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
			local buff = goal
			local submenu = messages:CreateButton(buff.name)
			submenu:CreateButton("Edit exact message", function() editMessage(buff) end)
			submenu:CreateButton("Restore polite default", function() ns.SetRaidBuffMessage(buff.key, nil) end)
		end
		local tracked = root:CreateButton("Tracked buffs")
		for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
			local buff = goal
			tracked:CreateCheckbox(buff.name, function() return config.buffEnabled[buff.key] end,
				function() ns.SetRaidBuffGoalEnabled(buff.key, not config.buffEnabled[buff.key]) end)
		end
		root:CreateTitle("Own-class buffs are excluded regardless of toggles. Unknown player class blocks requests.")
		root:CreateTitle("{buff} = buff name; {player} = your name. No message sent from settings.")
	end)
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
		OnClick = function(frame, mouse)
			if mouse == "RightButton" then ns.ShowRaidBuffMenu(frame)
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
