# Château-Thierry · German advance, depths 1–3

Allied region 16, Rethel → Château-Thierry (`FAR_MAP_B_NORMAL_SIDE_B`), not the unpinned Laon route. Germany attacks south to north on screen (+Y), bearing 200° on the survey. `FAR_20X22_MAP_03_000_GERMAN` selects the starts; `FAR_20X22_MAP_03_1916` supplies stock terrain and style.

## Repeat the private build

Use the [production setup and field function](../production.md) with the Château layouts. [recipe.json](recipe.json) pins `<id>.json`, `<id>_smoothed.json` and `<id>.npz` in that order. Use the stored Belleau corridor (IGN RGE ALTI and État-major), not a blank mask. No fades or manual fixes. Supply `stock` and `src` as in the [places step](../production.md). The Allied Home boundaries at Y 10,510 / 8,220 / 9,110 leave every rear flag in its sector.

```bash
layouts=$(realpath ../gq-layout-chateau/work/layout)
p="$PWD/maps/chateau-thierry"
mkdir -m700 "$batch/layouts" || exit 1
status=0
for n in 1 2 3; do
    id=chateau-thierry-d$n; parent=()
    if ((n > 1)); then parent=(--parent "$batch/chateau-thierry-d$((n-1))/clean"); fi
    file="$layouts/$id.json"; water=()
    if ((n < 3)); then water=(--water "$p/d$n-water.json"); fi
    # Replace whole sites: heights and reasons belong to the original locations.
    jq -es '.[0] as $a | .[1] as $b | $a * $b | del(.verification) |
        .hqs = ($a.hqs + ($b.hqs // {})) |
        .flags.attacker = ($a.flags.attacker + ($b.flags.attacker // {}))' \
        "$file" "$p/d$n-starts.json" >"$batch/layouts/$id.json" || exit 1
    file="$batch/layouts/$id.json"
    field "$file" "$id" --roads "$p/d$n-roads.json" "${parent[@]}" "${water[@]}" \
        --places "$p/d$n-places.json" "$stock" "$src/xml/Objects/Props/Props_Test.xml" "$src/misc/MODELBOUNDS.XML" || exit 1
    (cd "$batch/$id/clean" && sha256sum -c SHA256SUMS.txt) || exit 1
    d="$batch/$id"
    openchamber-heavy run chateau-r4 -- "$s/.venv/bin/python" -B -c 'import sys,json,pathlib,check_generated_maps as c; r=c.check_candidate(*map(pathlib.Path,sys.argv[1:])); print(json.dumps(r,indent=2)); sys.exit(r["overall"]!="PASS")' "$d/clean" "$d/input/$id.json" "$facts" "$d/input/styles.json" >"$d/r4.json" || status=1
done
openchamber-heavy run chateau-banks -- "$s/.venv/bin/python" -B -m tools.maps.mapformat.bank_review "$batch"/chateau-thierry-d{1,2,3} && test "$status" = 0
```

Each German HQ follows the last Allied HQ by −19,200 Y. Move the Givry pair three trench spaces west together. The Clignon clears both ends of each command strip by at least 1,320 units. The original survey kept the fronts 5,760 apart. D2 now allows a 5,600 gap at two left-hand knots so the German left can dig. Two sector boundaries put a whole trench on each side of the Clignon approaches. D3 moves B along the ridge. Check both armies’ offers on the finished ground with scenery, then again on the saved mesh. Never borrow a trench from the pilot.

Original survey means favour defenders by 16.1 / 9.5 / 30.9 m; buildable ratios are 1.050 / 1.048 / 1.035.

- `V2_CHATEAU_THIERRY_D1_MONTHIERS_HILL193_1916` · The Germans start in captured farmland. A flanks Hill 193 along Rue Creuse; B holds the Monthiers junction. X guards the Givry exit; Y overlooks the plateau road across the wooded hill. The Allied HQ shelters behind Givry.
- `V2_CHATEAU_THIERRY_D2_CLIGNON_BELLEAU_1916` · From Givry, A covers the valley descent, B the station crossing and C the Torcy approach. X guards the open eastern ridge, Y the central spur and Z the western highway. The Allied HQ sits behind the Belleau–Torcy ridge.
- `V2_CHATEAU_THIERRY_D3_BOIS_DE_BELLEAU_LUCY_1916` · From the Torcy plateau, A controls a forest clearing and B stages armour towards Hill 142. X seals the forest exit; Y holds the open western approach. The Allied HQ lies in the hollow behind Lucy-le-Bocage.

