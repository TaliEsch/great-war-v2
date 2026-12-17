# Cambrai · Bourlon shoulder study

## Interface
- [relief.json](relief.json) contains the original relief and separate early corridor sketch.
  `from tools.maps.mapformat.design import design`; `field = design('cambrai')`.
  `image = field.encode(field.relief())` gives a NumPy byte raster; `field.graph(image)` the v1 graph.
- [Bourlon terrain](../../tools/maps/bourlon2/terrain.py) uses the relief and sample frame.
  `soil` holds the ordered RGB choices for the downstream Saddles ground, not for height generation.
  Its four claims come from [field.json](../bourlon/field.json), not this three-goal graph.
- See the [dated study and scale limits](../../docs/research/cambrai-terrain.md).

## Invariants
- Use 838 rows × 683 columns, north up, 40 editor units per sample. Pixel (341,419)
  is world (0,0). Round displacements **before** adding the origin. Decode across −570…540.
- `shift` moves relief 1520 units south. Anchor coordinates are final: the interior rows
  already include this shift, not the staging rows (Central north and Allied south).
- Ridges specify rise, centre XY, width, south/north depths, cosine bend, phase and scale.
  Hills give signed rise, centre XY, width, depth and slope; benches omit X and depth.
- Straight corridors are partial proposals, without movement or tree masks. Use
  [topology.py](../../tools/maps/topology.py) for graph checks and the downstream
  [field controls](../../tools/maps/bourlon2/test_field.py) for relief and placement constraints.

## Side effects
- Under a heavy claim: `python3 -B -m tools.maps.mapformat.render cambrai "$OUT"`
  creates `relief.png` (RGB) and `corridors.json` in an existing absolute private 0700
  directory without replacing outputs. No editor, native layers or battle registration.
