# aachen-d1 · SHARED Save As

`aachenb/save` opens `V2_AACHEN_D1_CROSSROADS_1916` from the dry source. [Procedure](../first-saves.md). TED `9f43d53746704c807a83fae51aa3d610d365ba48f229e4ba07b24a4ecbed568f`.

1. Use the accepted [aachen-d0](../aachena/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (-1420, -12380). The Allied side remains south and the German side north.
4. Retain the [surveyed roads](../aachen/README.md) without adding tracks across the join.
5. Preserve the captured brush and 0 inherited props. Blocking woodland covers 0.00% of the middle band.
6. Follow all four approach roads into Breinig. Do not straighten the approaches inside the join.
7. The paper Jammetsbach crosses the seam at x = 2828.4. The parent has no marked water there. Keep the join dry on both sides. The 1536 fresh shallow survey cells are not a water region or an impassable barrier.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The lane guards the left flank and the riverbank the right. Neither side has much of a height advantage. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean aachen-d0 directory. Use the registered layout, yard fringe, survey mask `5fa111ae706aa08b5145a9e3cc39b50e18100cee7f49c058c03dec9f33f3d9d8` and projected styles `a6da43bbfa89de0532067652a4da12cf1fb37e5252c4e120de6ba07033b8df90`. Pass `--places ../aachen/aachen-d1-places.json` with stock bounds. Use the projected survey grid without a geodata argument.

## Ground review

The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000000 units.

Private evidence, SHA-256:

- Required clean parent TED: `8788c67cad4de0605fc8232816c7fc6621105c5d77f80b4d900ed14dae6f6b2a`
- Stock style reference: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `8f4ec2c7b33065b683d4d12092a9b77ef5420f878a3dc8d0d528273d7f6968b0`
- Paint beside stock: `adaa8aaf926436507caae95f92e2999705dacce108718095ec5d3c2af2f619eb`
- Comparison sheet: `918254769c1613a6906c64e49e3a55cdc851ec3f953bae659c9055fbd8e168cd`
- Strip, water, scenery and lanes: `5871299c1d9e193e3544b13b5323bf42681d9a7d01ac27b83a26c6ca8ee38c32`

Independent stock comparison by Claude, 1 January 2027, board 20659. Requires the previous depth’s completed editor save.
