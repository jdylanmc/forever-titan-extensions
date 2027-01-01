# Doctor's Raid Buffs

Independent Titan broker `DoctorsRaidBuffs`, with Titan label **Buffs**
(Titan supplies the colon). Settings and tooltip retain **Doctor's Raid Buffs**.
Off by default. `/dte` → **Raid Buffs** opens its dedicated settings tab.
Titan right-click opens that tab directly, without a context menu or separate editor.
Character-specific enable, per-buff toggles, messages and Primary/Secondary profiles persist in
`DoctorsTitanExtensionsCharacterDB.raidBuffs`. No consumable settings are shared.

## Goals and roles

Only **the player's** auras are read. Group members' auras and spellbooks are
never scanned. Group classes identify **potential providers**, not knowledge,
reagents, range, willingness or a promise that the requested spell is available.
The bar counts **eligible missing** goals: enabled, compatible goals from
other classes with an observed provider class in the current party/raid.
Your own class's buff families are excluded, not treated as group dependencies:
druids never request Mark/Gift of the Wild; priests never request Fortitude/Spirit;
mages never request Intellect/Brilliance; paladins never request the listed blessings.
This class-wide exclusion does not guess your known spells or talents.
Hover uses the same native three-column renderer as Raid Consumables:
icon/buff, provider names, and the player's aura status or remaining `m:ss`.
**Available** means class-potential coverage in the current party/raid, not
verified spell knowledge. It includes **Yourself**, even outside a group,
for enabled compatible own-class families; those families still never count
or request. A druid's tracked Mark/Gift is first in **Available**, solo or grouped,
without changing teammate request order. **Unavailable** contains compatible tracked goals without a
provider or without another paladin's blessing capacity. All its cells are
gray, even if the player still has an active aura. Incomplete roster data
uses **Unknown** instead of falsely declaring absent classes unavailable.
Unreadable player class and unresolved role use short Unknown labels.
Provider lists show up to three names and a remaining-name count.
On small screens, long availability lists use the same bounded pages as Raid
Consumables. Use the mousewheel over the Titan entry; leaving resets the page.
Paging changes neither tracked buffs nor requests. Secure-overlay wheel handlers
are installed outside combat and stay dormant when their tooltip is closed.

Available buff names/status are green for permanent active auras or sufficient
verified remaining duration, orange below the threshold, and red only for
verified missing auras. Buffs with an actual duration of at least one hour use
a ten-minute threshold (600 seconds is green, 599 is orange); shorter buffs
use 33% of their actual duration. Unreadable duration/expiration is neutral
gray, never guessed fresh or missing. Countdown updates run once per second
only while this tooltip is shown; hide/clear removes the update handler.
The overall plugin toggle does not change tracked interests; while off,
the hover retains availability rows but shows neutral unknown aura status.

- All roles: Power Word: Fortitude and Mark of the Wild.
- Caster/healer: Arcane Intellect, Divine Spirit and Blessing of Wisdom.
- Melee: Blessing of Might.
- Tank: Blessing of Kings.
- Existing role choices retain one blessing, except an explicitly selected
  HEALER profile on a currently identified druid: Wisdom is preferred, then
  Kings. No talent/spec inference or broad optimal-profile mapping is added.
- One paladin can provide one blessing per target: only the first tracked
  compatible blessing is Available/requestable. Two distinct paladins permit
  both Wisdom and Kings for that druid. Disabled Wisdom promotes Kings.
  GUIDs, or observed names when GUIDs are unreadable, deduplicate roster entries.
  Single priests can still provide both Fortitude and Spirit.
  This is deterministic potential-capacity allocation, not caster assignment:
  no spellbook or aura-caster identity is inferred and no individual whispers
  are added. Native party/raid chat cannot guarantee which paladin responds.
- Every listed single/group rank satisfies the same goal, regardless of rank
  strength. An active readable equivalent wins over unknown other equivalents.

