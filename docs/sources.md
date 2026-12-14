# Sources

The Lua feature implementations, test model, focused tests and catalog generator
were ported from [Forever Macro Manager](https://github.com/jdylanmc/forever-macro-manager)
at commit `9a140cf4fe9ea55fce62eef276b332cf0c279418` (MIT). Its copyright notice is
preserved in LICENSE. No macro library or third-party macro recipes are included.

The changelog generator originated in Forever Radial Bars (MIT), as recorded by
the source repository. Catalog facts and per-item source hashes remain in
`smart-consumables-catalogue.json`. Food buff and activation-spell provenance
remain in `food-buffs.md` and `spec-gear.md`.

Best Bandage's runtime, catalogue, generator and focused tests were ported from
Forever Macro Manager at `61e309de0ccacb2057ee3c3956bb8b20eb51a78c` (MIT).
Exact item/area hashes remain in `bandages-catalogue.json`; native API contracts,
targeting and live-client acceptance limits remain in `bandages.md`. This
migration changes ownership, not the pinned catalogue facts.

`spec/support/v010_runtime.lua` is the exact `Runtime.lua` importer from
`929f605e3194ca434f11cf0abeaff305cd8f911a` (v0.1.0, MIT). Regression tests run
that saved-variable import with downstream initialization stubbed, advance the
legacy owner's bandage record, then upgrade in both addon load orders.
