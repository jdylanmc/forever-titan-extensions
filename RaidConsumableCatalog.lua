local _, ns = ...
-- Live Forever item and buff tooltips, verified 2026-12-28; docs/raid-consumables.md.
ns.RAID_CONSUMABLE_GROUPS = {
	{ key = "flask", label = "Flasks" }, { key = "elixir", label = "Elixirs" },
	{ key = "potion", label = "Potions" }, { key = "food", label = "Food buffs" },
	{ key = "alcohol", label = "Alcohol buffs" }, { key = "weapon", label = "Weapon buffs" },
	{ key = "rune", label = "Runes" }, { key = "utility", label = "Utility" },
}
ns.RAID_CONSUMABLES = {
	[13510] = { name = "Flask of the Titans", group = "flask", goal = "alchemy", aura = 17626 },
	[13511] = { name = "Flask of Distilled Wisdom", group = "flask", goal = "alchemy", aura = 17627 },
	[13512] = { name = "Flask of Supreme Power", group = "flask", goal = "alchemy", aura = 17628 },
	[13513] = { name = "Flask of Chromatic Resistance", group = "flask", goal = "alchemy", aura = 17629 },
	[13452] = { name = "Elixir of the Mongoose", group = "elixir", goal = "alchemy", aura = 17538 },
	[13444] = { name = "Major Mana Potion", group = "potion" },
	[21151] = { name = "Rumsey Rum Black Label", group = "alcohol", goal = "alcohol", aura = 25804 },
	[12404] = { name = "Dense Sharpening Stone", group = "weapon",
		note = "Inventory only: weapon-slot enchant identity not verified." },
	[12662] = { name = "Demonic Rune", group = "rune" },
	[17020] = { name = "Arcane Powder", group = "utility" },
}
for id, aura in pairs(ns.FOOD_BUFFS) do
	ns.RAID_CONSUMABLES[id] = { name = "item:" .. id, group = "food", goal = "food", aura = aura }
end
ns.RAID_CONSUMABLE_GOALS = {
	{ key = "alchemy", label = "Alchemy: one flask OR one elixir" },
	{ key = "food", label = "Food: one chosen buff (equivalent foods count once)" },
	{ key = "alcohol", label = "Alcohol: one chosen buff" },
}
