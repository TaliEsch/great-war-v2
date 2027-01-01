# oudenaarde-d1 · SHARED Save As

`oudenaardeb/save` opens `V2_OUDENAARDE_D1_LANES_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `32047cdd0ae281018d761ee4a961b249d2449e06e33b48222335041b54f6b822`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../oudenaarde/README.md).
4. No unexplained turn of 50° or more. Checked 14 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../oudenaarde/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 15.00. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The lane guards the left flank and the village approach the right. Neither side has much of a height advantage. No play claim.
11. Surveyed watercourses or branches: 8. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `57d4605b` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `157cd2cf404e1e1540b2298b8faef6244c5974e54ad3a8609f511c9dd6264e42`, wood and channel mask `74c075581d086cc0a29d233fe550d62fbe5fb345a7199ac910e5e17c1b890dbf`. Use the local survey in the projected grid. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 12:18 UTC (board 19300, View 115). Approved for appearance beside stock, not for play. No Round 4 failure. The two ends lie outside the western limit of play. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Height beside stock: `94ecc09de7cfba7617295924fcb6f402c0dae29bdcd2173164796ae818d7c01f`
- Painted overview beside stock: `6baa35ad951b26a07321fcdc8d4f044e281ad36b9b1efbee08af74cda6911579`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `bcb22bc9d3d20946876c463f0de67de48ea13a47fad6b755f46a74ba97966631`
- Surface and banks by field: `8516f40f30a3405777c35e1c44a587a99724cfbc94e8f053ffe9e7563ed7419e`
