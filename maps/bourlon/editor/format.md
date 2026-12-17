# Matched W20 saves · lead only

## W72 · movement class control (not a new Bourlon field)
- After [private runtime setup and marker verification](../../sample/README.md), same empty Documents maps:
  `python3 -B -c 'from tools.maps import mapio; mapio.sparse(mapio.ROOT / "work", create=True)'` with umask 077.
- Under heavy, run `tools/maps/studio/launch reserve-control bourlon/still` then `tools/maps/studio/launch reserve-edit bourlon/spawn`.
  Independent `author` copies: select the same reserve swatch; only the second sends the W26 rectangle.
  Check `selected`, `back`, `complete` and each receipt. Compare all files including GPD with
  `python3 -B -m tools.maps.mapformat inventory work/runs/reserve-{control,edit}/copy`.
  No default generation. A dark-blue preview alone cannot identify a stored bit or prove reinforcements.

## W72 · material index
- Same authenticated sparse input in the same private room. No SHARED or zoom; each run starts fresh.
  `bourlon/palette` and `bourlon/loaded` are now read-only short and long checks for a black preview.
  It remains black after 49 s. Read the texture name under the palette instead.
- Under heavy one at a time, `tools/maps/studio/launch texture-control bourlon/bare`
  then `tools/maps/studio/launch texture-edit bourlon/tint`. Both select `wt_grass_02_d`
  at (117,213), move to (1067,830) and save TED. Only tint clicks once at the latter point.
  Check `palette` → `selected` (`wt_rdt_soil_03_d` → `wt_grass_02_d`), `painted`, `menu`, `complete`.
  `mapio.evidence` requires `ted*` for painted and menu only on tint, then the clean title after Save.
- Compare with `python3 -B -m tools.maps.mapformat terrain-diff work/runs/texture-{control,edit}/copy/V2_BOURLON_01.ted`.
  Expected one changed material cell (352,420), 0 → 17. Both are surface 2; this cannot explain
  how to change surface type. No player map, install or gameplay evidence.
