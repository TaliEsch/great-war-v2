# Hazebrouck · Wulvergem to Loker

Region 57 starts Allied. A fixed opening field replaces the random draw. Germans advance from Lille along +Y. The farm lanes converge below Lindenhoek; the next fight starts there, with a choice between the saddle beside Monteberg and the longer road round Kemmel. Beyond the crest, Loker and Scherpenberg guard opposite ends of the valley. Passchendaele stays on Ypres.

## Interface

Use `hazebrouck-d0.json` through `hazebrouck-d2.json` in order with the [common recipe](../production.md#inputs), the Belgian projected sheet and matching private masks. No parent on D0; subsequent fields inherit the preceding clean field. `FAR_20X25_MAP_05_1916` supplies style only. Coordinates are local game units; `places` are search points, not building footprints.

- Digitaal Vlaanderen, DHMVI 5 m relief (`5643b3859984`) and Vandermaelen 1846–54 (`b3b1732b0786`), Modellicentie Gratis Hergebruik v1.0. Survey 14 approach, survey 5 hills. Modern exclusions only: © OpenStreetMap contributors, ODbL, survey 14 (`1cfc598cbb04`) over all three fields. No memorials, war cemeteries or postwar command bunker.
- Belgian grid EPSG:31370: E 41902.342, N 164060.905 at 290°. Production EPSG:2154: E 688410.692, N 7075618.166 at 288.9361°. Use the latter once on the resampled sheet, not as another rotation of the masks. Back-projected grid differs by at most 11.06 m from the Belgian survey. No gaps at the rims. Full corridor 27.98–153.37 m TAW; one datum, scale 0.16.
- Stack south-first `wood_em` masks `370db2a4bbbf`, `3248c7fc43bc`, `b00273693bc1` at rows 0/560/1120. Use the full-resolution outlines, not automatic colour or the farm-tree symbols. Reserve all three fields' arrival strips, inward lanes, fronts (260 units), sites (HQ 1960, flag 960, entrance 840), beds and roads plus five cells, and bank boxes below. Run `copse.select` once, label the connected stands once, then slice. No added trees.

## Invariants · paper checks, D0 / D1 / D2

1. **Capture.** Centres −6400 / 16000 / 38400. Each 838×683 window shares 278 rows including rims, 216 playable (`[591:807]` → `[31:247]`). Both raw wood overlaps identical. North HQs at (−4300,11620) and (−6220,11620) transfer at y=−10780. Copy every built layer at production.
2. **Relief.** Survey 14 and 5 heights agree across the first 216 rows. No detected artificial bank or quarry. Mean Allied height advantages 6.9 / 6.1 / 20.8 m. Avoid the isolated steep Rodeberg sample near (−5000,13960); recheck generated seams.
3. **Period.** Keep the château park and Lindenhoek copses on both windows, both wooded summits and the Loker street fan. The dark trace uphill of the Stuiversbeek head (−3260,−5200) is not the Vrooiland lane.
4. **Roads.** Both full joins retain identity, surface and width for 21 / 12 roads; clipped centre lines differ by <0.05 unit from decimal rounding. Sheet bends ≥50°: H03 Wulvergem, H21 Dries (both windows), H28 Klokhof, H36 Monteberg, H42 Douanestraat and H52 Ommegang.
5. **Ends.** All other roads meet or leave the frame. H75 and H78 serve farm buildings; H77 ends at the hilltop buildings. Do not extend it through Rodeberg wood. Within 600 units of a playable edge, `fade_start` and `fade_end` prevent projection past a surveyed junction or stub (10 / 5 / 5 ends). No `--fades` or width change. H16 stops at Dries, H34 at Brulozestraat; at (−12660,3920) H44 and H65 meet H43, the only outward arm.
6. **Forks.** Keep both converging approaches and both exits at H04/H05 (−540,2920), the park and village branches at Kemmel, H26–29 on the saddle, and the Douanestraat, village and ridge arms at Loker. Do not turn sheet borders into lanes.
7. **Wear.** Use common fixed ground detail. Compare wear on either side of both joins after generation; no battle damage baked here.
8. **Access.** Real → blocking / open woodland (%): 3.22 → 1.82 / 0; 12.59 → 7.83 / 0; 7.92 → 4.78 / 0. Middle: 0 → 0 / 0; 21.20 → 13.93 / 0; 5.16 → 3.56 / 0. Largest stands 4.59 / 11.63 / 8.46 ha. No Pit. All eight entrances per field have clear 1600-unit exits and grid routes to every site. Separate 11-cell tank and 5-cell foot approaches throughout; D1 A crosses midfield at x=−9280/−8000, X at −3160/−120, Y at 5320/6600.
9. **Works.** Whole firing/communication spans fit 3758 of 4808 and 4426 of 5434; leave the rest behind whole at the rear strip. Both HQs fit. No wire or emplacements carried.
10. **Overlay.** Reviewed dated road and water overlays and both deployments. Front gaps 5680–5840 / 5640–5920 / 5640–5840; buildable ratios 1.054 / 1.007 / 1.062. Back strips 1040, side strips 1360 (end gaps 60/20). Closest flag–HQ pairs: X–N 6331.27 / X–N 6670.32 / A–S 5834.60.
11. **Water.** Open 40-unit brooks. Three / five reaches in the full joins, including the Willebeek branches and Lindebeek. At the playable seams H56 crosses x=11575.56 and H62 x=10030.77. Interior heads mark the first surveyed wet reach, not proven spring structures. Keep the roads open over the channels.

Horizontal Basic bank centres by sector, A–C then X–Z where present. Both halves clear of beds plus five cells (±34×10); no dense or open trees within ±46×22 cells. Maximum sampled grade 0.0615. Flat lanes are not embankments.

- D0: (−8140,−5980), (1460,−5980), (5300,−4380); (−7660,4420), (−1420,5220), (8180,3620).
- D1: (−5260,−5980), (8660,−3580); (−9580,7620), (5780,7620). One corner cell of B touches the extra five-cell flat-lane buffer (1/1449), not a raised bank.
- D2: (−4780,−3580), (3380,−5980); (−7660,4420), (2420,6820).

## Side effects

None. These are layouts, not generated terrain, navigation, editor or play evidence. Recheck actual prop clearances, canopy and forest floor after generation.
