# Doctor's Titan Extensions

Six independent Titan Panel entries for **World of Warcraft: Forever**:

- **Best Food** and **Best Water**: strongest eligible carried restoration,
  conjured-first or restoration-first priority, counts, combined-item policy,
  additional restorative-food choices and independent optional **Smart Food Buffs**
  controls in their settings tabs. Each chooses one carried buff consumable for Titan clicks only.
- **Best Bandage**: strongest supported usable unlocked carried bandage at your
  First Aid rank; independent enable switch, always-self or living-friendly-
  target-otherwise-self mode, native item tooltip and `xN (Y)` counts.
- **Spec Swapping**: toggle Primary/Secondary, then optionally equip the
  destination's native equipment set after confirmed activation. Mappings are
  per character. Manual talent changes never equip gear.
- **Doctor's Raid Consumables**: native **Primary / Secondary / Off** item controls
  in its dedicated settings tab, retained supported bag discoveries, and confirmed
  core-only class/spec preset replacements for all nine classes. Separate flask
  and safe elixir goals, grouped
  bag and cached character-bank counts, and current-class raid spell reagent
  inventory. Click-to-use defaults off, including existing configurations;
  opting in allows one missing-goal item per Titan click. Every flask requires
  its own secure confirmation-button click.
  Unknown auras fail closed; potions, runes, utility and unverified weapon
  enchants are inventory-only. [Configuration, sources and acceptance](docs/raid-consumables.md).
- **Doctor's Raid Buffs**: opt-in player-only long-duration class-buff checks.
  Hover separates Available and Unavailable tracked buffs in aligned native
  columns, with current provider names, player aura status and freshness colors.
  Hover also works while disabled, without enabling tracking or casting.
  If no buffs are tracked, hover shows a short status instead of an empty list.
  Per-buff toggles default on; disabled and own-class buffs never count or
  request. Unknown player class blocks requests without using cached identity.
  Own-class buffs may appear Available as **Yourself**, without becoming requests.
  A druid's tracked Mark/Gift stays first in Available, solo or grouped.
  A druid's Titan click casts missing/expiring tracked Mark/Gift on self outside
  combat: highest known Gift with its carried reagent, otherwise highest known
  Mark. Fresh self buffs skip to the next missing/expiring teammate request; unknown
  self data fails closed. A cast click never sends chat.
  Other clicks request the next missing or expiring buff in raid/party chat, with exact
  per-buff messages and rotation past cooling buffs. Different buffs send immediately;
  the same buff family has a five-second cooldown, with no queued requests.
  Chat requests also work in combat, including on druids while their secure
  spell overlay is hidden; own-class buffs never become chat requests. Unknown auras/roles are
  explicit; no automatic requests. [Roles, sources and acceptance](docs/raid-buffs.md).

Install the `DoctorsTitanExtensions` folder in `Interface\AddOns`, then reload.
CurseForge project: **1864223**. Forever Macro Manager is not a dependency.
Titan is optional: without it, `/dte` settings and Shared helper macros still
work. Consumable clicks on other broker displays open settings or report status;
only Titan gets secure native consume targets.

## Use

Open `/dte` or the native **Doctor's Titan Extensions** settings entry for
**Best Water**, **Best Food**, **Best Bandage**, **Raid Consumables**, **Raid Buffs**
and **Spec Swapping** tabs. **General** holds shared food/water enable, buff-food
inclusion and combined-item preferences. Controls come first; hover for brief
warnings and usage help. Expand **Diagnostics** in General for current source,
selection and macro-ownership status, including errors. It starts collapsed;
no diagnostics or notifications are discarded.
Full tab names wrap into native rows to fit the settings canvas.
Each tab scrolls independently. Reopening keeps the last tab and scroll position
until reload; no tab selection is written to saved preferences.
Food/water/bandage preferences remain account-wide; gear and raid settings remain
per character. Raid Consumables contains per-item **Primary / Secondary / Off**
dropdowns, class/spec selectors and replacement preview directly in the tab.
A separate **Left-click uses consumables** checkbox controls consumption without changing
item states.
Hover puts Primary items in **My consumables**, then a native divider and
**Other consumables** for Secondary inventory. Off hides rows, not settings controls.
Only compatible Primary items affect readiness and optional use.
Confirmed preset replacement makes core items Primary and all others Secondary,
including Off choices; it never enables the plugin or consumption.
Raid Buffs contains inline enable, per-buff toggles, role profiles and
exact-message inputs with per-buff save/default controls. Best Food, Best Water,
Best Bandage, Spec Swapping, Raid Consumables and Raid Buffs right-click open their exact native
settings tab directly, without a context menu. Food/water tabs contain independent
Smart Food Buffs enable and chosen-consumable controls; Best Food also contains
additional restorative-food checkboxes, including saved depleted choices.
Bandage enable, target and icon controls stay in Best Bandage; General's shared
food/water switches do not affect it.
Click or drag a consumable helper from settings to a Blizzard action bar.
Right-click Best Food or Best Water, then use its inline **Smart Food Buffs** controls. Choose one eligible
carried consumable, then enable that entry's option (both default off).
Water offers supported drinks/mana restoratives, including Sage's Tea; pure
foods cannot serve as water. A missing chosen buff selects that consumable;
an active matching buff selects normal restoration. Unavailable items/data or
unreadable auras fall back with an explicit tooltip reason, never a guessed
missing buff. The bar adds `[m:ss xB]`, `[No buff xB]` or `[Unavailable xB]`
to normal selection counts; `B` counts the chosen buff item in bags. Icon and
native tooltip identify the actual action. Disable to restore normal behavior;
choice persists independently, including when depleted. **All macros stay normal.**
Show/hide/position entries in Titan's plugin/bar settings.
Best Water, Raid Buffs and Raid Consumables use the short Titan labels
**Drinks:**, **Buffs:** and **Consumables:**. Full settings and tooltip names
remain unchanged; Titan's show-label preference still controls label visibility.
On the first reload with this update, Best Water's **Drinks:** label is enabled
once per character after Titan is ready. You can hide it again in Titan's
settings; later reloads preserve that choice. Other entries' label preferences
are unchanged.
Left-click a consumable entry to consume outside combat; Raid Buffs casts one
eligible druid self buff outside combat or requests one teammate buff, including
in combat.
Hide does not disable a helper.

