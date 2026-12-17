# St Quentin Canal · Bellicourt to Riqueval

## Interface
- [relief.json](relief.json) supplies the landform, anchors, links and ordered paint layers.
  `from tools.maps.mapformat.design import design`; `field = design('quentin')`;
  `field.graph(field.encode(field.relief()))` returns the [portal.json](portal.json) proposal.
  Its `maps/quentin/field.py` source label is historical, not an executable path.
- `tools.maps.mapformat.paint.layers(field, style)` yields `(filename, image)` for `guide`,
  `tint` or `harvest`. The last two include a full-field 1024-square RGBA preview.
- See [regional sources and compromises](../../docs/research/quentin.md) and [editor inputs](editor/README.md).

## Invariants
- The 683 × 838 north-up raster uses 40-unit steps and −570…540 encoding. Round absolute pixels.
  Preserve Station, Village, Bridge from north to south. `channel` gives slant and crossing Y;
  `inset` gives start Y, taper, dry half-span, ramp, half-width and lip. `bed` sets base,
  rise, flat half-width and bank width. Only the southern cut opens; the crossing is raised land.
- West/Allied and east/Central graph starts are staging proxies, not saved spawn markers.
  Ordered groups specify centre XY, half-sizes and slope; strokes give pixel width and colour.
  Preserve seed and drawing order. Paint is not cover or movement data.
- [verify.py](../../tools/maps/studio/verify.py) requires the regenerated graph and height input
  to match, dry ±400-unit corridors and access to remaining goals after any one node loss.
- Controls: [corridors](../../tools/maps/studio/test_editor.py) and [colour](../../tools/maps/studio/test_scenery.py).

## Side effects
- Under a heavy claim: `python3 -B -m tools.maps.mapformat.render quentin "$OUT"` creates
  `V2_QC_PORTAL.png` and `portal.json` in an existing absolute private 0700 directory.
  Append `guide tint` instead for the three TGA inputs. Use a separate folder for `harvest`:
  both styles name the preview `V2_BELLICOURT_00.tga`. No overwrites or tracked graph updates.
  Neither operation creates editor layers, registers the field or launches the game.