The **Raid Buffs** tab contains the overall enable checkbox, native Primary/Secondary
profile selectors and **Tracked buffs**, the existing on/off checkboxes for
every listed buff. They filter both hover sections and requests; no second
interest selector or migration is added. Each buff
defaults on, preserving existing enabled-buff behavior;
the broker itself remains off by default. Disabled buffs are excluded from
goals, missing counts, unknown-aura counts and requests. There is no separate
missing-percentage metric. Re-enabling restores tracking subject to class,
role and current composition, without changing its exact message or cooldown.
Own-class toggles remain saved but cannot override own-class request exclusion.
For a current druid, tracked Mark/Gift also controls the self-cast action below.
Settings, hover and request rotation put Wisdom before Kings for an explicitly
selected druid HEALER profile, preserving other buff order and message drafts.
Existing saved messages, overall enable and role profiles are preserved;
new explicit per-buff flags live in `raidBuffs.buffEnabled`.

AUTO uses the player's native assigned HEALER/TANK role, then unambiguous
class needs: mage/warlock/priest caster, rogue melee, warrior melee only
with an assigned DAMAGER role. An unassigned warrior also needs a profile.
Forever has
class-wide specialization IDs, not retail's separate hybrid spec IDs.
An unassigned/ambiguous druid, paladin, shaman or hunter gets universal goals
and an explicit **role-specific coverage unavailable** warning, never a guessed
caster/melee profile. Hunters' ranged blessing preference is not inferred.
Choose CASTER/HEALER/MELEE/TANK for each native Primary/Secondary group when
needed; the **currently active** native spec group selects that profile.
AUTO does not inspect equipment, current shapeshift form or another player's
talents. A configured role profile is a user decision, not verified talent
classification. A missing active-group API disables profile overrides.

This is a bounded catalogue, not every class buff. No consumables (use
**Raid Consumables**), procs, totems, proximity auras, shouts, Thorns,
resistance/situational buffs, weapon enchants or talent-specific performance
optimization. Tank mana/intellect preferences are not inferred. Unsupported
buffs/roles need verified evidence before expanding the catalogue.

## Requests and messages

For a current druid, an actual Titan **left-click**, outside combat, first
casts tracked missing/expiring Mark/Gift on **yourself**. Other actual broker
left-clicks request the next eligible missing or expiring goal:
**RAID** when in a raid, **PARTY** otherwise. No requests out of group, from
login, aura/roster/talent events, tooltip/settings, timers or retries.
Chat requests also work **in combat**. Titan's native button dispatches the
unprotected chat click while the druid's secure spell overlay is hidden.
Combat never authorizes a self-cast or turns an own-class buff into a chat request;
druids can request eligible teammate buffs even when their own Mark/Gift is missing.
Unreadable/incomplete group composition blocks requests.
The current `UnitClass("player")` class filename is read again on each snapshot
and click, never cached in preferences. Missing, restricted, erroring or
unrecognized class data produces **Player class unknown**, no goals/count and
no requests, even if every raid member's class is readable. Reload does not
reuse a previously detected identity.

There is no delay between different buffs: each hardware click can immediately
request a different eligible buff. The same buff family cannot be requested
again until five seconds after its own successfully submitted request
(exactly five seconds is allowed), regardless of rank, alias or message edits.
Ten rapid clicks with only two eligible buffs send two requests, then nothing
until their individual cooldowns expire and you click again. Clicks rotate past
cooling goals; they never queue or schedule a later request. Self-casts do not
start chat cooldowns. The count does not pretend pending buffs are active. Changed auras,
classes, roles and membership are rechecked on every click. Pending state
is session-only; it is not an aura or delivery acknowledgment.
Chat API errors report restriction/unavailability and do not retry
automatically. Native chat restrictions still apply; actual chat delivery
and hardware authorization need in-game acceptance.

Edit the exact-message input below each buff in the **Raid Buffs** tab, then
click its **Save … message** button. Save changes settings only. Unsaved drafts
survive tab navigation and status refreshes; **Escape** discards that input's
draft and restores its saved value. **Restore polite default** resets that buff
only and discards its draft. Invalid messages remain editable without changing
the saved value. Default:

