# Thionville · two TEST visits

## Interface
- `maps.thionville.plan.windows()` returns two fresh dictionaries: opening, then push back.
  Coordinates are world units, north +Y; `bounds` is `((xmin,ymin),(xmax,ymax))`.
- `anchors` maps original direct start or spawned child names to `(x,y)`, never parent names.
  Keep marker facing (45.011°); the 90° horizontal command is a separate footprint hypothesis.
  Retain child transforms except placement; put spawner parents at child + (75,75).
- `zones` maps six exact Capturable_Region names to half-open `(xmin,ymin,xmax,ymax)`.
  Paint by cell centre. At x=0 the east claim wins; verify raster edges separately.
- `witness` is a dig target, **not** a template: (2420,−1180), Allied Home → German 02.
  Try one paid north-facing horizontal Basic (~90°, tips x=1460,3380). Never turn it on capture.

## Invariants
- Both visits are 24880 × 17600 in one 27320 × 33520 world. Translate all anchors and sectors
  south 11200 (seven lattice periods), not the witness, surviving works or terrain.
- Shared Y [−3200,3200) changes hands in full. Each end has 3200 Home + 3200 claims;
  the middle 4800 is neutral. No unowned reserve cutouts or implied no-build cells.
- Magnets 000–005 are south then north rear, west to east; 006–009 serve A/B/X/Y.
  Straight lanes from 520 to 1680 inboard cross a proposed 1040 reserve band.
  Check both rear lips, side access and surviving works against actual movement and placement.
- [Tests](../../tools/twwf/tests/test_windows.py) compare Belleau survey buffers, alternate pads
  and two approaches per claim. Planar clearance and length are not pathfinding or balance.

## Side effects
- Reads the shared map registry on import. No desktop, editor, native assets or state changes.
  Run `python3 -B -m unittest tools.twwf.tests.test_windows` under a heavy claim.
- [Pilot criteria](../../docs/designs/deep-front.md): a scheduled move proves neither a native
  push nor persistence. Inspect actual work, condition, facing and ownership before construction.
