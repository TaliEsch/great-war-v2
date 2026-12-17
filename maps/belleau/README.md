# Belleau Wood · Waist and Fork

## Interface
- [design.json](design.json) describes a [June 1918 composite](../../docs/research/belleau-design.md).
  [tools.maps.woodland.terrain](../../tools/maps/woodland/terrain.py) loads it as `D`, with `frame` as `F`.
- Example: `from tools.maps.woodland import terrain as t, access`;
  `z = t.decode(t.encode(t.surface()))`; `t.verify(z)` returns terrain and landmark statistics.
- `access.graph('waist', z, fine=False)` returns a partial v1 graph with inboard exit proxies.
  Compare `fork` on the same relief. [access.py](../../tools/maps/woodland/access.py) uses the stress boxes
  to test route loss; the woods, lanes and field seams guide drawing, not pathfinding.

## Invariants
- North is +Y. Pixel (341,419) is the origin; each step is 40 units on a 683 × 838 raster.
  Encode −570…540 without clipping. Reject wet ground, inverted landmarks and excessive slopes.
- Each layout places A/B south and X/Y north in their own zones. Keep both home commands
  and the four sites on the grid, inside the inner bounds and at least 4000 units apart.
- Each exit is `[zone, flag, innerPoint]`. The flag belongs in the reserve band;
  the inner point stays in the same zone. Neither is a measured travel time.
- The design commands are proposals. [seed.py](../../tools/maps/woodland/editor/seed.py) uses separate
  lattice-aligned `STARTS` and only the Waist layout for native object inputs.

## Side effects
- Reading the JSON and constructing a graph only allocate in memory.
- [build.py](../../tools/maps/woodland/build.py) writes BW.png, guides, graph reports and checksums
  to a fresh `tools/maps/woodland/.private/TAG`. An incomplete graph gate is expected here.
- See [terrain tests](../../tools/maps/woodland/test_woodland.py), [placement tests](../../tools/maps/woodland/editor/test_waist.py)
  and the separate [editor contract](editor/README.md). Neither layout proves forest cover in play.
