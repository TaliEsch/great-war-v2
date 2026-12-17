# St Quentin Canal · Bellicourt to Riqueval

## Interface
- Example: `from tools.maps.quentin import field, tint, harvest`;
  `raster = field.encode(field.relief())`; `field.graph(raster)` returns the v1 corridor
  proposal stored in [portal.json](portal.json). `field.guide(field.relief())` draws an RGB trace.
- [field.py](../../tools/maps/quentin/field.py) supplies world and pixel transforms, heights and three claim centres.
  [tint.py](../../tools/maps/quentin/tint.py) supplies `palette()` (RGB) and `preview()` (1024-square RGBA).
- [harvest.py](../../tools/maps/quentin/harvest.py) offers alternative `paint()` and `preview(tint)` images;
  `outputs()` yields `(filename, TGA bytes)` for Harvest and the field preview.
- See [regional sources and compromises](../../docs/research/quentin.md) and [editor inputs](editor/README.md).

## Invariants
- The 683 × 838 north-up raster uses 40-unit steps and −570…540 encoding. Preserve
  Station, Village, Bridge from north to south. Only the southern cut is open water;
  the crossing is raised land, not stacked terrain or a simulated tunnel.
- West/Allied and east/Central graph starts are staging proxies, not saved spawn markers.
  The fourth claim tuple value separates approaches; it is not a capture radius.
- [verify.py](../../tools/maps/studio/verify.py) requires the regenerated graph and height input
  to match, dry ±400-unit corridors and access to remaining goals after any one node loss.
  The generators alone do not enforce those checks. Paint is not cover or movement data.
- Controls: [corridors](../../tools/maps/studio/test_editor.py) and [colour](../../tools/maps/studio/test_scenery.py).

## Side effects
- Imports and image functions do not save files. Running `field.py` rewrites tracked
  `portal.json` and writes `V2_QC_PORTAL.png` and `V2_QC_GUIDE.tga` in `work/inputs`.
- Running `tint.py` writes `V2_BELLICOURT.tga` and `V2_BELLICOURT_00.tga` there.
  Use a fresh physical private destination; existing outputs can be overwritten.
  Neither generator creates editor layers, registers the field or launches the game.
