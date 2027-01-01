---
"forever-titan-extensions": patch
---

Read consumable quantities from the native item-count API and check them against readable stacks so crafting and bank transfers cannot be pinned to an old cached count. Show unreadable or contradictory live counts as unknown and mark closed-bank totals as last seen instead of presenting cached stock as current.

Recognize Forever's bank interaction events and reconcile native bank state during inventory refresh and tooltip hover, including when the bank becomes active after login without an open event.
