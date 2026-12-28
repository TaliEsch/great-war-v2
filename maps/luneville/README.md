# Lunéville · the Amis valley and the Parroy flank

Region 101 starts Allied. German +Y runs from the ENE on bearing 245°. All three fields are new. Two flags per army keep the decision between the open valley shelf and the sheltered approach along the wood. A third would turn the connecting ride into an objective instead of a way to outflank one.

## Ground

Heights in metres NGF from IGN RGE ALTI, not engine Z. The valley readings are points on the Amis, not field minima. Coordinates are local game units.

- **D0 · Bois d’Emberménil.** South command 276.4, north 259.2, valley 246.8 at (−10920, 13760). The open 297.6 m shoulder at (−10520, −6640) overlooks the western approach. The ride divides the wood; keep vehicles on dry ground rather than sending them across the R18 footbridge.
- **D1 · Emberménil.** South command 259.2, north 254.9, valley 241.2 at (−12200, 14720). Keep trees on the 311.3 m Parroy crest at (6880, −2040) and on the tongue across the sheet seam. The infantry opening passes below it near (3400, −2300), between the summit and the village. D161 runs along the opposite shelf.
- **D2 · Laneuveville-aux-Bois.** South command 254.9, north 249.9, valley 239.9 at (−12300, 370). Open the lower margin of Pantonviller before breaking up its wooded heights. Keep the naturally open 276 m shoulder at (3480, 8600) above C5 clear. D161 crosses Saint-Nicolas on the way to the village.

## Interface

