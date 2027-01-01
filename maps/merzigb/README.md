# merzig-d1 · SHARED Save As

`merzigb/save` opens `V2_MERZIG_D1_CROSSROADS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `cc86020909efc7dd132ee0c50f73c9b6c8492389200b2d6a48a936e3ef122f3e`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../merzig/README.md).
4. No unexplained turn of 50° or more. Checked 11 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../merzig/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 16.82. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The crest on the left stands 9 metres above the junction on the right. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 1. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `57d4605b` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `a14ecc30917ea56141a6a968d2df057ef45729d156b2eae621f9273488d98ae4`, wood and channel mask `9d6bebd422d7ddb95bdb6025c0c0651d9ab21491a809667344892bab004497bc`. Use the local survey in the projected grid. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 10:55 UTC (board 19222). Approved for appearance beside stock, not for play. The stock comparison flags fine relief across the join (2.12 against 1.65). The inherited strip is unchanged. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Height beside stock: `55cb0d0dde3ec149d7cbd972391c1f82ecaa2df8588508f6a5169cbe9ad9b2b0`
- Painted overview beside stock: `bf7f331efc5ea7522bd255425dae1a6e032b0d7aea172b61b6c513ee4690c4c7`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `29ebe5b5969dfae82e97c7be1763a5af144171b37175885962e4f452019a8f5b`
- Surface and banks by field: `2a40de939c4062d5bc770d2fa8f0fe6a307ae638774eaf5c2979f7a414d7d0bc`