```text
Could I please have {buff}? Thank you! - {player}
```

`{buff}` substitutes the goal name. **`{player}` is your own player's name**,
not the provider's. Substitution is literal-safe (percent signs are not format
strings); other placeholders remain unchanged. User message text is used
exactly: no added prefix, suffix, recipient or politeness. Empty/control-character
messages and substituted messages over 255 bytes are rejected, not rewritten
or split. An unreadable player name blocks sending. Requests never cast or
consume; no macro changes, bindings or automatic announcements.

## Druid self-cast

Enabled, tracked Mark/Gift stays **Available / Yourself**, including solo,
with a HEALER profile or an incomplete roster. This describes self-provider
potential, not guaranteed spell knowledge. A red missing or orange expiring
self aura is a cast candidate; green skips to the next missing or orange
expiring tracked teammate request, preserving role priority, exact messages
and chat cooldowns. The bar still counts missing goals, not expiring goals.
Gray/unknown self aura does nothing, never blindly refreshes.
Solo druids see **Self buff missing**, **Self buff expiring**, **Self buff active**
or **Self aura unknown** on the bar instead of **No group** while Mark/Gift is
tracked. This is aura status, not a promise that a spell is known or can succeed.
No party or raid is required for the self-cast; fresh self buffs send no chat
while solo. Group missing counts and chat still require actual group providers.

Check `C_SpellBook.IsSpellKnown` highest rank first. Prefer the highest known
Gift of the Wild only when its exact reagent is currently carried:
21849 → 17021 Wild Berries; 21850 → 17026 Wild Thornroot.
Use the existing verified reagent map. A known zero count for that rank falls
back to the highest known Mark of the Wild, not a lower Gift with another
reagent. Bank, reagent-bank and account-bank stock cannot authorize Gift.
Unknown/erroring/restricted knowledge or stock fails closed; no known
Mark/Gift means no action and never an own-class chat request.

The separate native Titan `SecureActionButtonTemplate` overlay dispatches one
numeric `spell1` with `type1 = "spell"` and `unit = "player"` on real left-button
**up** only. Native `OnClick` is preserved, not called from Lua. Its chat hook
handles only a disjoint request action: a cast click cannot also send chat.
No consumable click-to-use flag is needed; the overall Raid Buffs enable and
Mark/Gift tracking toggle control this behavior. Other classes do not gain
self-casting.

Outside combat, PreClick rechecks current aura freshness, class, tracking,
knowledge, exact bag reagent, selected action and Titan bounds. A changed
action or moved/hidden/overlapping known Titan target clears the action rather
than casting/requesting a substitute. PostClick clears spell attributes.
A native visibility driver hides the secure layer in combat; no protected
creation, attributes or geometry are changed there. Titan's underlying
`OnClick` forwards to the broker's chat handler, without calling the hidden
secure button or dispatching a second action. Missing or unknown combat
state prevents self-casting, not eligible chat requests. Availability and
missing counts remain aura/provider projections, not a general combat blocker.
If `InCombatLockdown` is unreadable, self-casting remains unavailable. The
broker uses native `SecureCmdOptionParse` with the same combat conditional
as the visibility driver to independently verify when protected target
cleanup is safe. A verified out-of-combat refresh clears any stale spell
and selects chat only. An immediate click before refresh clears the changed
spell without casting or chatting; a fresh click can request a teammate buff.
Actual combat still forbids addon attribute/geometry updates. If the native
parser is also unavailable or unreadable, it cannot authorize cleanup.
No casting from events,
timers, hovering, settings, broker fallback callbacks or retries. Mana,
cooldown, form and native targeting restrictions can reject a cast; there is
no second action or automatic fallback after dispatch.

Unknown/restricted/erroring aura reads are **unknown**, never absent.
For every equivalent spell `C_Secrets.ShouldSpellAuraBeSecret` must explicitly
return false before a nil player aura can establish missing. One unknown
equivalent prevents missing unless another is verified active. Missing APIs
fail closed. Permanent readable auras are active; expired ones are absent.
No eligible missing goals, pending cooldown, unsupported role and unknown
auras/group state have distinct status explanations.

