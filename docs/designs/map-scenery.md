# Offline Battlefield Scenery Detailing

`tools/maps/mapformat/detail.py` populates finished battlefield maps with stock-model villages, farmsteads, churches, ruins, walls, gardens, trees, farm wagons, roadside poles, battlefield wrecks, and rear camps, writing a complete private detailed copy (`0700` directory, `0600` files) to a separate output directory without modifying the source map.

## Approach

- **Destructible cover & persistent ruins:** Playable buildings, churches, stone walls, fences, wagons, and rear camp structures are appended via `sob.Objects.append_destructibles` as four-component `DestructibleProp` `<Chunk Name="125">` entries in `<leaf>_SHARED.sob`. Visual clutter (ruin shells, debris shards, garden bushes, village and roadside trees, telephone poles, and wrecks) is appended via `scenery.append` as passive `Decoration` records in `<leaf>.ted` group 2.
- **Fixed numbers in data:** All tier budgets (`intact`, `damaged`, `front`), passability extents, playability guards, period-sheet ink thresholds, and aerial rendering colours live in `tools/maps/mapformat/detail.json`.
- **Pre-1914 filtering & thinning:** Modern OSM building tags (`warehouse`, `supermarket`, `industrial`, `apartments`, `school`, etc.) and tiny sheds are dropped before placement. When a georeferenced IGN Carte d'État-Major period sheet is supplied, OSM village clusters where the period sheet shows no historic building ink are rejected, and buildings matching the pre-1914 village core are prioritised ahead of modern edge sprawl.
- **Bidirectional depth inheritance:** Depth >= 1 maps require an explicit `shift.captured_seam_y` and branch on `attack_direction` (`"north"` or `"south"`). When `--prior-dir` is given, all `.sob` destructibles and `.ted` decorations falling inside the captured strip (`y < captured_seam_y` shifted by `-shift.units` on northward advances; `y > captured_seam_y` shifted by `+shift.units` on southward advances) are carried forward with heights resampled on the new terrain, and the captured strip is locked against fresh placement.

## Playability, Digging & Pipeline Boundary

Every SOB placement is gated by `street.check_routes` (exact 5-cell infantry connectivity across all HQs, flags, and 8 entrances; 11-cell interior armour connectivity across all HQs and flags; and two-way paired approaches via `approach.paired`). Buildings may occupy the `480–1,000u` flag capture ring (up to 5 per flag) while keeping a `480u` inner flag pad, `1,800u` HQ pad, `840u` entrance pad, `260u` front-line trench setback, clear firing banks, clear HQ core and horizontal trench socket corridors, zero full-footprint road overlaps, foundation deviation `<= 22u` (`<= 24u` for churches), strict TED/SOB prop caps, and `<leaf>_SHARED.cpd` untouched.

`detail` is a **post-defence** pass on already-certified finished ground exports: `defence.baked` validates the pre-detail ground files (where `_SHARED.sob` holds only zero-yaw spawners/markers and `.ted` holds only trees/poles), whereas detailed copies introduce rotated `DestructibleProp`s and non-tree `.ted` ruins/wrecks and should not be passed back into pre-detail `defence.baked`.

## Outputs & Remaining Editor Work

Each run writes `<leaf>.ted`, `<leaf>_SHARED.sob`, untouched copies of `<leaf>_SHARED.cpd` and `<leaf>_CTRL.sob`, a natural-colour top-down aerial picture (`<leaf>_natural.png`, no technical labels), a JSON verification report (`<leaf>_detail_report.json`), and an editor checklist (`<leaf>_editor_todo.md`). Because `_SHARED.sob` gains new `DestructibleProp` footprints, one automated SHARED Save As in the map editor is still required to rebake `<leaf>_SHARED.gpd` navigation before play.
