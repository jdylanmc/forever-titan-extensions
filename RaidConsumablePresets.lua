local _, ns = ...
ns.RAID_CONSUMABLE_PRESET_CLASSES = {
	{ key = "WARRIOR", label = "Warrior" }, { key = "PALADIN", label = "Paladin" },
	{ key = "HUNTER", label = "Hunter" }, { key = "ROGUE", label = "Rogue" },
	{ key = "PRIEST", label = "Priest" }, { key = "SHAMAN", label = "Shaman" },
	{ key = "MAGE", label = "Mage" }, { key = "WARLOCK", label = "Warlock" },
	{ key = "DRUID", label = "Druid" },
}
ns.RAID_CONSUMABLE_PRESETS = {}
local bases = {
	strength = { core = { 250351, 250071, 21151 },
		optional = { 250070, 20452, 13452, 12460, 12820, 12217, 13510, 250943, 13446 } },
	agility = { core = { 13452, 13928, 21151 },
		optional = { 250351, 12460, 12820, 12217, 250943, 13446, 18262 } },
	tank = { core = { 13510, 250329, 250068, 21151 },
		optional = { 250081, 250335, 13445, 12217, 13455, 13446 } },
	healer = { core = { 13511, 250333, 250341, 249870, 21151 },
		optional = { 13444, 250949, 20520, 12662, 13446, 20748, 20747, 20749, 250066 } },
	caster = { core = { 13512, 13454, 13933, 21151 },
		optional = { 13935, 13931, 250341, 250937, 13444, 20520, 12662, 20749, 20750 } },
}
local function copy(list)
	local result = {}
	for _, id in ipairs(list) do result[#result + 1] = id end
	return result
end
local function append(list, extra)
	for _, id in ipairs(extra or {}) do list[#list + 1] = id end
end
local function preset(class, spec, base, core, optional, note)
	local source = bases[base]
	local result = { key = class .. ":" .. spec, class = class, spec = spec,
		core = copy(source.core), optional = copy(source.optional),
		situational = { 274273, 274274, 274275, 274276, 13513, 13457, 13456, 13458, 13459 },
		note = note or "Role-based recommendation; no verified spec-specific optimum. Edit for gear and encounter." }
	append(result.core, core)
	append(result.optional, optional)
	ns.RAID_CONSUMABLE_PRESETS[#ns.RAID_CONSUMABLE_PRESETS + 1] = result
end
local melee = "Grizzly core; Mongoose optional. If both are Primary, overlapping elixir goals pause (stacking unverified)."
local tank = "Phalanx core. Fortitude / Defense are Secondary alternatives, not additions to Phalanx."
preset("WARRIOR", "Arms", "strength", nil, { 13442, 18262, 12404 }, melee)
preset("WARRIOR", "Fury", "strength", nil, { 13442, 18262, 12404 }, melee)
preset("WARRIOR", "Protection", "tank", nil, { 250351, 13442, 9088 }, tank)
preset("PALADIN", "Holy", "healer", nil, { 250337 }, "Owl optional; Intellect overlap with class buffs unverified.")
preset("PALADIN", "Protection", "tank", nil, { 13454, 13444, 20749, 3824, 3829 }, tank)
preset("PALADIN", "Retribution", "strength", nil, { 13512, 13454, 13444, 20749 },
	"Choose Supreme Power or Titans yourself; hybrid scaling and gear not assumed.")
for _, spec in ipairs({ "Beast Mastery", "Marksmanship", "Survival" }) do
	preset("HUNTER", spec, "agility", nil, { 13444 },
		"Hunter role baseline shared across specs; no verified spec-specific differences. Ranged enchants unsupported.")
end
for _, spec in ipairs({ "Assassination", "Combat", "Subtlety" }) do
	preset("ROGUE", spec, "agility", nil, { 7676 },
		"Agility role baseline shared across specs; no verified spec-specific differences. Weapon items inventory only.")
end
preset("PRIEST", "Discipline", "healer", nil, { 250338, 249876 },
	"Sages / Smoothie optional; Divine Spirit overlap and Smoothie aura need native verification.")
preset("PRIEST", "Holy", "healer", nil, { 250338, 249876 },
	"Sages / Smoothie optional; Divine Spirit overlap and Smoothie aura need native verification.")
preset("PRIEST", "Shadow", "caster", { 9264 }, nil, "Shadow Power recommended; school stacking still needs native verification.")
preset("SHAMAN", "Restoration", "healer")
preset("SHAMAN", "Enhancement", "strength", nil, { 13454, 13512, 13444, 20749, 3824, 3829 },
	"Strength role baseline; spell-power and weapon choices optional, not a verified hybrid optimum.")
preset("SHAMAN", "Elemental", "caster", { 250343 }, nil, "Nature Power recommended; mixed shock schools not assumed.")
preset("MAGE", "Arcane", "caster", nil, nil, "No verified Arcane-school elixir. Intellect alternatives not recommended with mage buffs.")
preset("MAGE", "Fire", "caster", nil, { 6373 }, "Fire Power only +10 fire, optional. Item 21546 is Holy, NOT Fire.")
preset("MAGE", "Frost", "caster", nil, { 17708 }, "Frost Power only +15 frost, optional.")
preset("WARLOCK", "Affliction", "caster", { 9264 }, { 5522 }, "Shadow baseline; weapon items inventory only.")
preset("WARLOCK", "Demonology", "caster", nil, { 9264, 6373, 5522 },
	"School mix unverified: Shadow / Fire elixirs OPTIONAL, not assumed from talent spec.")
preset("WARLOCK", "Destruction (Shadow)", "caster", { 9264 }, { 5522 }, "Explicit Shadow build recommendation, not automatic school detection.")
preset("WARLOCK", "Destruction (Fire)", "caster", nil, { 6373, 5522 }, "Explicit Fire build; Fire Power only +10 fire, optional.")
preset("DRUID", "Restoration", "healer")
preset("DRUID", "Balance", "caster", { 250343 }, nil, "Nature Power recommended; Arcane share / gear not assumed.")
preset("DRUID", "Feral (Cat)", "agility", nil, { 7676, 12404, 12643 },
	"Agility role baseline; physical and weapon options need native verification.")
preset("DRUID", "Feral (Tank)", "tank", nil, { 250351, 13442 }, tank)
