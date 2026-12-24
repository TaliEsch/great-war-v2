# Château-Thierry · German advance, depths 1–3

**Hold for regeneration. Not approved for use or editor save.** The first field loses roads on the captured side. The next two fields depend on it.

## Inputs and order

Use Allied region 16, **Rethel → Château-Thierry** (`FAR_MAP_B_NORMAL_SIDE_B`, not the unpinned Laon route). The German attack runs south to north on screen (+Y), bearing 200° on the survey. `FAR_20X22_MAP_03_000_GERMAN` selects the starting positions; `FAR_20X22_MAP_03_1916` supplies the stock terrain and style. Do not use the control suffix to find the terrain.

For each ID in [recipe.json](recipe.json), verify the accepted layout `<id>.json`, road study `<id>_smoothed.json` and stored corridor mask `<id>.npz` against the three SHA-256 digests. Apply `overrides` at the top level of the layout, preserving its filename. The Allied Home boundary must fall between the rear flag and HQ: d1 at 10,500 (10,200 / 10,820), d3 at 9,110 (8,200 / 10,020, previously set during generation). Neither moves a site. Use the region 16 Belleau survey (IGN RGE ALTI and État-major) and masks from the same corridor, not the empty fallback.

Run the shared compact-field production wrapper on the normalized layouts in order. Its generator must use 745 rows × 683 columns, 26-cell rim, 40 units per cell and a 480-row advance; the unadapted defaults are wrong. Pass the **finished** preceding directory as `--parent-dir` for d2 and d3, not the raw output. After inherited decal cleanup, verify each result against its own layout and actual parent:

```sh
openchamber-heavy run chateau-check -- "$PY" -B "$PROOF/check_generated_maps.py" \
  "$CLEAN/$id" "$LAYOUT/$id.json" "$FACTS" --json "$REVIEW/$id.result.json"
```

## Positions

Each German HQ is the preceding Allied HQ shifted by −19,200 Y. The fronts are 5,760 apart. Layout survey means favour the defenders by 16.1 / 9.5 / 30.9 m; measured buildable ratios are 1.050 / 1.048 / 1.035.

- `V2_CHATEAU_THIERRY_D1_MONTHIERS_HILL193_1916` · The Germans start in captured farmland. A flanks Hill 193 along Rue Creuse; B holds the Monthiers junction. X guards the Givry exit; Y overlooks the plateau road across the wooded hill. The Allied HQ shelters behind Givry.
- `V2_CHATEAU_THIERRY_D2_CLIGNON_BELLEAU_1916` · From Givry, A covers the valley descent, B the station crossing and C the Torcy approach. X guards the open eastern ridge, Y the central spur and Z the western highway. The Allied HQ sits behind the Belleau–Torcy ridge.
- `V2_CHATEAU_THIERRY_D3_BOIS_DE_BELLEAU_LUCY_1916` · From the Torcy plateau, A controls a forest clearing and B stages armour towards Hill 142. X seals the forest exit; Y holds the open western approach. The Allied HQ lies in the hollow behind Lucy-le-Bocage.

## Before the editor · interim offline evidence

1. **Capture:** parent rows `[506,719)` → child `[26,239)`, seam Y −5,340. All terrain layers match on d2–3. On d1 only non-build rows differ (heights from 213, colour from 222); one reserve cell changes movement byte 1→0 at row 42, column 575. Road inheritance fails separately below.
2. **Join:** Round 4 reports fine/small relief ratios 2.30/2.54 on d1 and fine 1.66 on d3. Recheck with compact dimensions: the old copy check reads through row 246 on d2–3, eight rows into new ground.
3. **Period:** the 29 July 1918 French plan shows the Monthiers ridge, Clignon crossings and Belleau approaches. État-major wood shares of 10.98/11.23/16.72% become 4.10/3.67/5.96% blocking, leaving tank routes.
4. **Roads:** no new playable turn ≥50° found. At d1 the stock gravel mouths at X −4,061 / 4,405 / 12,457 (widths 400 / 365 / 400) lose their incoming splines. Outgoing widths are 240 / 280 and 240 / 400. On d2–3 gravel centres differ by up to 62 / 13 units at the seam.
5. **Ends:** d1 also drops the incoming lane at X 1,055. The road check misses broken joins because paired wheel ruts count as neighbours. No isolated new interior ends found by the 300-unit screen.
6. **Junctions:** Monthiers fork and Givry crossroads, the Torcy loop and the forest road to D 82 retain their arms on the layouts. Verify again after crossing repairs.
7. **Detail:** new/captured local height variation is 17.4/14.2, 15.9/17.6 and 16.9/13.6 units. Crater pockets are visible, but d2 slope variation reads 0.532 against 0.54 in the old window.
8. **Access:** Clignon is shallow and open; no Pit cells. Woods screen Hill 193, flank the valley and split the forest approach. Largest stand 12.69 ha; minimum flag/HQ clearances 1,360/3,402. All 24 magnets lie on free reserve cells in their own sectors; all 14 flags and six HQs match their regions. Each field has one connected set of sites and entrances, with opposing foot and armour approaches to midfield. Mesh untested.
9. **Works:** accepted layouts fit the captured HQs and 4,800 / 4,233 / 3,925 whole trench candidates; 1,068 / 1,036 / 1,054 stay behind whole. No wire or emplacements carry. Recheck after regeneration; no return journey tested.
10. **Pictures:** reviewed period overlays, hillshades, minimaps, stock comparison and six camera angles per field. D1 shows a broken road in the rear and a straight light edge (36 cells, limit 28). Redraw minimaps and repeat visual review on the repaired chain.

Use one 1916 look. Keep seasonal trees and rain, summer and winter settings; verify after regeneration. No baked snow or extra shelled versions. Independent picture review, saved mesh and player crossing remain open.
