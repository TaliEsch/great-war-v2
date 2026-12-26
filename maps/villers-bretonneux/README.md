# Villers-Bretonneux · three paper fields

Region 37 starts Allied. Replace the random opening with new ground. Germans advance up the map (+Y, 265° from Péronne, not Noyon). The inn and the Bois du Sart divide the opening attack. At Bayonvillers the flanks can bypass the exposed centre. The captured village then feeds the lanes to Lamotte-en-Santerre.

## Interface
Use the [field recipe](../production.md) in order with `villers-bretonneux-dN.json`, the French `--geodata` index, matching private masks, `--roads dN-roads.json` and `--places dN-places.json` with the usual sources. Only D1 and D2 take `--parent`, always the preceding field’s `clean/`. Place points are search origins; keep the inn approach behind the front.

Survey D1 is the centre of the three-field strip. Use its EPSG:2154 origin and bearing, 4 m cells, centres −6400 / 16000 / 38400 game units. Use the opening survey’s reviewed `wood_em` masks. Check the sheet digest, origin, bearing and all 278 rows of each overlap. Join the masks before running `copse.select` once on 1958×683 centred at 16000, not the stock D1–3 CLI. Keep the D1 copse east of the village. The coloured district boundary across D2 is not a forest. Clear open fringe near captured flags on the common grid. Label connected stands before slicing south-first 838 rows at offsets 0/560/1120. Store blocking, context, open fringe, empty Pit and sheet digest per recipe. `kept_blocking_wood_pct` is the selection before route and site clearances.

Before slicing, remove only open fringe inside each captured flag clearance. On parent rows `[591:807]`, omit cell centres strictly within 960 units of a parent flag from the common `open_trees` layer. D0 Z (8000,9400) is the only hit: 248 cells. Without this step D1 redraws an arc across the old clearing at (8000,−13000), even though the trees themselves come from D0. Keep blocking, Brush context and all site clearances unchanged.

`production.Render` calls `layout_io.select_style_parent`: dry 683-column fields with ≥3% real woods select `FAR_20X25_MAP_06_1916` at D0 and D1; the declared family keeps that style at D2. No stock predecessor. The 838×683 style accepts the 776×621 layout under `scene.play_rectangle` (half-cell end rounding).

## Invariants · D0 / D1 / D2, on paper only
- HQ spans 24172 / 24258 / 27562; mean buildable elevations S:N (m) 89.5:85.6 / 89.5:92.0 / 92.3:91.1. Buildable ratios 1.059 / 1.013 / 1.002 after wood and reserves. Front gap 5760.
- HQs on lattice in Home; 3 / 2 / 3 flags each in numbered sectors. German forward flags 1760 / 1360 behind the front on advances versus Allied 3583 / 3120. Four arrivals each, including side entries ahead of flank flags; markers and +75 parents on reserve, ≥980 behind the line. Reserve 1040 rear, 34 cells each side.

1. **Capture.** Move `[591:807]` to `[31:247]` (−22400). Raw heights match; carry HQs to (−4300,−10780) and (6740,−11580). Verify all finished layers later.
2. **Banks.** Verified manifest and full IGN RGE ALTI and staff sheet coverage. Old OSM exclusion bounds cover 44.1% of D0 play (approach incomplete), all D1–2. Common exclusion removes A29 detections on all three; no residual straight earthwork or quarry detected. Raw seam grade p99 7.8 / 9.3%. Recheck finished relief, especially the eastern gully.
3. **Period.** IGN Carte d’État-major 1820–1866 (Licence Ouverte 2.0): Harbonnières fringe, estate rides, Bayonvillers, Lamotte and the Péronne–Amiens road. No modern roads used for layout.
4. **Continuity.** Smoothed `road_strip.sections` at 15520→−6880: National 360, Bayonvillers 280 and Diagonal 120; then National 360, VillageRim and NorthRow 240, NorthLane, Garden, NorthTrack and Common 120. Max centre differences 0.02 / 3.07 before `crossings.plan`; verify exact XYZ, widths and paired ruts after production. The 50° review applies to the smoothed knots, not the survey strokes. Raw corners can exceed it (D0 Cart, D1 Common and Village, D2 HighStreet and Corner). Recheck the rounded paths after fitting the junctions.
5. **Ends.** D1 OrchardTrack stops at (−3920,−1220) where the mapped cart track ends in fields. Other routes meet or leave. No fades.
6. **Forks.** Keep the inn crossroads, estate star, village approaches and garden fork. Fit branches with `junctions.connect` before clipping. At Bayonvillers, MarketWest ends where Market starts; Green and EastByway join the far end of Market, where MarketRise climbs to Church. Keep the sharp turn at this crossroads. Check all four arms on the painted layer, as the bend check stops at the ends of each road. EastLane and EastRoad project their shared tip onto the same rounded Church curve. On D2 both Lamotte and Line start on NorthRow. Captured roads come from the parent, not a retrace.
7. **Wear.** No terrain built. Compare banks, craters and surface detail on fresh and inherited ground after generation.
8. **Access on the earlier paper survey.** Real→retained wood 20.01→7.56 / 3.20→1.42 / 1.68→0.30%; middle retained 12.11 / 0 / 0.28%. Open fringe 1.76 / 0.13 / 0%; largest stand 12.87 ha or less. With woods closed and five cells of clearance, both midfield flanks connect to each site; all entrances and inward probes (1280 rear, 1600 side) share one component. Not navigation proof.
9. **Works.** Predict 4014 inherited wood cells in D1’s rear `[31:57,237:523]` bounding box: movement 36→32 (Brush only), same context, not new brush or Pit. Both rear probes stay ≥1530 from wood. Verify actual movement, whole firing/communication trenches and HQs later; no wire or emplacements.
10. **Overlays.** Three private period/control sheets and two enlarged joins reviewed. Check painted roads and actual exits again on saved layers.
11. **Water.** Dry folds across both joins. No period channel or ford. The small uncertain pond at (−3231,13219) on D1, (−3231,−9181) on D2 lacks period support; omit on both.

## Side effects
Layout data only. No registration, generated assets, editor or play evidence.
