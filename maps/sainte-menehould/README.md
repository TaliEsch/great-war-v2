# Sainte-Menehould · Cheppy to Vauquois

Region 14 needs a new first field (region facts row 38, not the old random draw). Germans enter from the north-west, game south. +Y advances on 165°; +X points towards geographic west. The Varennes road leads out of Cheppy’s valley to two ways round the broken crest: the long western climb past Ridge 220 and the shorter eastern ascent. Use `--roads dN-roads.json` with the corresponding layout. D0 has no parent; D1 takes D0. Both fit the 745-column wooded-heights style.

## Reproduce the paper comparison

1. Use the expanded corridor, © IGN RGE ALTI (1262×1724) and Carte d’État-major 1820–1866 (1122×1532), Licence Ouverte 2.0. Verify the manifest: EPSG:2154 bounds 847994,6900244–853041,6907138; SHA-256 prefixes `2ea4a63db665`, `a7eea0409b94`. Both cover all 1,041,510 samples.[1]
2. Use proof `compute_en_grids` once on **1398 rows × 745 columns**, south first, corridor centre +4800, origin and bearing as in the layouts. Bilinear `_sample_raster_en` at cell centres, 40 units (4 m) apart. Keep raw heights in metres as float32. D0 `[0:838]`, D1 `[560:1398]` give the same samples as centres −6400 and +16000 separately. No stretch.
3. Compare with survey 5 `condition_corridor_dem(slug, raw, E, N)` on a scratch copy of the whole pair, slug `sainte-menehould`. Use `apply_wood_override` on the same grid with an empty starting mask. Slice **after** both operations. Export playable copses and connected contexts, plus the open fringe described below. No Pit raster; channels come from `streams`. Apply the proof road, reserve, wood and crossing clearances, preserving D0 in the transfer.[2]
4. Check `0.16 × hypot(dZ/dX, dZ/dY)` using 4 m differences (central inside). Raw D1 peaks at 284.9 m, no cells over 0.154. The dated comparison peaks at 288.9 m; 2,299 samples change (−20.42 to +4.56 m), none on D0. **231** exceed 0.154, all on the crest; none west of E850400 or east of E851180. The earlier survey’s 206 used a different fetch and integer rows instead of half-cell Y centres. Do not force that count.

The seven permanent bowls represent the hill after 14 May 1916, not exact surveyed rims or damage from play. Number them west to east. The old summit street and a hypothetical trench along Y=−380 intersect bowls 2 and 4–7; the street only grazes the May bowl (2). R19’s nearest edge stays about 395 units outside the modelled outer lip of 7. No crest objective, deployment or scripted craters. Raw relief alone **does not** supply this mine line; verify the permanent relief transfer before production.

### D1 supplement · broken wood above the lower lane

The olive wash surrounding N and running down to X matches Ridge 220. Survey 5 omitted it. Trace the outer edge, not the hachure strokes or the blue valley meadow. It indicates woodland extent, not continuous dense canopy.

- On the paired grid, rasterize `period_wood_addition_xy` in D1 coordinates (paired row 978.5 is Y=0) with survey 5’s polygon mask. Union with the period woods, close then open once as in the survey. The difference from the original mask is the addition. It touches no D0 cell.
- Run `copse.select` on that difference only. Append 560 empty rows at +Y for the selector’s fixed three-field frame; discard them afterwards. No rescaling or third field. For D1 combine the selected cores with the original woods and retain the selector’s open fringe separately. Clip both to play, then label connected cores. D0 keeps its original archive byte for byte. Run ordinary proof selection and clearances, not edits to rendered layers.

## Eleven checks · paper only

1. D0 `[591:807]` → D1 `[31:247]`, subtract 22400; survey heights and kept woods agree. Recheck every finished layer later.
2. No new steep belt at the cut. D0 spans 153.1–226.2 m, D1 171.1–288.9 m. Mean Allied minus German height −0.2 / +16.3 m.
3. Keep Cheppy, the forge, Papeterie, the ridge copses and lower Vauquois lane. Do not restore the lost summit street.[2]
4. R01 gravel runs through both fields. Protect R01/R13/R17/R18 mouths near X −6971/+10088/−12842/−85, widths 320/240/150/150. Independent smoothed lines differ by <0.22 units before the final tie.
5. R06 starts at the last houses on the near bank, not a crossing. All other ends join or reach the rim. No taper order.
6. R03/R25 meet R06 at the upper fork. Keep both forge approaches and the two ascents. No internal turn ≥50°; check final splines and ruts again.
7. Match wear across the cut in production. No wear or battle state supplied here.
8. All eight entrances per field reach every site on paper. Each 1600-unit inward ray clears surveyed water by ≥553. Dry 440-wide lanes across Y ±5300: D0 X −9000/+6200, D1 −7800/+6200. D1’s left Allied entry can turn at X −12120 and pass above the wood at Y 6100. All eight D1 entries connect at that width using the crossings. Recheck movement after rendering.
9. D0 N (4340,10020) uses a sheltered hollow 5500 from the rear, within the 5540 limit. D1 S (4340,−12380) fits whole. Of 5960 firing/communication candidates, 4818 fit and 1142 stay behind whole. No wire or emplacements.
10. Reviewed both period overlays, the revised D0 ridge bend at the forge crossing and the same-axis summit comparison. Repeat with final paint before saving.
11. Buante (80, Pit) and Vauquois hollow (40, open) continue at X −11740 and −2306. All 1073 shared wet cells match including the eastern feeder. Inherit the mill crossing; only the second R17 crossing is new. Check both finished banks.[3]

**Deployment.** The D0 lines follow the eastern Cheppy ridge and turn back at the forge crossing. The lead’s landform trial measured local slope variation 0.553 there, up from 0.532 on the shallower front. HQ spans 24258 / 26622; gap 5760 on both bent fronts. German:Allied buildable cells 181690:177577 and 178220:171142. D1 nearest flag setbacks 1400:2640. Dry horizontal basic firing centres A/B/X/Y, endpoints X ±960: D0 (−8140,−7580), (9620,−5180), (−4780,4420), (5780,6020); D1 (−4300,−5980), (2420,−4380), (1460,6820), (6260,6820). At least 700 units spare beyond exclusion masks.[4]

[1] © OpenStreetMap contributors (ODbL), modern exclusions only: bounding box covers 54.35% of D0 play and all D1. No modern linear work or quarry detected. D1 scanline advisory (0.110 m high-pass RMS), not an earthwork. No correction.

[2] Survey 5 excludes wet meadows and later reforestation. Whole/midfield real → blocking shares (%): D0 2.73/0 → 0.54/0; D1 22.79/9.48 → 2.65/3.07. D1 with open fringe 3.45/3.47; largest kept stand 5.66 ha. The new stands screen the approach from X but leave a 1960-unit clearing around N. No rendered canopy claim.

[3] Widths are play widths. Keep the three D0 road openings and clear reserve strips. Omit uncertain modern ponds and the former pond as standing barriers; the sheet supports meadow drainage, not a measured impoundment. The marsh head is an interpretation, not a surveyed spring.

[4] Use `field_recipe.lines`, midpoint splits, both fort-grid phases. Exclude home and captured ground, reserve, `frontage.protected`, kept woods and open fringe, all water, grade >0.154 and five cells either side of smoothed roads. Test both cells bracketing each endpoint; subtract 60 units from minimum distance to forbidden cells. Require ≥260 spare. Examples only, not placed trenches.
