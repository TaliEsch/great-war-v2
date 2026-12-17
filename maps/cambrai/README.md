# Cambrai · Bourlon shoulder study

## Interface
- [bourlon.py](../../tools/maps/cambrai/bourlon.py) supplies original relief and a separate early corridor sketch.
  Example: `from tools.maps.cambrai.bourlon import relief, approaches`;
  `image = relief()` returns a NumPy uint8 array; `approaches(image)` returns a v1 graph.
- [Bourlon terrain](../../tools/maps/bourlon2/terrain.py) imports `relief`, `LOW`, `HIGH`, `COLS`, `ROWS`.
  Its four claims come from [field.json](../bourlon/field.json), not this three-goal graph.
- See the [dated study and scale limits](../../docs/research/cambrai-terrain.md).

## Invariants
- Use 838 rows × 683 columns, north up, 40 editor units per sample. Pixel (341,419)
  is world (0,0). Decode a level as `LOW + level * (HIGH - LOW) / 255` (−570…540).
- The 1520-unit shift moves relief and interior rows south, not the two spawn rows.
  Those rows represent staging anchors, Central north and Allied south, not saved markers.
- Supply the unmodified raster. `approaches` samples by index without validating its input.
  Out-of-contract shapes or values can raise or silently change heights.
- Straight corridors are partial proposals, without movement or tree masks. Use
  [topology.py](../../tools/maps/topology.py) for graph checks and the downstream
  [field controls](../../tools/maps/bourlon2/test_field.py) for relief and placement constraints.

## Side effects
- Imports and function calls produce in-memory values, not native layers or gameplay changes.
- Running the file as a script writes `relief.png` (RGB) and `corridors.json` under
  `work/bourlon/`. It refuses a redirected directory but can replace existing outputs.
  Use only a fresh private destination. Neither output registers a Cambrai battle.
