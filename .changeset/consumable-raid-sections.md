---
"forever-titan-extensions": patch
---

Replace Raid Consumables checkboxes with native Primary / Secondary / Off controls. Primary items appear above the hover divider and alone affect compatible readiness and optional use; Secondary items appear below as inventory only; Off hides rows but keeps settings controls available. Preserve previous selections as Primary, other visible choices as Secondary, and explicit Off across discovery and reload. Confirmed presets make core items Primary and all others Secondary. Apply the same states to reagents and the pooled Runes row; retain icons, three-column counts, stock colors and bank cache. Changes immediately redraw hover and invalidate demoted secure actions without enabling consumption.
