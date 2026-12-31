---
"forever-titan-extensions": patch
---

Refresh tracked character-bank quantities after deposits and withdrawals even while tracking is off. Read the client's regular bank or purchased character-bank containers; zero-slot purchased containers in the supported player-bank-bag layout no longer block readable stock in other containers. Retain last-known counts during incomplete reads and reject false empty counts that contradict native character totals. Fixed-tab layouts still require every purchased tab to load. Closed-bank and idle hover updates do not scan the bank.
