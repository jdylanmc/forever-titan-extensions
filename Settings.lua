local _, ns = ...

local function help(control, text)
	control.settingsHelp = text
	if control.settingsHelpHooked then return end
	control.settingsHelpHooked = true
	control:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.settingsHelp, nil, nil, nil, nil, true)
		GameTooltip:Show()
	end)
	control:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function ns.ShowBrokerMenu()
	return ns.OpenSettingsTab("general")
end

function ns.CreateRaidConsumableSettings(parent, prefix)
	local panel = CreateFrame("Frame", nil, parent)
	local items, rows = {}, {}
	local selectedClass, selectedPreset = "WARRIOR"
	local function label(text)
		local caption = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		caption:SetText(text)
		caption:SetJustifyH("LEFT")
		caption:SetNonSpaceWrap(true)
		items[#items + 1] = { object = caption, label = true }
		return caption
	end
	local function checkbox(name, text, action)
		local control = CreateFrame("CheckButton", prefix .. name, panel, "UICheckButtonTemplate")
		control:SetSize(26, 26)
		local caption = control:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		caption:SetPoint("TOPLEFT", control, "TOPRIGHT", 4, -4)
		caption:SetJustifyH("LEFT")
		caption:SetNonSpaceWrap(true)
		caption:SetText(text)
		control:SetScript("OnClick", action)
		return { object = control, caption = caption }
	end
	local enabled = checkbox("RaidConsumablesEnabled", "Enable Raid Consumables",
		function(self) ns.SetRaidConsumableEnabled(self:GetChecked() == true) end)
	help(enabled.object, "Per character; off by default. Only Primary items affect readiness and optional use.")
	items[#items + 1] = enabled
	local clickToUse = checkbox("RaidConsumablesClickToUse", "Left-click uses consumables", function(self)
		ns.SetRaidConsumableClickToUse(self:GetChecked() == true)
		panel:Refresh()
	end)
	clickToUse.object:SetMotionScriptsWhileDisabled(true)
	items[#items + 1] = clickToUse
	label("Class / spec recommendation")
	local classControl = CreateFrame("DropdownButton", prefix .. "RaidConsumablesClass", panel, "WowStyle1DropdownTemplate")
	classControl:SetSize(340, 26)
	items[#items + 1] = { object = classControl }
	local specControl = CreateFrame("DropdownButton", prefix .. "RaidConsumablesSpec", panel, "WowStyle1DropdownTemplate")
	specControl:SetSize(340, 26)
	items[#items + 1] = { object = specControl }
	local function chooseClass(key)
		selectedClass, selectedPreset = key, nil
		for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS) do
			if preset.class == key then selectedPreset = preset; break end
		end
	end
	local settings = ns.InitializeRaidConsumables()
	for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS) do
		if settings and settings.preset == preset.key then selectedClass, selectedPreset = preset.class, preset end
	end
	if not selectedPreset then
		local _, class = UnitClass("player")
		for _, entry in ipairs(ns.RAID_CONSUMABLE_PRESET_CLASSES) do
			if class == entry.key then selectedClass = class end
		end
		chooseClass(selectedClass)
	end
	classControl:SetupMenu(function(_, root)
		for _, class in ipairs(ns.RAID_CONSUMABLE_PRESET_CLASSES) do
			root:CreateRadio(class.label, function() return selectedClass == class.key end,
				function() chooseClass(class.key); panel:Refresh() end)
		end
	end)
	specControl:SetupMenu(function(_, root)
		for _, preset in ipairs(ns.RAID_CONSUMABLE_PRESETS) do
			if preset.class == selectedClass then
				root:CreateRadio(preset.spec, function() return selectedPreset == preset end,
					function() selectedPreset = preset; panel:Refresh() end)
			end
		end
	end)
	local apply = CreateFrame("Button", prefix .. "RaidConsumablesApply", panel, "UIPanelButtonTemplate")
	apply:SetSize(340, 30)
	apply:SetText("Review preset replacement...")
	apply:SetScript("OnClick", function() if selectedPreset then ns.RequestRaidConsumablePreset(selectedPreset.key) end end)
	items[#items + 1] = { object = apply }
	local status = label("")
	label("Primary: above divider, compatible readiness / optional use. Secondary: below divider, inventory only. Off: hidden.")
	local fixedCount = #items
	function panel:Layout(width)
		self:SetWidth(width)
		local y = 0
		for _, item in ipairs(items) do
			local object = item.object
			object:ClearAllPoints()
			object:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
			local height = object:GetHeight()
			if item.label then
				object:SetWidth(math.max(1, width))
				height = object:GetStringHeight()
			elseif item.caption then
				item.caption:SetWidth(math.max(1, width - (item.stateControl and 0 or 32)))
				height = math.max(height, item.caption:GetStringHeight() + (item.stateControl and 34 or 4))
			else object:SetWidth(math.max(1, math.min(340, width))) end
			y = y + height + 12
		end
		self:SetHeight(y)
		if parent.UpdateScrollChildRect then parent:UpdateScrollChildRect() end
	end
	function panel:Refresh()
		local state = ns.RaidConsumableSnapshot()
		enabled.object:SetChecked(state and state.enabled == true)
		enabled.object:SetEnabled(not InCombatLockdown())
		local config = ns.InitializeRaidConsumables()
		local clickAvailable = type(ns.SetRaidConsumableClickToUse) == "function"
		clickToUse.object:SetChecked(config and config.clickToUse == true)
		clickToUse.object:SetEnabled(clickAvailable and not InCombatLockdown())
		help(clickToUse.object, clickAvailable
			and "Off: inventory only. On: left-click may consume an item."
			or "Click-to-use unavailable; inventory tracking remains available.")
		classControl:OverrideText(selectedClass)
		specControl:OverrideText(selectedPreset and selectedPreset.spec or "Select spec")
		apply:SetEnabled(not InCombatLockdown())
		help(apply, "Confirmed replacement makes core items Primary and all others Secondary, including Off. Enable and click-to-use are unchanged."
			.. (selectedPreset and selectedPreset.note and ("\n" .. selectedPreset.note) or ""))
		status:SetText(not state and "Unavailable" or (state.enabled and "" or "Off — ")
			.. (state.total == 0 and "No automatic goals"
				or state.unknown > 0 and "Aura unknown; auto handling paused"
				or state.percent .. "% buffed (" .. state.active .. "/" .. state.total .. ")")
			.. (InCombatLockdown() and " — combat locked" or ""))
		local tiers = {}
		if selectedPreset then
			for _, tier in ipairs({ "core", "optional", "situational" }) do
				for _, id in ipairs(selectedPreset[tier]) do if not tiers[id] then tiers[id] = tier end end
			end
		end
		for _, row in pairs(rows) do row.object:Hide() end
		for index = #items, fixedCount + 1, -1 do items[index] = nil end
		for _, id in ipairs(ns.RaidConsumableVisibleIDs()) do
			if not rows[id] then
				local control = CreateFrame("DropdownButton", prefix .. "RaidConsumable" .. id,
					panel, "WowStyle1DropdownTemplate")
				control:SetSize(180, 26)
				local caption = control:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
				caption:SetPoint("TOPLEFT", control, "TOPLEFT", 0, -30)
				caption:SetJustifyH("LEFT")
				caption:SetNonSpaceWrap(true)
				control:SetupMenu(function(_, root)
					for _, choice in ipairs({ { "PRIMARY", "Primary" }, { "SECONDARY", "Secondary" }, { "OFF", "Off" } }) do
						local value = choice[1]
						root:CreateRadio(choice[2], function() return ns.RaidConsumableItemState(id) == value end,
							function() ns.SetRaidConsumableItemState(id, value) end)
					end
				end)
				rows[id] = { object = control, caption = caption, stateControl = true }
			end
			local row, item = rows[id], ns.RAID_CONSUMABLES[id]
			local inventoryOnly = ns.RaidConsumableItemState(id) ~= "PRIMARY"
				or not item.goal or state and state.inventoryOnly[id]
			local bags, bank = state and state.bags[id], state and state.bank[id]
			row.caption:SetText(ns.RaidConsumableItemName(id)
				.. (tiers[id] and (" [" .. tiers[id] .. "]") or "")
				.. (inventoryOnly and " [inventory only]" or "")
				.. " — bags " .. (bags or "?") .. " / bank " .. (bank or "?")
				.. " / total " .. (bags ~= nil and bank ~= nil and bags + bank or "?"))
			help(row.object, "Primary: above divider, compatible goals and optional use. Secondary: inventory below divider. Off: hidden."
				.. "\nUnknown counts are not zero; cached bank stock cannot be consumed."
				.. (item.goal == "flask" and "\nEvery flask requires a separate consumption confirmation."
					or "\nOne carried missing-goal item per Titan click, outside combat.")
				.. (inventoryOnly and "\nInventory-only items do not affect buff goals or automatic use." or "")
				.. (state and state.inventoryOnly[id] and ("\n" .. state.inventoryOnly[id]) or "")
				.. "\nChoose one flask, food or alcohol alternative; overlapping elixir groups pause automatic handling.")
			local value = ns.RaidConsumableItemState(id)
			row.object:OverrideText(value == "PRIMARY" and "Primary" or value == "OFF" and "Off" or "Secondary")
			row.object:SetEnabled(not InCombatLockdown())
			row.object:Show()
			items[#items + 1] = row
		end
		if self:GetWidth() > 0 then self:Layout(self:GetWidth()) end
	end
	ns.WatchRaidConsumables(function() panel:Refresh() end)
	panel:SetScript("OnShow", function() ns.RefreshRaidConsumables(true); panel:Refresh() end)
	panel:Refresh()
	return panel
end

function ns.CreateSettings(parent, prefix, section)
	if section == "raidConsumables" then return ns.CreateRaidConsumableSettings(parent, prefix) end
	local panel = CreateFrame("Frame", nil, parent)
	local items, controls = {}, {}
	local config = ns.InitializeSmartConsumables()
	local buffControls, extraFoods, extraStatus = {}
	local function label(text, key)
		local object = panel:CreateFontString(key and prefix .. key, "ARTWORK", "GameFontHighlight")
		object:SetText(text)
		object:SetJustifyH("LEFT")
		object:SetNonSpaceWrap(true)
		items[#items + 1] = { object = object, label = true }
		return object
	end
	local function check(key, text, getter, setter, tooltip)
		local control = CreateFrame("CheckButton", prefix .. key, panel, "UICheckButtonTemplate")
		control:SetSize(26, 26)
		local caption = control:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		caption:SetPoint("TOPLEFT", control, "TOPRIGHT", 4, -4)
		caption:SetJustifyH("LEFT")
		caption:SetNonSpaceWrap(true)
		caption:SetText(text)
		items[#items + 1] = { object = control, caption = caption }
		control:SetScript("OnClick", function(self)
			if setter then setter(self:GetChecked() == true)
			else ns.SetSmartConsumableSetting(key, self:GetChecked() == true) end
		end)
		controls[key] = getter and { object = control, get = getter } or control
		if tooltip then help(control, tooltip) end
	end
	local function dropdown(key, text, options, getter, setter, tooltip)
		label(text)
		local control = CreateFrame("DropdownButton", prefix .. key, panel, "WowStyle1DropdownTemplate")
		control:SetSize(340, 26)
		items[#items + 1] = { object = control }
		control:SetupMenu(function(_, root)
			for _, option in ipairs(options) do
				local value, caption = option[1], option[2]
				root:CreateRadio(caption, function() return (getter and getter() or config[key]) == value end,
					function()
						if setter then setter(value) else ns.SetSmartConsumableSetting(key, value) end
					end)
			end
		end)
		controls[key] = { object = control, options = options, get = getter }
		if tooltip then help(control, tooltip) end
	end
	local function button(key, text, action)
		local control = CreateFrame("Button", prefix .. key, panel, "UIPanelButtonTemplate")
		control:SetSize(340, 30)
		control:SetText(text)
		control:SetScript("OnClick", action)
		items[#items + 1] = { object = control }
		return control
	end
	local priorities = { { "CONJURED", "Conjured first, then strongest" },
		{ "RESTORATION", "Highest total restoration first" } }
	local icons = { { "AUTO", "Automatic: selected item's icon" },
		{ "MACRO", "Custom: native macro picker choice" } }
	if not section or section == "general" then
		label("Account-wide preferences for Best Food and Best Water.")
		check("enabled", "Enable Best Food / Best Water")
		check("buffFood", "Include buff foods", nil, nil, "May spend valuable buffs for restoration.")
		dropdown("combined", "Combined health/mana items", {
			{ "BOTH", "Eligible for food and water" }, { "FOOD", "Food only" },
			{ "WATER", "Water only" }, { "NEITHER", "Exclude combined items" },
		})
	end
	for _, kind in ipairs({ "food", "water", "bandage" }) do
		if not section or section == kind then
			local title = "Best " .. (kind == "food" and "Food" or (kind == "water" and "Water" or "Bandage"))
			check(kind .. "Enabled", "Enable " .. title)
			if kind == "bandage" then
				dropdown("bandageTarget", "Bandage target", {
					{ "SELF", "Always self" }, { "TARGET", "Living friendly target, otherwise self" },
				}, nil, nil, "Outside combat only. Native cooldown, Recently Bandaged and range checks apply; no retry or alternate patient.")
			else
				dropdown(kind .. "Priority", title .. " priority", priorities)
				local buffKind = kind
				check(kind .. "BuffEnabled", "Enable Smart Food Buffs for " .. title,
					function() return ns.SmartFoodBuffEnabled(buffKind) end,
					function(value) ns.SetSmartFoodBuffEnabled(buffKind, value) end,
					"Independent; off by default. Titan clicks only; macros stay normal. Unknown auras are never assumed missing.")
				local choice = CreateFrame("DropdownButton", prefix .. kind .. "BuffChoice", panel,
					"WowStyle1DropdownTemplate")
				choice:SetSize(340, 26)
				items[#items + 1] = { object = choice }
				help(choice, "Choose one carried, usable buff consumable. Depleted choices stay saved; active buffs use normal restoration.")
				choice:SetupMenu(function(_, root)
					local state = ns.SmartFoodBuffSettingsSnapshot(buffKind, true)
					for _, option in ipairs(state.choices) do
						local id = option.id
						root:CreateRadio(option.name .. " x" .. option.count,
							function() return ns.SmartFoodBuffSettingsSnapshot(buffKind).selected == id end,
							function() ns.SetSmartFoodBuffChoice(buffKind, id) end)
					end
					if #state.choices == 0 then root:CreateTitle("No eligible supported buff consumables in bags.") end
					if state.problem then root:CreateTitle(state.problem) end
				end)
				local buffStatus = label("", kind .. "BuffStatus")
				buffControls[kind] = { object = choice, status = buffStatus }
				if kind == "food" then
					label("Additional restorative foods")
					extraFoods = CreateFrame("Frame", prefix .. "ExtraFoods", panel)
					extraFoods.rows = {}
					items[#items + 1] = { object = extraFoods, extraFoods = true }
					extraStatus = label("")
				end
			end
			dropdown(kind .. "Icon", title .. " macro icon", icons, nil, nil, "Choose custom icons in the native /macro editor.")
			local control = button(kind, title .. " — click/drag", function() ns.PickupSmartConsumable(kind) end)
			control:RegisterForDrag("LeftButton")
			control:SetScript("OnDragStart", function() ns.PickupSmartConsumable(kind) end)
			help(control, "Click or drag to a Blizzard action bar; Shared macros only. Changed selections may need a second press.")
		end
	end
	local status
	if not section or section == "general" then
		local diagnostics = CreateFrame("Button", prefix .. "Diagnostics", panel, "ExpandBarTemplate")
		diagnostics:SetSize(340, 32)
		local caption = diagnostics:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		caption:SetPoint("LEFT", diagnostics, "LEFT", 8, 0)
		caption:SetText("Diagnostics")
		items[#items + 1] = { object = diagnostics }
		status = label("", "DiagnosticsStatus")
		status:Hide()
		diagnostics:SetExpandTarget(status)
		diagnostics:SetOnToggleCallback(function()
			panel:Refresh()
			panel:Layout(panel:GetWidth())
			if parent.UpdateScrollChildRect then parent:UpdateScrollChildRect() end
		end)
		help(diagnostics, "Current sources, selections and macro ownership errors."
			.. "\nOnly unchanged owned actions are maintained; edited/copied blocks are preserved."
			.. "\nDo not edit #fmm-sc/#fmm-end blocks. Combat and unsaved /macro drafts defer maintenance."
			.. "\nLegacy /fmm-best-food, /fmm-best-water, /fmm-best-bandage and /fmm-smart-tooltip markers remain supported.")
	end
	local gearControls, gearStatus = {}
	if not section or section == "spec" then
		for index = 1, 2 do
			local groupIndex = index
			label(ns.SpecGearGroupName(index))
			local control = CreateFrame("DropdownButton", prefix .. "Gear" .. index, panel, "WowStyle1DropdownTemplate")
			control:SetSize(340, 26)
			items[#items + 1] = { object = control }
			help(control, "Per character. Only the Spec Swapping toggle equips this set after confirmed activation; manual talent changes never equip gear.")
			control:SetupMenu(function(_, root)
				local state = ns.SpecGearSnapshot()
				root:CreateRadio("Spec only (no gear change)", function() return state.mappings[groupIndex] == nil end,
					function() ns.SetSpecGearMapping(groupIndex, nil) end)
				for _, set in ipairs(state.sets or {}) do
					local id = set.id
					root:CreateRadio(set.name, function() return state.mappings[groupIndex] == id end,
						function() ns.SetSpecGearMapping(groupIndex, id) end)
				end
				if not state.sets then root:CreateTitle("Native equipment sets unavailable.") end
			end)
			gearControls[index] = control
		end
		gearStatus = label("")
	end
	if not section or section == "raidConsumables" then
		local control = button("RaidConsumables", "My Raid Consumables",
			function(self) ns.ShowRaidConsumableMenu(self) end)
		help(control, "Per character; off by default. Every flask requires its own consumption confirmation; unknown counts are not zero.")
	end
	local raidMessages = {}
	local raidBuffBlocks, raidBuffStart = {}, nil
	if not section or section == "raidBuffs" then
		local raidConfig = ns.InitializeRaidBuffs()
		check("RaidBuffs", "Enable Doctor's Raid Buffs", function() return raidConfig.enabled end,
			ns.SetRaidBuffEnabled, "Per character; off by default. One request per Titan click, never automatic."
				.. "\nDisabled and own-class buffs do not count; unknown auras are not absent."
				.. "\nCurrent group classes indicate possible providers, not verified spell knowledge."
				.. "\nRequests use raid/party chat; 5 seconds before requesting the same buff again, no delay between different buffs."
				.. "\nChat requests work in combat; druid self-casting remains outside combat.")
		local options = { { "AUTO", "AUTO" }, { "TANK", "TANK" }, { "MELEE", "MELEE" },
			{ "CASTER", "CASTER" }, { "HEALER", "HEALER" } }
		for index = 1, 2 do
			local group = index
			dropdown("RaidBuffProfile" .. group, ns.SpecGearGroupName(group) .. " — role profile", options,
				function() return raidConfig.profiles[group] or "AUTO" end,
				function(value) ns.SetRaidBuffProfile(group, value) end,
				"Choose an explicit role when AUTO cannot resolve a hybrid spec.")
		end
		label("Tracked buffs")
		raidBuffStart = #items
		local buffState = ns.RaidBuffSnapshot()
		for _, goal in ipairs(ns.RaidBuffOrderedGoals(buffState.playerClass, buffState.profile)) do
			local buff = goal
			local first = #items + 1
			check("RaidBuffEnabled" .. buff.key, buff.name,
				function() return raidConfig.buffEnabled[buff.key] end,
				function(enabled) ns.SetRaidBuffGoalEnabled(buff.key, enabled) end)
			local input = CreateFrame("EditBox", prefix .. "RaidBuffMessage" .. buff.key, panel, "InputBoxTemplate")
			input:SetSize(340, 28)
			input:SetAutoFocus(false)
			input:SetMaxLetters(255)
			help(input, "{buff} = buff name; {player} = your name. Save applies this message only; Escape discards its draft."
				.. "\nRestore polite default discards the draft. Settings never send chat.")
			local message = { object = input, key = buff.key }
			items[#items + 1] = message
			raidMessages[#raidMessages + 1] = message
			input:SetScript("OnEscapePressed", function(self)
				self:SetText(ns.RaidBuffMessage(buff.key))
				message.saved = self:GetText()
				self:ClearFocus()
			end)
			button("RaidBuffSave" .. buff.key, "Save " .. buff.name .. " message", function()
				if ns.SetRaidBuffMessage(buff.key, input:GetText()) then input:ClearFocus()
				else ns.AnnouncementNotice("Raid Buffs: message must be nonempty, one line, at most 255 bytes.") end
			end)
			button("RaidBuffReset" .. buff.key, "Restore polite default", function()
				message.saved = nil
				ns.SetRaidBuffMessage(buff.key, nil)
				input:ClearFocus()
			end)
			raidBuffBlocks[buff.key] = {}
			for index = first, #items do
				raidBuffBlocks[buff.key][#raidBuffBlocks[buff.key] + 1] = items[index]
			end
		end
	end
	function panel:Refresh()
		if raidBuffStart then
			local state, index = ns.RaidBuffSnapshot(), raidBuffStart
			for _, goal in ipairs(ns.RaidBuffOrderedGoals(state.playerClass, state.profile)) do
				for _, item in ipairs(raidBuffBlocks[goal.key]) do
					index = index + 1
					items[index] = item
				end
			end
		end
		for key, control in pairs(controls) do
			if control.options then
				local value = control.get and control.get() or config[key]
				for _, option in ipairs(control.options) do
					if value == option[1] then control.object:OverrideText(option[2]) end
				end
			elseif control.get then control.object:SetChecked(control.get())
			else control:SetChecked(config[key]) end
		end
		for kind, control in pairs(buffControls) do
			local state = ns.SmartFoodBuffSettingsSnapshot(kind)
			control.object:OverrideText(state.selected and (state.name .. " x" .. state.count) or "Choose a buff consumable")
			local snapshot = ns.TitanFoodBuffSnapshot(kind, ns.SmartConsumableSnapshot(kind))
			control.status:SetText(state.problem or (snapshot and snapshot.buffStatus)
				or "")
		end
		if extraFoods then
			local rows, problem = ns.ExtraFoodSettingsSnapshot()
			for _, row in pairs(extraFoods.rows) do row.object:Hide() end
			extraFoods.visibleRows = {}
			for _, option in ipairs(rows) do
				local id = option.id
				local row = extraFoods.rows[id]
				if not row then
					local control = CreateFrame("CheckButton", prefix .. "ExtraFood" .. id, extraFoods, "UICheckButtonTemplate")
					control:SetSize(26, 26)
					local caption = control:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
					caption:SetPoint("TOPLEFT", control, "TOPRIGHT", 4, -4)
					caption:SetJustifyH("LEFT")
					caption:SetNonSpaceWrap(true)
					control:SetScript("OnClick", function(checkbox)
						ns.SetExtraFoodSelected(id, checkbox:GetChecked() == true)
						panel:Refresh()
						panel:Layout(panel:GetWidth())
					end)
					help(control, "Checked buff foods bypass Include buff foods in General. Uncheck to remove, even when absent.")
					row = { object = control, caption = caption }
					extraFoods.rows[id] = row
				end
				row.caption:SetText(option.name .. " x" .. option.count)
				row.object:SetChecked(option.selected)
				row.object:Show()
				extraFoods.visibleRows[#extraFoods.visibleRows + 1] = row
			end
			extraStatus:SetText(problem or (#rows == 0 and "No supported restorative foods in bags or saved choices." or ""))
		end
		for _, message in ipairs(raidMessages) do
			local saved = ns.RaidBuffMessage(message.key)
			if message.saved == nil or message.object:GetText() == message.saved then message.object:SetText(saved) end
			message.saved = saved
		end
		if status then status:SetText(ns.SmartConsumableState()) end
		if gearStatus then
			local state = ns.SpecGearSnapshot()
			for index, control in ipairs(gearControls) do
				local mapped = state.mappings[index]
				local caption = mapped ~= nil and "Mapped set deleted / unavailable" or "Spec only (no gear change)"
				for _, set in ipairs(state.sets or {}) do if set.id == mapped then caption = set.name end end
				control:OverrideText(caption)
			end
			gearStatus:SetText(ns.SpecGearGroupName(state.group) .. " — " .. state.gear
				.. (state.pending and " — switch pending; mappings locked" or "")
				.. (state.status and (" — " .. state.status) or ""))
		end
	end
	function panel:Layout(width)
		self:SetWidth(width)
		local y = 0
		for _, item in ipairs(items) do
			local object = item.object
			if object:IsShown() then
				object:ClearAllPoints()
				object:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
				local height = object:GetHeight()
				if item.label then
					object:SetWidth(math.max(1, width))
					height = object:GetStringHeight()
				elseif item.caption then
					item.caption:SetWidth(math.max(1, width - 32))
					height = math.max(height, item.caption:GetStringHeight() + 4)
				elseif item.extraFoods then
					object:SetWidth(width)
					height = 0
					for _, row in ipairs(object.visibleRows or {}) do
						row.object:ClearAllPoints()
						row.object:SetPoint("TOPLEFT", object, "TOPLEFT", 0, -height)
						row.caption:SetWidth(math.max(1, width - 32))
						height = height + math.max(26, row.caption:GetStringHeight() + 4) + 8
					end
					object:SetHeight(math.max(1, height))
				else object:SetWidth(math.max(1, math.min(340, width))) end
				if height > 0 then y = y + height + 12 end
			end
		end
		self:SetHeight(y)
	end
	local function refresh()
		panel:Refresh()
		if panel:GetWidth() > 0 then panel:Layout(panel:GetWidth()) end
		if parent and parent.UpdateScrollChildRect then parent:UpdateScrollChildRect() end
	end
	ns.WatchSmartConsumables(refresh)
	ns.WatchSpecGear(refresh)
	if not section or section == "food" or section == "water" then ns.WatchFoodBuffs(refresh) end
	if not section or section == "raidBuffs" then ns.WatchRaidBuffs(refresh) end
	panel:SetScript("OnShow", refresh)
	panel:Refresh()
	return panel
end

function ns.RegisterSettings()
	local panel = CreateFrame("Frame")
	panel:Hide()
	local definitions = {
		{ "general", "General" }, { "water", "Best Water" }, { "food", "Best Food" },
		{ "bandage", "Best Bandage" }, { "raidConsumables", "Raid Consumables" },
		{ "raidBuffs", "Raid Buffs" }, { "spec", "Spec Swapping" },
	}
	local rows, pages = {}, {}
	for index = 1, #definitions do
		local row = CreateFrame("Frame", nil, panel, "TabSystemTemplate")
		row.spacing = 8
		row:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -16 - (index - 1) * 34)
		row:Hide()
		rows[index] = row
	end
	local function selectTab(key)
		for _, page in ipairs(pages) do
			page.scroll:SetShown(page.key == key)
		end
		for _, row in ipairs(rows) do
			local selected
			for _, page in ipairs(pages) do
				if page.row == row and page.key == key then selected = page.id end
			end
			row:SetTabVisuallySelected(selected)
		end
		panel.selectedTab = key
	end
	for index, definition in ipairs(definitions) do
		local key, title = definition[1], definition[2]
		local row = rows[index <= 4 and 1 or 2]
		local id = row:AddTab(title)
		local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
		scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -94)
		scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, 20)
		scroll:Hide()
		local form = ns.CreateSettings(scroll, "DoctorsTitanExtensions", key)
		scroll:SetScrollChild(form)
		pages[#pages + 1] = { key = key, title = title, row = row, id = id, scroll = scroll, form = form }
	end
	for _, row in ipairs(rows) do
		row:SetTabSelectedCallback(function(id)
			for _, page in ipairs(pages) do
				if page.row == row and page.id == id then selectTab(page.key); break end
			end
		end)
	end
	local function layout()
		local width = panel:GetWidth() > 1 and panel:GetWidth() or 592
		local available = math.max(1, width - 52)
		local rowIndex, used, changed = 1, 0, false
		for _, page in ipairs(pages) do
			local tab = page.row.tabs[page.id]
			-- Undo native text constraints before measuring a full label.
			tab.Text:SetWidth(0)
			tab:UpdateTabWidth()
			local tabWidth = tab:GetWidth()
			local spacing = used > 0 and rows[rowIndex].spacing or 0
			if used > 0 and used + spacing + tabWidth > available then
				rowIndex, used, spacing = rowIndex + 1, 0, 0
			end
			page.nextRow = rows[rowIndex]
			changed = changed or page.row ~= page.nextRow
			used = used + spacing + tabWidth
		end
		if changed then
			for _, row in ipairs(rows) do row:RemoveAllTabs() end
			for _, page in ipairs(pages) do
				page.row = page.nextRow
				page.id = page.row:AddTab(page.title)
			end
		end
		for index, row in ipairs(rows) do
			row:SetShown(index <= rowIndex)
			if index <= rowIndex then row:MarkDirty() end
		end
		for _, page in ipairs(pages) do
			page.scroll:ClearAllPoints()
			page.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -26 - rowIndex * 34)
			page.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, 20)
			page.form:Layout(available)
			page.scroll:UpdateScrollChildRect()
		end
		if panel.selectedTab then selectTab(panel.selectedTab) end
	end
	panel:SetScript("OnSizeChanged", layout)
	panel:HookScript("OnShow", layout)
	layout()
	selectTab("general")
	ns.SettingsCategory = Settings.RegisterCanvasLayoutCategory(panel, "Doctor's Titan Extensions")
	Settings.RegisterAddOnCategory(ns.SettingsCategory)
	function ns.OpenSettingsTab(key)
		for _, page in ipairs(pages) do
			if page.key == key then
				selectTab(key)
				Settings.OpenToCategory(ns.SettingsCategory:GetID())
				return true
			end
		end
		return false
	end
end
