# Châlons-en-Champagne · Hurlus to the Chaussée romaine

Region 104 (Châlons-sur-Marne) starts Allied. Replace the random draw with two fixed fields. At two stars the Germans approach from Vouziers (21), moving south-west in France but **south to north on screen** (+Y, bearing 200°). At one star the captured ground leads onto the bare chalk downs.

## Interface

Use `chalons-en-champagne-d0.json` then `chalons-en-champagne-d1.json` with the [common recipe](../production.md), the latter inheriting the former. Bind both to `FAR_20X25_MAP_06` for open plateau style and size only. The older proof selector defaults to MAP_05 on D0 and MAP_06 on D1; do not switch styles at the join.

- Survey 7 corridor and D0, survey 2 D1. Lambert-93 origin (818866.693, 6898143.272), centres −6400 and +16000 units. Each 838×683 raster has 776×621 playable cells at 4 m. Survey relief: 154.30–196.78 m then 163.27–206.39 m. Use one height datum for the chain.
- Sources: © IGN, RGE ALTI and Carte d’État-major 1820–1866 (Licence Ouverte 2.0). The sheet supplies roads, villages and woods. The modern exclusion survey covers both windows; no camp plantations, memorials or modern camp tracks. Place names mark search centres, not building footprints.
- For the private masks join the south-first period `wood_em` windows, keeping D0 and appending D1 from row 278. Add 560 empty rows at +Y for `copse.select` only. Drop the padding, reserve both fields’ approaches, banks and edge strips together, then cut at rows 0 and 560.

## Invariants · paper review

D0 offers the 192 m spur opposite Hurlus or the 160 m hollow below Perthes. On D1 use the turn of the Hurlus lane or the open shoulder to its right. The 206 m crest behind X and the 204 m central crest are the skyline, not a tree line.

| D0 / D1 | HQ spacing | Nearest flag to either HQ | South / north trenchable cells | Mean ground south / north |
|---|---:|---|---:|---:|
| Villages | 26,220 | Y–N 6,130 | 160,719 / 160,601 | 175.5 / 181.5 m |
| Chaussée | 24,019 | B–S 6,240 | 160,960 / 160,357 | 185.2 / 190.9 m |

Each side gets two staggered flags, two rear arrivals and two flank arrivals with spawn zones. Side entries are ahead of their flags and at least 800 units behind their own front. The fronts bend together, 5,760 apart. Back and side reserves are 1,040 and 1,360 wide; trench-end gaps west/east are 60/20. Each numbered sector has a horizontal Basic site. The full bank and scatter margin (±46 by ±22 cells) are treeless. The firing lines clear HQs, flags and entrances by at least 2,700, 1,350 and 1,200 units respectively.

1. **Capture.** New D0. Copy `[591:807]` to D1 `[31:247]` (−560 rows, −22,400 units). Four mask layers match. N (3380,11620) becomes S (3380,−10780) at 179.82 m. Verify all built layers later.
2. **Join.** One continuous relief sample; peak grades at the two strip boundaries are 0.035 and 0.097 at 2.5 units/m. Inspect the finished terrain for a ridge.
3. **Period.** R01 passes the isolated enclosure between Hurlus and Perthes-lès-Hurlus. R05 follows the straight Roman road, not the stepped commune boundary.
4. **Continuity.** Ten shared roads have identical traces and widths. At D0 y=15520 → D1 y=−6880, R02/04/06/13/20 cross at x=−1100/−7566/−8122/10388/11021 (rounded). No turn reaches 50°.
5. **Ends.** Short field accesses end at the sheet’s headlands: R14 off R15, R22 above Perthes and R06 off the Hurlus lane. Other routes join a lane or leave the field. On D0 stop R20 on R13 just outside play. Do not project this fork to the rim: the same junction lies inside D1 at (11040,−6300).
6. **Junctions.** R01/02/08/09 meet above Hurlus; R24 and R25 link its inner lanes. R12 and R26 meet R01 beyond the Perthes street. R04 crosses R05 at (−600,2340) on D1.
7. **Wear.** Preserve the open crest and dry folds. Check banks, craters and surface detail against the captured strip after generation.
8. **Access.** D0 period wood 0.106% (middle 0.164%). The 0.8 ha Côte 197 copse at (12125,−4995) lies in the east arrival strip, just 315 units from the boundary. Leave the strip clear; do not move the trees. D1 has none. Both keep 0% blocking and 0% open trees. All arrivals and sites connect at two- and five-cell clearance.
9. **Works.** Carry only whole eligible firing and communication trenches and the captured HQ. Leave edge conflicts intact on D0; no wire or emplacements. Verify the return after generation.
10. **Overlay.** Compared the road fans, village junctions, dry approaches and Chaussée against the dated sheet. Recheck finished splines and both starts after props are placed.
11. **Water.** Both windows are dry. No crossings, sources or water joins; the folds below the villages are not streams.

## Side effects

Layout inputs only. No terrain, editor save, deployment templates or play result.
