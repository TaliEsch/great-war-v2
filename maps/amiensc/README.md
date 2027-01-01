# amiens-d2 · SHARED Save As

`amiensc/save` opens `V2_AMIENS_D2_CROSSROADS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `f661f40d1eae07759a49670ac42fbbfb73f091d3d0d75887faf3bd4f857352dc`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../amiens/README.md).
4. No unexplained turn of 50° or more. Checked 23 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../amiens/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 15.38. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The lane guards the left flank and the junction the right. Neither side has much of a height advantage. No play claim.
11. Surveyed watercourses or branches: 2. Keep the recorded widths and crossings. R56 is a reconstructed ford between R11 and R22, not a surveyed bridge. R09 crosses in the middle, R10 in the east. Retain the fourth, inherited route.

## Reproduction

Use the [production procedure](../production.md) with the bank mask recipe in this revision (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `91a3d367460982d79e6b0bbb1212ef0a29b7a316a65934dbe1d38edb44eb0d35`, wood and channel mask `301f09433d5ab55bd90a5989fbfa8a6f8dbbbe33e3c207d53cc92a96258a6bb0`. Use the Amiens survey (French sheet 8). Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Projection review, 1 January 2027. The signed survey is the reference for relief and roads. See the region notes for the western ford. Recheck the saved parent before advancing. No play claim. No Round 4 failure. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Survey layouts: `5b94d492760108cf9d77c0a25f3b796d01901c696997afde56f22ae2c9c4fa4f`
- Round 4: `3c00306f9fb52350fe0f8bb4a4c73a429089bd532e69cc06176d6aaeac175088`
- Surface and banks by field: `41b85f4cd7984ed48ad8b82ed6a54d5765b0d644450ce65a85e8e94c51c062dd`
