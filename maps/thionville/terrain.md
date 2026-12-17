# Thionville · recognise the ground on the way back

The [pilot](../../docs/designs/deep-front.md) borrows the **Verdun end** of the axis, not the town of Thionville or a historical battle. On the return, look for the same two unequal heights and the hollow between them. Beyond them the easy middle approach gives way to a long climb with lower ground on either flank.

## Sources and invention

- Based on [W6’s map readings, locators and source limits](../../docs/research/forts.md#map-concordance), not a new survey. IGN-hosted *Verdun nord : fronts français* (21–26 Feb 1916, F, nominal 1:20,000) and *Fort Douaumont* (18 May, D, 1:5,000) inform the broken western crown and its descent southeast towards Caillette. *Organisation défensive sur la Meuse* (April, V, 1:20,000) suggests the contrast of a valley with folded high ground to the south near Vaux.
- [Michelin, *The Battle of Verdun*](https://www.gutenberg.org/cache/epub/53408/pg53408-images.html), 1919, pp. 71–74 and 62–64, as compared in that note: neighbouring slopes rather than a lone peak; a valley floor distinct from the southern height. Retrospective sketches, not independent elevation measurements. The dates do not describe a single front line.
- I compressed the folds, widened the hollow and invented both outer approaches. All distances, heights, grades and the relative positions of these shapes are design choices in editor units, not metres. No fort, village, pond, woods, trench, copied contour or scenery layer.

## Interface and invariants

- `tools.maps.thionville.relief.height()` returns a fresh `(838, 683)` NumPy `uint8` image in memory only. Import once at `LOW=-570`, `HIGH=540`. North (+Y, towards Thionville in the pilot) is up; east is right. This is a straightened campaign axis, not a compass bearing between towns. `(column,row)=(341,419)` is world zero; 40 units/sample.
- No resizing, recentering or new terrain. X ±12440; opening Y [−3200,14400], push back [−14400,3200]. The same 6400 units (36.36%) lie between Y ±3200. At Y 0 the west crown (X −6000) reads 396, the gap 166 and the east spur (X 6000) 301. The hollow bends southeast across both rims. X 0 at Y +10000 reads 131; at −10000 it reads 396.

## Offline checks · 17 Dec 2026

- [Raster controls](../../tools/maps/tests/test_thionville.py) pin raw C-order bytes and decode before subtraction. Codes 157–224 → 113.4–405.1, dry. Maximum axis step 4.353. Combining the larger absolute rise on each pair of opposite edges bounds all four corner grades: ≤0.154 per cell, <0.085 on **every** 400/800/1600/3200-unit square (side lengths up to a full command pad). Design limits, not engine rules.
- Spot survey of both proposed sets of 16 sites: 400-unit grade below 0.079 within the sampled pads (half-widths 475 including parent allowance, 800, 1600, plus one sample). At Y −1180, nearest samples at X 1460, 2420, 3380 on the proposed shared trench rise 161 → 192 → 222. Half-sample ties use nearest even row and column, not an assumption about engine interpolation.
- Over either 17600-unit march in either direction, every sampled line within 400 of X ±8600 climbs less than 130 cumulatively. The return centreline climbs 252 going south and 157 going north. Watch for a west-flank bias: opening X −8600 climbs only 17 going north. This measures relief, not movement cost or cover.
- Next: verify actual import, both landmarks, diggability and exits in both windows. Compare both seats against the AI for route choice, reinforcement timing and access to claims before judging balance. No game or persistence result here.
