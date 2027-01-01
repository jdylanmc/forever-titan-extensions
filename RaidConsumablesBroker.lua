local _, ns = ...
local NAME = "DoctorsRaidConsumables"
local FRAME = "TitanPanel" .. NAME .. "Button"
local events = CreateFrame("Frame")
local object, root, overlay, dialog, confirm, text
local bounds, armed, pending
local elapsed = 0

local function number(value)
	return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
		and value == value and math.abs(value) < 10000000
end

local function geometry()
	local frame = _G[FRAME]
	if not frame or not object or frame.ldb_obj ~= object or not frame:IsVisible() then return end
	local left, bottom, width, height = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	local scale, base, level = frame:GetEffectiveScale(), UIParent:GetEffectiveScale(), frame:GetFrameLevel()
	if not number(left) or not number(bottom) or not number(width) or not number(height)
		or width <= 0 or height <= 0 or not number(scale) or scale <= 0
		or not number(base) or base <= 0 or not number(level) then return end
	local ratio = scale / base
	local rect = { frame = frame, left = left * ratio, bottom = bottom * ratio,
		width = width * ratio, height = height * ratio, level = level + 1, strata = frame:GetFrameStrata() }
	if not number(rect.left) or not number(rect.bottom) or not number(rect.width) or not number(rect.height) then return end
	-- Never cover another Titan plugin's click target.
	for _, key in ipairs({ "ForeverMacroManagerFood", "ForeverMacroManagerWater",
		"ForeverMacroManagerBandage", "ForeverMacroManagerSpecGear", "DoctorsRaidBuffs" }) do
		local other = _G["TitanPanel" .. key .. "Button"]
		if other and other:IsVisible() then
			local x, y, w, h, s = other:GetLeft(), other:GetBottom(), other:GetWidth(), other:GetHeight(), other:GetEffectiveScale()
			if not number(x) or not number(y) or not number(w) or not number(h) or not number(s) then return end
			x, y, w, h = x * s / base, y * s / base, w * s / base, h * s / base
			if rect.left < x + w and x < rect.left + rect.width
				and rect.bottom < y + h and y < rect.bottom + rect.height then return end
		end
	end
	return rect
end

local function sameBounds(a, b)
	return a and b and a.frame == b.frame and a.left == b.left and a.bottom == b.bottom
		and a.width == b.width and a.height == b.height and a.strata == b.strata and a.level == b.level
end

local function notice(message)
	UIErrorsFrame:AddMessage("Doctor's Raid Consumables: " .. message, 1, 0.82, 0)
end

local function clear(button)
	button:SetAttribute("type1", nil)
	button:SetAttribute("item1", nil)
end

local function cancel()
	pending = nil
	if InCombatLockdown() then return end
	if confirm then clear(confirm) end
	if dialog then dialog:Hide() end
end

local function action(button, selection)
	clear(button)
	if selection and not selection.flask then
		button:SetAttribute("item1", selection.bag .. " " .. selection.slot)
		button:SetAttribute("type1", "item")
	end
end

local function showTooltip(button, immediate)
	GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
	ns.AddRaidConsumableTooltip(GameTooltip, immediate)
	GameTooltip:Show()
end