Use [the field recipe](../production.md#surveyed-french-valleys) with the corridor geography index, the reviewed south-first masks by map ID, and the preceding `clean/` as parent on each advance. No stock predecessor. The 838×683 river-country style is compatible with `FAR_20X25_MAP_05_1916` for appearance only.

Use one scale on all three fields: `Z = 5.8 × metres NGF − 1375.375` before grading. The fifth percentile of the opening ground is about Z 80. Keep that datum through both advances. Use the lighter river-country scatter (800 small pits on the first field, 650 on new ground, four large pits and four medium pockets). Check the paid starts, reserve lanes and crossings on the finished ground and again after an editor save.

| Layout | Explicit `--places` | Closest HQ–flag (units) | Buildable ratio |
|---|---|---:|---:|
| [D0](luneville-d0.json) | None | S–A 6,515 | 1.054 |
| [D1](luneville-d1.json) | [Emberménil and Mont Laval](d1-places.json) | N–X 6,251 | 1.000 |
| [D2](luneville-d2.json) | [Laneuveville outskirts](d2-places.json) | S–A 6,658 | 1.024 |

`firing_banks` are horizontal Basic centres in sector order: A, B south (F2); X, Y north (F1). Measure obstacle gaps from the nearest point of the 1,920-unit connector, not its centre. The [paid-start rule](../../tools/maps/mapformat/defence.py) requires 1,350 units to every flag, 2,700 to commands and 1,200 to entrances. Its footprint is 69 × 21 cells, including both ends.

`woodland_clearings` are the original paper openings, **not** deployment sites. Keep their ±46 columns and ±22 rows free of dense and open trees across the joined corridor. They include clearance for tree scatter and need not be centred on a Basic. The place anchors are search origins only.

Replaying the joined selection changed no blocking, context or open-tree cells. On retained clean ground the paid-start test accepted all 12 centres in their numbered sectors with arrival lanes protected. The nearest flag clearance was 1,390 units (D1 B). No footprint contained trees, blocked cells or ground at or below the water plane. This is not a five-cell setback from every mapped brook: the open shallow survey touches D0 A and B (4 and 23 cells) and D2 X (63 cells). Recheck those three on the finished wet ground. The larger clearing boxes, not the paid sites, keep the seven-cell minimum from the paper beds.

## Crossings to verify on finished ground

All brooks are open, not Pit. Widths below are **bed / road in game units**, not historical bridge measurements. A line on both banks supports a through road, not a particular bridge or ford. The dry sketch uses an 11-cell vehicle width and trial openings 19 cells across at R01, R03, R17 and R24 only. Check both shoulders after curve fitting. Keep a separate five-cell infantry approach.

- **D0.** Follow R03 over the Amis at (0, 5640), 80/220, then the Emberménil brook at (−5602, 11853), 40/220. Both continue on the dated sheet; ford, culvert or bridge uncertain. The second reappears at (−5602, −10547) on D1. R18 is a path bridge at (−10930, 13500), 80/120, **not** the vehicle way. D19 crosses the Amis in the skirt at (−11300, 16280), on D1 at (−11300, −6120), 80/280.
- **D1 → D2.** D161 (R17) crosses the orchard brook at (−9058, 1823), then Vaudrecourt at (−9580, 11380) → (−9580, −11020), both 40/280. Keep R22 along the forest margin: its lane continues across Vaudrecourt at (35, 9809) → (35, −12591), 40/120. This is a flank alternative, not another proved ford.
- **D2.** R22 reaches C5 over the Saint-Nicolas tributary (8677, −1161) and the main brook (10083, 1685), both 40/120. Neither is on D1. Use the lower D161 crossing towards Laneuveville at (−11500, 3960), 40/280, rather than counting on R22 or the R31 track crossing at (−10037, 4945).
- **D2 north-east rear gap.** The R24 ride continues from the C5 fork through the R32 junction, across the Pantonviller brook at (10890, 13736), 40/120, and into R27. The crossing type is entirely unknown. Without an open crossing the dry sketch isolates arrival N2 at (9700, 15000). **This is not a certified vehicle route.** Verify that gap separately from the D161 through route.

## Invariants · [eleven paper checks](../../docs/designs/map-layout.md#checklist-before-the-map-editor)

1. **Capture.** Advance 22,400 units. Copy `[591:807]` to `[31:247]`; blocking, context, open trees and Pit agree exactly both ways. Translate each captured north HQ to south without moving it across the field. Finished layers still need comparison.
2. **Relief.** One continuous IGN grid, Lambert 93 origin (972879.541, 6844160.807), centres −6400 / 16000 / 38400. No missing cells. Inspect the graded joins later for artificial ridges.
3. **Period.** © IGN RGE ALTI and Carte d’État-Major 1820–1866, Licence Ouverte 2.0. Complete coverage. © OpenStreetMap contributors (ODbL), modern exclusions only: omit reservoir, later memorials, retention basin and modern access drives.
4. **Roads.** D19, D185 and D161 keep their lines and widths. D0 R01/R01W and D1 R22/R22E are separate visits, never connected along the raster edge. Check bends, ruts and shoulders on the finished splines.
5. **Ends.** R12 and R13 meet D185; no invented ford beyond it. R15 stops in the near meadow above the Xousse brook. R32 runs from the last secure R24 junction to the edge, not downhill across water.
6. **Forks.** Keep D19’s R14 and R21 approaches, R17 and R19 at Emberménil and the D185 arm beside the Amis. D161 feeds R20 and R26. R22 meets R23 and R24 at C5; R25 serves the orchard edge. D161 and C5 leave together at the village.
7. **Wear.** Preserve living woods and the same sites in every year. No baked battle damage, weather or seasonal changes here. Ground finish remains open.
8. **Access.** Four entrances per side with spawn zones, two rear and two lateral. Front gap 5,760; back strip 1,040, side strips 1,360. Vehicle / infantry midfield x near −5100 / 2840, −8000 / 3280, −8300 / 3880. Paper connectivity only, subject to the crossings above.
9. **Works.** D1 retains 4,663 of 5,716 paper candidates whole; D2 retains 4,260 of 5,307. Leave the others whole on the earlier map. Both commands fit; no wire or emplacements carried.
10. **Overlay.** Compared all three layouts to the corrected sheet. Preserve the Parroy tongue through the scan seam; blue-green meadow is not wood. Repeat on finished land.
11. **Water.** At y=15520 → −6880 the 80-unit Amis intersects the first join at x=−11656.7 and 4193.4 (headwater bend), the second at −12134.9. Emberménil brook crosses the first at −2843.6, width 40. D1 records two separate Amis reaches: the water leaves at (0, −16760) and returns at (−9912.6, −16760) after looping across D0. The split removes 246 false shallow cells on row zero without changing playable water or either join. Inland sources are identified individually.

## Woodland selection

Use the corrected sheet `2f09260ea9d9` and `wood_em` masks `c3c954cd3d60`, `0d3ff1e08a60`, `4d67d36de90d` (SHA-256 prefixes). Stack south first at rows 0, 560 and 1120. Reserve roads, water, both routes, commands, flags, arrivals and woodland clearings across the whole corridor before `copse.select`. Keep dense stands of at least 60 cells, use remaining surveyed trees as open canopy, favouring contiguous high ground. Cut the windows only afterwards. Largest dense stand 22.4 ha.

| Area | D0 real / blocking / open % | D1 | D2 |
|---|---:|---:|---:|
| Playable | 5.65 / 3.92 / 0.69 | 11.89 / 5.21 / 2.27 | 29.91 / 9.62 / 8.80 |
| Middle ±5000 | 4.80 / 2.71 / 0.99 | 20.77 / 9.93 / 4.79 | 41.00 / 14.20 / 11.03 |

## Side effects

Layout and landmark data only. No generated terrain, props, movement mesh, editor save or play result. See [the handoff](../../workers/W128-report.md).
