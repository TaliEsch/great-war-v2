# Lille · Fauquissart to Fromelles

At Fauquissart the cottages follow the road across an almost flat plain. The Allies can push through the ribbon of houses or turn the flank by the Delval crossing. Beyond Leval the ride through La Bicotte gives infantry cover, while tanks have room to pass the wood on the right. Fromelles overlooks the last climb.

## Interface

Region 43 starts German. Allied south, German north; +Y runs 110° from the WNW towards the ridge. Use [D0](lille-d0.json) for two stars and [D1](lille-d1.json) for one. Arras, Hazebrouck and Ypres all open on D0 regardless of their own stars. One layout per depth. `FAR_20X25_MAP_05_1916` supplies style only; use the [common inputs](../production.md#inputs) and the clean D0 as D1's parent.

- © IGN, Licence Ouverte 2.0: État-major 1820–1866 `b67204d0ef08`, RGE ALTI `f1a51eac0e2c`. Survey 7 corridor, surveys 7 / 2 `75d99af7f2ed` / `430b7857da22`. Full coverage. Lambert 93 origin (686883.618, 7057233.927); Y centres −6400 / 16000. Modern comparison only: © OpenStreetMap contributors, ODbL `2fa7dc4fbce7`. Omit later housing, cemeteries, memorials and their access paths.
- Stack the reviewed south-first `wood_em` masks `7259ae899760` / `00fdfc9d91f0` at rows 0 / 560. Append 560 blank rows for `copse.select` only, then discard them. Clear both tree classes on the joined strip before slicing. Exclude both reserves, 280 units along fronts, 2040 around commands, 1080 around flags and 1000 around entrances. Keep the full bank pads below. Buffer road and stream centrelines by half-width rounded up plus five cells, then expand by one cell on all sides.

## Paper review

1. **Capture.** Two new 838×683 rasters, 776×621 playable, 4 m per cell. Shift 560 rows (22400 units). D0 `[591:807]` becomes D1 `[31:247]`. Relief and reviewed forest agree there; both tree layers, brush context and water masks agree across all 278 common raster rows.
2. **Relief.** Survey ranges 16.7–23.5 / 17.6–33.0 m. At scale 2.6 the maximum grades near the two strip edges are 0.041 and 0.066. Mean buildable heights south/north are 18.7/19.3 and 19.6/25.9 m. The advantage on the ridge is real.
3. **Period.** Keep the Rue Plate and Picantin road frontages, the Fauquissart crossroads and the street through Fromelles. Use `places` as search points, not building footprints. The blue-green enclosures are pasture, not extra woodland.
4. **Roads.** At Y 15520 → −6880 the same X/width pairs recur: Delval R10 −11559.6/240 gravel; Leval R11 −6623.6/200, La Vallée R12 5934.9/200 and Rue Neuve R14 11036.8/160 tracks. The ≥50° bends follow the sheet: R14's shared elbow, R10's two field corners, the R13 dogleg and two ride bends, R18's two outer corners, R19's fork, the R21/R23 streets and R25's enclosure. Check the finished curves and ruts again.
5. **Ends.** Only two interior free ends, both at farm buildings: Trivelet R09 (9760,2780) and Rue Plate R26 (−6240,−5420). Do not extend Trivelet across the Layes. All other roads meet a road or leave the field. `fade_start` prevents an extra arm past four near-edge forks: D0 R06 on R05 (−7480,−15700), R08 on R02 (7800,−15260), R13 on R11 (−6640,15580); D1 R19 on R18 (12480,13460). The R13 fork returns at (−6640,−6820), 60 units beyond the seam. D1 R15 uses `fade_end` at (11840,460) to keep the T on R16 exactly 600 units from the side. No `--fades` or width change.
6. **Junctions.** R01 crosses R07 at the mill lane and connects R08/R09 at Fauquissart. R11 meets R12 and branches to R13 just beyond the old line. Keep R13 and R19 at the Aubers fork, R15's T on R16 and both branches round Fromelles, including R17 towards Herlies.
7. **Wear.** Apply the same ditch banks, wheel marks and field texture on both sides of the join. Check wear after generation; these layouts contain no paint.
8. **Access.** Real → blocking + open woodland: 0.381 → 0.098 + 0.013% and 12.348 → 4.345 + 1.014%. Midfield: none on D0; 30.788 → 9.308 + 2.897% on D1. Largest blocks 0.75 / 8.79 ha. Rides separate the lobes of Bois de la Vallée; keep the outer timber fringe and Bois du Hem. All eight entrances per field connect to every site at 11 and 5 cells wide on the open-water grid. Even excluding open trees each site has opposed approaches. D1's dry tank path crosses midfield near X 4640; the flanks reach X −8600 and 7440 from A and B.
9. **Works.** Keep the captured HQ (1460,11620) → (1460,−10780). Carry only whole firing and communication trenches and HQs, never wire or emplacements. Each `firing_banks` centre reserves ±46 by ±22 cells free of trees. Both halves of each ±34 by ±10 core avoid buffered water; maximum core grade 0.041. Check actual starts after scenery, especially D1 B at the timber edge.
10. **Overlay.** Maps reviewed both revised road sheets against the État-major. Stop at the Trivelet farm, retain the Rue Plate spur and stop the Plouich lane at the Aubers road. The far side is a field boundary.
11. **Water.** Keep shallow drains open in both directions. The Layes (100 wide) cuts the lower strip edge at X 3066.5; the Leval ditch (40) crosses the upper edge at −5732.7 and joins it at D0 (−7800,12500). Both the Delval and Leval crossings lie inside the overlap. D0 has no wholly dry HQ bypass; never seal the stream. Keep the Bannois crossing on Rue Plate. The two inland drain heads are marked wet pasture, not deep ponds.

## Deployment and limits

- Two staggered flags and four protected entrances per side. Both flank entrances lead their flags and stay at least 800 behind the front. Front gap 5760; buildable ratios 1.004 / 1.006. Back strips 1040, sides 1360, outer trench gaps 60/20.
- HQ separations 25356 / 22727. Nearest flag to either HQ: German Y to N, 6522 / 6225. Nearest entrance to water, Allied/German: 2090/1310 and 1948/12215.
- Paper only. Recheck inherited layers, prop clearance, issued company starts, actual crossings, movement meshes and play on the built fields.
