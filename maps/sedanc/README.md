# sedan-d2 · SHARED Save As

`sedanc/save` opens `V2_SEDAN_D2_ROAD_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `399f6abea98233f7f698b2fc7f2b3ccfe3dae7de8269f3273dd0820866b9d2df`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../sedan/README.md).
4. No unexplained turn of 50° or more. Checked 6 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../sedan/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 15.43. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The crest on the right stands 19 metres above the junction on the left. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 0. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `04114f4c` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `b39a82a8fbc55d0d4bd016c392d42aaf316815bb6c303704ebf63ff38c6837fa`, wood and channel mask `1a3393494901bb300ef2b12e0b7d5034299c004897eedecbdf12aae4aaf4e289`. Pass the survey geodata. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 10:55 UTC (board 19222). Approved for appearance beside stock, not for play. No Round 4 failure. No two distinct loose road tips come within 12 cells in play. Keep the reviewed bends: 69° at (9838, 3202), 64° at (9679, 3366).

Private evidence, SHA-256:

- Height beside stock: `f639e64409f7bef10012c4cc690c9d9996f1e1748c37c3c2cef734189a690848`
- Painted overview beside stock: `b7b150feb5c4e3e026c5ac18874f1e66766162371f2ec4c7c49f5c9ae4eb84c3`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `29ff60ecc6c279c865717fc8bddf3eebac1815238d4790a9e3bdb00123183e8e`
- Surface and banks by field: `32df3cef68790a761a7f6c0e907e98436b1977087ae4e65636a5e065637f9360`
