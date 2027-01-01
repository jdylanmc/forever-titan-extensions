local _, ns = ...
-- Forever primary tooltips, verified 2026-12-29; docs/raid-consumables.md.
ns.RAID_CONSUMABLE_GROUPS = {
	{ key = "flask", label = "Flasks" }, { key = "elixir", label = "Elixirs" },
	{ key = "potion", label = "Potions" }, { key = "food", label = "Food buffs" },
	{ key = "alcohol", label = "Alcohol buffs" }, { key = "weapon", label = "Weapon buffs" },
	{ key = "rune", label = "Runes" }, { key = "utility", label = "Utility" },
}
ns.RAID_CONSUMABLES = {
	[13510] = { name = "Flask of the Titans", group = "flask", goal = "flask", aura = 17626 },
	[13511] = { name = "Flask of Distilled Wisdom", group = "flask", goal = "flask", aura = 17627 },
	[13512] = { name = "Flask of Supreme Power", group = "flask", goal = "flask", aura = 17628 },
	[13513] = { name = "Flask of Chromatic Resistance", group = "flask", goal = "flask", aura = 17629 },
	[13452] = { name = "Elixir of the Mongoose", group = "elixir", aura = 17538 },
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
	{ key = "flask", label = "Flasks: one chosen effect" },
	{ key = "food", label = "Food: one chosen buff (equivalent foods count once)" },
	{ key = "alcohol", label = "Alcohol: one chosen buff" },
}

-- Known legacy foods stay supported, but are visible only if discovered or selected.
local function add(id, name, group, aura, safety)
	local item = ns.RAID_CONSUMABLES[id] or {}
	item.name, item.group, item.curated = name, group, true
	item.aura, item.safety = aura, safety
	if group == "flask" or group == "food" or group == "alcohol" then item.goal = group end
	if group == "elixir" and aura then item.goal = "elixir:" .. aura end
	if not aura then item.goal = nil; item.note = "Inventory only: no verified player aura / automatic use." end
	ns.RAID_CONSUMABLES[id] = item
end

for _, row in ipairs({
	{ 274273, "Flask of Natural Accuracy", 1293740 },
	{ 274274, "Flask of Natural Aggression", 1293741 },
	{ 274275, "Flask of Natural Precision", 1293742 },
	{ 274276, "Flask of Natural Swiftness", 1293743 },
}) do
	add(row[1], row[2], "flask", row[3])
	ns.RAID_CONSUMABLES[row[1]].note =
		"+30 Stamina; extra effect only in Mount Hyjal, Hyjal Summit and Barrow Deeps. Situational."
end

-- Safety exclusions are a conservative product policy, NOT verified game stacking rules.
for _, row in ipairs({
	{ 250329, "Elixir of the Phalanx", 1250920, { "health", "armor" } },
	{ 250335, "Elixir of Greater Fortitude", 1250931, { "health" } },
	{ 13445, "Elixir of Greater Defense", 11348, { "armor" } },
	{ 250351, "Elixir of the Grizzly", 1250986, { "strength", "crit" } },
	{ 13452, "Elixir of the Mongoose", 17538, { "agility", "crit" } },
	{ 250328, "Elixir of Cunning", 1250918, { "agility", "intellect" } },
	{ 12820, "Winterfall Firewater", 17038, { "attackPower" } },
	{ 13454, "Greater Arcane Elixir", 17539, { "spellPower" } },
	{ 250337, "Elixir of the Owl", 1250940, { "intellect", "crit" } },
	{ 250338, "Elixir of Sages", 1250941, { "spirit", "crit" } },
	{ 250333, "Greater Cleric's Elixir", 1250926, { "healing" } },
	{ 250341, "Greater Mageblood Elixir", 1250948, { "manaRegen" } },
	{ 250336, "Elixir of Wicked Regeneration", 1250932, { "healthRegen", "manaRegen" } },
	{ 9264, "Elixir of Shadow Power", 11474, { "shadow" } },
	{ 250343, "Elixir of Nature Power", 1250972, { "nature" } },
	{ 17708, "Elixir of Frost Power", 21920, { "frost" } },
	{ 6373, "Elixir of Fire Power", 7844, { "fire" } },
	{ 21546, "Elixir of Holy Power", 1310077, { "holy" } },
	{ 9088, "Gift of Arthas", 11371, { "enemyDamageTaken" } },
	{ 9179, "Elixir of Greater Intellect", 11396, { "intellect" } },
	{ 250347, "Elixir of Greater Spirit", 1250979, { "spirit" } },
}) do add(row[1], row[2], "elixir", row[3], row[4]) end
for _, id in ipairs({ 250328, 250337, 250338, 9179, 250347 }) do
	ns.RAID_CONSUMABLES[id].goal = nil
	ns.RAID_CONSUMABLES[id].note = "Inventory only: Intellect / Spirit overlap with class buffs not verified."
end
-- Full-bonus overlap only; safety stat tags do not establish class-buff compatibility.
ns.RAID_CONSUMABLES[9179].classBuffOverlap = {
	buff = "Arcane Intellect",
	reason = "Entire bonus is Intellect; non-stacking with Arcane Intellect confirmed by the user.",
	itemSource = "https://nether.wowhead.com/forever/tooltip/item/9179",
	buffSource = "https://nether.wowhead.com/forever/tooltip/spell/10157",
}
ns.RAID_CONSUMABLES[9179].note = "Inventory only: does not stack with Arcane Intellect."

