---
"forever-titan-extensions": minor
---

Add Doctor's Raid Buffs as an independent, opt-in Titan plugin: check the player's long-duration class buffs, show potential providers in the current group, and request the next eligible missing or expiring buff only on a click, including in combat. Configure exact per-buff messages and native spec-group role profiles. Equivalent single/group ranks satisfy one goal; unknown auras are never requested. Different eligible buffs can be requested immediately on separate clicks, with a five-second cooldown before repeating the same buff family and no queued announcements. Druids can request teammate buffs while their secure self-cast overlay is hidden in combat; own-class buffs never become chat requests, and protected casting remains outside combat. Raid Consumables, other plugins, macros and bindings remain unchanged.

Separate tracked buffs into aligned Available and Unavailable hover sections with native icons, current provider names and player-aura freshness colors. Show your own class as Yourself without counting or requesting its buffs. Existing Tracked buffs checkboxes filter both sections. Explicit druid HEALER profiles prefer Wisdom, then Kings; one distinct paladin makes only the preferred tracked blessing requestable, while two permit both. Unavailable rows stay gray and hidden tooltips stop countdown updates.
