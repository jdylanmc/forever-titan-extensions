local _, ns = ...
local GAP = 12

local function leftLine(tip, index)
	if type(tip.GetLeftLine) == "function" then return tip:GetLeftLine(index) end
	-- Classic templates expose their line regions, not the newer mixin accessor.
	return tip["TextLeft" .. index] or _G[tip:GetName() .. "TextLeft" .. index]
end

function ns.NativeTooltipColumns(tip, key, title, entries, limitProviders)
	local rowsKey, activeKey = key .. "Rows", key .. "Active"
	local minimumKey, forcedKey = key .. "MinimumWidth", key .. "ForcedWidth"
	if not tip[key .. "Hooks"] then
		tip[key .. "Hooks"] = true
		local function cleanup()
			if not tip[activeKey] then return end
			tip[activeKey] = nil
			for _, row in ipairs(tip[rowsKey] or {}) do
				row:Hide()
				if row.spacer then row.spacer:SetAlpha(1) end
			end
			local divider = tip[key .. "Divider"]
			if divider then
				divider:Hide()
				if divider.spacer then divider.spacer:SetAlpha(1) end
			end
			tip:SetMinimumWidth(tip[minimumKey], tip[forcedKey])
		end
		tip:HookScript("OnTooltipCleared", cleanup)
		tip:HookScript("OnHide", cleanup)
	end
	tip:ClearLines()
	tip[minimumKey], tip[forcedKey] = tip:GetMinimumWidth()
	tip[activeKey] = true
	tip:AddLine(title, 1, 1, 1)
	tip:SetClampedToScreen(true)
	tip[rowsKey] = tip[rowsKey] or {}
	local widths, count, dividerUsed = { name = 0, bags = 0, total = 0 }, 0, false
	for _, entry in ipairs(entries) do
		if type(entry) == "string" then
			tip:AddLine(entry, 1, 0.82, 0)
		elseif entry.kind == "header" then
			tip:AddLine(entry.name, 1, 0.82, 0)
		elseif entry.kind == "divider" then
			dividerUsed = true
			local divider = tip[key .. "Divider"]
			if not divider then
				divider = CreateFrame("Frame", nil, tip)
				divider:EnableMouse(false)
				divider.line = divider:CreateTexture(nil, "ARTWORK")
				divider.line:SetColorTexture(1, 1, 1, 0.25)
				divider.line:SetHeight(1)
				divider.line:SetPoint("LEFT", divider, "LEFT", 0, 0)
				divider.line:SetPoint("RIGHT", divider, "RIGHT", 0, 0)
				tip[key .. "Divider"] = divider
			end
			tip:AddLine("|T134400:8:1|t", 1, 1, 1)
			divider.spacer = leftLine(tip, tip:NumLines())
			divider.spacer:SetAlpha(0)
			divider:ClearAllPoints()
			divider:SetPoint("TOPLEFT", divider.spacer, "TOPLEFT", 0, 0)
			divider:SetHeight(8)
		else
			count = count + 1
			local row = tip[rowsKey][count]
			if not row then
				row = CreateFrame("Frame", nil, tip)
				row:EnableMouse(false)
				for _, cell in ipairs({ "name", "bags", "total" }) do
					row[cell] = row:CreateFontString(nil, "ARTWORK", "GameTooltipText")
					row[cell]:SetWordWrap(false)
					row[cell]:SetJustifyH(cell == "name" and "LEFT" or "RIGHT")
					row[cell]:SetTextColor(1, 1, 1)
				end
				tip[rowsKey][count] = row
			end
			local height = 16
			row.iconOffset = entry.icon and 20 or 0
			if entry.icon then
				if not row.icon then row.icon = row:CreateTexture(nil, "ARTWORK") end
				row.icon:SetTexture(entry.icon)
				row.icon:SetSize(16, 16)
				row.icon:ClearAllPoints()
				row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
				local color = entry.tint or "ffffff"
				row.icon:SetVertexColor(tonumber(color:sub(1, 2), 16) / 255,
					tonumber(color:sub(3, 4), 16) / 255, tonumber(color:sub(5, 6), 16) / 255)
				row.icon:Show()
			elseif row.icon then row.icon:Hide() end
			for cell in pairs(widths) do
				row[cell]:SetWidth(0)
				row[cell]:SetText(entry[cell] or "")
				widths[cell] = math.max(widths[cell], row[cell]:GetStringWidth() + (cell == "name" and row.iconOffset or 0))
				height = math.max(height, row[cell]:GetStringHeight())
			end
			height = math.ceil(height)
			-- Native lines reserve height and anchor the independently aligned cells.
			tip:AddLine("|T134400:" .. height .. ":1|t", 1, 1, 1)
			row.spacer = leftLine(tip, tip:NumLines())
			row.spacer:SetAlpha(0)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", row.spacer, "TOPLEFT", 0, 0)
			row:SetHeight(height)
		end
	end
	local screenWidth = UIParent:GetWidth() * UIParent:GetEffectiveScale() / tip:GetEffectiveScale()
	if limitProviders then widths.bags = math.min(widths.bags, math.max(40, screenWidth * 0.4)) end
	widths.name = math.min(widths.name, math.max(40, screenWidth - widths.bags - widths.total - 2 * GAP - 40))
	local width = widths.name + widths.bags + widths.total + 2 * GAP
	tip:SetMinimumWidth(width + 20)
	local divider = tip[key .. "Divider"]
	if divider and dividerUsed then
		divider:SetWidth(width)
		divider:Show()
	end
	for index = 1, count do
		local row = tip[rowsKey][index]
		row:SetWidth(width)
		for cell, cellWidth in pairs(widths) do
			row[cell]:SetWidth(cellWidth - (cell == "name" and row.iconOffset or 0))
			row[cell]:ClearAllPoints()
			row[cell]:SetHeight(row:GetHeight())
		end
		row.name:SetPoint("TOPLEFT", row, "TOPLEFT", row.iconOffset, 0)
		row.bags:SetPoint("TOPRIGHT", row, "TOPRIGHT", -widths.total - GAP, 0)
		row.total:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
		row:Show()
	end
end
