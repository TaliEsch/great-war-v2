# kaiserlautern-d1 · SHARED Save As

`kaiserlauternb/save` opens `V2_KAISERLAUTERN_D1_CROSSROADS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `798e487edccd0388498ff051fad4b90b30ffe2e401b6ee294c5796cc566c46fc`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../kaiserlautern/README.md).
4. No unexplained turn of 50° or more. Checked 23 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../kaiserlautern/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 17.85. Keep the turf intact. Keep the surveyed relief despite the stock comparison warning. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The lane on the left stands 7 metres above the junction on the right. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 1. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `04114f4c` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `9de7b34423ff2467a95709cdf020f28663151d199c5624b06d30e0b4ee9e7857`, wood and channel mask `e542cce0190fe89a6cf117b2766d190a7ee0de5449ac9ea8549dc4bce737a143`. Use the local survey in the projected grid. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 10:55 UTC (board 19222). Approved for appearance beside stock, not for play. The approval includes the subsequent road-only change. The hashes below describe the revised field. Retain the surveyed slope. The stock relief comparison flagged the local slope variation, not a blocked approach. The two flagged tracks lie on opposite skirts, outside play. No two distinct loose road tips come within 12 cells in play. Keep the reviewed bends: 58° at (-6790, -2689), 58° at (-6790, -2689).

Private evidence, SHA-256:

- Height beside stock: `93ff01579e83bb4da61e529b8717f779cb48504942d49ae8d12fa954914e93fd`
- Painted overview beside stock: `4856d8887d31cb66e9e34da8f5555f466d93bae37e5cf01ae9c643241745c1a9`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `fe43e7d889ccc2d9943821d4f56411c9127954d99421fc36899974ced1dc9f8c`
- Surface and banks by field: `dab183e514e42026581df2ff97006f90834773450ed9df62476247c35e9a7ad8`
