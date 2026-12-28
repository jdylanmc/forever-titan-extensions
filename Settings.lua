local _, ns = ...

function ns.ShowBrokerMenu(frame)
	MenuUtil.CreateContextMenu(frame, function(_, root)
		root:CreateTitle("Doctor's Titan Extensions")
		root:CreateButton("All settings", function()
			if ns.SettingsCategory then Settings.OpenToCategory(ns.SettingsCategory:GetID()) end
		end)
		root:CreateButton("Best Food — additional choices", function() ns.ShowFoodChoiceMenu(frame) end)
		root:CreateButton("Best Water — Smart Food Buffs", function() ns.ShowWaterChoiceMenu(frame) end)
		root:CreateButton("Best Bandage — target and settings", function() ns.ShowBandageMenu(frame) end)
		root:CreateButton("Spec Swapping — optional gear", function() ns.ShowSpecGearMenu(frame) end)
		root:CreateButton("Doctor's Raid Consumables", function() ns.ShowRaidConsumableMenu(frame) end)
		root:CreateButton("Doctor's Raid Buffs", function() ns.ShowRaidBuffMenu(frame) end)
	end)
end

function ns.CreateSettings(parent, prefix)
	local panel = CreateFrame("Frame", nil, parent)
	local items, controls = {}, {}
	local config = ns.InitializeSmartConsumables()
	local function label(text)
		local object = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		object:SetText(text)
		object:SetJustifyH("LEFT")
		object:SetNonSpaceWrap(true)
		items[#items + 1] = { object = object, label = true }
		return object
	end
	local function check(key, text)
		local control = CreateFrame("CheckButton", prefix .. key, panel, "UICheckButtonTemplate")
		control:SetSize(26, 26)
		local caption = control:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		caption:SetPoint("TOPLEFT", control, "TOPRIGHT", 4, -4)
		caption:SetJustifyH("LEFT")
		caption:SetNonSpaceWrap(true)
		caption:SetText(text)
		items[#items + 1] = { object = control, caption = caption }
		control:SetScript("OnClick", function(self)
			ns.SetSmartConsumableSetting(key, self:GetChecked() == true)
		end)
		controls[key] = control
	end
	local function dropdown(key, text, options)
		label(text)
		local control = CreateFrame("DropdownButton", prefix .. key, panel, "WowStyle1DropdownTemplate")
		control:SetSize(340, 26)
		items[#items + 1] = { object = control }
		control:SetupMenu(function(_, root)
			for _, option in ipairs(options) do
				local value, caption = option[1], option[2]
				root:CreateRadio(caption, function() return config[key] == value end,
					function() ns.SetSmartConsumableSetting(key, value) end)
			end
		end)
		controls[key] = { object = control, options = options }
	end
	local function button(key, text, action)
		local control = CreateFrame("Button", prefix .. key, panel, "UIPanelButtonTemplate")
		control:SetSize(340, 30)
		control:SetText(text)
		control:SetScript("OnClick", action)
		items[#items + 1] = { object = control }
		return control
	end
	label("Doctor's Titan Extensions")
	label("Best Food / Best Water — account-wide preferences")
	check("enabled", "Enable Best Food / Best Water")
	check("foodEnabled", "Enable Best Food")
	check("waterEnabled", "Enable Best Water")
	local priorities = { { "CONJURED", "Conjured first, then strongest" },
		{ "RESTORATION", "Highest total restoration first" } }
	dropdown("foodPriority", "Food priority", priorities)
	dropdown("waterPriority", "Water priority", priorities)
	check("buffFood", "Include buff foods (may spend valuable buffs)")
	button("FoodChoices", "Best Food — choose additional foods", function(self) ns.ShowFoodChoiceMenu(self) end)
	dropdown("combined", "Combined health/mana items", {
		{ "BOTH", "Eligible for food and water" }, { "FOOD", "Food only" },
		{ "WATER", "Water only" }, { "NEITHER", "Exclude combined items" },
	})
	local icons = { { "AUTO", "Automatic: selected item's icon" },
		{ "MACRO", "Custom: native macro picker choice" } }
	dropdown("foodIcon", "Food macro icon", icons)
	dropdown("waterIcon", "Water macro icon", icons)
	label("Best Bandage — independent of food/water, outside combat only")
	check("bandageEnabled", "Enable Best Bandage")
	dropdown("bandageTarget", "Bandage target (native conditions at click)", {
		{ "SELF", "Always self" }, { "TARGET", "Living friendly target, otherwise self" },
	})
	dropdown("bandageIcon", "Bandage macro icon", icons)
	label("Highest supported total healing at your First Aid rank; unlocked carried units only.\n"
		.. "Native cooldown, Recently Bandaged and range checks never retry or choose another patient.")
	label("Click or drag a helper onto a Blizzard action bar. Uses Shared macros only.\n"
		.. "For custom icons, choose an icon in the native /macro editor. Existing /fmm-best-food,\n"
		.. "/fmm-best-water, /fmm-best-bandage and /fmm-smart-tooltip markers remain supported. Do not edit #fmm-sc/#fmm-end blocks.\n"
		.. "Only unchanged owned actions are maintained; user text and edited/copied blocks are preserved.\n"
		.. "Combat and unsaved native editor work defer maintenance. Changed selections may require a second press.")
	for _, kind in ipairs({ "food", "water", "bandage" }) do
		local control = button(kind, "Best " .. (kind == "food" and "Food" or (kind == "water" and "Water" or "Bandage")) .. " — click/drag",
			function() ns.PickupSmartConsumable(kind) end)
		control:RegisterForDrag("LeftButton")
		control:SetScript("OnDragStart", function() ns.PickupSmartConsumable(kind) end)
	end
	local status = label("")
	label("Smart Food Buffs — independent, off by default; Titan clicks only")
	button("WaterChoices", "Best Water — Smart Food Buffs", function(self) ns.ShowWaterChoiceMenu(self) end)
	label("Spec Swapping — this character")
	label("Toggle Primary / Secondary with the Spec Swapping Titan entry or /fmm-spec-swap.\n"
		.. "Only this toggle equips the optional destination set, after confirmed talent activation.\n"
		.. "Manual talent changes never equip gear. Spec only is the default.")
	local gearControls = {}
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
	local gearStatus = label("")
	label("Doctor's Raid Consumables — independent; this character; off by default")
	button("RaidConsumables", "Doctor's Raid Consumables — goals and inventory",
		function(self) ns.ShowRaidConsumableMenu(self) end)
	label("Choose compatible buff goals separately from tracked inventory. Out-of-stock goals still count.\n"
		.. "One flask OR one elixir; one food buff; one alcohol buff. Equivalent items satisfy one goal.\n"
		.. "Potions, runes, utility and unverified weapon enchants are inventory-only.\n"
		.. "Character-bank counts remain cached while closed; unread counts are unknown, never assumed zero.\n"
		.. "Titan clicks use one carried usable missing-goal item outside combat. EVERY flask requires\n"
		.. "a separate confirmation-button click. Macros, bindings and Best Food / Water choices are unchanged.")
	label("Doctor's Raid Buffs — independent; this character; off by default")
	button("RaidBuffs", "Doctor's Raid Buffs — roles and request messages",
		function(self) ns.ShowRaidBuffMenu(self) end)
	label("Checks only your long-duration class buffs, with equivalent single/group ranks.\n"
		.. "Only current group provider classes count; spell knowledge is not verified.\n"
		.. "One request per left-click: RAID in a raid, PARTY otherwise; never automatic.\n"
		.. "3-second global / 30-second per-buff cooldown; next missing buff rotates while pending.\n"
		.. "Configure exact messages per buff: {buff} is the buff name; {player} is YOUR name.\n"
		.. "Unknown auras are not absent. Ambiguous hybrid roles need a Primary/Secondary profile.\n"
		.. "Consumables stay in Raid Consumables; no procs, totems, shouts or short-duration buffs.")
	label("Titan: show, hide and position the six independent entries in Titan's plugin/bar settings.\n"
		.. "Left-click a consumable entry outside combat to consume; right-click for settings.\n"
		.. "Other broker displays offer consumable status/settings, not consumption. /dte opens this page.")
	function panel:Refresh()
		for key, control in pairs(controls) do
			if control.options then
				for _, option in ipairs(control.options) do
					if config[key] == option[1] then control.object:OverrideText(option[2]) end
				end
			else control:SetChecked(config[key]) end
		end
		status:SetText(ns.SmartConsumableState())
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
	end
	local function refresh()
		panel:Refresh()
		if panel:GetWidth() > 0 then panel:Layout(panel:GetWidth()) end
	end
	ns.WatchSmartConsumables(refresh)
	ns.WatchSpecGear(refresh)
	panel:SetScript("OnShow", refresh)
	panel:Refresh()
	return panel
end

function ns.RegisterSettings()
	local panel = CreateFrame("Frame")
	panel:Hide()
	local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -20)
	scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, 20)
	local form = ns.CreateSettings(scroll, "DoctorsTitanExtensions")
	scroll:SetScrollChild(form)
	local function layout() form:Layout(math.max(1, scroll:GetWidth() > 1 and scroll:GetWidth() or 540)) end
	scroll:SetScript("OnSizeChanged", layout)
	scroll:HookScript("OnShow", layout)
	layout()
	form:Show()
	ns.SettingsCategory = Settings.RegisterCanvasLayoutCategory(panel, "Doctor's Titan Extensions")
	Settings.RegisterAddOnCategory(ns.SettingsCategory)
end
