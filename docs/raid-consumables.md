# Doctor's Raid Consumables

Independent Titan plugin **Doctor's Raid Consumables**, broker identity
`DoctorsRaidConsumables`. Enable in its right-click menu or the named section
under `/dte`; off by default. Settings and inventory cache are **per character**
in `DoctorsTitanExtensionsCharacterDB.raidConsumables`.

## Configure

- Open **My Raid Consumables** and check each item you want to track. One flat
  checklist controls both inventory and automatic buff goals; uncheck any item
  to remove it from both. The independent character enable switch is unchanged.
  Blizzard's native scroll menu keeps every item in that list, bounded to
  400 UI units or 60% of the screen's UI height, whichever is smaller.
- Checked persistent buffs form at most three compatible slots: alchemy, food
  and alcohol. **Any checked alternative** satisfies its slot. Multiple flasks
  or a flask and an elixir never demand simultaneous incompatible effects or
  increase the denominator. All checked items remain inventory-tracked.
- Equivalent items with the same verified granted aura satisfy **one** goal.
  When a slot is missing, currently usable checked carried non-flasks are chosen
  before flasks, then the lowest item ID within that preference. No unchecked
  item is enabled or consumed. The tooltip states this choice order.
- Potions, runes, utility and Dense Sharpening Stone are **inventory-only**.
  Weapon-slot enchant identities/application are not verified; there are no
  weapon goals, automatic weapon choices or guessed enchant IDs.

The catalogue is bounded, not every Forever consumable. Unsupported items are
not guessed or inferred from names, item levels, neighboring IDs or Classic.
Food choices reuse this addon's documented granted-aura catalogue unchanged.
No class-buff requests or announcements are included.

### Existing settings

The one-time checklist migration retains all valid previously tracked items
and explicitly selected valid goal items, plus the enable flag and inventory
cache. Old independent goal controls are removed. A previously inventory-tracked
persistent buff now contributes to its automatic slot; inventory-only items
still contribute counts only. Checked alternatives are never silently discarded.
The versioned migration cannot re-enable an unchecked legacy goal after reload.

## Percentage and inventory

The percentage is `floor(active configured goals / configured goals * 100)`.
No active goals gives **0%**; all active gives **100%**. Out-of-stock or bank-only
goals remain in the denominator. No goals gives **No goals**, not 100%.
Any unreadable/restricted selected alternative gives **Aura unknown**, not a
false missing buff or a guessed percentage, even when another selected
alternative is active. Unknown auras disable consumption. Permanent readable
auras count as active when every selected alternative is readable.
Expiry is checked against the native expiration time, not a local timer.

Hover lists each tracked item by group with **bags / character bank / total**.
Unknown counts and incomplete totals are `?`. Counts reflect quantities,
not usability. Cache timestamps are Unix seconds of the last successful read.
Bags update on inventory, lock, cooldown, item-data and level events. Cached
bags remain informational if a read fails or combat prevents a refresh.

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

Rechecked **2026-12-28**. Public data/API evidence, **not native game execution**.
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

Flask item and buff text explicitly says one flask at a time. The alchemy
slot further restricts all supported flasks/elixirs to a single alternative goal;
this is conservative product behavior, not a claim about all game stacking.
Food and alcohol stacking combinations need live acceptance for the selected
character. Equivalence means identical verified aura identity, not equal
potency; the aura cannot identify which food originally supplied it. A newly
checked alchemy alternative is only actionable while no checked alchemy buff
is active, and flasks always require explicit confirmation. An unchecked active
buff does not satisfy a slot. No buff cancellation API is called.

## Verification and manual acceptance

Headless Busted tests cover cache persistence, unseen bank/partial data,
equivalent goals, denominator, unknown auras, tooltips, native callback
preservation, one action per click, per-flask confirmation and invalidation.
Mocks **cannot establish secure execution, taint freedom or game compatibility**.

Before calling this ready in game, independently review and install the
integrated candidate. Then:

1. Enable the fifth Titan entry and check known carried consumables in
   **My Raid Consumables**. Uncheck/recheck them and reload; no hidden selections.
2. Confirm 0%, partial percentage and 100% with actual aura gains/expiry.
3. Confirm bank-only goals count but cannot consume; open/close/reload the bank
   and inspect cached/unread labels and quantities.
4. Click a flask: no consumption until the separate confirmation click.
   Cancel, change counts/slot/settings, enter combat, and confirm nothing is spent.
5. Verify each non-flask click spends at most one item; combat blocks all actions.
6. Check native errors/taint logs and unchanged Best Food/Water, other plugins,
   user macros, key bindings and native item choice.

No installation or game-client validation is part of this worker's candidate.