local function create()
	root = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
	root:SetSize(1, 1)
	root:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
	root:SetFrameStrata("FULLSCREEN_DIALOG")
	root:EnableMouse(false)
	RegisterStateDriver(root, "visibility", "[combat] hide; show")
	overlay = CreateFrame("Button", "DoctorsRaidConsumablesTitanClick", root, "SecureActionButtonTemplate")
	overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	overlay:SetAttribute("useOnKeyDown", false)
	overlay:EnableMouse(true)
	overlay:EnableMouseWheel(true)
	overlay:SetScript("OnMouseWheel", ns.NativeTooltipColumnWheel)
	overlay:Hide()
	dialog = CreateFrame("Frame", "DoctorsRaidConsumablesConfirmation", root)
	dialog:SetSize(400, 160)
	dialog:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	dialog:SetFrameStrata("FULLSCREEN_DIALOG")
	dialog:SetFrameLevel(100)
	dialog:EnableMouse(true)
	local background = dialog:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints(dialog)
	background:SetColorTexture(0.05, 0.05, 0.05, 0.98)
	text = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	text:SetPoint("TOPLEFT", dialog, "TOPLEFT", 16, -16)
	text:SetWidth(368)
	text:SetJustifyH("LEFT")
	confirm = CreateFrame("Button", "DoctorsRaidConsumablesConfirm", dialog,
		"UIPanelButtonTemplate,SecureActionButtonTemplate")
	confirm:SetSize(170, 30)
	confirm:SetPoint("BOTTOMLEFT", dialog, "BOTTOMLEFT", 16, 16)
	confirm:SetText("Consume this flask")
	confirm:RegisterForClicks("LeftButtonUp")
	confirm:SetAttribute("useOnKeyDown", false)
	local dismiss = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
	dismiss:SetSize(170, 30)
	dismiss:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -16, 16)
	dismiss:SetText("Cancel")
	dismiss:SetScript("OnClick", cancel)
	dialog:Hide()
	confirm:SetScript("PreClick", function(_, mouse)
		if InCombatLockdown() then return end
		local state = ns.RaidConsumableSnapshot(true)
		if not state or not state.clickToUse or not state.enabled
			or mouse ~= "LeftButton" or not pending or not dialog:IsVisible()
			or not sameBounds(bounds, geometry())
			or not ns.SameRaidConsumableAction(pending, state and state.action) then
			cancel()
			notice("Confirmation expired or selection changed. Click the Titan entry again.")
		end
	end)
	confirm:HookScript("PostClick", function()
		-- Native secure OnClick has already dispatched exactly once.
		cancel()
	end)
	overlay:SetScript("PreClick", function(_, mouse)
		if InCombatLockdown() then return end
		local state = ns.RaidConsumableSnapshot(true)
		if not state or not state.clickToUse or not state.enabled or not sameBounds(bounds, geometry())
			or not ns.SameRaidConsumableAction(armed, state and state.action) then
			clear(overlay)
			cancel()
			if mouse == "LeftButton" then notice("Selection changed or unavailable; try again after it settles.") end
			armed = nil
		elseif mouse == "LeftButton" and armed.flask then
			cancel()
			pending = armed
			text:SetText("Consume " .. ns.RaidConsumableItemName(pending.id)
				.. "?\nThis spends ONE carried flask. Cancel spends nothing.")
			confirm:SetAttribute("item1", pending.bag .. " " .. pending.slot)
			confirm:SetAttribute("type1", "item")
			dialog:Show()
		end
	end)
	overlay:HookScript("OnClick", function(self, mouse)
		if mouse == "RightButton" then cancel(); ns.ShowRaidConsumableMenu(self) end
	end)
	overlay:HookScript("PostClick", function(_, mouse)
		if InCombatLockdown() then return end
		clear(overlay)
		if mouse == "LeftButton" and armed and not armed.flask then armed = nil end
	end)
	overlay:SetScript("OnEnter", function(self) showTooltip(self, true) end)
	overlay:SetScript("OnLeave", function(self)
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)
	overlay:HookScript("OnHide", function(self)
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)
end

local function sync()
	local state = ns.RaidConsumableSnapshot()
	if object and state then
		object.text = not state.enabled and "off" or state.total == 0 and "No goals"
			or state.unknown > 0 and "Aura unknown" or state.percent .. "% buffed"
	end
	if InCombatLockdown() then pending = nil; return end
	local rect = geometry()
	local selection = state and state.action
	if pending and (not sameBounds(bounds, rect)
		or not ns.SameRaidConsumableAction(pending, selection)) then cancel() end
	if not rect or not state or not state.enabled or not state.clickToUse then
		cancel()
		if overlay then clear(overlay); overlay:Hide() end
		bounds, armed = nil, nil
		return
	end
	if not root then create() end
	if not sameBounds(bounds, rect) then
		overlay:ClearAllPoints()
		overlay:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.left, rect.bottom)
		overlay:SetSize(rect.width, rect.height)
		bounds = rect
	end
	armed = selection
	action(overlay, selection)
	overlay:Show()
	if GameTooltip:GetOwner() == overlay then showTooltip(overlay, false) end
end

local function register()
	if object or not ns.Ready or not LibStub then return end
	local broker = LibStub("LibDataBroker-1.1", true)
	if not broker then return end
	object = broker:GetDataObjectByName(NAME) or broker:NewDataObject(NAME, {
		type = "data source", label = "Consumables", icon = 134744, text = "off",
		OnTooltipShow = ns.AddRaidConsumableTooltip,
		OnClick = function(frame, mouse)
			if mouse == "RightButton" then ns.ShowRaidConsumableMenu(frame)
			elseif mouse == "LeftButton" then
				local state = ns.RaidConsumableSnapshot(true)
				notice(state and state.clickToUse and "Use the visible Titan secure target, outside combat."
					or "Click-to-use is off. Readiness tracking is inventory-only.")
			end
		end,
	})
end

ns.WatchRaidConsumables(sync)
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ADDON_LOADED",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then cancel() end
	register()
	sync()
end)
events:SetScript("OnUpdate", function(_, delta)
	elapsed = elapsed + delta
	if elapsed < 0.2 then return end
	elapsed = 0
	register()
	sync()
end)
