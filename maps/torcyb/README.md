# torcy-d1 · SHARED Save As

`torcyb/save` opens `V2_TORCY_D1_CROSSROADS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `49d3714f50071a9edfc4115291a6610b82201f9a5d33780085b0299615071016`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../torcy/README.md).
4. No unexplained turn of 50° or more. Checked 14 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../torcy/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 15.25. Keep the turf intact. Keep the surveyed relief despite the stock comparison warning. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The lane guards the left flank and the wood line the right. Neither side has much of a height advantage. No play claim.
11. Surveyed watercourses or branches: 1. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `04114f4c` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `9a5508aaf4a14a955c5ddf23076c623d22135e6231804f95a47f96973ca548a9`, wood and channel mask `75de9d5d2e59081471d37c57c8b463c03c682e7bf750453449da039cdeab4a35`. Pass the survey geodata. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 11:34 UTC (board 19258). Approved for appearance beside stock, not for play. Retain the surveyed slope. The stock relief comparison flagged the local slope variation, not a blocked approach. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Height beside stock: `9d173f2858178fbdcc20a48df9e88c46eab3d2f4d1212aa6b993be5c4090395d`
- Painted overview beside stock: `37a1adda967b6bd88e9aabe449be29616a275e0a3c93ad95baa75299f2da2151`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `5770e00a91615e44cb84d2584847a362e4fb0d3153c4eda3ca9967c7ddd4a372`
- Surface and banks by field: `99d5cc8d382ee26a88b773f1b729da56d0dac53731ddf6dda78296703c2c402a`
