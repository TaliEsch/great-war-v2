# Metz · advance from Vionville to Gravelotte

**Roll 3 · hold before Save As.** Region 20 starts German. Allies attack up the field (+Y, bearing 060°). Nancy and Bar-le-Duc name `FAR_20X25_MAP_06`, not Verdun's MAP_02. Use `FAR_20X25_MAP_06_1916` for d0 and style. Hold the captured HQ while the attack swings from the Flavigny valley to Rezonville's junction and then the wooded Mance crossing.

| Accepted layout (SHA-256 prefix) | Leaf | South → north HQ (x,y) | Flags per side |
|---|---|---|---|
| metz-d1.json `34b891f4e979be14` | `V2_METZ_D1_VIONVILLE_FLAVIGNY_1916` | −1420,−10780 → 5300,11620 | 2 |
| metz-d2.json `b57d23fa21abbc78` | `V2_METZ_D2_REZONVILLE_1916` | 5300,−10780 → −6220,11620 | 3 |
| metz-d3.json `16556315010a0eea` | `V2_METZ_D3_REZONVILLE_GRAVELOTTE_1916` | −6220,−10780 → 1940,12420 | 2 |

## Recipe

Use the private trial's [batch commands and checks](../meaux/README.md#batch-commands) with `L` set to the accepted Metz layouts. Use the corresponding smoothed roads and stored masks, including the full `metz-d3.npz` corridor export. D1 selects the dated stock predecessor from the layout. Use only the production recipe's explicit fade file.

```bash
field metz-d1 --fades maps/metz/approaches.json
field metz-d2 --parent "$batch/metz-d1/clean"
field metz-d3 --parent "$batch/metz-d2/clean"
```

## Proposed road corrections after roll 3

`d1-roads.json` closes both ends of the Vionville connector. It does not extend stock paths or change the separate R06 fade. `d3-roads.json` ties R10b and R13 into their trunks and follows the clearest État-major woodland ride (R15) from R12 across R10 and R14S to the rim. Do not interpret parcel lines as extra rides. Check the resulting curves and clearances again.

## Before the editor · d1 / d2 / d3

TED SHA-256 prefixes: `c1bc1ba7ef6e` / `0a8da61ad310` / `25494ab75cf2`. HQ ground heights south→north: 0→36 / 36→11 / 11→10 units. Front gaps 5720–5800 / 5800–5840 / 5800–5880. Buildable ratios 1.028 / 1.010 / 1.022.

1. **Capture.** 838×683, shift −560 rows (−22400 units): `[591:807]` → `[31:247]`. All 13 layers exact d2/3. Legacy d1 fails at stock wall: non-buildable paint from row 225 and relief from 230 through 246. Retained prop IDs with shifted XY: 89 / 38 / 0 including skirt, 66 / 33 / 0 inside playable Y. All six HQs and 14 flags in correct SHARED regions.
2. **Join.** No oriented ridge or bank failure (d3 y=8000–10000 correlation 0.009). Legacy steep belts still fail at 9.18 / 7.59 / 8.79% against 0.5%.
3. **Period.** IGN 5 m relief and État-major 1820–66: D 903 links the villages; open farms give way to the Jurée and Ognons woods. Leave tank passages across the ravine.
4. **Continuity.** No flagged new turn ≥50°. Parent y=15520→child −6880, exact XYZ and widths: d2 R01/R06 at x=−8699.52/6632.07 (400/240); d3 R01 at −3751.67 (400). All with 150 ruts. R07 at −3497.73, R10/R11 at 1754.70/−7981.88 are 120 tracks. All 14 / 9 / 12 inherited layers match stock or preceding clips.
5. **Ends.** No d1 stock mouth. R06 paths 25/26 taper from 6/6 at (10450,−6860) to 240/150 at (10395,−6353), 510 units. D1 path 24 and d3 paths 15/16/19 exit at x=±13640; legacy flags the two west exits as a straight cut. Stock 5 and bend 51 are in the rear skirt. Stock 62 ends at (6456,−13308) in play, open but inherited verbatim, not a seam cut.
6. **Junctions.** Rezonville's main arms present. **Open:** ignoring coincident wheel marks, d1 Vionville connector R04b ends 321/364 units from R04/R03, d3 R13 starts 403 from R12. R10b comes within 121 of R10. The period woodland ride from R12 across R10 and R14S to the east rim is missing.
7. **Wear.** New/captured detail 14.7/13.4, 15.0/13.1, 14.4/13.8. Visible painted craters 66 / 96 / 89; d3 crater row step 2.05 against 2.8 maximum.
8. **Access.** Period wood→blocking %: 5.31→2.32 / 7.79→0.57 / 18.90→5.40. Tight/broad maxima 6.79/8.08% overall, 13.69/16.06% middle; largest stand 12.86 ha. No dense road overlap, Pit or blocking water. D1 removes 3473 Dense bits only on the arrival reserve, retaining Brush on 3269. All 24 magnets on reserve; infantry and tank grid routes to every site.
9. **Works.** Whole firing/communication works fitting out of candidates: 4367/4967 (includes 131 stock examples), 4466/5492, 4652/5681. Inherited HQs fit; no conflicts. Leave others behind whole; no wire or emplacements carried.
10. **Overlay.** Compared each TED road sheet with the period map. Tree types match the stock donor. Minimap headers checked; redraw after changes. Still owed: independent overlay and picture review including the Metz join, rain/summer/winter settings on reopen, saved mesh and play.
