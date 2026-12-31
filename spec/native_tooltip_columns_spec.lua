local Wow = require("spec.support.wow")
local nativeTooltip = require("spec.support.native_tooltip")

describe("bounded native tooltip paging", function()
	it("keeps every Primary and Secondary row accessible and clears dormant secure-owner navigation in combat", function()
		local world = Wow.new()
		local env, ns = world.env, world.namespace
		env._G = env
		env.UIParent:SetSize(320, 384)
		world:load("NativeTooltipColumns.lua")
		local tip = nativeTooltip(world)
		local owner = env.CreateFrame("Button", nil, env.UIParent)
		owner:EnableMouseWheel(true)
		owner:SetScript("OnMouseWheel", ns.NativeTooltipColumnWheel)
		owner.SetScript = function() error("Secure scripts cannot change during combat") end
		owner.EnableMouseWheel = function() error("Secure input cannot change during combat") end
		tip:SetOwner(owner, "ANCHOR_BOTTOM")
		local entries = { { kind = "header", name = "Primary" } }
		for index = 1, 90 do
			if index == 43 then
				entries[#entries + 1] = { kind = "divider" }
				entries[#entries + 1] = { kind = "header", name = "Secondary" }
			end
			entries[#entries + 1] = { name = string.rep("Long name ", 30) .. index, bags = tostring(index), total = "[?]" }
		end
		tip:Show()
		ns.NativeTooltipColumns(tip, "raidReadiness", "Consumables", entries)
		local pages, seen = tip.nativeColumnPaging.pages, {}
		for page = 1, pages do
			assert.equals(page, tip.nativeColumnPaging.page)
			assert.is_true(20 + #tip.lines * 18 <= 384)
			assert.is_true(tip.minimumWidth <= 320)
			for _, row in ipairs(tip.raidReadinessRows) do
				if row:IsShown() then
					seen[#seen + 1] = row.name.text
					assert.equals(tostring(#seen), row.bags.text)
				end
			end
			owner:Fire("OnMouseWheel", -1)
		end
		assert.equals(90, #seen)
		for index, name in ipairs(seen) do assert.equals(string.rep("Long name ", 30) .. index, name) end
		owner:Fire("OnMouseWheel", -1)
		assert.equals(pages, tip.nativeColumnPaging.page)
		owner:Fire("OnMouseWheel", 1)
		assert.equals(pages - 1, tip.nativeColumnPaging.page)
		world.combat = true
		tip:Hide()
		assert.is_nil(owner.nativeColumnTooltip)
		assert.is_nil(tip.nativeColumnPaging)
		owner:Fire("OnMouseWheel", -1)
		tip:Show()
		ns.NativeTooltipColumns(tip, "raidBuffAvailability", "Buffs", { { name = "Yourself" } })
		assert.is_nil(tip.nativeColumnPaging)
		assert.equals(ns.NativeTooltipColumnWheel, owner:GetScript("OnMouseWheel"))
		assert.is_false(tip.raidReadinessRows[1]:IsShown())
	end)
end)
