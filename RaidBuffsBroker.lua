local _, ns = ...
local events = CreateFrame("Frame")
local object
local elapsed = 0
local root, overlay, bounds, armed, clicked

local function outsideCombat()
	local ok, combat = pcall(InCombatLockdown)
	if ok and not (issecretvalue and issecretvalue(combat)) and type(combat) == "boolean" then
		return combat == false
	end
	-- The native visibility driver uses this independent parser too. A verified
	-- safe result permits clearing stale attributes, never unknown-state casting.
	local parsed, state = pcall(SecureCmdOptionParse, "[combat] combat; safe")
	return parsed and not (issecretvalue and issecretvalue(state)) and state == "safe"
end

local function number(value)
	return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
		and value == value and math.abs(value) < 10000000
end

local function geometry()
	local frame = _G.TitanPanelDoctorsRaidBuffsButton
	if not frame or not object or frame.ldb_obj ~= object or not frame:IsVisible() then return end
	local left, bottom, width, height = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	local scale, base, level = frame:GetEffectiveScale(), UIParent:GetEffectiveScale(), frame:GetFrameLevel()
	if not number(left) or not number(bottom) or not number(width) or not number(height)
		or width <= 0 or height <= 0 or not number(scale) or scale <= 0
		or not number(base) or base <= 0 or not number(level) then return end
	local ratio = scale / base
	local rect = { frame = frame, left = left * ratio, bottom = bottom * ratio,
		width = width * ratio, height = height * ratio, strata = frame:GetFrameStrata(), level = level + 1 }
	if not number(rect.left) or not number(rect.bottom) or not number(rect.width) or not number(rect.height) then return end
	for _, key in ipairs({ "ForeverMacroManagerFood", "ForeverMacroManagerWater",
		"ForeverMacroManagerBandage", "ForeverMacroManagerSpecGear", "DoctorsRaidConsumables" }) do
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
	ns.AnnouncementNotice("Raid Buffs: " .. message)
end

local function clear()
	overlay:SetAttribute("type1", nil)
	overlay:SetAttribute("spell1", nil)
	overlay:SetAttribute("unit", nil)
end

local function setAction(action)
	clear()
	if action and action.kind == "spell" then
		overlay:SetAttribute("spell1", action.spell)
		overlay:SetAttribute("unit", "player")
		overlay:SetAttribute("type1", "spell")
	end
end

local function hideTooltip(button)
	if GameTooltip:GetOwner() == button then GameTooltip:Hide() end
end

local function showTooltip(button)
	if not button.doctorsRaidBuffHoverHide then
		button.doctorsRaidBuffHoverHide = true
		button:HookScript("OnHide", hideTooltip)
	end
	GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
	ns.AddRaidBuffTooltip(GameTooltip)
	GameTooltip:Show()
end

local function create()
	root = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
	root:SetSize(1, 1)
	root:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
	root:SetFrameStrata("FULLSCREEN_DIALOG")
	root:EnableMouse(false)
	RegisterStateDriver(root, "visibility", "[combat] hide; show")
	overlay = CreateFrame("Button", "DoctorsRaidBuffsTitanClick", root, "SecureActionButtonTemplate")
	overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	overlay:SetAttribute("useOnKeyDown", false)
	overlay:EnableMouse(true)
	overlay:EnableMouseWheel(true)
	overlay:SetScript("OnMouseWheel", ns.NativeTooltipColumnWheel)
	overlay:Hide()
	overlay:SetScript("PreClick", function(_, mouse)
		clicked = nil
		if not outsideCombat() then return end
		local action, problem = ns.RaidBuffClickAction()
		local ready = ns.SameRaidBuffAction(armed, action)
			or not armed and action and action.kind == "request"
		if mouse == "LeftButton" and sameBounds(bounds, geometry()) and ready then
			clicked = action
			setAction(action)
		else
			clear()
			if mouse == "LeftButton" then notice(problem or "Selection changed; no action. Click again after it settles.") end
		end
	end)
	-- Native secure OnClick alone casts; the hook handles only the disjoint chat action.
	overlay:HookScript("OnClick", function(_, mouse)
		if not outsideCombat() then return end
		if mouse == "RightButton" then ns.ShowRaidBuffMenu()
		elseif mouse == "LeftButton" and clicked and clicked.kind == "request" then
			local _, message = ns.RequestNextRaidBuff(clicked)
			notice(message)
		end
	end)
	overlay:HookScript("PostClick", function()
		clicked = nil
		if not outsideCombat() then return end
		clear()
		armed = ns.RaidBuffClickAction()
	end)
	overlay:SetScript("OnEnter", showTooltip)
	overlay:SetScript("OnLeave", hideTooltip)
end

function ns.ShowRaidBuffMenu()
	return ns.OpenSettingsTab and ns.OpenSettingsTab("raidBuffs") or false
end

local function soloText(model)
	if model.state.playerClass == "DRUID" then
		for _, row in ipairs(model.available) do
			if row.goal.key == "mark" then
				return row.color == "ff0000" and "Self buff missing"
					or row.color == "ff8000" and "Self buff expiring"
					or row.color == "00ff00" and "Self buff active" or "Self aura unknown"
			end
		end
	end
	return "No group"
end

local function sync()
	if not object then return end
	local model = ns.RaidBuffAvailabilitySnapshot()
	local state = model.state
	object.text = not state.enabled and "off" or state.playerClassUnknown and "Class unknown"
		or state.groupUnknown and "Group unknown"
		or not state.channel and soloText(model) or state.unknown > 0 and state.missing .. " missing / aura unknown"
		or state.missing .. " missing"
	if state.enabled and state.coverage then object.text = object.text .. " / role unknown" end
	if not outsideCombat() then armed, clicked = nil, nil; return end
	local rect = geometry()
	if not state.enabled or state.playerClass ~= "DRUID" or not rect then
		if overlay then clear(); overlay:Hide() end
		bounds, armed, clicked = nil, nil, nil
		return
	end
	if not root then create() end
	if not sameBounds(bounds, rect) then
		overlay:ClearAllPoints()
		overlay:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.left, rect.bottom)
		overlay:SetSize(rect.width, rect.height)
		bounds = rect
	end
	armed = ns.RaidBuffClickAction()
	setAction(armed)
	overlay:Show()
end

local function register()
	if object or not ns.Ready or not LibStub then return end
	local broker = LibStub("LibDataBroker-1.1", true)
	if not broker then return end
	object = broker:GetDataObjectByName("DoctorsRaidBuffs") or broker:NewDataObject("DoctorsRaidBuffs", {
		type = "data source", label = "Buffs", icon = 135987, text = "off",
		OnEnter = showTooltip,
		OnLeave = hideTooltip,
		OnTooltipShow = ns.AddRaidBuffTooltip,
		OnClick = function(_, mouse)
			if mouse == "RightButton" then ns.ShowRaidBuffMenu()
			elseif mouse == "LeftButton" then
				local state = ns.RaidBuffSnapshot()
				-- Combat hides the spell overlay; Titan still dispatches unprotected chat clicks.
				if state.enabled and state.playerClass == "DRUID" and outsideCombat() then
					notice("Self-casting requires the visible Titan secure target.")
					return
				end
				local _, message = ns.RequestNextRaidBuff()
				notice(message)
			end
		end,
	})
	sync()
end

ns.WatchRaidBuffs(sync)
for _, event in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_ENTERING_WORLD",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function()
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
