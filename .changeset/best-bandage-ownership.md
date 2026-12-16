---
"forever-titan-extensions": minor
---

Add Best Bandage with First Aid-aware carried inventory selection, native self/friendly-target conditions, independent settings and secure outside-combat Titan clicks. Import missing legacy bandage preferences and macro ownership once, including accounts already migrated in v0.1.0. Existing helper macros and Titan placement identities are reused; edited or conflicting blocks are preserved. Requires the coordinated Macro Manager update when both addons are enabled.

Reconcile obsolete bandage ownership copied by v0.1.0 only against uniquely verified current legacy generated blocks. Preserve mixed-helper macros and existing ownership without writes, even when disabling a helper.

Shorten the spec-swapping bar label to "Spec" (Titan adds the colon), preserving configuration text and the branded tooltip. Publish the equipped spec and gear when the broker first registers, without requiring an initial swap. Pending-state text remains unchanged.
