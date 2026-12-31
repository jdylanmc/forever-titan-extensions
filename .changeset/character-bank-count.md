---
"forever-titan-extensions": patch
---

Refresh tracked character-bank quantities after deposits and withdrawals even while tracking is off. Read the client's regular bank or character-bank tabs, retain last-known counts during incomplete reads, and reject false empty counts that contradict native character totals. Closed-bank and idle hover updates do not scan the bank.
