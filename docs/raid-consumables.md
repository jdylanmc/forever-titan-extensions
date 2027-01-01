# Doctor's Raid Consumables

Click-to-use is **off by default**, including existing character configurations.
Tracking and hover inventory remain independent of this flag. The **Left-click
uses consumables** checkbox calls `ns.SetRaidConsumableClickToUse(bool)`; the saved
character field and snapshot field are `clickToUse`. Turning it off
immediately disarms the secure target and cancels pending flask confirmation.

[Current-class raid reagents](raid-reagents.md) are additional inventory-only
readiness rows, never buff goals or consumption actions.

Independent Titan plugin **Doctor's Raid Consumables**, broker identity
`DoctorsRaidConsumables`. Configure and enable directly in the **Raid Consumables**
tab under `/dte`; off by default. Titan right-click opens this tab, not an item
context menu. Settings and inventory cache are **per character**
in `DoctorsTitanExtensionsCharacterDB.raidConsumables`.

Initial and reopened hover recheck carried inventory even while the plugin or
main tracker is off. Periodic secure-target tooltip redraws reuse that cache;
idle 0.2-second updates do not rescan bags.
`BAG_UPDATE`, `BAG_UPDATE_DELAYED` and item-data events refresh an open tooltip
on the existing next-frame update; there is no inventory polling timer.
The carried action scan uses Forever's `Enum.BagIndex.Backpack`, `Bag_1` through `Bag_4`
and `ReagentBag` (0–5), not character-bank tabs (6–14) or account-bank tabs
(15–23). The existing equipped-bag constant remains a fallback if the enum is
unavailable. An unloaded zero-slot backpack or partial item identity/stack data
does not authorize consumption. A never-read bank
remains `?`; opening an accessible character bank updates the bracketed total.
Displayed quantities come from native `C_Item.GetItemCount`, independently of
slot metadata and loaded item names. Readable items continue updating when
another item's metadata is incomplete. Unreadable current quantities show `?`,
not an old cached positive number or an assumed zero.

Character-bank reads follow the client's container contract: when
`Enum.BagIndex.Bank` exists, read that regular bank and its bank bags; otherwise
read purchased character-bank tabs. Never substitute an account-bank container.
When `C_Bank.ShouldUsePlayerBagsInBank()` explicitly reports the player-bag
layout, purchased but unequipped bank bags may have zero slots. They do not
invalidate the other character-bank containers. At least one purchased
container must have readable slots; an entirely unloaded bank retains its
previous cache without presenting it as live stock. Fixed-tab layouts still
require every purchased tab to load.
Regular bank bags follow `NUM_BAG_SLOTS + index`; explicit bank-bag enum entries
are a fallback when that native constant is unavailable.
Forever's `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` / `_HIDE` events track Banker,
CharacterBanker and AccountBanker interactions; unrelated interactions do not
change bank state. Every inventory refresh, including explicit tooltip hover,
checks native interaction state. A bank that becomes active after login or
reload is recognized even if no bank-open event arrives. A readable closed
interaction state invalidates live-bank readiness; unreadable interaction
queries retain the event-derived state. Idle tooltip ticks do not poll it.
Legacy `BANKFRAME_OPENED` / `_CLOSED` remain supported.
`PLAYERBANKSLOTS_CHANGED`, bank-bag and container updates
refresh the cache on the existing next-frame update, including deposits while
tracking is off. Closed-bank events retain the last-known quantities across
reload. Aura updates and idle hover ticks do not rescan the bank.

