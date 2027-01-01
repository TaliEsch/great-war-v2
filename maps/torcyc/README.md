# torcy-d2 · SHARED Save As

`torcyc/save` opens `V2_TORCY_D2_HEIGHTS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `10e69d6e66c0fb93aacef284b5d90fcb251a740318cd7a9e4fb24876e418d2b9`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../torcy/README.md).
4. No unexplained turn of 50° or more. Checked 12 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../torcy/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 16.15. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The lane guards the left flank and the junction the right. Neither side has much of a height advantage. No play claim.
11. Surveyed watercourses or branches: 2. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) with the bank mask recipe in this revision (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `9a5508aaf4a14a955c5ddf23076c623d22135e6231804f95a47f96973ca548a9`, wood and channel mask `aa634bfa8c1e027e33fab81eb068ce8e0a7d43bdaec9394d4420f0332f7884b6`. Pass the survey geodata. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, boards 19367, 19461 and 19468. Ground comparison: view111. The overview predates the water cut. River recipe checked at Pimprez, not a play claim here. No Round 4 failure. The two field tracks serve separate parcels 2,724 units apart. No two distinct loose road tips come within 12 cells in play. Keep the reviewed bends: 50° at (12019, 15074), 50° at (12019, 15074).

Private evidence, SHA-256:

- Height beside stock: `9d173f2858178fbdcc20a48df9e88c46eab3d2f4d1212aa6b993be5c4090395d`
- Painted overview beside stock: `37a1adda967b6bd88e9aabe449be29616a275e0a3c93ad95baa75299f2da2151`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `3e781df5d9788cf6a5b2c0f4bc31df67f218194248fb1fa3402aacec89461d44`
- Surface and banks by field: `3118081bbd72e610399f3634f05168fb185ec93c06463f1d4419b905c09c4417`).
