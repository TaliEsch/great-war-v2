# Thionville · two TEST visits
> **Retired after 18 Dec separate-map decision** (VALE/RIDGE single-terrain TEST code contract). Active Slice 2 recipe: [maps/bezonvaux/README.md](../../../maps/bezonvaux/README.md); paired editor contract: [maps/thionville/README.md](../../../maps/thionville/README.md).

## Interface
- `tools.maps.thionville.plan.windows()` returns two fresh dictionaries: RIDGE, then VALE.
  Coordinates are world units, north +Y; `bounds` is `((xmin,ymin),(xmax,ymax))`.
- `exits` holds the targets returned by `plan.survey(window)` in magnet order. Recompute
  after editing anchors. shared `fort_grid.span`, `margin` and `gap` measure tips, clearance and bounding-box gaps.
- `anchors` maps original direct start or spawned child names to `(x,y)`, never parent names.
  Keep marker facing (45.011°); the 90° horizontal command is a separate footprint hypothesis.
  Retain child transforms except placement; put spawner parents at child + (75,75).
- `zones` maps six exact Capturable_Region names to half-open `(xmin,ymin,xmax,ymax)`.
  Paint by cell centre. At x=0 the east claim wins; verify raster edges separately.
- `witness` (2420,−1180) changes from German 02 to Allied Home on VALE → RIDGE.
  For the reverse visit order leave this pad clear for a player dig. Never turn it on capture.
- `tools.maps.thionville.layout.layout()` → four ASCII byte strings keyed by relative Lua path:
  `TrenchTemplates/V2_THIONVILLE_{RIDGE|VALE}_TMP_{NORTH|SOUTH}_000.lua` (visit VALE first for an Allied push).
  AI requests only: one Basic per claim. `layout(advance=True)` first offers an extra Basic
  at the witness to VALE NORTH only (~270°, tips x=1460,3380). No proof of sale or survival.

## Invariants
- Both visits are 24880 × 17600 in one 27320 × 33520 world. On VALE → RIDGE, translate all anchors and sectors
  north 11200 (seven lattice periods), not the witness, surviving works or terrain.
- Shared Y [−3200,3200) changes hands in full. Each end has 3200 Home + 3200 claims;
  the middle 4800 is neutral. No unowned reserve cutouts or implied no-build cells.
- Magnets 000–005 are south then north rear, west to east; 006–009 serve A/B/X/Y.
  Straight lanes from 520 to 1680 inboard cross a proposed 1040 reserve band.
  Check both rear lips, side access and surviving works against actual movement and placement.
- [Tests](../tests/test_windows.py) compare Belleau survey buffers, alternate pads
  and two approaches per claim. Planar clearance and length are not pathfinding or balance.
- New works avoid the reserve band. Check spans against **both** visits’ exits, approaches,
  claims, witness and all proposed works. On return, shared works lie in the rear band;
  allow ≥1200 from the horizontal HQ span instead of ≥2700 from the centre for fresh builds.
  [Margins](../../../workers/W69-report.md) unverified. TEST age ×40 schedules B; A alone asks for surrender.

## Side effects
- [Private editor procedure](../../../maps/thionville/README.md): `author` writes sources; `readback.assets()` returns 13 files in memory.
  [Ground](../../../docs/tests/ground.md) authenticates these against [reviewed pins](../../../maps/thionville/ground.json) before packaging.
- [Pilot criteria](../../../docs/designs/deep-front.md): a scheduled move proves neither a native
  push nor persistence. Inspect actual work, condition, facing and ownership before construction.
