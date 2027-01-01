---
"forever-titan-extensions": minor
---

Add Best Bandage with First Aid-aware carried inventory selection, native self/friendly-target conditions, independent settings and secure outside-combat Titan clicks. Import missing legacy bandage preferences and macro ownership once, using current Macro Manager values for untouched v0.1.0 snapshots. Keep explicit Doctor's bandage enable, target and icon choices when Macro Manager returns after being disabled; untouched choices still receive the one-time legacy import. Existing helper macros and Titan placement identities are reused; edited or conflicting blocks are preserved. Disarm Best Food, Best Water and Best Bandage targets over visible Raid Buffs or Raid Consumables entries, even when those plugins are off; separating entries restores clicks. Requires the coordinated Macro Manager update when both addons are enabled.

Reconcile obsolete bandage ownership copied by v0.1.0 only against uniquely verified current legacy generated blocks. Preserve mixed-helper macros and existing ownership without writes, even when disabling a helper.

Shorten the spec-swapping bar label to "Spec" (Titan adds the colon), preserving configuration text and the branded tooltip. Publish the equipped spec and gear when the broker first registers, without requiring an initial swap. Pending-state text remains unchanged.

Replace the standalone Food Buffs Titan plugin with independently reversible, off-by-default Smart Food Buffs controls in Best Food and Best Water settings. Each selects one eligible carried buff consumable for Titan clicks only; matching active buffs use normal restoration, while unavailable inventory or unreadable auras show explicit fallback reasons. Require public, explicitly nonsecret per-spell aura status before selecting buff food or water; otherwise use safe normal restoration without spending an unreadable buff consumable. Water offers drinks/mana restoratives, including Sage's Tea, never unrelated pure foods. Show chosen-buff time/count alongside normal counts, with the actual action's icon and tooltip. Retain legacy buff settings and seed compatible choices without enabling either option. Preserve all food/water/bandage macros, legacy food/water placement identities and the spec display fix.

Fix consumable startup icons by publishing the current selection when each Titan broker registers, instead of waiting for a bag refresh. Keep matching normal and chosen-buff artwork through temporary missing or question-mark item textures; discard saved question-mark placeholders so normal food and water fallbacks remain visible. Never reuse another chosen item's artwork or restore an unavailable consume action.

Show level-55 Conjured Crystal Water artwork when Best Water has no known item icon. Current and matching cached artwork still take priority; this display-only fallback never selects an item or enables consumption.