After validating the character-bank container layout, bank quantities come
directly from `C_Item.GetItemCount(id, true, false, false, false)` minus native
`C_Item.GetItemCount(id, false, false, false, false)`. Uses, reagent-bank and
account-bank counts are excluded. Readable stacks establish a minimum quantity,
not an exact total: native 30 with partial slot evidence 20 remains valid, but
native 20 with readable stacks totaling 30 is a contradiction. Incomplete slot
metadata cannot pin a quantity to an old cached value. A zero also requires
complete slot evidence, so an unreadable bank cannot appear empty. Restricted, invalid or
contradictory native quantities show `?` while the bank is open; the historical
cache is preserved separately. With the bank closed, `~` marks last-seen bank
stock and bracketed totals. Reopen the bank to verify them. Bank-only stock
never authorizes consumption. No speculative variant or name pooling is used.

Container identities, slot records and bag events are verified against
the [Forever native container API](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua)
and [bag enum](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/BagIndexConstantsDocumentation.lua).
The public Forever enum describes character-bank tabs, while the
[Classic enum](https://github.com/Gethe/wow-ui-source/blob/ed79d945e8ae1d939ff3823170436f665a317092/Interface/AddOns/Blizzard_APIDocumentationGenerated/BagIndexConstantsDocumentation.lua)
exposes `Bank = -1`. Container selection uses the runtime enum, not an assumed
client layout. The native character-total arguments are documented in the
[Forever item API](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua).
The [Forever bank frame](https://github.com/Ketho/wow-ui-source-forever/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/BankFrame.lua)
uses purchased tab IDs and sums their container slots in the player-bag layout;
it does not require each purchased bank bag to contain slots.
The [native interaction controller](https://github.com/Ketho/wow-ui-source-forever/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua)
dispatches bank visibility through interaction-manager events. The
[shared bank frame](https://github.com/Ketho/wow-ui-source-forever/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/BankFrameTemplates.lua)
registers all three bank interaction types.
Rumsey Rum Black Label uses verified item **21151**, maximum stack **10**.
No additional account-bound Rumsey item ID has been verified; no name-based
pooling or speculative variant IDs are added.

**Lesser Mana Oil (20747)** is a separate curated inventory-only weapon row
and a Secondary healer-profile option, including Druid / Shaman Restoration.
Its [Forever item tooltip](https://nether.wowhead.com/forever/tooltip/item/20747)
and [use effect 25120](https://nether.wowhead.com/forever/tooltip/spell/25120)
verify +10 mana every 5 seconds and up to +20 healing, applied to a weapon for
30 minutes. Five **charges** are not five carried items: stock and colors use
native stack counts and the loaded item maximum stack, not remaining charges.
It has its own icon and bags / [character total] cells, never pooled with
Brilliant Mana Oil; it adds no player-aura goal or automatic use.

## Configure

- Choose **Primary**, **Secondary** or **Off** in each item's native dropdown.
  Primary appears above the hover divider and affects compatible readiness
  goals and existing optional click-to-use. Secondary appears below, inventory
  only. Off is hidden from hover and excluded from goals/actions. All choices
  remain in settings, including Off, so they can be reenabled.
  The tab's native scroll frame contains item states, counts and class/spec
  controls. Changing states never enables the plugin or consumption.
- Initial choices are curated from the [Skycoach list](https://skycoach.gg/blog/wow-forever/articles/best-consumables),
  not the full restorative-food catalog. The commercial guide supplies names
  and role recommendations, not verified IDs or authoritative mechanics.
  Known supported bag items become additional visible choices after a complete
  successful bag scan. New discoveries default to Secondary; discovery never
  overrides explicit Off. Choices persist across depletion, events and reload.
  Unknown bag items / loot
  are not added. Character-bank scans update counts, not discoveries.
- Flask, food and alcohol are independent slots. **Any Primary alternative**
  satisfies its slot. Only one flask goal exists; a flask and an elixir are
  not alternatives to one another.
- Verified elixir auras have separate goals. Conservative safety groups pause
  every overlapping Primary elixir as **inventory only**, removing those goals
  from the percentage and automatic choices. E.g. Grizzly + Mongoose (crit),
  or Phalanx + Fortitude / Defense. Demote alternatives to resume.
  Non-overlapping Fortitude and Defense have separate goals. This is a product
  safeguard, **not a verified statement of Forever stacking**. Primary tooltips
  verify effects and aura IDs, but not the detailed elixir stacking matrix.
  No buff cancellation or speculative aura-name matching.
- Equivalent items with the same verified granted aura satisfy **one** goal.
  When a slot is missing, currently usable Primary carried non-flasks are chosen
  before flasks, then the lowest item ID within that preference. No Secondary or Off
  item is enabled or consumed. Hover priority does not change this click order.
- Potions, runes, utility, weapon items, Juju, Dragonbreath Chili, Wicked Smoothie
  and unverified/class-buff-overlapping effects are **inventory-only**.
  Weapon-slot enchant identities/application are not verified; there are no
  weapon goals, automatic weapon choices or guessed enchant IDs.

The visible catalog is curated plus discoveries and retained selections, not
every Forever consumable. Unsupported items are
not guessed or inferred from names, item levels, neighboring IDs or Classic.
Food choices reuse this addon's documented granted-aura mappings. Clam Linguine
and Soaring Pamplona use independently verified item use-spells already mapped
to the Stamina and Intellect Well Fed auras. Best Food / Best Water and Smart
Food Buffs catalogs, choices and macros are unchanged.
No class-buff requests or announcements are included.

### Existing settings

Long hover lists use screen-height-bounded pages. Scroll the mousewheel while
remaining over the Titan entry to see every Primary and Secondary row in order.
Continuation pages retain the section heading and the Secondary divider; no
item state is removed or changed. Live redraws retain the page, shrinking lists
clamp it, and leaving/reentering starts at page one. Native tooltip ownership,
column alignment and colors remain unchanged.

Previous selected items become Primary, including legacy foods hidden from the
curated base. Previously unselected visible items become Secondary. Enable,
explicit click-to-use off, preset, discoveries and inventory cache are retained.
`itemStates` stores explicit `PRIMARY`, `SECONDARY` and `OFF` choices;
`tracked` remains the Primary-only compatibility view for goals/actions.
Unsupported integer-ID selections remain inventory-only; no effect is inferred.
Old selected `alchemy` goals still migrate to their actual flask/elixir item.
Versioned checklists never reimport stale old goals. Explicit item states win
over stale tracking on login; Off cannot be reenabled by discovery or refresh.

### Class / spec presets

Choose class and spec, then **Review preset replacement...**. The confirmation
names the Primary core, Secondary optional/situational choices and evidence
limitations. **Replace item states** replaces the entire selection; Cancel
changes nothing. It never enables the plugin, removes discoveries or wipes
quantity caches or changes click-to-use. Core items become Primary; all other
entries become Secondary, including previously Off choices, as stated in the
confirmation. Existing legacy choices remain in settings after replacement.
Edits/combat invalidate pending confirmation. Edit any item state
afterward; a preset is not a continuously enforced profile.

All nine classes have explicit spec choices, including Fury vs Protection,
mage Arcane/Fire/Frost, warlock explicit Destruction Shadow/Fire builds and
druid Cat/Tank. These are role-based recommendations, **not fully optimal or
independently verified per-spec builds**. Hunter and rogue variants share their
role baseline; Arms/Fury share Strength recommendations. Demonology's school
is unverified, so school elixirs stay optional.

| Recommendation baseline | Core Primary | Examples left Secondary |
| --- | --- | --- |
| Strength melee | Grizzly, Steaming Stag Steak, Rumsey Rum | Mongoose, flask choice, damage potions, weapon items |
| Agility / Hunter | Mongoose, Grilled Squid, Rumsey Rum | Grizzly, Juju / Firewater, potions, weapon items |
| Tank | Titans, Phalanx, Savory Turtle Stew, Rumsey Rum | Fortitude / Defense **alternatives**, threat elixirs, Stoneshield |
| Healer | Distilled Wisdom, Greater Cleric's, Greater Mageblood, Sage's Tea, Rumsey Rum | Mana potions / runes / oils, Intellect or Spirit options |
| Caster | Supreme Power, Greater Arcane, Lobster Stew, Rumsey Rum | Food alternatives, oils, potions, Mageblood |

Shadow priest / explicit Shadow warlock add Shadow Power to core; Elemental /
Balance add Nature Power. Fire (+10) and Frost (+15) elixirs remain optional;
21546 is **Holy**, not Fire. Retribution leaves Supreme Power vs Titans to the
user. Natural flasks are always situational / Secondary: +30 Stamina everywhere,
extra bonus only in Mount Hyjal, Hyjal Summit and Barrow Deeps, not Onyxia.
Natural Swiftness uses spell **1293743**, whose tooltip name is misleading.

Intellect / Spirit elixirs (including Cunning, Owl and Sages) remain inventory-only.
The hover classification below does not add aura goals or automatic use. Unknown Juju auras,
Chili's questionable player aura and Smoothie's unknown Well Fed aura never
produce false missing goals or automatic consumption. Blasted Lands items and
weapon oils/stones remain inventory-only pending stacking/enchant verification.
No nonexistent **Superior Wizard Oil** entry: **Wizard Oil (20750)** is a
separately verified item, not a guessed alias.

Verified account-bound Grilled Squid (287974), Free Action Potion (287976) and
Elemental Sharpening Stone (287980) are discovery-only extras. Copies have the
same primary use-spells/effects as 13928 / 5634 / 18262. Grilled Squid shares
one aura goal; all item quantities remain separate, and only Primary IDs can
be consumed. Copies are not automatically made Primary by a preset.

## Percentage and inventory

The percentage is `floor(active configured goals / configured goals * 100)`.
No active goals gives **0%**; all active gives **100%**. Out-of-stock or bank-only
goals remain in the denominator. No goals gives **No goals**, not 100%.
Any unreadable/restricted selected alternative gives **Aura unknown**, not a
false missing buff or a guessed percentage, even when another selected
alternative is active. Unknown auras disable consumption. Permanent readable
auras count as active when every selected alternative is readable.
Expiry is checked against the native expiration time, not a local timer.

Hover is a stock check, including while the plugin is **disabled** or with no Primary items.
**My consumables** contains only Primary items,
including choices from a confirmed preset replacement. **Other consumables**
contains Secondary curated, discovered and class/spec readiness
items, including **Mongoose (13452)** and **Grizzly (250351)** for
Restoration unless manually changed. Off items do not appear in hover.
Current-class reagents use the same states, but always remain inventory-only.
No automatic recommendations appear above the
divider. An empty selection keeps the My consumables heading with no rows.
State changes immediately redraw an open hover without changing counts,
other choices, enable or click-to-use. Demoting a Primary removes its goal
and immediately invalidates its secure action or pending flask confirmation.
Native specialization names
select the profile; Feral uses the native tank/damage role. Unread specialization
can use an explicitly saved same-class profile;
otherwise retained selections, curated items and discoveries appear. Destruction shows school options
unless an explicit matching school profile was saved.

Hover shows its title, **My consumables** / **Other consumables** headings,
a separate native frame divider and
**one line** per consumable, with three columns:
**[item icon] Item name**, **X**, and **[Y]**, where `X` is carried inventory (bags)
and `Y` is the character total (bags plus bank). Bank is not shown separately.
Three independently anchored columns align item names on the left, bag counts
on the right, and bracketed totals on the right. Column widths use the widest
cell in each column, not spaces or tabs. The native tooltip retains its owner,
background, font scale and screen clamp. Row frames are reused on refresh and
hidden when the tooltip clears or hides. Names do not wrap into count columns;
on narrow screens, the name column is bounded and native single-line truncation
keeps the full item name in the readiness model.
Each name has an inline native item icon, using the native icon lookup or cached
item artwork; unavailable artwork uses the existing question-mark icon.
No count-column headers, item tags, profile summary or footer appear.
Each canonical item appears once across both sections. Either Primary rune
puts the single combined **Runes** row above the divider; otherwise either
Secondary rune puts it below. Both Off hides it. Counts still include both
physical items. Other equivalent rows follow the highest state of visible
choices; an undiscovered equivalent cannot revive an Off row.
Primary legacy or unsupported selections stay above too.
Class-buff overlap metadata does not determine section membership.
This is a read-only display partition: it never changes item states,
deletes or consumes an item, and never changes with group composition.

**Elixir of Greater Intellect (9179)** stays in **My consumables** when Primary,
even without a mage; Secondary puts it below and Off hides it. Its
[Forever item tooltip](https://nether.wowhead.com/forever/tooltip/item/9179)
gives only +25 Intellect for one hour; the
[Arcane Intellect tooltip (10157)](https://nether.wowhead.com/forever/tooltip/spell/10157)
gives +31 Intellect for one hour. These primary records verify the full bonuses;
the user explicitly confirms their non-stacking relationship. Tooltips alone
do not establish a general stacking rule.

No other catalog record currently has confirmed full-bonus non-stacking
evidence. **Elixir of Greater Spirit (250347)** gives
[only +18 Spirit](https://nether.wowhead.com/forever/tooltip/item/250347), and
[Divine Spirit (27841)](https://nether.wowhead.com/forever/tooltip/spell/27841)
gives +40 Spirit, but matching stats alone do not verify non-stacking. Greater
Spirit follows the same item-state partition, not a non-stacking claim.
**Elixir of Sages (250338)** gives
[+25 Spirit and +2% critical hit chance](https://nether.wowhead.com/forever/tooltip/item/250338);
its extra bonus may remain useful. Sages, Owl, Cunning and other unknown or
partial overlaps follow explicit selection like every other item, not a label
of full redundancy. Their existing inventory-only goal/action policy is
unchanged; the `safety` stat tags are not compatibility evidence.

The single `RAID_ENDGAME_ELIXIRS` display set uses existing curated guide records:
Phalanx, Greater Fortitude, Greater Defense, Grizzly, Mongoose, Cunning, Winterfall
Firewater, Greater Arcane, Owl, Sages, Greater Cleric's, Greater Mageblood, Wicked
Regeneration, Shadow / Nature / Frost / Fire / Holy Power and Gift of Arthas.
Existing Juju and Distilled Firewater rows follow the item-state partition.
The hover does not add the full low-level food catalog and does not
modify role preset replacements, goals, item states or automatic actions.

[Mongoose's primary tooltip](https://nether.wowhead.com/forever/tooltip/item/13452)
verifies +25 Agility and +2% critical hit chance;
[Grizzly's primary tooltip](https://nether.wowhead.com/forever/tooltip/item/250351)
verifies +25 Strength and +2% critical hit chance. Existing weaker
[Greater Agility (9187)](https://nether.wowhead.com/forever/tooltip/item/9187) and
[Greater Strength (9206)](https://nether.wowhead.com/forever/tooltip/item/9206)
provide +25 of their stat without that extra bonus. They are retained as
inventory-only supported legacy selections, not recommended or automatically
made Primary. Primary weaker elixirs appear in **My consumables**; Secondary
puts them below and Off hides them. Their settings controls remain available.

Within each section, priority is
flasks, elixirs, food, alcohol, potions, runes, utility, then weapon oils/stones.
Within a category, the preset's core/optional/situational order wins, followed
by stable item name and ID. This is a role baseline, not a claim that expensive
flasks are universally optimal.
Explicitly selected supported extras are retained, not new
recommendations, including legacy inventory-only selections. The existing
model accepts those selections; hover does not invent class restrictions or
infer incompatibility from another role's recommendation list.
Verified account-bound copies share one row and their physical stacks are
summed once. Other foods sharing an aura are not combined into one stock count.
Dark Rune (20520) and Demonic Rune (12662) instead share one **Runes** row
at the existing rune priority and earliest applicable preset position.
Unless both are Off, both items' carried and character-bank
stock count once, irrespective of binding or which item is Primary. The existing
scanner already caches both catalog items without selecting either. No verified
account-bound rune copies exist in this catalog. The row uses Demonic Rune's
native icon with the existing artwork fallback; individual item settings and
inventory-only behavior are unchanged.

Known counts, including cached facts, appear as numbers without `~`.
Unread counts remain `?`: an unread bank shows `X [?]`,
not a false zero or a partial total.
Bags and bracketed character totals are colored independently against the item's
native maximum stack size (`C_Item.GetItemInfo`, eighth return). The name and
bracketed total use the same scale based on the combined total. The icon stays outside color
markup; one count's color cannot override another.
Zero is red; positive stock below 20% is orange, 20–<40% dark yellow,
40–<60% yellow, 60–<100% chartreuse, 100–<200% green, and 200% or more
bright light teal (RGB 0.35, 1, 1; `#59ffff`).
Unknown quantities and positive quantities with unread/invalid maximum stack
size stay neutral. Stack size is never guessed; size 1 is valid.
Both rune [primary](https://nether.wowhead.com/forever/tooltip/item/20520)
[tooltips](https://nether.wowhead.com/forever/tooltip/item/12662) report a maximum
stack of 20 (verified 2026-12-30). The combined row still reads native stack
metadata for both represented types, rather than hardcoding that value. If
their maxima differ, the largest is the conservative group threshold; any
unread maximum leaves positive stock neutral. An unread count for either rune
type makes that combined count unknown, including the bracketed total when
either bank entry is unread.
No legend, status, missing, bank-only or selection tags are added.
No shopping quantity or minimum-stock threshold is assumed.
Counts reflect quantities, not usability. Bags update on inventory, lock,
cooldown, item-data and level events even while off; an open hover updates too.
Cached bags remain informational if a read fails or combat prevents a refresh.
Old missing cache entries remain unknown until a complete successful scan.

Bank refresh requires `BANKFRAME_OPENED`, `C_Bank.CanUseBank(Character)` and
complete purchased character-bank tab metadata with loaded slots. It uses
the actual returned tab IDs, not guessed bank bag offsets. Account/guild banks,
mail and auctions are excluded. Closed, inaccessible or partially loaded
bank reads retain the last successful bank cache and timestamp. No unavailable
zero replaces unseen contents. Zero purchased tabs or zero loaded tab slots
remain unknown/incomplete rather than claiming an empty bank.
Item identities and stack counts must be readable throughout a scan; failed
scans do not partially overwrite the prior cache.

## Click safety

Only an actual currently carried, unlocked, loaded, level-appropriate usable
item with readable ready cooldown can be selected. Saved bank/bag counts
**never** grant an action. A Titan left-click selects one missing configured
goal outside combat; no utility/potion automation, chain, retry, spell casting,
macro edits, binding changes or alterations to Best Food/Water choices.

Non-flasks use this addon's established independent secure-overlay approach.
A flask click only opens a confirmation; it cannot consume. **Consume this
flask** is itself a `SecureActionButtonTemplate` item button, dispatching on
its own actual left-button-up click. Native `OnClick` is preserved, never
invoked programmatically. Cancel spends nothing. Each flask requires a new
confirmation. The confirmation cannot consume a substitute item.

Both targets recheck current bags, count, item/slot identity, chosen goal,
configuration revision, aura, usability/cooldown and Titan geometry before
native dispatch. Changed selection fails closed. PostClick clears the action;
the confirmation also closes. A secure visibility driver hides the layer in
combat; no protected creation, attribute or geometry changes occur in combat.
Combat entry/exit invalidates confirmation and requires a fresh click.
Hidden/missing/moved/overlapping known Titan entries disable consumption.
Other broker displays offer status/settings only.

## Verified data and APIs

Rechecked **2026-12-29**. Public data/API evidence, **not native game execution**.
Blizzard UI mirror `Gethe/wow-ui-source` Forever revision
`2b3f09328bec9bc7ccc08aa3a15090d0307d86ac`:

- [Container documentation](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua):
  slot identity, info, quantity, locked state, cooldown and `HasContainerItem`.
- [Bank documentation](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/BankDocumentation.lua)
  and [Camelot bank UI](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/BankFrame.lua):
  purchased tab data, `ID`, purchased count and character-bank access.
- [Aura documentation](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua)
  and [secrecy APIs](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicateAPIDocumentation.lua):
  `GetPlayerAuraBySpellID` and `ShouldSpellAuraBeSecret`.
  [RequiresNonSecretAura](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicatesDocumentation.lua)
  can return **nothing** for restricted auras. A nil aura alone is insufficient:
  the secrecy query must explicitly return false first. Missing secrecy API
  means unknown and disables action.
- [Menu implementation](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_Menu/Menu.lua)
  and [menu guide](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_Menu/11_0_0_MenuImplementationGuide.lua):
  root `SetScrollMode(maxScrollExtent)` accepts a numeric height. When children
  exceed that height, the native menu places all entries in its scroll data
  provider and provides a scrollbar. Context-menu roots clamp to the screen.
- [Secure templates](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_FrameXML/SecureTemplates.lua)
  and [template XML](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_FrameXML/SecureTemplates.xml):
  native item action parses bag/slot via `SecureCmdItemParse` and dispatches
  `SecureCmdUseItem`; confirmation inherits this action, not an insecure callback.
  Mirror code was read for API contracts, not copied.

Live Forever tooltip evidence:

| Item | Verified granted aura | Sources |
| --- | --- | --- |
| Flask of the Titans (13510) | 17626 | [item](https://nether.wowhead.com/forever/tooltip/item/13510), [buff](https://nether.wowhead.com/forever/tooltip/spell/17626) |
| Flask of Distilled Wisdom (13511) | 17627 | [item](https://nether.wowhead.com/forever/tooltip/item/13511), [buff](https://nether.wowhead.com/forever/tooltip/spell/17627) |
| Flask of Supreme Power (13512) | 17628 | [item](https://nether.wowhead.com/forever/tooltip/item/13512), [buff](https://nether.wowhead.com/forever/tooltip/spell/17628) |
| Flask of Chromatic Resistance (13513) | 17629 | [item](https://nether.wowhead.com/forever/tooltip/item/13513), [buff](https://nether.wowhead.com/forever/tooltip/spell/17629) |
| Elixir of the Mongoose (13452) | 17538 | [item](https://nether.wowhead.com/forever/tooltip/item/13452), [buff](https://nether.wowhead.com/forever/tooltip/spell/17538) |
| Rumsey Rum Black Label (21151) | 25804 | [item](https://nether.wowhead.com/forever/tooltip/item/21151), [buff](https://nether.wowhead.com/forever/tooltip/spell/25804) |
| Major Mana Potion (13444) | Inventory only | [item](https://nether.wowhead.com/forever/tooltip/item/13444) |
| Dense Sharpening Stone (12404) | Inventory only; no verified slot enchant mapping | [item](https://nether.wowhead.com/forever/tooltip/item/12404) |
| Demonic Rune (12662) | Inventory only; restores mana at life cost | [item](https://nether.wowhead.com/forever/tooltip/item/12662) |
| Arcane Powder (17020) | Inventory only; reagent, not an automatic buff | [item](https://nether.wowhead.com/forever/tooltip/item/17020) |
| Supported foods | Existing reviewed granted auras | [Food source chains](food-buffs.md#verified-grant-chains) |

Additional data comes from [primary item tooltips](https://nether.wowhead.com/forever/tooltip/item/250351)
and [primary spell/buff tooltips](https://nether.wowhead.com/forever/tooltip/spell/1250986).
Replace the trailing ID with the catalog's item or aura ID to inspect each
record. The [editorial stacking guide](https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide)
informs conservative exclusions only; it is not primary proof.

| Additional effect | Item → verified player aura |
| --- | --- |
| Natural Accuracy / Aggression / Precision / Swiftness | 274273–274276 → 1293740–1293743 |
| Phalanx / Greater Fortitude / Greater Defense | 250329 → 1250920; 250335 → 1250931; 13445 → 11348 |
| Grizzly / Greater Arcane / Cleric's / Mageblood | 250351 → 1250986; 13454 → 17539; 250333 → 1250926; 250341 → 1250948 |
| Shadow / Nature / Frost / Fire / Holy Power | 9264 → 11474; 250343 → 1250972; 17708 → 21920; 6373 → 7844; 21546 → 1310077 |
| Clam Linguine / Soaring Pamplona | 250081 use 1248398 → 1248406; 250066 use 1248400 → 1248421 |
| Account-bound copies, independently rechecked | [287974](https://nether.wowhead.com/forever/tooltip/item/287974) use 1249522; [287976](https://nether.wowhead.com/forever/tooltip/item/287976) use 6615; [287980](https://nether.wowhead.com/forever/tooltip/item/287980) use 22756 |

Flask item text explicitly says one flask at a time. Food, alcohol, disjoint
elixirs and class-buff stacking combinations still need live acceptance for
the selected character. Equivalence means identical verified aura identity,
not equal potency; the aura cannot identify which food supplied it. A non-Primary
active buff does not satisfy a slot. No buff cancellation API is called.
Season of Discovery-only duplicates 223913 / 223912 are excluded.

## Verification and manual acceptance

Headless Busted tests cover cache persistence, unseen bank/partial data,
equivalent goals, denominator, unknown auras, tooltips, native callback
preservation, one action per click, per-flask confirmation and invalidation.
Mocks **cannot establish secure execution, taint freedom or game compatibility**.

Before calling this ready in game, independently review and install the
integrated candidate. Then:

1. Right-click the Raid Consumables Titan entry: its dedicated tab opens.
   Choose Primary / Secondary / Off directly; inspect native scrolling and counts.
   Confirm Primary above the divider, Secondary below, and Off hidden but still
   editable in settings after reload. Confirm discovery does not override Off;
   unknown loot is absent. Check retained legacy choices can be demoted or hidden.
2. Confirm 0%, partial percentage and 100% with actual aura gains/expiry.
3. Confirm bank-only goals count but cannot consume; open/close/reload the bank
   and inspect known quantities and `?` for unread counts. While off with no selections,
   verify the current class/spec stock rows still appear, one line per item.
   Check `Item name    X [Y]` alignment, zero counts, no tags/prose, no wrapping/overlap and
   tooltip height at your UI scale; bag changes should refresh an open hover.
4. Click a flask: no consumption until the separate confirmation click.
   Cancel, change counts/slot/settings, enter combat, and confirm nothing is spent.
5. Verify each non-flask click spends at most one item; combat blocks all actions.
6. Check native errors/taint logs and unchanged Best Food/Water, other plugins,
   user macros, key bindings and native item choice.
7. Preview class/spec presets, Cancel (no changes), then confirm replacement.
   Only core is Primary, other entries (including Off) are Secondary,
   and enable / click-to-use are unchanged; all choices remain editable.
   Test live layout / scroll / hitboxes at your UI scale.
8. Independently verify real elixir aura IDs and stacking with a flask, food,
   alcohol and raid class buffs. Do not interpret safety-group labels as proven
   mechanics. Confirm overlapping choices have inventory counts but no auto
   goals, and unsupported effects never trigger spending. Verify the account-
   bound copy's aura in game. Resolve Juju / Chili / Smoothie / weapon identity
   gaps before adding automatic handling.

No installation or game-client validation is part of this worker's candidate.