## Verified Forever evidence

Rechecked **2026-12-28**; source contracts, not game execution. Original
implementation; no reference-only addon source copied.

Own-class exclusions rechecked **2026-12-29**: the single/group examples for
each family below explicitly require Druid, Priest, Mage or Paladin at the
live Forever tooltip endpoint. The linked Unit documentation permits
`UnitClass` to return nothing and exposes `classFilename` separately from
localized `className`; unknown identity is not inferred from roster or profile.

Blessing capacity rechecked **2026-12-30** directly against the Forever
[Wisdom](https://nether.wowhead.com/forever/tooltip/spell/19742) and
[Kings](https://nether.wowhead.com/forever/tooltip/spell/20217) records.
Both explicitly say a player may have only one Blessing per Paladin at a time.
Distinct current paladins therefore supply potential concurrent capacity;
their known spells, aura caster assignment and actual response remain unverified.

Each rank below was fetched from the live Forever endpoint
`https://nether.wowhead.com/forever/tooltip/spell/<ID>`. Every record names the
listed class buff and **one hour** duration. Each group version explicitly
applies the corresponding buff to group/raid members; blessings allow only
one blessing per paladin.

| Goal | Single ranks | Group ranks | Example |
| --- | --- | --- | --- |
| Fortitude | 1243, 1244, 1245, 2791, 10937, 10938 | 21562, 21564 | [Prayer](https://nether.wowhead.com/forever/tooltip/spell/21564) |
| Mark | 1126, 5232, 6756, 5234, 8907, 9884, 9885 | 21849, 21850 | [Gift](https://nether.wowhead.com/forever/tooltip/spell/21850) |
| Intellect | 1459, 1460, 1461, 10156, 10157 | 23028 | [Brilliance](https://nether.wowhead.com/forever/tooltip/spell/23028) |
| Spirit | 14752, 14818, 14819, 27841 | 27681 | [Prayer](https://nether.wowhead.com/forever/tooltip/spell/27681) |
| Kings | 20217 | 25898 | [Greater](https://nether.wowhead.com/forever/tooltip/spell/25898) |
| Might | 19740, 19834, 19835, 19836, 19837, 19838, 25291 | 25782, 25916 | [Greater](https://nether.wowhead.com/forever/tooltip/spell/25916) |
| Wisdom | 19742, 19850, 19852, 19853, 19854, 25290 | 25894, 25918 | [Greater](https://nether.wowhead.com/forever/tooltip/spell/25918) |

Blizzard mirror `Gethe/wow-ui-source` Forever revision
`2b3f09328bec9bc7ccc08aa3a15090d0307d86ac`:

- [Aura documentation](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua)
  and [secrecy](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicateAPIDocumentation.lua):
  `GetPlayerAuraBySpellID` requires nonsecret aura; secrecy query contract.
- [Unit documentation](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua):
  `UnitClass` class filename, `UnitName`, `UnitGroupRolesAssigned`.
- [Party UI](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_UnitFrame/Shared/PartyFrame.lua)
  and [raid container](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.lua):
  `GetNumSubgroupMembers`, `GetNumGroupMembers`, `IsInRaid`.
- [Forever talents](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua)
  uses `C_SpecializationInfo.GetActiveSpecGroup`; [class-wide IDs](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentUtil.lua)
  show why retail hybrid-spec mappings cannot be reused.
- [Chat documentation](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua):
  `C_ChatInfo.SendChatMessage` has native restrictions.
- [Secure templates](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_FrameXML/SecureTemplates.lua):
  native spell action accepts a numeric spell ID and passes its configured
  unit to native dispatch; the addon does not call any cast API.
- [Spell knowledge and reagent evidence](raid-reagents.md#native-api-proof-and-acceptance-gap)
  and [item count contract](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua):
  `IsSpellKnown` returns a boolean for the player's current knowledge;
  `GetItemCount` explicitly excludes all banks with its four false flags.
  Self-cast contracts rechecked **2026-12-30**; not game execution.

## Native acceptance pending

Headless tests cannot prove native hardware-authorized chat, aura secrecy
or game compatibility. No installation or game-file changes in this candidate.

After independent integrated review and authorized installation:

1. Show/enable the sixth Titan entry; compare its missing goals with **your**
   buffs in party and raid. Change roster/classes and verify potential providers.
2. Apply single/group equivalents and confirm active/expired/unknown status.
3. Switch Primary/Secondary profiles; verify hybrid warning and one blessing.
4. Configure distinct exact messages; verify own-name substitution and chat
   routing. Click rapidly: different eligible buffs send immediately; two
   eligible buffs produce exactly two messages across ten rapid clicks.
5. Verify no chat without clicks, no out-of-group requests, no automatic
   retries under restrictions, and no duplicate buff before its own five-second
   cooldown expires. Exactly five seconds allows another hardware-click request;
   cooldown expiry alone sends nothing.
6. Verify unchanged Raid Consumables, Best Food/Water/Bandage, spec swapping,
   user macros and bindings; check native errors/taint logs.
7. On a druid, verify Mark/Gift appears as Yourself in Available when tracked
   but never appears among counted goals or requests, including
   with another druid present. Repeat with priest, mage and paladin families.
8. Right-click the Raid Buffs Titan entry and confirm the dedicated tab opens,
   without a context menu. Toggle each buff off/on inline and edit/save/reset
   its message. Check that drafts survive status refreshes and tab navigation.
   Check counts, no disabled requests, preserved messages/profiles after reload
   and fail-closed behavior while player class is unavailable.
9. On a druid with HEALER selected, verify Wisdom above Kings. With one paladin,
   Kings stays gray below Unavailable and is never requested; with two distinct
   paladins, both are Available. Disable Wisdom and verify Kings moves up.
   Check one priest can provide Fortitude and Spirit. Native response/caster
   assignment and simultaneous blessing delivery remain in-game checks.
10. Leave the tooltip open across the 10:00 boundary: green becomes orange.
    Verify shorter actual durations use 33%, missing is red, unknown is neutral,
    and all Unavailable rows remain gray. Check scaled/screen-edge alignment,
    roster/toggle redraws, native tooltip reuse and hide without stale cells.
11. On a druid, enable Raid Buffs and track Mark/Gift, including solo and HEALER.
    Click with a known Gift and its carried reagent: exactly one Gift on self,
    no chat. Remove that reagent: highest known Mark instead, no chat. Verify
    no lower Gift substitution or bank-stock authorization.
12. Fresh green self buff skips to a missing teammate request; orange self
    refreshes. Outside combat, unknown aura/knowledge/stock, disabled tracking/plugin,
    changed selection/bounds and missing Titan target must not cast or chat.
    Right-click still opens settings. Verify native hardware authorization,
    rank selection, reagent consumption, taint logs and unchanged other helpers
    after authorized SOURCE-only installation and user reload.
13. Enter combat with the druid self-cast overlay armed. Confirm it hides
    without protected mutations or casts; the underlying Buffs button must
    still send one eligible teammate request per click, never Mark/Gift.
    Repeat on another class. Two eligible buffs and ten rapid clicks send two
    requests; neither repeats before five seconds, and expiry alone sends nothing.
    Verify disabled tracking/plugin, unknown class/group/aura, fresh buffs and
    absent providers remain safe. Leave combat: no automatic cast or chat,
    and the next out-of-combat druid click uses the secure self-cast again.
    Confirm no native chat restriction errors, double announcements or taint.
14. While Buffs is **off**, hover its native Titan button: Disabled and
    read-only availability must appear without enabling tracking. Leave and
    re-enter, including in combat with the spell overlay hidden. No cast,
    announcement or saved-setting change should occur. If nothing appears,
    inspect native mouse ownership, current `OnEnter` callback and Lua errors;
    source/fixture hover success alone does not prove live visibility.