-- Display baseline across classes, not a spec optimum or an automatic selection.
ns.RAID_ENDGAME_ELIXIRS = {}
for _, id in ipairs({
	250329, 250335, 13445, 250351, 13452, 250328, 12820, 13454,
	250337, 250338, 250333, 250341, 250336, 9264, 250343, 17708, 6373, 21546, 9088,
}) do
	ns.RAID_ENDGAME_ELIXIRS[id] = true
	ns.RAID_CONSUMABLES[id].endgame = true
end
-- Verified weaker legacy selections remain inventory-only, never recommended.
for _, row in ipairs({
	{ 9187, "Elixir of Greater Agility" }, { 9206, "Elixir of Greater Strength" },
}) do
	add(row[1], row[2], "elixir")
	ns.RAID_CONSUMABLES[row[1]].curated = false
end

for _, row in ipairs({
	{ 250071, "Steaming Stag Steak", 1248422 }, { 250070, "Bear Bruscitti", 1248422 },
	{ 20452, "Smoked Desert Dumplings", 1248422 }, { 13928, "Grilled Squid", 1249523 },
	{ 13933, "Lobster Stew", 1249520 }, { 13935, "Baked Salmon", 1249520 },
	{ 13931, "Nightfin Soup", 1249520 }, { 249870, "Sage's Tea", 1249927 },
	{ 249876, "Wicked Smoothie" }, { 250066, "Soaring Pamplona", 1248421 },
	{ 250067, "Bat Hachee", 1248421 }, { 250068, "Savory Turtle Stew", 1248406 },
	{ 250081, "Clam Linguine", 1248406 },
}) do add(row[1], row[2], "food", row[3]) end

for _, row in ipairs({
	{ 250943, "Major Frenzy Potion" }, { 250937, "Major Spellblasting Potion" },
	{ 250949, "Major Mender's Potion" }, { 13444, "Major Mana Potion" },
	{ 13446, "Major Healing Potion" }, { 18253, "Major Rejuvenation Potion" },
	{ 13442, "Mighty Rage Potion" }, { 13455, "Greater Stoneshield Potion" },
	{ 5634, "Free Action Potion" }, { 3387, "Limited Invulnerability Potion" },
	{ 13457, "Greater Fire Protection Potion" }, { 13456, "Greater Frost Protection Potion" },
	{ 13458, "Greater Nature Protection Potion" }, { 13459, "Greater Shadow Protection Potion" },
	{ 13460, "Greater Holy Protection Potion" }, { 13461, "Greater Arcane Protection Potion" },
	{ 13462, "Purification Potion" },
}) do add(row[1], row[2], "potion") end
for _, row in ipairs({
	{ 18262, "Elemental Sharpening Stone" }, { 12404, "Dense Sharpening Stone" },
	{ 12643, "Dense Weightstone" }, { 20749, "Brilliant Wizard Oil" },
	{ 20748, "Brilliant Mana Oil" }, { 20747, "Lesser Mana Oil" }, { 20750, "Wizard Oil" },
	{ 3824, "Shadow Oil" }, { 3829, "Frost Oil" }, { 5522, "Spellstone" },
}) do add(row[1], row[2], "weapon") end
for _, row in ipairs({ { 20520, "Dark Rune" }, { 12662, "Demonic Rune" } }) do
	add(row[1], row[2], "rune")
end
for _, row in ipairs({
	{ 12460, "Juju Might" }, { 12451, "Juju Power" }, { 12455, "Juju Ember" },
}) do
	add(row[1], row[2], "elixir")
	ns.RAID_CONSUMABLES[row[1]].raidUtility = true
end
ns.RAID_CONSUMABLES[12460].safety = { "attackPower" }
ns.RAID_CONSUMABLES[12451].safety = { "strength" }
for _, row in ipairs({
	{ 12217, "Dragonbreath Chili" }, { 7676, "Thistle Tea" },
	{ 10646, "Goblin Sapper Charge" }, { 15993, "Thorium Grenade" },
	{ 18641, "Dense Dynamite" }, { 14530, "Heavy Runecloth Bandage" },
	{ 19301, "Alterac Manna Biscuit" },
	{ 8410, "R.O.I.D.S." }, { 8412, "Ground Scorpok Assay" },
	{ 8411, "Lung Juice Cocktail" }, { 8423, "Cerebral Cortex Compound" },
	{ 8424, "Gizzard Gum" },
}) do add(row[1], row[2], "utility") end
add(21151, "Rumsey Rum Black Label", "alcohol", 25804)
for _, id in ipairs({ 13460, 13461, 8410, 8412, 8411, 8423, 8424 }) do
	ns.RAID_CONSUMABLES[id].curated = false
end
-- These extras have evidence but are not in the curated Skycoach list.
add(18284, "Kreeg's Stout Beatdown", "alcohol")
ns.RAID_CONSUMABLES[18284].curated = false
add(246948, "Distilled Firewater", "elixir", 17038, { "attackPower" })
ns.RAID_CONSUMABLES[246948].curated = false
ns.RAID_CONSUMABLES[246948].raidUtility = true
for _, id in ipairs({ 13510, 13511, 13512, 13513 }) do ns.RAID_CONSUMABLES[id].curated = true end

-- Same use spells AND effects verified independently for the account-bound copies.
for copy, original in pairs({ [287974] = 13928, [287976] = 5634, [287980] = 18262 }) do
	local source = ns.RAID_CONSUMABLES[original]
	add(copy, source.name .. " (account-bound)", source.group, source.aura, source.safety)
	ns.RAID_CONSUMABLES[copy].equivalent, ns.RAID_CONSUMABLES[copy].curated = original, false
end
