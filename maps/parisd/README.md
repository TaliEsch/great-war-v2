# paris-d3 · SHARED Save As

`parisd/save` opens `V2_PARIS_D3_VILLIERS_1916` from the dry source. [Procedure](../first-saves.md). TED `89241b6141da950761b1e83bf8b6f4425b84b26e99af0ef33bdec7aad543ebfc`.

1. Use the accepted [paris-d2](../parisc/README.md) clean files. Do not regenerate the parent.
2. Advance 480 rows south. Keep the 234 captured rows including the rim.
3. Move the captured headquarters to (-5740, 9220). The Allied side remains south and the German side north.
4. Retain the [surveyed roads](../paris/README.md) without adding tracks across the join.
5. Preserve the captured brush and 32 inherited props. Blocking woodland covers 5.61% of the middle band.
6. Follow all three approach roads from Orsigny, including the road in the eastern margin. Keep the mill reach open.
7. Move the 706 inherited cells of Étang de Villiers from reserve to impassable water. Complete the pond with 438 fresh cells. Keep the Mérantaise shallow.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. A German advance across the plateau. The Châteaufort road cuts across the fields west of Villiers-le-Bâcle. The avenues split at the village, with tracks down towards the wooded banks of the Mérantaise. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean paris-d2 directory. Use the registered layout, yard fringe, survey mask `6667b0a20c233936be2f7c0ce85ce03ba3ed6f695e0dbb26d83d06716d08c0ea` and projected styles `48b6dfc26712fa6281571cc0196d095b136292b877466a79ff7d5b02968db2ad`. Use stock bounds without a places file. Use survey 13 geodata.

## Ground review

The dry check connected 140 points including 130 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000068 units.

Private evidence, SHA-256:

- Required clean parent TED: `3dd4ec65f6ad0f7ea50d76d928737157783ef562d8f80eb0bc9040c93573ee49`
- Stock style reference: `e9ee9ebe196bb1abc1ebfacd08626439e45e0394a2d7cf0b6f24d127dd8bd190`
- Relief beside stock: `071dac0b8b2f06bb36f60891986179c99bda1918ff874905752b6e3fad8c44b6`
- Paint beside stock: `ef375e985a28c4b41e9ed303a24dfae00536869c7070139bfedf8d0de8487878`
- Comparison sheet: `f46f064b7892c6c8ac5aeb7e672eabb5ca576434c1c8e7093d1885a1d9a21e1f`
- Strip, water, scenery and lanes: `ac5c32cf15fb9e5e7ff18d0b23c5c89f627bc3fec624075d1dff187063eb0b07`

Independent stock comparison by Claude, 1 January 2027, board 20600. Requires the previous depth’s completed editor save.
