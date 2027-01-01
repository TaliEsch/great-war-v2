# chantilly-d1 · SHARED Save As

`chantillyb/save` opens `V2_CHANTILLY_D1_ROAD_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `d27ee900cf78e9277840a33f6bcc65086d6783e74bf1d20da1b266a2a24a889b`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../chantilly/README.md).
4. No unexplained turn of 50° or more. Checked 14 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../chantilly/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 14.54. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The open slope guards the left flank and the village approach the right. Neither side has much of a height advantage. No play claim.
11. Surveyed watercourses or branches: 0. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) from `4c4360a6` plus the `yard_fringe` recipe in this field’s registration commit with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `02c65f30be37612eece0117250690428a3e02a1ebf89778476d9c21304efe132`, wood and channel mask `1f7500c837ec8d64757aea221fa11edde4b2117d605df46bebb1630209ad30d4`. Pass the survey geodata. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 08:28 UTC (board 18937). Approved for appearance beside stock, not for play. No Round 4 failure.

Private evidence, SHA-256:

- Height beside stock: `7df4d8dd9e51e34817751808d12c57a3473039758f1bd60af3d37d06d1c48c15`
- Painted overview beside stock: `d3567fd7f04b46ffe24c4fe16eab7ede3a1e42c37adf59d63a7110c55778b4c4`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `6324b208ed61b5c4445180e6df46b3216f27096b5ac99dbf2a618f22b4d7dfe5`
- Surface and banks by field: `4fb3aee548854e756503262f49681f0d5828d861f7d771dbff0ad873b5036526`
