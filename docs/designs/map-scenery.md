# Offline Battlefield Scenery Detailing

`tools/maps/mapformat/detail.py` populates finished battlefield maps with stock-model villages, farmsteads, churches, ruins, walls, gardens, trees, farm wagons, roadside poles, battlefield wrecks, and rear camps, writing a complete detailed copy to a separate output directory without modifying the source map.

## Approach

- **Destructible cover & persistent ruins:** Playable buildings, churches, stone walls, fences, wagons, and rear camp structures are appended as four-component `DestructibleProp` `<Chunk Name="125">` entries in `<leaf>_SHARED.sob`. Visual clutter (ruin shells, debris shards, garden bushes, village and roadside trees, telephone poles, and wrecks) is appended as passive `Decoration` records in `<leaf>.ted` group 2 via `scenery.with_uid`.
- **Fixed numbers in data:** All tier budgets (`intact`, `damaged`, `front`), passability extents, playability guards, period-sheet ink thresholds, and aerial rendering colours live in `tools/maps/mapformat/detail.json`.
- **Pre-1914 filtering & thinning:** Modern OSM building tags (`warehouse`, `supermarket`, `industrial`, `apartments`, `school`, etc.) and tiny sheds are dropped before placement. When a georeferenced IGN Carte d'État-Major period sheet is supplied, OSM village clusters where the period sheet shows no historic building ink are rejected, and buildings matching the pre-1914 village core are prioritised ahead of modern edge sprawl.
- **Depth inheritance:** On Depth >= 1 maps with a detailed prior map (`--prior-dir`), all `.sob` destructibles and `.ted` decorations falling inside the captured strip (`y < captured_seam_y`) are carried forward shifted by `-shift.units`, heights are resampled on the new terrain, and the captured strip is locked against fresh placement.

## Playability & Digging Guards

Every SOB placement is gated by exact 5-cell infantry connectivity (all HQs, flags, and 8 entrances), 11-cell interior armour connectivity (all HQs and flags), and two-way paired approaches (`approach.paired`). Buildings may occupy the `480–1,000u` flag capture ring (up to 5 per flag) while keeping a `480u` inner flag pad, `1,800u` HQ pad, `840u` entrance pad, `260u` front-line trench setback, clear firing banks, clear HQ horizontal trench socket axes, zero road overlaps, foundation deviation `<= 22u`, and `<leaf>_SHARED.cpd` untouched.

## Outputs & Remaining Editor Work

Each run writes `<leaf>.ted`, `<leaf>_SHARED.sob`, untouched copies of `<leaf>_SHARED.cpd` and `<leaf>_CTRL.sob`, a natural-colour top-down aerial picture (`<leaf>_natural.png`, no technical labels), a JSON verification report (`<leaf>_detail_report.json`), and an editor checklist (`<leaf>_editor_todo.md`). Because `_SHARED.sob` gains new `DestructibleProp` footprints, one automated SHARED Save As in the map editor is still required to rebake `<leaf>_SHARED.gpd` navigation before play.
