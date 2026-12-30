local _, ns = ...

-- Exact Forever spell/item records; docs/raid-reagents.md. Lists are low to high rank.
ns.RAID_REAGENT_SPELLS = {
	DRUID = {
		{ { 21849, 17021 }, { 21850, 17026 } },
		{ { 20484, 17034 }, { 20739, 17035 }, { 20742, 17036 }, { 20747, 17037 }, { 20748, 17038 } },
	},
	PRIEST = {
		{ { 21562, 17028 }, { 21564, 17029 } },
		{ { 27681, 17029 } }, { { 27683, 17029 } },
	},
	PALADIN = {
		{ { 25782, 21177 }, { 25916, 21177 } },
		{ { 25894, 21177 }, { 25918, 21177 } }, { { 25898, 21177 } },
		{ { 19752, 17033 } },
	},
	MAGE = {
		{ { 23028, 17020 } },
		{ { 10059, 17032 } }, { { 11416, 17032 } }, { { 11419, 17032 } },
		{ { 11417, 17032 } }, { { 11418, 17032 } }, { { 11420, 17032 } },
		{ { 3561, 17031 } }, { { 3562, 17031 } }, { { 3563, 17031 } },
		{ { 3565, 17031 } }, { { 3566, 17031 } }, { { 3567, 17031 } },
	},
	WARLOCK = {
		{ { 698, 6265 } },
		{ { 693, 6265 }, { 20752, 6265 }, { 20755, 6265 }, { 20756, 6265 }, { 20757, 6265 } },
		{ { 18540, 16583 } },
	},
	SHAMAN = { { { 20608, 17030 } }, { { 131, 17057 } }, { { 546, 17058 } } },
	ROGUE = { { { 2094, 5530 } }, { { 1856, 5140 }, { 1857, 5140 } } },
	WARRIOR = {},
	HUNTER = {},
}

for id, name in pairs({
	[17021] = "Wild Berries", [17026] = "Wild Thornroot",
	[17034] = "Maple Seed", [17035] = "Stranglethorn Seed", [17036] = "Ashwood Seed",
	[17037] = "Hornbeam Seed", [17038] = "Ironwood Seed",
	[17028] = "Holy Candle", [17029] = "Sacred Candle",
	[21177] = "Symbol of Kings", [17020] = "Arcane Powder",
	[17032] = "Rune of Portals", [17031] = "Rune of Teleportation",
	[6265] = "Soul Shard", [16583] = "Demonic Figurine",
	[17030] = "Ankh", [17057] = "Shiny Fish Scales", [17058] = "Fish Oil",
	[17033] = "Symbol of Divinity",
	[5530] = "Blinding Powder", [5140] = "Flash Powder",
}) do
	ns.RAID_CONSUMABLES[id] = { name = name, group = "utility", reagent = true,
		note = "Inventory only: spell reagent; never a buff goal or item-use action." }
end

local function public(value)
	return not issecretvalue or not issecretvalue(value)
end

function ns.CurrentRaidReagents()
	if not UnitClass then return {}, "Player class unknown" end
	local ok, _, class = pcall(UnitClass, "player")
	if not ok or not public(class) or type(class) ~= "string" or not ns.RAID_REAGENT_SPELLS[class] then
		return {}, "Player class unknown"
	end
	local families = ns.RAID_REAGENT_SPELLS[class]
	if #families == 0 then return {}, "No reagents in supported raid spell families" end
	if not C_SpellBook or not C_SpellBook.IsSpellKnown then return {}, "Known spells unknown" end
	local ids, unknown = {}, false
	for _, ranks in ipairs(families) do
		for rank = #ranks, 1, -1 do
			local record = ranks[rank]
			local read, known = pcall(C_SpellBook.IsSpellKnown, record[1])
			if not read or not public(known) or type(known) ~= "boolean" then
				unknown = true
				break
			elseif known then
				ids[record[2]] = true
				break
			end
		end
	end
	return ids, unknown and "Some known spells unknown" or "Known spell reagents"
end
