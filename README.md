# Doctor's Titan Extensions

Four independent Titan Panel entries for **World of Warcraft: Forever**:

- **Best Food** and **Best Water**: strongest eligible carried restoration,
  conjured-first or restoration-first priority, counts, combined-item policy,
  additional restorative-food choices and optional buff foods.
- **Food Buffs**: selected foods in saved priority order, selected-food Well Fed
  timer, counts and optional prevention while buffed.
- **Spec Swapping**: toggle Primary/Secondary, then optionally equip the
  destination's native equipment set after confirmed activation. Mappings are
  per character. Manual talent changes never equip gear.

Install the `DoctorsTitanExtensions` folder in `Interface\AddOns`, then reload.
CurseForge project: **1864223**. Forever Macro Manager is not a dependency.
Titan is optional: without it, `/dte` settings and Shared helper macros still
work. Consumable clicks on other broker displays open settings or report status;
only Titan gets secure native consume targets.

## Use

Open `/dte` for account-wide food/water preferences and character gear mappings.
Click or drag a food/water helper from settings to a Blizzard action bar.
Right-click Food Buffs to select carried supported foods, reorder them and set
buff protection. Show/hide/position entries in Titan's plugin/bar settings.
Left-click consumes outside combat. Hide does not disable a helper.

Selection, cooldowns, range and target restrictions remain native checks.
Combat never changes protected targets or macros; inventory updates wait until
combat ends. Depleted/remembered items are display-only, never armed actions.
Food Buffs fails closed when protected aura status is unreadable.

## Moving from Forever Macro Manager

Update Macro Manager **and** install this addon. Enable both once and log in
on each character whose gear mappings you want to import. At login, after all
enabled addons load their saved variables, missing food/water, buff and character
gear tables are copied once. Existing Doctor's preferences win; imports are not
shared references and later edits do not sync backwards. Legacy data is retained.

Disabled addons' saved-variable files cannot be read. If you initially ran this
addon alone and changed its settings, enabling Macro Manager later will not
overwrite those tables. Configure remaining preferences manually in `/dte`.
No raw saved-variable file editing or automatic game installation is performed.

Legacy `/fmm-best-food`, `/fmm-best-water`, `/fmm-spec-swap` and
`/fmm-smart-tooltip` macro lines remain supported. Broker identities intentionally
retain their old internal names so Titan can retain placement. Visible food/water
labels use Doctor's branding.

Use the coordinated Macro Manager update: older versions still own the moved
actions and are not a supported coinstalled pair. Updated Macro Manager never
maintains food/water blocks, so it cannot erase their actions during migration.
Without this addon it retains those macros unchanged, but their saved item
actions do not dynamically refresh.

Unchanged `#fmm-sc`/`#fmm-end` blocks are maintained by the owning addon only.
User bytes, edited/copied blocks and ambiguous mixed-helper macros are preserved.
Use one helper per macro. Unsaved native editor drafts defer maintenance; an
item changed during a press may need a second press. Generic smart-tooltip macros,
bandages, announcements, recruitment and the macro library stay in Macro Manager.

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
