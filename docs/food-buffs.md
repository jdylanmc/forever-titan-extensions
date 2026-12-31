# Smart Food Buffs: selection and source evidence

Right-click **Best Food** or **Best Water** → **Smart Food Buffs**. Each submenu
has its own enable checkbox (off by default) and one selected consumable.
Radio choices come only from currently carried, loaded, usable,
level-appropriate supported buff items. Best Food uses the restorative-food
catalogue; Best Water requires positive mana restoration or the verified
Sage's Tea drink identity. Combined items respect the existing combined-item
setting. Pure foods are not water. No restoration amount is invented for Tea.

With the option enabled, a successfully queried missing **chosen item's**
granted buff selects that item. An active matching buff selects normal best
restoration. Missing/ineligible/unusable items, unavailable inventory/item
data or unknown/restricted aura data select normal restoration with an
explicit tooltip reason. Unknown aura data is never called missing; if the
normal selection is itself a buff consumable, unknown aura data leaves no
safe consume action. Native cooldown/use failures never trigger another item.
An aura query is trusted only when `C_Secrets.ShouldSpellAuraBeSecret` returns
public `false` for that spell. Missing, erroring or unreadable secrecy queries
use the same per-spell unknown-status fallback, even when the aura query returns nil.

**`xN (Y) [m:ss xB]`** retains normal selected-item count `N` and total usable
normal restoration `Y`, adding chosen-buff bag count `B`. A readable missing
buff shows **`[No buff xB]`**; unreadable status shows **`[Unavailable xB]`**.
The icon and native item tooltip identify the actually selected consumable,
not necessarily the normal item counted by `N`. Tooltip gives both actual and
normal counts, matching-buff status and fallback reason. Timers use real aura
expiration, persist through depletion and expire without an aura event.

Choices persist account-wide when disabled or out of bags. Disabling each
option restores normal selection, text and clicks without changing the other.
This policy is **Titan clicks only**: every helper macro remains unchanged.
The standalone Food Buffs broker, overlay and settings entry are removed.
Its existing selection/prevention data remains saved for compatibility; the
first eligible legacy item seeds each new choice once, without enabling it.
Existing new settings win. Food/water broker and frame IDs preserve placement.

Only the chosen item's granted aura controls that entry. Unrelated active
buffs, eating/drinking, the use spell and shared experience bonus do not count.
Different foods can grant the same effect; aura identity cannot distinguish
which item originally granted that matching effect.

## Verified grant chains

Observed 2026-12-03. Public Forever tooltip responses establish item identity
and on-use spell; the published client spell-effect data establishes the
periodic grant. This is data evidence, not a native consumption observation.
Do not substitute Classic Era IDs, localized-name matching or cast events.

