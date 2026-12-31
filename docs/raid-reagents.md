# Current-class raid reagents

Raid Consumables shows inventory-only reagent rows after the consumable
categories within each hover section. Primary reagents appear
in **My consumables**; Secondary reagents stay in **Other consumables** and Off
reagents are hidden. Off controls remain visible in settings for reenabling.
These are **not selected buff goals** and never enable tracking,
change the buff percentage, arm an item, or cast/craft anything. An explicitly
preserved Primary or Secondary reagent remains visible even after a class or rank change.
Otherwise only the current player's verified known-spell families appear.
Discovery alone does not show another class's or an obsolete rank's reagent.
The existing Raid Consumables tab contains their native three-state controls.

`UnitClass("player")` supplies the class filename on every readiness read.
`C_SpellBook.IsSpellKnown(spellID)` queries the player (default spell bank).
Exact ranks are checked highest first; the first public boolean true wins.
An error, restricted value, missing API or nonboolean at a higher rank stops
that family rather than guessing a lower rank. No class, level, spec or saved
profile inference substitutes for knowledge. `reagentStatus` on the readiness
model identifies unknown class/knowledge; unknown families produce no automatic
rows. Explicit saved selections still show their inventory.

Complete transactional bag and accessible character-bank scans include every
verified reagent, even without a consumable or reagent selection. Actual
discovery, counts and timestamps reuse character `raidConsumables.discovered`
and `raidConsumables.cache`; no separate cache or format migration. Known
absence in a complete scan is zero. An unread bank or missing old-cache entry
stays unknown, not zero. Cached closed-bank counts remain usable.
Each reagent uses the same native icon, eighth-return item stack maximum,
independent bag/character-total colors and exact `X [Y]` renderer, where `X`
is carried inventory and `Y` is bags plus bank.
Neither item artwork nor maximum stacks are guessed from this catalogue.

## Primary Forever records

Verified **2026-12-30** at
`https://nether.wowhead.com/forever/tooltip/spell/<ID>` and
`https://nether.wowhead.com/forever/tooltip/item/<ID>`.
Each mapped spell explicitly names its required class and links the listed
item under **Reagents**. Rank lists below are low to high, based on the actual
required levels and spell effects, not numeric ID ordering.

| Class | Spell family / exact IDs | Reagent item IDs |
| --- | --- | --- |
| Druid | Gift of the Wild: 21849, 21850 | 17021 Wild Berries; 17026 Wild Thornroot |
| Druid | Rebirth: 20484, 20739, 20742, 20747, 20748 | 17034 Maple Seed; 17035 Stranglethorn Seed; 17036 Ashwood Seed; 17037 Hornbeam Seed; 17038 Ironwood Seed |
| Priest | Prayer of Fortitude: 21562, 21564 | 17028 Holy Candle; 17029 Sacred Candle |
| Priest | Prayer of Spirit: 27681; Prayer of Shadow Protection: 27683 | 17029 Sacred Candle |
| Paladin | Greater Blessing of Might: 25782, 25916; Wisdom: 25894, 25918; Kings: 25898 | 21177 Symbol of Kings |
| Paladin | Divine Intervention: 19752 | 17033 Symbol of Divinity |
| Mage | Arcane Brilliance: 23028 | 17020 Arcane Powder |
| Mage | Portal: 10059, 11416, 11419, 11417, 11418, 11420 | 17032 Rune of Portals |
| Mage | Teleport: 3561, 3562, 3563, 3565, 3566, 3567 | 17031 Rune of Teleportation |
| Warlock | Ritual of Summoning: 698; Create Soulstone: 693, 20752, 20755, 20756, 20757 | 6265 Soul Shard |
| Warlock | Ritual of Doom: 18540 | 16583 Demonic Figurine |
| Shaman | Reincarnation: 20608 | 17030 Ankh |
| Shaman | Water Breathing: 131; Water Walking: 546 | 17057 Shiny Fish Scales; 17058 Fish Oil |
| Rogue | Blind: 2094; Vanish: 1856, 1857 | 5530 Blinding Powder; 5140 Flash Powder |
| Warrior | Battle Shout 6673, Challenging Shout 1161, Intimidating Shout 5246 | No reagent in these verified utility records; no automatic rows |
| Hunter | Deterrence 19263, Feign Death 5384, Revive Pet 982, Freezing Trap 1499 | No reagent in these verified utility records; no automatic rows |

This is a bounded raid buff/resurrection/utility catalogue, not every spell,
poison, ammunition, pet food or crafting material. All nine classes have an
explicit scope; empty Warrior/Hunter mappings do not assert every possible
ability is reagent-free. Older assumed Greater Blessing IDs 25895, 25899 and
25890 and Ritual of Souls 29893 returned **Entity not found**; none is mapped
or replaced by a guessed modern/Classic record. Other unsupported families
need a verified Forever record before adding rows.

The primary item records corroborate the exact names. Displayed maxima include
20 for druid seeds/roots, 100 for Symbol of Kings, 5 for Ankh/Symbol of Divinity/
Demonic Figurine, and 10 for portal/teleport runes. Soul Shard's tooltip does
not publish a stack maximum: the runtime still requires actual native metadata
and colors unknown positive stock neutrally.

## Native API proof and acceptance gap

Pinned Blizzard generated contracts:
[SpellBookDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellBookDocumentation.lua)
documents `C_SpellBook.IsSpellKnown(spellID, spellBank = Player) -> bool`,
including temporarily granted spells. `IsSpellInSpellBook` may report unknown
override spells and is deliberately **not** used as proof of knowledge.
Unit and item/container contracts remain those cited in `raid-buffs.md` and
`raid-consumables.md`. Missing APIs fail closed.

Headless tests prove selection, inventory transactions, persistence, colors
and action isolation against these seams, not client implementation. Native
Forever acceptance must confirm exact highest-rank knowledge, runtime item
metadata, bank loading and texture rendering. Unlisted custom spell families
are an explicit catalogue gap, not inferred absent. No game files or saved
variables were written during this work.
