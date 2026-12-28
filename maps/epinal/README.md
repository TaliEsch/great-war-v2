# Épinal · the road to Bruyères

Region 9 starts Allied. The Germans come from Colmar on the south edge; map +Y points WSW (250°). All three fields are new. The stock draw is not a predecessor.

- **D0 · Domfaing – Brouvelieures.** Take the bridge road or pass the mill and follow the village street around the spur of the Bois de Fouchons.
- **D1 · Monplaisir – Prés de la Bouillante.** The Germans descend from the spur. The French can follow the open Arentèle valley from the opposite end to reach the crossings first.
- **D2 · Forêt de Faîte – Les Hauts Bois.** Five rides meet above the valley. The cart road past the farm clearing lets a column turn the ridge without fighting through that junction.

## Interface

Use [the field recipe](../production.md#surveyed-french-valleys), the continuous Épinal geography index and the reviewed south-first masks by map ID. Use `FAR_20X25_MAP_05_1916` for river-country style only. Start without a parent, then supply the previous `clean/` on each advance. Pass the dated anchors explicitly with `--places`; they are search origins, not compulsory buildings.

| Layout | Places | HQs S → N, m NGF | Local rise S / N, m | HQ span | Nearest flag | Buildable S/N |
|---|---|---:|---:|---:|---:|---:|
| [D0](epinal-d0.json) | [Village streets](d0-places.json) | 386.99 → 535.94 | 9.06 / 22.92 | 23,442 | S–A 5,236 | 1.075 |
| [D1](epinal-d1.json) | [Valley forks](d1-places.json) | 535.94 → 488.76 | 22.92 / 6.01 | 22,727 | N–Y 6,108 | 1.036 |
| [D2](epinal-d2.json) | [Farm clearing](d2-places.json) | 488.76 → 402.57 | 6.01 / 4.78 | 23,386 | N–Z 6,150 | 1.023 |

Rise is the height range in an 800-unit square centred on the HQ. IGN RGE ALTI gives playing ranges of 359.95–550.66, 384.52–568.48 and 374.02–560.90 m. Use `Z = 1.52 × metres NGF − 461.9765` before grading on all three. This puts the opening fifth percentile at 95 and the D1 high point near 402. Use 15–38 units for the woodland mounds, no large pits, four medium pockets and 800 small pits on the opening field (650 on new ground). Higher mounds left the approach to Domfaing too steep. All three dry layouts now fit both armies’ Basic trenches and keep the reserve lanes clear. Repeat on the editor saves.

**D2 C verified on paper.** Moving C four cells west to (9120, −4300) leaves 3,320 units to the east edge. At 398.69 m it clears S/N by 9,321/15,920 units and dense wood by at least 3,151. The nearest water and road edges are 1,849 and 2,105 units away. The B/C split is x=5340; C’s first firing cell centre is at x=5380. Both firing steps fit their own sectors.

## Invariants · [eleven paper checks](../../docs/designs/map-layout.md#checklist-before-the-map-editor)

1. **Capture.** At both joins move 560 rows: `[591:807]` becomes `[31:247]`. Sampled relief and all four paper masks agree. Inherit N as S at (−1420, −10780), then (2420, −10780). Check every generated layer in both directions.
2. **Relief.** One Lambert-93 frame, 4 m cells, 40 units per cell, centres −6400 / 16000 / 38400. No independent levelling. Check for a new ridge at each cut after grading.
3. **Period.** IGN Carte d’État-major 1820–1866 and RGE ALTI, © IGN, Licence Ouverte 2.0. Both cover all three frames. OpenStreetMap contributors (ODbL) supply modern exclusions and an outlet cross-check only. Omit later works, basins, tower and roundabout. Track names are descriptive; alignments through hatching and the mill channels are approximate.
4. **Roads.** At y=15520 → −6880, R02 crosses twice at x=−7216 and −6235 and R03 at −7909.47, all width 240. At the second cut R24 turns back across x=3260 and 4128, width 120. Keep the fork turns at R08/R13, R10/R11, R14/R15, R18/R19 and R25/R26. Round the R08 approach to R11 and the R23 shoulder in the common smoothing pass, then check the finished curves.
5. **Ends.** Clip the full lines at the outer rim, not the capture seam. D0 R16/R18 carry the junction with R03 outside play. D1 R01/R04 continue to the south rim; R24 enters and returns through the north rim. D2 R16 is only the far corner of the valley road. Do not add a spur to make a clipped line look longer.
6. **Forks.** R01 keeps the Brouvelieures loop R04/R05 and the R06, R09 and R10 branches. R08 and R13 meet above Domfaing. R03, R16 and R18 meet at the valley entrance. The two through rides R24/R25 and R27 share one five-arm knot at (−5800, 1620); R29 leaves R25 farther uphill. Follow the black ride marks, not the red district boundary. The exact ride junction is a reconstruction, not a claim that all modern tracks existed.
7. **Wear.** No baked battle damage or seasonal variant. Keep living woods, roads, water and sites fixed. Only local banks and light pits where justified; compare finished ground separately.
8. **Access.** Four arrivals per side on the reserve; flank entries are at least 900 units behind their own front. Front gap 5,760. The dry screen excludes dense wood, Pit and slopes ≥0.154, uses a five-cell obstacle clearance and allows wet beds only at road approaches. Allowing detours, both flank screens connect all starts, flags and arrivals on the revised masks (16, 14 and 16 points). See the stricter check below. D1 A has 738 units to the road, 1,176 to water and at least 1,166 to dense wood. The captured D1 HQ has 2,809 to the Pointhaie road. Recheck crossings and vehicles on the finished mesh.
9. **Works.** Each `firing_banks` coordinate is the paid horizontal Basic centre in its numbered sector, A–C south (F2) and X–Z north (F1). `woodland_clearings` are the original tree reserves (±46 by ±22 cells inclusive), not deployment coordinates. The closest wet bed is nine cells outside a reserve. Check whole firing and communication trenches and HQs after generation. Never carry wire or emplacements.
10. **Overlay.** Reviewed the period road and water sheets, paired strips and approach plots. The farm east of the R26/R27 fork is not evidence for a village on the ridge. Review scenery, roads, minimaps and the stock comparison after generation.
11. **Water.** The Arentèle (80) and Pointhaie feeder (40) cross the first cut at x=−7766.67 and −11855. No channel crosses the second playable cut. The Arentèle clips only the outer eastern rim. Check the last two off-play Arentèle points against the graded valley: raw relief rises there. Spring coordinates are estimates from wet meadows and descending ground, not mapped outlets. Near D2 Z only the short lower hollow is retained; the later stream confirms the eastern outlet, not a historical spring head.

The IGN État-major (1820–1866) shows a narrow meadow beside the forest buildings at about 407 m. Its inferred spring at D1 (2520, 16060) lies 540 units beyond the playable edge. Keep the entire stream trace but declare the source only at D2 (2520, −6340), where it enters play. The other declared tips, one on D0 and two more on D2, are also inside play and each has one neighbour.

## Command grid and approaches

**HQ access.** The original horizontal centres were off the stock connector grid. D0 starts at (−4780, −11580). Its north HQ at (−1420, 11620) keeps opposing approaches both before and after capture, unlike the closer crest candidates. D1 and D2 end at (2420, 11620) and (9140, 11620). Each transfer subtracts exactly 22,400. All six 49-cell horizontal spans clear the paper obstacles. The first shared HQ needed 1,064 open-tree cells cleared once across the join.

**Flag access.** On raw masks the advance-only screen found a tank lane and an opposing infantry lane to midfield for every HQ, but no such pair for D0 Y, D1 Y or D2 A, B, X and Y. That screen forbids backtracking and is not the production defence check. The later dry field accepted the lanes, paid starts and banks before the R26 surface change.

**Paid firing banks.** In the first dry D0 defence check, not one of twelve Allied 02 candidates fitted. At (2900, 4420) movement blocked 13 cells, rising to 102 with scenery. The revised 93×45 reserve removes 313 dense cells from the paper input, not from a generated field. The spur track brushes the paper footprint; the dry check found no wet or surface obstruction there. Keep all six reserves. The actual D0 firing centres at A, B, C and X differ from their original clearings. The listed reserves also give dry alternatives for sectors where the first generated choices crossed open brooks. D1 and D2 use the same connector phases, sector bounds and separation rules. Recheck all positions after scattering trees and props.

On D2 the first dry field left German sector A without a paid Basic. Of the two alternatives with clear lanes, (−5740, −3580) had fewer obstructed cells including scenery (298 vs 324). Its full reserve required removing 510 dense and 27 open-tree cells, compared with 676 and 180 at (−5260, −4380). Y at (500, 6820) was already clear of trees. Both flank screens still connect all 16 sites and arrivals. Recheck the paid placements after changing the farm road.

## Crossings and woods

**D2 supply road.** R16 clips the outer rim, leaving no visible carriage road on the new ground. The État-major sheet shows a lane along the clearing at Les Hauts Bois beside farm buildings. R26 links the ridge fork on R25 (4320, 9260) to the farm fork on R27 (10120, 2420) and exits east at (13660, −220). Treat this as the cart route for timber and supplies: 240-unit minor gravel with the standard paired wheel ruts. The improved surface is a gameplay inference, not evidence of period paving. Keep the interior rides narrow.

The existing line stays at least 6,660 units ahead of the capture cut, crosses no water and turns at most 36° between chords. It passes west of the meadow head before turning east below it. The closest fit is the upper right corner of the Z firing step: about 58 units clear of the proposed gravel edge before smoothing. Check that corner, the farm fork and the visible wheel marks on regenerated ground. No changes to the bank, trees, stream, junctions or endpoints.

Only the 120-unit Mortagne blocks movement. Leave 720 units clear at R10 (9840, −7660) and 640 at R11 (9480, −9380). The first dry generation put one Pit cell on R10 at (10120, −7500), 322.49 units from the crossing centre, just outside the original 320-unit radius. The extra cell on each side extended that radius to 360 and cleared the conflict on regeneration.

R10 crosses the Domfaing brook and the 60-unit mill leat separately before the river; R11 crosses river and leat separately. Keep R06 over the Faing hollow, R08 over the brook and southern split, and R09 over the branch mouth dry. Check the valley road, R03 bridge, R17–R22 meadow crossings and both approaches to each deck after smoothing. Open water is not a Pit.

Corrected period forest, selected once on the full corridor. Keep Bois de Fouchons continuous across the district tint. Reserve the roads, beds, sites, banks and both flank lanes before selecting irregular cores and open fringe. The largest connected core covers 16.43 ha. Figures are percentages of play, with the central ±5,000 band in parentheses. Floor is a three-cell expansion estimate, not finished paint.

| Field | Real | Blocking | Open | Combined canopy | With floor |
|---|---:|---:|---:|---:|---:|
| D0 | 31.86 (17.07) | 5.846 (4.866) | 2.389 (0.675) | 8.235 (5.541) | 11.095 (7.867) |
| D1 | 80.57 (69.53) | 11.969 (14.137) | 7.707 (6.461) | 19.676 (20.598) | 25.125 (25.657) |
| D2 | 79.49 (77.06) | 9.912 (12.817) | 7.910 (10.040) | 17.822 (22.857) | 23.056 (29.287) |

## Side effects

Paper data only. No generated terrain, navigation, editor or play result.