Selection, cooldowns, range and target restrictions remain native checks.
Combat never changes protected targets or macros; inventory updates wait until
combat ends. Depleted/remembered items are display-only, never armed actions.
Smart Food Buffs never spends a buff blindly when aura status is unreadable.
If the normal selection is itself a buff food and aura status is unknown,
there is no safe consume action.
Bandage target conditions resolve natively on the hardware click. Cooldown,
Recently Bandaged and range failures never retry or choose another patient.
See [catalogue, targeting, secure contract and native acceptance](docs/bandages.md).

Secure targets track the whole native Titan frame outside combat. Their
independent `FULLSCREEN_DIALOG` layer reserves those rectangles, including
above lower-layer windows. Close overlapping windows or hide the entry when
needed. Move entries through Titan's configuration, not drag gestures.
Missing, hidden, overlapping or changed targets disarm; there is no insecure
consume fallback. Other broker displays only provide status/settings.

## Moving from Forever Macro Manager

Update Macro Manager **and** install this addon. Enable both once and log in
on each character whose gear mappings you want to import. At login, after all
enabled addons load their saved variables, missing food/water/bandage, buff and character
gear tables are copied once. Existing Doctor's preferences win; imports are not
shared references and later edits do not sync backwards. Legacy data is retained.
The standalone Food Buffs broker, menu entry and secure overlay are removed.
The old ordered selection and prevention settings remain saved, harmlessly.
On first upgrade, the first compatible legacy choice seeds each Smart Food Buffs
settings choice without enabling it; existing new choices win. Food/water broker and
frame identities, Titan placement and all macro actions remain unchanged.
Accounts that already imported food/water in v0.1.0 get a separate one-time
bandage import: missing bandage settings, ownership records and the Shared
helper identity are deep-copied without replacing existing Doctor's values.
Conflicting ownership remains untouched for manual resolution.
When v0.1.0 already copied an older bandage record, the upgrade reconciles it
only against a uniquely verified current legacy generated block directly after
one bandage helper. Edited records/blocks, copied identities and mixed helpers
remain unchanged, including on disable; their warnings require manual resolution.

Disabled addons' saved-variable files cannot be read. If you initially ran this
addon alone and changed its settings, enabling Macro Manager later will not
overwrite those tables. Configure remaining preferences manually in `/dte`.
No raw saved-variable file editing or automatic game installation is performed.

Legacy `/fmm-best-food`, `/fmm-best-water`, `/fmm-best-bandage`, `/fmm-spec-swap` and
`/fmm-smart-tooltip` macro lines remain supported. Broker identities intentionally
retain their old internal names so Titan can retain placement. Visible food/water
and bandage labels use Doctor's branding. The bandage broker retains
`ForeverMacroManagerBandage` and its native Titan frame identity.

Use the coordinated Macro Manager update: older versions still own the moved
actions and are not a supported coinstalled pair. Updated Macro Manager never
maintains food/water/bandage blocks, so it cannot erase their actions during migration.
Without this addon it retains those macros unchanged, but their saved item
actions do not dynamically refresh.

Unchanged `#fmm-sc`/`#fmm-end` blocks are maintained by the owning addon only.
User bytes, edited/copied blocks and ambiguous mixed-helper macros are preserved.
Use one helper per macro. Unsaved native editor drafts defer maintenance; an
item changed during a press may need a second press. Existing macro names,
indices, action slots and bindings are not changed during migration. Generic
smart-tooltip macros, announcements, recruitment and the editor/library stay
in Macro Manager. Consumable helpers use this addon's shared tooltip provider;
both addons attach just one hook set regardless of load order.

## Development and releases

`npm ci`; `npm run test:scripts`; `npm run catalog:check`;
`npm run changelog:check`; `npm test` (Busted); `npm run lint` (Luacheck).
Tests use the source's native API contract model, not the live secure engine.
In-game taint/native timing checks remain necessary before release.

Set `FMM_PEER_ROOT` to a coordinated Macro Manager checkout, then run
`npm run test:compatibility` (or `busted` for the whole matrix). CI checks out the
exact source commit pinned in `compatibility.json`, covering updated Macro
Manager alone and both load orders as well as standalone operation. Publish that
source candidate before running this new repository's pull-request checks.
Update the pin if review changes the coordinated source candidate.

For paired in-game acceptance, download the `DoctorsTitanExtensions-<commit>`
and matching `ForeverMacroManager-<commit>` artifacts from each pull request's
tooling job. Each artifact contains its addon ZIP; these builds do not create
releases or upload to CurseForge.

Changesets owns versions and CHANGELOG.md. Add a changeset for notable changes;
`npm run version` also regenerates packaged Changelog.lua. The initial `0.0.0`
is tooling-only and the release workflow rejects it. Pull requests lint, test,
validate generated data and build a package without publishing. Main creates a
version PR; approved version tags package to GitHub and CurseForge using
`CF_API_TOKEN`. No token belongs in source.

MIT. Original code and test provenance: [docs/sources.md](docs/sources.md).