| Item | On-use spell | Granted effect |
| --- | --- | --- |
| [Sage's Tea, 249870](https://nether.wowhead.com/forever/tooltip/item/249870) | [Nutritious Drink, 1249925](https://db.icy-veins.com/wow-forever/spells/1249925) | Effect #2 periodically triggers **[Well Fed, 1249927](https://nether.wowhead.com/forever/tooltip/spell/1249927)** after 10 seconds, with 44 healing power |
| [Poached Sunscale Salmon, 13932](https://nether.wowhead.com/forever/tooltip/item/13932) | [Nutritious Food, 1249515](https://db.icy-veins.com/wow-forever/spells/1249515) | Effect #2 periodically triggers **[Well Fed, 1249519](https://nether.wowhead.com/forever/tooltip/spell/1249519)** after 10 seconds, with 40 attack power |

Both grant records describe a 15-minute aura. Runtime time comes from the
actual player's aura expiration, never a locally assumed 15-minute timer.
The bare granted spells describe base points of 1; the use spell's periodic
trigger supplies the stat value. The use spell is **not** the granted aura.
Both Wowhead buff tooltips also link `1243969`, the experience bonus; matching
that shared bonus alone would incorrectly treat other foods as selected.

The [reverse trigger list for 1249519](https://db.icy-veins.com/wow-forever/spells/1249519)
independently links `1249515`; the
[reverse list for 1249927](https://db.icy-veins.com/wow-forever/spells/1249927)
links `1249925`. Wowhead's full spell pages returned HTTP 403 (web fetch) /
empty HTTP 202 (direct request), so their full effect tables were not claimed
as read. Their public JSON tooltip endpoints worked. Icy Veins' published
Forever spell-effect records were read directly, including forward/reverse
links; no spell-number adjacency was used to infer a grant. Their displayed
restoration amounts differ from Wowhead's current tooltips; this feature
does not use those amounts.

### Supported catalogue

`FoodBuffCatalog.lua` covers the 78 buff-marked items in the existing
`docs/smart-consumables-catalogue.json`, plus Sage's Tea (79 items). This is
bounded support, not a claim to cover every Forever food. Only these IDs can
be added from inventory; unsupported foods never get guessed aura mappings.
Restoration's catalogue, settings, counts, ranking and macros remain unchanged.
Smart Food Buffs filters these mappings by the relevant restorative kind,
with the independently verified Sage's Tea drink exception.

For each item below, the on-use ID was read from
`https://nether.wowhead.com/forever/tooltip/item/<itemID>`.
Each linked granted-aura page lists the stated use spells under **Triggered
By** and describes the actual lasting aura:

| Granted aura / source | Verified use spells |
| --- | --- |
| [1248406: Stamina](https://db.icy-veins.com/wow-forever/spells/1248406) | 1248377, 1248381, 1248386, 1248390, 1248394, 1248398 |
| [1248420: Agility](https://db.icy-veins.com/wow-forever/spells/1248420) | 1248378, 1248382, 1248387, 1248391, 1248395, 1248399 |
| [1248421: Intellect](https://db.icy-veins.com/wow-forever/spells/1248421) | 1248379, 1248383, 1248388, 1248392, 1248396, 1248400 |
| [1248422: Strength](https://db.icy-veins.com/wow-forever/spells/1248422) | 1248380, 1248384, 1248389, 1248393, 1248397, 1248401 |
| [1249519: Attack power](https://db.icy-veins.com/wow-forever/spells/1249519) | 1249500, 1249503, 1249506, 1249509, 1249512, 1249515 |
| [1249520: Spell damage](https://db.icy-veins.com/wow-forever/spells/1249520) | 1249501, 1249504, 1249507, 1249510, 1249513, 1249516 |
| [1249521: Fishing](https://db.icy-veins.com/wow-forever/spells/1249521) | 1249502, 1249505, 1249508, 1249511, 1249514, 1249517 |
| [1249523: Critical strike](https://db.icy-veins.com/wow-forever/spells/1249523) | [1249522](https://db.icy-veins.com/wow-forever/spells/1249522) |
| [1249927: Healing](https://db.icy-veins.com/wow-forever/spells/1249927) | [1249925](https://db.icy-veins.com/wow-forever/spells/1249925) |
| [1319310: Armor](https://db.icy-veins.com/wow-forever/spells/1319310) | [1319311](https://db.icy-veins.com/wow-forever/spells/1319311) |
| [25661: Increased Stamina](https://db.icy-veins.com/wow-forever/spells/25661) | [25660](https://db.icy-veins.com/wow-forever/spells/25660) |

The last row is the lasting well-fed effect described by Dirge's Kickin'
Chimaerok Chops, although its actual aura name is **Increased Stamina**, not
Well Fed. It is included by verified food grant, not by English aura name.

| Use spell | Item IDs |
| --- | --- |
| 1248377 | 5472, 5474, 6888 |
| 1248378 | 2680 |
| 1248379 | 2682, 5477, 12224, 250079 |
| 1248380 | 2681, 2888, 6890 |
| 1248381 | 3663, 5479, 12213, 250080 |
| 1248382 | 2684, 3662 |
| 1248383 | 1082, 2683, 250077 |
| 1248384 | 3220, 3726 |
| 1248386 | 3665, 3666, 3729, 12214 |
| 1248387 | 3664, 3727, 12209 |
| 1248388 | 12210 |
| 1248389 | 5480 |
| 1248390 | 12215, 250078 |
| 1248391 | 3728, 13851, 20074 |
| 1248392 | 4457, 12216, 250073 |
| 1248393 | 250074, 274976 |
| 1248394 | 12218, 17222 |
| 1248395 | 12212, 18045 |
| 1248396 | 18254, 250076 |
| 1248398 | 250068 |
| 1248399 | 250069, 250072 |
| 1248400 | 250067, 250075 |
| 1248401 | 20452, 250070, 250071 |
| 1249500 | 6290 |
| 1249501 | 5095 |
| 1249503 | 787 |
| 1249504 | 21072 |
| 1249505 | 5476 |
| 1249506 | 4592 |
| 1249507 | 21217 |
| 1249508 | 4593 |
| 1249509 | 8364 |
| 1249510 | 274971 |
| 1249511 | 4594 |
| 1249512 | 13927 |
| 1249513 | 13931 |
| 1249514 | 8957, 13930 |
| 1249515 | 13932, 13934 |
| 1249516 | 13933, 13935 |
| 1249522 | 13928, 13929 |
| 1249925 | 249870 |
| 1319311 | 286152 |
| 25660 | 21023 |

## Native API and secure-click contract

Reviewed native source remains
[`Gethe/wow-ui-source@d9c22e32cb240afb82bb2ecefbb78ef935333f59`](https://github.com/Gethe/wow-ui-source/tree/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns):

- [`Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua`](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua)
  defines `C_UnitAuras.GetPlayerAuraBySpellID(spellID) -> AuraData?`,
  including the nonsecret-aura precondition, and `UNIT_AURA(unitTarget,
  updateInfo)`. This feature queries only deduplicated selected grant IDs.
- [`Blizzard_FrameXMLUtil/AuraUtil.lua:40–54`](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_FrameXMLUtil/AuraUtil.lua#L40-L54)
  reads `AuraData.expirationTime` and `AuraData.spellId`.
- [`Blizzard_BuffFrame/BuffFrame.lua:552–555`](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_BuffFrame/BuffFrame.lua#L552-L555)
  computes remaining seconds as `expirationTime - GetTime()`.
- [`Blizzard_AuraContainer/Blizzard_AuraButton.lua:165–169`](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraButton.lua#L165-L169)
  recognizes missing/nonpositive expiration. This feature fails closed if a
  selected food aura lacks a readable finite positive expiration. It does not
  invent a timer.

Inventory/item-data/lifecycle bursts share one next-frame refresh and listener
notification. Item-data events for unsupported or unreadable IDs are ignored.
Bag and item-data changes refresh inventory without querying unchanged selected
auras. Lifecycle events also refresh selected aura status. Player `UNIT_AURA`
bursts query only selected aura IDs once per frame, not inventory or macros.
Combat retains dirty inventory until combat exit without polling; player aura
bursts still coalesce. Hardware clicks, menu opening and changed settings
resolve pending data synchronously rather than waiting for the queued batch.
No cast-event timer is used. Cached expirations drive the visible countdown
at the existing five-per-second cadence; those ticks query neither bags nor auras. Cached
countdown projection continues through combat while its enabled native Food
or Water entry exists, including normal expiry. Protected-target layout sync
still stops in combat. Combat-only visual tracking stops when those entries disappear.
Without matching native entries there is no periodic work. Lifecycle events
and one coalesced next-frame check discover late entries, not a repeating
discovery timer.

Immediately before native left-click dispatch, `PreClick` rechecks inventory,
selected aura IDs, expiration, policy and geometry, even if an event has not
arrived. Stale changes disarm before native dispatch;
the next settled tick rearms. Every pair of overlapping entry rectangles is
disarmed, including empty/blocked entries; unrelated targets stay independent.
The existing secure root, inherited layer and native `OnClick` remain intact.
Combat's state driver hides the targets. No protected frame/attribute changes
or inventory scans occur during combat; settings may change and apply on exit.

Missing/restricted/erroring aura APIs and malformed responses show
`[Unavailable xB]` and an explicit normal-restorative fallback reason. Each
chosen spell's error is isolated, so another choice's unreadable aura cannot
disable a readable choice. The display has no invented remaining time.
Unsupported/failed normal inventory data never arms an item. The old aggregate
snapshot and selection API remain compatibility-only, never a Titan policy.

## Verification limits / native acceptance

Lua tests exercise independent selection, counts, database reload, food-grant
identity, unrelated/expired/restricted auras, toggles, depletion, native
dispatch modeling, immediate stale clicks, target overlap, combat and
absent-entry timing, filtered event bursts, deferred combat inventory and
synchronous actions ahead of queued updates. They do **not** execute WoW's
secure engine.

Native-only proof remains **unverified**. No addon was installed and no actual
SavedVariables file was read or edited. In the client, verify:

1. Enable Best Food and Best Water in Titan; choose Salmon and Tea respectively.
   Enable each Smart Food Buffs option; no standalone Food Buffs button should exist.
2. Reload; check choices and enable flags persist independently, including depleted choices.
3. Consume; eating/drinking alone must say No buff, then show the actual
   granted Well Fed timer. Check both named foods and a nonselected food.
4. With the chosen buff active, consume normal restoration. Disable each option
   and verify normal behavior without changing the other or any macro. Verify no taint.
5. Deplete the chosen food while its buff remains; timer must persist, and
   tooltip must explain normal fallback. Unreadable aura data must never spend a buff blindly.
6. Exercise combat, hidden/late entries and every pair/all-three overlaps.
   The cached countdown must continue and expire during combat without
   enabling consumption. Unavailable aura data must not display No buff.
