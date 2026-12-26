# Labuissière · Lens lanes to the Double Crassier

**Paper only · region 105.** Start on new ground, not a random draw. Germans enter from the east at the bottom and advance west (270°, +Y); true north is right (+X). On D0 take the Lens crossing, the high shoulder or the village. On D1 use the gap between the tips, pass outside them on the left or come round from Loos on the right. Keep the view to Fosse 5 open.

## Reproduce the comparison

Use `labuissiere-d0.json` then `labuissiere-d1.json` with D0 as parent. Region facts 105, land survey 5 `labuissiere-d1.json` and the expanded Labuissière pair in the striking-ground manifest. EPSG:2154: E = 685062.693 − (Y + centre)/10, N = 7039022.412 + X/10; centre −6400 / 16000. Sample both 838×683 grids at 4 m cell centres, south first. Compare raw relief with survey 5 applied once to D0 plus D1 `[278:]`, then slice at rows 0 and 560. No field-specific terrain edits.

- © IGN France, RGE ALTI (`ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES`) and Carte d’État-Major 1820–1866 (`GEOGRAPHICALGRIDSYSTEMS.ETATMAJOR40`), Licence Ouverte 2.0. Both cover the full corridor: box 681426,7037296–687739,7040749. © OpenStreetMap contributors (ODbL), exclusions only: D1 covered, much of the eastern approach missing.
- Survey 5 `wartime_features` (September 1915 Loos, Sheet 36c interpretation) and `wood_overrides`, not a claim that the older sheet shows the pits. The 1916 leaf suffix is the game style. Use the two bank axes, **not** the survey summary midpoint or today’s Base 11/19 cones. The reconstructed shapes and heights are estimates.

## Paper checks before the [field recipe](../production.md)

1. **Capture.** Advance 560 rows (22400 units). D0 `[591:807]` equals D1 `[31:247]` for both height samples and the period sheet. Copy every final layer. HQ (−7180,11620) becomes (−7180,−10780).
2. **Join.** Both tips straddle the join. NW centre (−2224,15427) is just 93 units inside D0 play; SE (−3274,14127). Five columns exceed 0.154 grade at the last shared row on the bank faces, not a continuous belt. Recheck after production; never cap the tips at the edge.
3. **Period.** At 38° from true north the 440×82 and 420×80 m banks leave about 86 m between toes. Keep Loos Crassier, Fosse 5 bank and yard, and the three miners’ rows distinct.
4. **Roads.** At Y = 15520 → −6880, gravel L01/L08 crosses at X = 9038.87/6961.89 (width 320/240), tracks L09/L10 at 1611.09/7501.25 (120 each). No ≥50° turn. Keep ruts continuous.
5. **Ends.** All 14/6 lines reach another road or the outer rim. No fades.
6. **Junctions.** Retain the Béthune crossings, Lens fork, Loos fan including the mill lane, and the fork towards Grenay.
7. **Wear.** Not measured on paper. Compare both sides of the final join for wear and detail.
8. **Access.** Period → blocking woods 0 → 0% on both. No invented Pit or forest. Two back and two side entries with spawn zones per army. Open mask routes are not navigation evidence.
9. **Works.** Meaux paper enumeration: 4651 of 5698 candidates fit whole including the HQ, 1047 stay behind whole, no conflicts. Carry no wire or emplacements.
10. **Overlay.** Reviewed both complete road sheets against the period scan. Recheck curves, borders and exits after generation.
11. **Water.** No period channel to carry. Modern bridge tags alone do not justify water.

## Deployment and unresolved relief

- HQ spans 25849/28092. Front gap 5760, buildable ratios 1.001/1.003, Allied minus German mean height −3.2/+11.1 m. Back strips 1040, sides 1360, trench end gaps 60/20. D1 forward flags stand 1240/1660 behind their lines.
- Horizontal 1920-unit firing trench examples in flag order, **not placements**: D0 ABC (−9580,−3580), (20,−3580), (4340,−5980); XYZ (−7180,5220), (2420,5220), (5300,3620). D1 AB (−6220,−4380), (8180,−4380); XY (−3340,6820), (7220,5220). Each rectangle padded by 360 on all sides fits its numbered sector, misses full road widths and stays ≥1414 from flags. Room also checked in both rear quarters.
- D1 gap (−4800,−6020) to (−700,−9220) and bypass X = −5550 from Y = −10100 to −4480 measure ≤0.005 grade on the survey sample. To the Fosse 5 yard (1176,4027), both crest-centre sight lines clear the intervening sample. X is 1147 off the dry road and 4901 from the nearest detected cut axis; Y is 823 clear of the nearest coron toe.
- **Repeat the earthworks scan on final ground.** Raw maximum 184.9 m → survey 79.3 m; NW/SE centre cells 117.1/107.5 → 73.9/75.1 m. Despite survey exclusions the paper scan still flags a possible D0 motorway bank (3760,−4620) to (2360,420), a straight cut near X = 3680 behind it and a D1 cut near (−8240,12780) to (−11320,9100). Do not accept these as wartime features. No terrain, editor or play clearance here.