## Before the editor · roll4, not acceptance

1. **Capture.** 745 × 683, rim 26, 40 units per cell. `finish.join` verifies all 13 rasters: d2–3 copy every column of `[506,719)` to `[26,239)` (shift 480). D1 eases only the stock wall: first height change row 213, tint 222. One reserve movement byte changes 1→0 at (575,42). Brush unchanged; 666 / 158 / 250 inherited props retain IDs and translated XY.
2. **Join.** At Y −5,340, no ridge or kink spike; finished colour steps 2.87 / 0.23 / 0.69. Round 4: 12/12, 11/12, 11/12. D2–3 fail only `layout_gameplay.exact_join_copy`: the legacy height check includes new rows 239–246. The full 213-row comparison above is separate.
3. **Period.** The 29 July 1918 French plan shows the ridge, Clignon crossings and forest road, not the later memorial loop. `dN-places.json` gives eight sourced anchors on new ground, not buildings in roll4. Do not repeat Givry across the cut. Skip off-field Champillon and Bouresches and the unlocated hunting lodge.
4. **Roads.** All 11 approaches share the cut XYZ and width. D1 stock 128→R14a (376→240), 129→R01/R02 (365→280/240), 104→R14b (150→133), 163→R14c (400), 60→R14d (150→126). First width change ≤4.95%; d2–3 unchanged. New gravel has coincident 150-unit ruts. No new playable turn ≥50°.
5. **Ends.** R14d serves both stock 60 and 59 (72 units apart), a compromise, not an attested extra road. Stock 101 overlaps 104; 82 lies inside 163. D1 output 11 (parent 57) ends on 128. Parent 3 ends outside play. D2 R06 and d3 R13_1 keep actual captured paths, not redraws. R13 leaves and re-enters at X 13,640 beyond play.
6. **Junctions.** Compare actual curves without their own ruts. Trimming R14a removes the duplicated last stretch on R03. Monthiers and Torcy connect. Of 19 approaches, 18 tips land within one unit; d2 R02 crosses R04 at Belleau Station but extends 215 units beyond its centre. Inspect that stub before saving.
7. **Wear.** Local relief variation new/captured 18.4/14.1, 15.1/18.3, 16.9/11.3. Six large craters and eight medium pockets per field, fixed in paint and relief. Longest straight light runs 14 / 19 / 16 cells (limit 28).
8. **Access.** Clignon shallow, no Pit or dry pond paint. Real woodland 10.98/11.23/16.72% becomes 4.10/3.67/5.96% blocking. Woods screen Hill 193, flank the valley and split the forest advance. Largest stand 12.69 ha. No new road overlap. All 24 entrances reach all their own field’s sites on the grid; 14 flags and six HQs in correct zones, with foot and armour routes.
9. **Works.** Paper layouts fit three captured HQs and 4,800 / 4,233 / 3,925 whole trench candidates; 1,068 / 1,036 / 1,054 stay behind whole. Only firing and communication trenches and HQs carry, not wire or emplacements. No return tested.
10. **Pictures.** Compare the actual TED overlay, fresh minimap, hillshade, six camera angles and 13 stock fields. Keep one 1916 look, seasonal trees and stock rain, summer and winter settings. No baked snow. Independent visual review, editor bake, saved mesh and player crossing remain open.
11. **Water (roll9 layout revision).** `d1-water.json` and `d2-water.json` replace the stream lists, retaining shallow, open movement and the survey widths. The IGN Carte d’État-Major (1820–1866) marks **Moulin** above Monthiers (buildings near 730, −8000), distinct from Moulin de Brise. The French Plan Directeur (29 July 1918) shows the divided Gué reach. The real upstream course falls on dry stock. Represent its mill head at 3200, −4890 in the same valley: `pond` is an interpretation, not a labelled pond, a spring or a modern fishpond. Keep the R02 ford at 4295, −5174, both arms and the R01 and R03b crossings.

At Givry, follow the IGN RGE ALTI valley from Ru Cornu (−6047.7, 12264.4) into the surveyed Clignon reach, not an impoundment. The same bend follows the R06 crossing in both fields. At D1 Y 13860 → D2 Y −5340 both channels share X −3667.363087 and 11922.068724 respectively; the latter also passes the side at X 12620, Y 12066.6 in D1. All seven overlapping polylines carry the same knots in order, shifted −19200. No water reaches D3. Rechecked the regenerated fields after the start changes: the 17, 14 and zero reaches agree across both joins. The shallow courses remain passable. These are paper, movement and shared-region checks, not play evidence.
