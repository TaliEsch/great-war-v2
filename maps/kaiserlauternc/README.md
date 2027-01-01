# kaiserlautern-d2 · SHARED Save As

`kaiserlauternc/save` opens `V2_KAISERLAUTERN_D2_WOOD_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `7983dafd0a9df8a2d62b4a7d5a5cee081be3bb2a25fbd84b4e294f9b31933922`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../kaiserlautern/README.md).
4. No unexplained turn of 50° or more. Checked 31 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../kaiserlautern/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 17.02. Keep the turf intact. Keep the surveyed relief despite the stock comparison warning. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The crest on the left stands 115 metres above the lane on the right. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 1. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `57d4605b` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `9de7b34423ff2467a95709cdf020f28663151d199c5624b06d30e0b4ee9e7857`, wood and channel mask `c2325c919ee0d6015d47d095c0b4c6a096f493c921ce6090e50fb38fdb3f08bd`. Use the local survey in the projected grid. No new landmark list. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 10:55 UTC (board 19222). Approved for appearance beside stock, not for play. The approval includes the subsequent road-only change. The hashes below describe the revised field. Retain the surveyed slope. The stock relief comparison flagged the local slope variation, not a blocked approach. No two distinct loose road tips come within 12 cells in play. Keep the reviewed bends: 55° at (9020, -6638), 134° at (-7110, -3596), 137° at (-6913, -3630), 80° at (10169, 11912), 115° at (10178, 12154).

Private evidence, SHA-256:

- Height beside stock: `93ff01579e83bb4da61e529b8717f779cb48504942d49ae8d12fa954914e93fd`
- Painted overview beside stock: `4856d8887d31cb66e9e34da8f5555f466d93bae37e5cf01ae9c643241745c1a9`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `de8f5ed164ffd481a418feed4ee5939fd89ecc9bb570c5d1c39f1f77db15998a`
- Surface and banks by field: `dab183e514e42026581df2ff97006f90834773450ed9df62476247c35e9a7ad8`
