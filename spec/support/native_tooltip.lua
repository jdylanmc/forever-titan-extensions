return function(world)
	local create = world.env.CreateFrame
	world.env.CreateFrame = function(...)
		local frame = create(...)
		local createFont = frame.CreateFontString
		function frame:CreateFontString(...)
			local font = createFont(self, ...)
			function font:SetWordWrap(wrap) self.wrap = wrap end
			function font:SetJustifyH(align) self.align = align end
			function font:GetStringWidth()
				local text = self.text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
				local _, icons = text:gsub("|T.-|t", "")
				return #text:gsub("|T.-|t", "") * 7 + icons * 16
			end
			function font:GetStringHeight() return 16 end
			return font
		end
		return frame
	end
	local tip = world.env.CreateFrame("GameTooltip", "ReadinessTestTooltip", world.env.UIParent)
	tip.lines = {}
	function tip:GetName() return self.name end
	function tip:GetLeftLine(line) return world.env[self.name .. "TextLeft" .. line] end
	function tip:GetRightLine(line) return world.env[self.name .. "TextRight" .. line] end
	function tip:NumLines() return #self.lines end
	function tip:SetMinimumWidth(width, force) self.minimumWidth, self.forcedWidth = width, force or false end
	function tip:GetMinimumWidth() return self.minimumWidth or 0, self.forcedWidth or false end
	function tip:AddDoubleLine(left, right, ...)
		self.lines[#self.lines + 1] = { left = left, right = right, colors = { ... } }
		for side, text in pairs({ Left = left, Right = right }) do
			local font = world.env[self.name .. "Text" .. side .. #self.lines] or self:CreateFontString()
			font:SetText(text)
			font:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -10 - (#self.lines - 1) * 18)
			world.env[self.name .. "Text" .. side .. #self.lines] = font
		end
	end
	function tip:AddLine(text, ...) self:AddDoubleLine(text, "", ...) end
	function tip:ClearLines() self.lines = {}; self:Fire("OnTooltipCleared") end
	function tip:SetOwner(owner, anchor) self.owner, self.ownerAnchor = owner, anchor end
	function tip:GetOwner() return self.owner end
	return tip
end
