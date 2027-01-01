local _, ns = ...

-- Every rank below was checked against the Forever spell tooltip; see docs/raid-buffs.md.
ns.RAID_BUFF_GOALS = {
	{ key = "fortitude", name = "Power Word: Fortitude", class = "PRIEST",
		spells = { 1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564 } },
	{ key = "mark", name = "Mark of the Wild", class = "DRUID",
		spells = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850 } },
	{ key = "intellect", name = "Arcane Intellect", class = "MAGE", mana = true,
		spells = { 1459, 1460, 1461, 10156, 10157, 23028 } },
	{ key = "spirit", name = "Divine Spirit", class = "PRIEST", mana = true,
		spells = { 14752, 14818, 14819, 27841, 27681 } },
	{ key = "kings", name = "Blessing of Kings", class = "PALADIN", profile = "TANK",
		spells = { 20217, 25898 } },
	{ key = "might", name = "Blessing of Might", class = "PALADIN", profile = "MELEE",
		spells = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916 } },
	{ key = "wisdom", name = "Blessing of Wisdom", class = "PALADIN", mana = true,
		spells = { 19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918 } },
}
