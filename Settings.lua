local _, ns = ...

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
	label("My Raid Consumables — this character")
	label("Curated raid choices plus supported bag discoveries retained across reload. No full low-level catalog.\n"
		.. "Presets are recommendations, not verified optimal builds. Confirmed apply REPLACES checked items;\n"
		.. "only core is checked, optional / situational remain unchecked. Edit afterward. Enable is unchanged.")
	local enabled = checkbox("RaidConsumablesEnabled", "Enable Raid Consumables (off by default)",
		function(self) ns.SetRaidConsumableEnabled(self:GetChecked() == true) end)
	items[#items + 1] = enabled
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
	local recommendation = label("")
	local status = label("")
	label("Flasks / food / alcohol: one chosen alternative per slot. Distinct safe elixir goals count separately.\n"
		.. "Overlapping elixir safety groups pause auto handling until alternatives are unchecked; stacking needs native tests.\n"
		.. "Inventory-only items never affect percentage or automatic use. Bank cache cannot grant an action.\n"
		.. "Titan uses one carried missing-goal item outside combat. EVERY flask needs its separate consumption confirmation.")
	label("Checked items track bags / character bank / total. Core / optional labels describe the preview, not extra selections.")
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
				item.caption:SetWidth(math.max(1, width - 32))
				height = math.max(height, item.caption:GetStringHeight() + 4)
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
		classControl:OverrideText(selectedClass)
		specControl:OverrideText(selectedPreset and selectedPreset.spec or "Select spec")
		apply:SetEnabled(not InCombatLockdown())
		recommendation:SetText(selectedPreset and selectedPreset.note or "")
		status:SetText(not state and "Unavailable" or (state.enabled and "" or "Off — ")
			.. (state.total == 0 and "No automatic goals"
				or state.unknown > 0 and "Aura unknown; auto handling paused"
				or state.percent .. "% buffed (" .. state.active .. "/" .. state.total .. ")")
			.. (InCombatLockdown() and "\nChanges / consumption locked during combat." or ""))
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
				rows[id] = checkbox("RaidConsumable" .. id, "", function(control)
					ns.SetRaidConsumableTracked(id, control:GetChecked() == true)
				end)
			end
			local row, item = rows[id], ns.RAID_CONSUMABLES[id]
			local inventoryOnly = not item.goal or state and state.inventoryOnly[id]
			local bags, bank = state and state.bags[id], state and state.bank[id]
			row.caption:SetText(ns.RaidConsumableItemName(id)
				.. (tiers[id] and (" [" .. tiers[id] .. " recommendation]") or "")
				.. (inventoryOnly and " [inventory only]" or "")
				.. "\nBags " .. (bags or "?") .. " / bank " .. (bank or "?")
				.. " / total " .. (bags ~= nil and bank ~= nil and bags + bank or "?")
				.. (state and state.inventoryOnly[id] and ("\n" .. state.inventoryOnly[id]) or ""))
			row.object:SetChecked(state and state.tracked[id] == true)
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
	local function check(key, text, getter, setter)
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
	end
	local function dropdown(key, text, options, getter, setter)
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
		label("General — shared food/water preferences")
		label("Account-wide. These options affect BOTH Best Food and Best Water, not Best Bandage.")
		check("enabled", "Enable Best Food / Best Water")
		check("buffFood", "Include buff foods (may spend valuable buffs)")
		dropdown("combined", "Combined health/mana items", {
			{ "BOTH", "Eligible for food and water" }, { "FOOD", "Food only" },
			{ "WATER", "Water only" }, { "NEITHER", "Exclude combined items" },
		})
		label("Click or drag a helper from its tab onto a Blizzard action bar. Uses Shared macros only.\n"
			.. "For custom icons, choose an icon in the native /macro editor. Existing /fmm-best-food,\n"
			.. "/fmm-best-water, /fmm-best-bandage and /fmm-smart-tooltip markers remain supported. Do not edit #fmm-sc/#fmm-end blocks.\n"
			.. "Only unchanged owned actions are maintained; user text and edited/copied blocks are preserved.\n"
			.. "Combat and unsaved native editor work defer maintenance. Changed selections may require a second press.")
		label("Titan: show, hide and position the six independent entries in Titan's plugin/bar settings.\n"
			.. "Left-click a consumable entry outside combat to consume; right-click for settings.\n"
			.. "Other broker displays offer consumable status/settings, not consumption. /dte opens these tabs.")
	end
	for _, kind in ipairs({ "food", "water", "bandage" }) do
		if not section or section == kind then
			local title = "Best " .. (kind == "food" and "Food" or (kind == "water" and "Water" or "Bandage"))
			label(title .. " — account-wide preferences")
			check(kind .. "Enabled", "Enable " .. title)
			if kind == "bandage" then
				label("Independent of food/water, outside combat only.")
				dropdown("bandageTarget", "Bandage target (native conditions at click)", {
					{ "SELF", "Always self" }, { "TARGET", "Living friendly target, otherwise self" },
				})
				label("Highest supported total healing at your First Aid rank; unlocked carried units only.\n"
					.. "Native cooldown, Recently Bandaged and range checks never retry or choose another patient.")
			else
				label("Shared enable, buff-food inclusion and combined-item policy are in General.")
				dropdown(kind .. "Priority", title .. " priority", priorities)
				label("Smart Food Buffs — independent, off by default; Titan clicks only")
				local buffKind = kind
				check(kind .. "BuffEnabled", "Enable Smart Food Buffs for " .. title,
					function() return ns.SmartFoodBuffEnabled(buffKind) end,
					function(value) ns.SetSmartFoodBuffEnabled(buffKind, value) end)
				label("Choose one carried, usable buff consumable. Depleted choices stay saved.\n"
					.. "Matching buff active: use normal restoration. Unknown aura: never assume missing.\n"
					.. "Does not change macros or the other entry's Smart Food Buffs option.")
				local choice = CreateFrame("DropdownButton", prefix .. kind .. "BuffChoice", panel,
					"WowStyle1DropdownTemplate")
				choice:SetSize(340, 26)
				items[#items + 1] = { object = choice }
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
					label("Additional restorative foods — saved choices and supported foods in bags.\n"
						.. "Checked buff foods bypass General's Include buff foods. Uncheck to remove, even when absent.")
					extraFoods = CreateFrame("Frame", prefix .. "ExtraFoods", panel)
					extraFoods.rows = {}
					items[#items + 1] = { object = extraFoods, extraFoods = true }
					extraStatus = label("")
				end
			end
			dropdown(kind .. "Icon", title .. " macro icon", icons)
			local control = button(kind, title .. " — click/drag", function() ns.PickupSmartConsumable(kind) end)
			control:RegisterForDrag("LeftButton")
			control:SetScript("OnDragStart", function() ns.PickupSmartConsumable(kind) end)
			label("Custom icons use the native /macro editor. See General for shared macro guidance.")
		end
	end
	local status
	if not section or section == "general" then status = label("") end
	local gearControls, gearStatus = {}
	if not section or section == "spec" then
		label("Spec Swapping — this character")
		label("Toggle Primary / Secondary with the Spec Swapping Titan entry or /fmm-spec-swap.\n"
			.. "Only this toggle equips the optional destination set, after confirmed talent activation.\n"
			.. "Manual talent changes never equip gear. Spec only is the default.")
		for index = 1, 2 do
			local groupIndex = index
			label(ns.SpecGearGroupName(index))
			local control = CreateFrame("DropdownButton", prefix .. "Gear" .. index, panel, "WowStyle1DropdownTemplate")
			control:SetSize(340, 26)
			items[#items + 1] = { object = control }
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
		label("Doctor's Raid Consumables — independent; this character; off by default")
		button("RaidConsumables", "My Raid Consumables",
			function(self) ns.ShowRaidConsumableMenu(self) end)
		label("Check the consumables you want to track in one list. Buff goals follow your selections automatically.\n"
			.. "Separate flask, food, alcohol and safe elixir goals. Out-of-stock goals still count.\n"
			.. "Potions, runes, utility and unverified weapon enchants are inventory-only.\n"
			.. "Character-bank counts remain cached while closed; unread counts are unknown, never assumed zero.\n"
			.. "Titan clicks use one carried usable missing-goal item outside combat. EVERY flask requires\n"
			.. "a separate confirmation-button click. Macros, bindings and Best Food / Water choices are unchanged.")
	end
	local raidMessages = {}
	if not section or section == "raidBuffs" then
		local raidConfig = ns.InitializeRaidBuffs()
		label("Doctor's Raid Buffs — independent; this character; off by default")
		check("RaidBuffs", "Enable Doctor's Raid Buffs", function() return raidConfig.enabled end,
			ns.SetRaidBuffEnabled)
		label("Checks only your long-duration class buffs, with equivalent single/group ranks.\n"
			.. "Each buff can be toggled; disabled and own-class buffs never count or request.\n"
			.. "Unknown player class blocks requests; your class is checked again on every click.\n"
			.. "Only current group provider classes count; spell knowledge is not verified.\n"
			.. "One request per left-click: RAID in a raid, PARTY otherwise; never automatic.\n"
			.. "3-second global / 30-second per-buff cooldown; next missing buff rotates while pending.\n"
			.. "Configure exact messages per buff: {buff} is the buff name; {player} is YOUR name.\n"
			.. "Unknown auras are not absent. Ambiguous hybrid roles need a Primary/Secondary profile.\n"
			.. "Consumables stay in Raid Consumables; no procs, totems, shouts or short-duration buffs.")
		local options = { { "AUTO", "AUTO" }, { "TANK", "TANK" }, { "MELEE", "MELEE" },
			{ "CASTER", "CASTER" }, { "HEALER", "HEALER" } }
		for index = 1, 2 do
			local group = index
			dropdown("RaidBuffProfile" .. group, ns.SpecGearGroupName(group) .. " — role profile", options,
				function() return raidConfig.profiles[group] or "AUTO" end,
				function(value) ns.SetRaidBuffProfile(group, value) end)
		end
		label("Per-buff tracking and exact messages. Save applies this buff only; Escape discards its draft.\n"
			.. "Restore polite default discards this buff's draft. Settings never send chat.")
		for _, goal in ipairs(ns.RAID_BUFF_GOALS) do
			local buff = goal
			check("RaidBuffEnabled" .. buff.key, buff.name,
				function() return raidConfig.buffEnabled[buff.key] end,
				function(enabled) ns.SetRaidBuffGoalEnabled(buff.key, enabled) end)
			local input = CreateFrame("EditBox", prefix .. "RaidBuffMessage" .. buff.key, panel, "InputBoxTemplate")
			input:SetSize(340, 28)
			input:SetAutoFocus(false)
			input:SetMaxLetters(255)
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
		end
	end
	function panel:Refresh()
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
				or "Smart Food Buffs disabled. Choice remains saved; macros stay normal.")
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
				.. (state.pending and "\nSwitch pending; mappings locked." or "")
				.. (state.status and ("\n" .. state.status) or ""))
		end
	end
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
			y = y + height + 12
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
	for index = 1, 2 do
		local row = CreateFrame("Frame", nil, panel, "TabSystemTemplate")
		row:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, index == 1 and -16 or -50)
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
		pages[#pages + 1] = { key = key, row = row, id = id, scroll = scroll, form = form }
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
		for index, row in ipairs(rows) do
			row.maxTabWidth = math.max(40, (width - 52) / (index == 1 and 4 or 3) - 8)
			for _, tab in ipairs(row.tabs) do tab:UpdateTabWidth() end
			row:MarkDirty()
		end
		for _, page in ipairs(pages) do
			page.form:Layout(math.max(1, width - 52))
			page.scroll:UpdateScrollChildRect()
		end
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
