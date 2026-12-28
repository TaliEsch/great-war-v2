# Ypres · the Passchendaele ridge

## Interface
Region 56, Allied; three fixed new fields instead of a random opening. German +Y from ENE, 240° in Belgian Lambert 72. May starts on D1 (two stars); the village must work without a prior battle. Use `ypres-dN.json`, the matching private masks and explicit `--places dN-places.json` per [production](../production.md). No stock ground; 838×683 stream-country MAP_05 style only. Keep living woods and leave battle damage to play.

Survey: © Digitaal Vlaanderen, DHMVI 5 m DTM and Vandermaelen 1846–54 (NGI/KBR, Modellicentie Gratis Hergebruik v1.0). Belgian origin 56186.87 E, 177804.18 N; centres −6400/16000/38400 game units. Sample 4 m cell centres south first at 10 units/m. Heights in metres TAW, not NGF. Only the production grid uses Lambert 93 and 238.945327°; allow up to 12 m projection difference at the corners. Period sheet SHA-256 prefix `b0bb085cc179`, relief `6023e90bf71c`. Modern exclusions only: no cemetery drives, memorials, greenhouses or extra fortifications.

## Invariants · paper, not a bake
1. Shift −22400: all four mask layers `[591:807]` equal `[31:247]` twice. The command posts at (−7180,11620) and (2420,11620) return at y=−10780. Terrain layers still to copy.
2. Continuous relief, 26–56 / 24–58 / 19–57 m TAW. North minus south +7.8 / −1.7 / −8.5 m. No raised seam; grade check awaits production.
3. From the woods take Y07–Y04 to the village and Y01, or Y06 past the Mandel to the Molenstraat fork. From the far side climb Y47 from Zonnebeke to Y01, or take Y05 from ’s Gravenstafel and turn onto Y48. Keep the ridge open to view.
4. One corridor cut at the outer rims. Y01 320, Y02/04/05/48 240; retain widths through both windows. Smooth and check ruts later.
5. Explicit farm ends on Vandermaelen: Y08 east of the crossing, Y14 beyond Molenstraat, Y24 above Dosseweg. The geometric end finder reports these three and the latter two again on D1. No seam fades.
6. Y04 leaves Y07 at (−2000,−4560) and reaches both arms each of Y01 and Y02 at (2440,15900), D1 (2440,−6500). Keep all five beyond the playable rim. Y03 and Y16 terminate on Y02 and Y05.
7. Retain banks and sunken lanes, no blanket craters or baked weather. Surface detail outstanding.
8. Join replacement `wood_em` masks `9044eea942c3` / `8b5781178efe` / `2137afeb17d6` before reserving roads, draws, arrivals and banks (±46 × ±22 cells). Keep Pottegems Goed in cores with open margins and two passages through the draws. Real → blocking + open % on 621 columns: 19.42 → 10.37 + 4.94; 2.59 → 1.18 + 0.56; 2.08 → 1.36 + 0.24. Largest block 25.97 ha. Paper routes from all eight entrances and separate 11/5-cell approaches to every site. Build ratios 1.048 / 1.006 / 1.038; gaps 5760. Closest flag/HQ A–S 5580, A–S 5569, Y–N 7166 units.
9. Keep whole firing and communication works and fixed HQs only. Exhaustive carry, actual spawn zones and navigation outstanding.
10. Reviewed linked roads against the engraving. Recheck the revised farm ends and Bornstraat bank before production. Explicit village anchors are search points only.
11. Open 80-unit brooks. Mandel head on the first overlap; Collievijverbeek and Passendalebeek start in the draws. Stroombeek rises above Canadalaan; Y46 stops there, not along the bed. Y48 (5534,12812) and Y05/Y50 (8622,15508) shift to y=−9588/−6892. At −520/+520 along Y48 and Y05 the road centres clear the wet edge by 480/370 and 462/366 respectively in both windows. Y66 crosses Nieuwebeek only at (−1602,−1005) and (−2417,2058), clearances 474/362 and 330/408. Keep the separate side draw from (7900,13255) to (11960,13440). Inland heads inferred from the surveyed valleys, not mapped springs.

**D0 German 01.** The only otherwise clear paid firing site was obstructed by a tree at (−2214,−3194). Keep the two original southern banks and add (−460,−2780): south-first `open_trees[327:372,284:377] = false` (93 × 45, centre column 330, row 349). This removes 141 open cells only, leaving 23,821. Use mask SHA-256 prefixes `912dca42e35a` / `15950cac2d70` / `fe595ab2c987`. No change to movement, water, flags or joins. Recheck the paid position after production.

## Side effects
Layout data only. No game files, scenery placement, gate or play result.
