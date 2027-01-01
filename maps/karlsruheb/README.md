# karlsruhe-d1 · SHARED Save As

`karlsruheb/save` opens `V2_KARLSRUHE_D1_CROSSROADS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `20c401ea9c776f935d68b2b60e4cadc84832d28c1b60c0626cc725fec305ca46`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../karlsruhe/README.md).
4. No unexplained turn of 50° or more. Checked 26 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../karlsruhe/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 17.40. Keep the turf intact. Keep the surveyed relief despite the stock comparison warning. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The lane on the right stands 7 metres above the crest on the left. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 5. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `57d4605b` (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `bcb57665e298b749cbc7384e70f37be2c16fc79903e1be5b2aa24520a05bac17`, wood and channel mask `b9dcd620b8d23a90398adedf881b11666dfed41e1cb4f58394050320a5f38e32`. Use the local survey in the projected grid. No new landmark list. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 11:30 UTC (board 19252). Approved for appearance beside stock, not for play. Retain the surveyed slope. The stock relief comparison flagged the local slope variation, not a blocked approach. No two distinct loose road tips come within 12 cells in play. Keep the reviewed bends: 90° at (330, 4803), 73° at (480, 4993). Removed close parallel tracks and small loops before this projection. The western farm track ends short of the brook.

Private evidence, SHA-256:

- Height beside stock: `d20077952ba907580b9dec75249e3a3142f60eb0784737eb679acfe56c87be0f`
- Painted overview beside stock: `94b30282f64e3bf4fdc083aee96e92b3e4566c0447f4244c7f7c896b4af6d86e`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4: `3cf5dd43488a9d5c057622fade34fbeac44b196e730f19b13e67f02dcddfecde`
- Surface and banks by field: `81432e5fe2afb95af71140b8fbd9362a4b82c53d69d4953c56c2b7a93725dda2`
