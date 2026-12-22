# Crop mutations

This subsystem extends existing seed and plant prefabs instead of replacing them.
The seven bits in `mutations.lua` are persistent IDs; do not reorder or reuse them.

| ID | Bit | Effect |
| --- | --- | --- |
| bloom | 1 | A ripe harvest restarts the plant at stage 1. |
| autoharvest | 2 | A ripe plant drops its complete loot automatically. |
| leafy | 4 | Pre-maturity growth durations are halved. |
| fertile | 8 | Each growth checkpoint removes one accumulated stress point, floored at zero. |
| vigorous | 16 | Growth stages allow darkness; burning and explicit pause reasons still apply. |
| specialized | 32 | Harvest adds one regular fruit, except for giant crops. |
| wild | 64 | No nutrient consumption, conversion or nutrient stress. |

`bloom + autoharvest` automatically drops loot and starts another cycle.
Normal harvesting still runs the crop's existing picked callback and event.
Digging/burning is destructive and does not trigger bloom or specialized.
Growth acceleration never shortens the ripe shelf life or rotten regrowth timer.

## Mutation probabilities

Each seed independently rolls all seven traits. Parents do not guarantee inheritance.
When harvested, traits carried by the plant itself have a 33% base inheritance chance
(configurable via `KEI_CROP_MUTATION_INHERIT_CHANCE`), while uncarried traits use the
configured base mutation rate (defaulting to 0.01).
Its final chance is capped at 1:

    base chance (0.33 for parent's own traits / 0.01 for other traits) + 0.01 * nearby family members carrying this trait

Family membership uses the original species tag and distance, including the plant
itself and excluding rotten crops. Vanilla defaults are a radius of 4 and at least
4 family members. Below that minimum only the base chances apply. Different traits
do not divide the family. This is a local neighborhood, not a transitive group.

Chances are snapshotted at maturity and saved; seeds roll against that snapshot
when actually created. Harvesting neighbors first does not change those chances.
Giant fruit carries the snapshot into its later seed drops when smashed. Crops
whose normal loot contains no seeds do not gain additional seeds.

## Identification and stacking

Seeds retain their original prefab, icon, planting behavior and perishability.
Unknown mutants show an unknown-mutation prefix; analysis reveals all trait names.
Unidentified seeds can still be planted and all their traits take effect.
Only seeds with identical traits AND identification state can stack. Splitting,
planting and saving preserve both values; ordinary seeds cannot absorb mutations.

The T1 plant analyzer costs 1 data disk or 4 seeds, 2 petals and 2 evil petals to research.
Build it with 2 red, 2 green and 2 blue caps plus 4 boards. Slots 1–4 accept unknown
mutant seeds. Slots 5–8 hold identified seeds. One seed is analyzed at a time
(10 seconds by default), skipping inputs with no compatible output space.
The container stays open during analysis. Removing the active stack cancels its
progress. Saving preserves progress and hammering returns the contents. The recipe uses kei_genetic_analysis_station.tex
from images/inventoryimages/kei_items_ir.xml, and the structure uses anim/kei_genetic_analysis_station.zip directly.

## Other-mod integration

Modern farm crops are detected by `farm_plant`, seeds by `deployedfarmplant`,
and giant produce by `oversized_veggie`. These tags must be present
on both server and client during prefab initialization so both allocate the same
netvars. A farm plant provides `plant_def`, `growable`, `farmplantstress`,
`pickable` and `lootdropper`, as in DST. No vanilla species whitelist is used.

The default hooks read `plant_def.seed`, `product`, `product_oversized`,
`plant_type_tag`, `family_min_count`, `family_check_dist`, `nutrient_consumption`
and `nutrient_restoration`. Maturity is the `full`, `grown` or `mature` stage (or a
stage with `inspect_str = "FULL"`). Seeds transfer their metadata through the
standard `on_planted` event, whose data includes `seed`.

For nonstandard prefab names or stage layouts, register before those prefabs spawn,
on both peers. The module is also exposed as `TENDOU_KEI_API.CropMutations`:

```lua
local mutations = require("kei/crops/mutations")
mutations.RegisterCrop("other_crop", {
    seed = "other_spore",
    product = "other_fruit",
    product_oversized = "other_giant_fruit",
    plant_type_tag = "other_crop_species",
    family_min_count = 4,
    family_check_dist = 4,
    first_stage = 1,
    mature_stage = 5,
    -- Optional overrides for a custom growable lifecycle:
    -- is_mature_fn = function(inst) return ... end,
    -- reset_fn = function(inst) ... end,
})
```

A custom `reset_fn` must restore the initial stage, remove harvestability and
restart the growth timer. Existing native stage callbacks handle this automatically.
Keep nutrient consumption in `inst.plant_def` to allow per-instance wild mutations.

Custom planting code must push `on_planted` with the source seed before removing it.
Custom loot code that bypasses `lootdropper` must call
`plant.components.kei_cropmutation:ProcessLoot(seed)` before giving seeds to an
inventory or stacking them. Entirely different farming systems need such an adapter;
registration alone cannot replace their growth, nutrient or harvest implementations.

For local debugging, component `SetMutations(mask, identified)` sets traits directly.
For example, mask 127 enables all seven and mask 3 enables bloom plus autoharvest.
Production seed rolls always use the configured probabilities.
