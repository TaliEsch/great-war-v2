# charmes-d1 · SHARED Save As

`charmesb/save` opens `V2_CHARMES_D1_BANK_1916` from the dry source. [Procedure](../first-saves.md). TED `2ec382c8b25c91b1a855ab83256182415beea0320b84abca93a81dc8c13c31fa`.

1. Use the accepted [charmes-d0](../charmesa/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (500, -10780). The German side remains south and the Allied side north.
4. Retain the [surveyed roads](../charmes/README.md) without adding tracks across the join.
5. Preserve the captured brush and 0 inherited props. Blocking woodland covers 0.54% of the middle band.
6. Keep all four road joins. The eastern approach 007 is five cells south at (11800, −4560). Keep the Paleboeuf join open.
7. Keep three independent dry crossings of the Euron: the inferred village lane R44, the inferred meadow track R45 and the R09 district road. The five eastern stations make one passage.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The crest on the left stands 15 metres above the wood line on the right. Which flank will you take first? No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean charmes-d0 directory. Use the registered layout, yard fringe, survey mask `6f43ba97e11352dd0594dca58b7bc85f85da1de6f47fc26cf1223e8ec31def4b` and projected styles `dab7b1cf26d9b0165d8a18e416603482097503c6ba3c2ee6a73dd49210f32506`. Pass `--places ../charmes/charmes-d1-places.json` with stock bounds. Use survey 10 geodata.

## Ground review

The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000000 units.

Private evidence, SHA-256:

- Required clean parent TED: `eb0c19e469761e4a0524c366243b6fd574738a3fb3be38d413001a8cd3635dca`
- Stock style reference: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `c887d2180b682e5c65f32fb156b1c596e72093c7765a47a75f4eea4086a9e56e`
- Paint beside stock: `a2376d70767aebb2da62d488c6dcbfbd0b76fe5c7ee63663cc5cc4c799e02f92`
- Comparison sheet: `6d0cdb5eb0223f6d37e561497e5dd3fb9cc5bf75e1c5eac4bf95f6c0d4688a0a`
- Strip, water, scenery and lanes: `27fbce3fed617522e12f4aadddb5621ff42995b5ad45783c28d1ba576e65f774`

Independent stock comparison by Claude, 1 January 2027, board 20659 and 20675. Use the completed parent save for each advance.
