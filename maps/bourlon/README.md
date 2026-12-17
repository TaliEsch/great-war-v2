# Bourlon · baseline geometry

## Interface
- [field.json](field.json) is the [23–24 November 1917 design](../../docs/research/bourlon.md).
  [tools.maps.bourlon2.terrain](../../tools/maps/bourlon2/terrain.py) reads it as `D` and imports
  `relief()` from [Cambrai](../cambrai/README.md) to compute `Z`. Treat `D` and `Z` as read-only.
- Example: `from tools.maps.bourlon2 import terrain as t`; `t.D['claims']['A']` gives
  `[label, x, y]`. `t.layout(t.D, t.Z, blocked)` returns keyed placement records for
  a boolean obstruction mask of the same shape, including roles, pixels, heights and pads.
- `roads`, `rail`, `village` and `stands` describe proposed scenery. `stress` defines cuts.
  The [layer experiment](../../docs/designs/bourlon-layer.md) uses the four principal
  outlines without either plug. [strips.json](strips.json) gives ordered zoom-60
  viewport pairs for `screen.strips` (back, crown, lip, spur). Leave room below the
  overlap for a separate 5×5 retry probe. These controls target `_01`, not the baseline.
  The old `gaps` labels are not the active [variant definitions](../bourlon2/README.md).

## Invariants
- Keep `V2_BOURLON_00` as the baseline prefix. The [sparse editor handoff](editor/README.md)
  uses `_01`, not this prefix. Do not substitute either stem for the other.
- Frame: north +Y, 683 × 838, 40 units per sample. Regions are `[label,left,bottom,right,top]`.
  S/N hold starts 000/001 for Faction1/2. Claims A/B and X/Y retain their order and labels.
- Exit order is `SSSNNNABXY`: `[region, flagX, flagY, exitX, exitY]`. The inner endpoint
  is a survey anchor, not another object. Keep the flag and offset attachment in the band.
- `layout` rejects overlapping regions, off-lattice starts, wet or obstructed pads and
  spacing violations. Use [negative controls](../../tools/maps/bourlon2/test_field.py) for examples.

## Side effects
- No writes or launches. The terrain module reads related JSON and computes relief at import.
  Changing the baseline affects every variant, including the placement and clearance checks.
- [start_alignment.py](../../tools/maps/start_alignment.py) also reads these commands as proposals.
  Geometry alone cannot verify saved objects, reinforcement behaviour or balance.
