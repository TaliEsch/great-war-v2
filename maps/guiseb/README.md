# guise-d1 · SHARED Save As

`guiseb/save` opens `V2_GUISE_D1_ROAD_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `da5f3e263ec9e5566f69fc0d5c4f29c5d577f1aa12f090b626db8d12a738394f`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../guise/README.md).
4. No unexplained turn of 50° or more. Checked 15 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../guise/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 14.92. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The crest on the left stands 17 metres above the junction on the right. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 0. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) with the bank mask recipe in this revision (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `0ad7f24d326f7c75a5d08cbca77027164ecf5cf7f910efb129ad8260fb04243e`, wood and channel mask `f9426e532fb7644bab6ce3b61001dfd4951e3bdc6a52c2cb56cb2db30fb941e1`. Pass the survey geodata. No new landmark list. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, boards 19367, 19461 and 19468. Ground comparison: view111. The overview predates the water cut. River recipe checked at Pimprez, not a play claim here. No Round 4 failure. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Height beside stock: `43303bbf47a6bc45e1abe9febef1246635439e201bc87300ff9a0797948c3733`
- Painted overview beside stock: `4590676ef225c54a134eb613e5e0ec18140014ada45896bd6ad8ff31c6453ef5`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `f6aa927a3803c4f8c2784e5c91ba024d3f274c3b9a34cab8eaedd4675e0a78c9`
- Surface and banks by field: `e9c0495787149d46797b8161df1afe9916adf9c61dc60d14fcda3ae2a58d4edd`
