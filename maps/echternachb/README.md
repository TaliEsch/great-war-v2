# echternach-d1 · SHARED Save As

`echternachb/save` opens `V2_ECHTERNACH_D1_HEIGHTS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `ea9b3df188cfb88295a9ded42ab8b11cf73f7516d33112f3f289c2e9a4dec6c8`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../echternach/README.md).
4. No unexplained turn of 50° or more. Checked 25 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../echternach/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 18.69. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The village approach on the right stands 18 metres above the lane on the left. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 41. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `57d4605b` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `f674d8ddb9b48c94914ff37c4814e5112ecb035be1f5e6630d7f329bc1f8164e`, wood and channel mask `ab24fd71b1e91a19c002cbe8f4561e6fc4b2e119f91a4495fa68b0149012871c`. Use the local survey in the projected grid. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 10:55 UTC (board 19222). Approved for appearance beside stock, not for play. The approval includes the subsequent road-only change. The hashes below describe the revised field. No Round 4 failure. These are separate field entrances, 9,196 units apart. No two distinct loose road tips come within 12 cells in play. Keep the reviewed bends: 89° at (1804, 7113), 104° at (1637, 6963).

Private evidence, SHA-256:

- Height beside stock: `a1ad35d7d690b961cbb5f77c0692b7f0067654d1ab58a9115a94ab801cf6ac35`
- Painted overview beside stock: `02a9158b4ef037bd63d5d48efbd24823b513d182afc7d10b21d909cf0e8081e7`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `10ed11558b68e50e8b13e703fc8c752f268266ca109a6e1e19e17799f78e88fe`
- Surface and banks by field: `1b6c0b0c35cf49d7fa883c0b41dfd3513aee99ca3a93a8f9d71a2015f9a9793b`
