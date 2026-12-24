# Metz · advance from Vionville to Gravelotte

**Roll 4 · pre-editor.** Region 20 starts German. Allies attack up the field (+Y, bearing 060°). Nancy and Bar-le-Duc name `FAR_20X25_MAP_06`, not Verdun's MAP_02. Use `FAR_20X25_MAP_06_1916` for d0 and style. Hold the captured HQ while the attack swings from the Flavigny valley to Rezonville's junction and then the wooded Mance crossing.

| Accepted layout (SHA-256 prefix) | Leaf | South → north HQ (x,y) | Flags per side |
|---|---|---|---|
| metz-d1.json `34b891f4e979be14` | `V2_METZ_D1_VIONVILLE_FLAVIGNY_1916` | −1420,−10780 → 5300,11620 | 2 |
| metz-d2.json `b57d23fa21abbc78` | `V2_METZ_D2_REZONVILLE_1916` | 5300,−10780 → −6220,11620 | 3 |
| metz-d3.json `16556315010a0eea` | `V2_METZ_D3_REZONVILLE_GRAVELOTTE_1916` | −6220,−10780 → 1940,12420 | 2 |

## Interface
Use `field` from the [common field recipe](../production.md), `layouts` set to the accepted Metz layouts, smoothed road inputs and stored masks including the full `metz-d3.npz`. `approaches.json` holds `road, end, distance, tip width`. The separate `dN-places.json` files give search origins for safe scenery placement, not building footprints.

```bash
field "$layouts/metz-d1.json" metz-d1 --roads maps/metz/d1-roads.json --fades maps/metz/approaches.json --join maps/metz/d1-join.json
field "$layouts/metz-d2.json" metz-d2 --parent "$batch/metz-d1/clean"
field "$layouts/metz-d3.json" metz-d3 --parent "$batch/metz-d2/clean" --roads maps/metz/d3-roads.json
```

## Invariants
R06 continues the last 400-unit gravel road from the old line. Keep the original taper in the terrain survey, then resolve it against the actual stock road with `--join`. The taper must not appear in the finished field. Preserve the [other inherited approaches](../../workers/W103-report.md).

[Ground review](../ground-review.md), d1 / d2 / d3. Survey TED prefixes `82e3e0912242` / `39304d66995f` / `68c97b926c8d`. Production after scenery and the R06 join: `5ce22d952dc9` / `b87f95a50e4e` / `f6201281b833`. HQ ground heights south→north: 0→36, 36→11, 11→9. Front gaps 5720–5800 / 5800–5840 / 5800–5880. Buildable ratios 1.028 / 1.010 / 1.019.

1. **Capture.** 838×683; shift −560 rows (−22400 units), `[591:807]` → `[31:247]`. All 13 layers exact d2/3. D1 stock wall exception: non-buildable paint from row 225 and relief from 230 through 246. Retained prop IDs and shifted XY: 89 / 38 / 0 including skirt. All six HQs and 14 flags in correct SHARED regions.
2. **Join.** No oriented ridge or bank failure. The older literal copy test rejects the stock wall, and its steep belt limit rejects all three.
3. **Period.** IGN 5 m relief and État-major 1820–66: D 903 links villages; open farms give way to the Jurée and Ognons woods. Use Vionville's east street and the enclosed farm east of D 903, not a second Rezonville on captured land. Gravelotte centre lies beyond d3.
4. **Continuity.** No flagged new turn ≥50°. At y=15520→−6880 exact XYZ and widths: d2 R01/R06 at x=−8699.52/6632.07 (400/240); d3 R01 at −3751.67 (400). All with 150 ruts. R07 at −3497.73, R10/R11 at 1754.70/−7981.88 are 120 tracks. All 14 / 9 / 12 inherited layers match parent clips.
5. **Ends.** R06 paths 25/26 meet the old gravel at (10335.4,−6880), then ease from 400 to 240 with 150-wide ruts. D1 path 24 and d3 paths 15/16/19/29 exit at x=±13640; legacy flags both east and west pairs as straight cuts. Stock 5 and bend 51 are in the rear skirt. Stock 62 ends at (6456,−13308) in play, open but inherited verbatim.
6. **Junctions.** D1 R04b connects R04 to R03 through Vionville. Keep Rezonville's splayed junction. D3 R10b and R13 meet R10 and R12; R15 follows the period woodland ride across R10 and R14S to the east rim.
7. **Wear.** New/captured detail 14.5/13.4, 15.0/13.0, 14.4/13.7. Visible painted craters 80 / 102 / 77; d3 crater row step 2.01 against 2.8 maximum.
8. **Access.** Period wood→blocking %: 5.31→2.32 / 7.79→0.57 / 18.90→5.30. Largest stand 12.86 ha; tight/broad tree maxima 6.81/8.07% overall, 14.09/16.50% middle. D1 clears 3473 Dense bits only on reserve, retaining Brush on 3269. No dense road overlap or blocking water. All 24 magnets on reserve; infantry and tank grid routes to every site.
9. **Works.** Whole firing/communication works fitting out of candidates: 4367/4967 (includes 131 stock examples), 4466/5492, 4652/5681. HQs fit; no conflicts. Leave others behind whole; no wire or emplacements carried.
10. **Overlay.** Compared all three TED road overlays with the period sheet. Tree types match stock. Redraw minimaps after changes. Independent overlay and picture review including the Metz join, rain/summer/winter settings on reopen, saved mesh and play remain open.

## Side effects
None. Offline layout data only, not an editor save.
