# liege-d1 · SHARED Save As

`liegeb/save` opens `V2_LIEGE_D1_PERY_1916` from the dry source. [Procedure](../first-saves.md). TED `4240ffdfd7ec772b8457c7397a0d6fb1799c36c6e09ec1bd89524ad83341e50e`.

1. Use the accepted [liege-d0](../liegea/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (1460, -10780). The Allied side remains south and the German side north.
4. Retain the [surveyed roads](../liege/README.md) without adding tracks across the join.
5. Preserve the captured brush and 178 inherited props. Blocking woodland covers 2.37% of the middle band.
6. Keep the high road and the descent to Trooz. The R07 bend clears the bank by moving one knot 80 units east.
7. Leave the narrow stream open across the join. Keep the Vesdre at the far edge with 2,196 blocking cells. No paid route floods.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The valley deepens beyond Le Péry. Hold the high road and the head of the hollow to secure the descent to Trooz. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean liege-d0 directory. Use the registered layout, yard fringe, survey mask `9406f4a479ad45b2c836345cdb66b9a212960670c9357015513c54972182adb3` and projected styles `585344bbc1138ac0bf83daacb25f9ed2877963cc4592c8fcc4da93e56250e9bc`. Pass `--places ../liege/liege-d1-places.json` with stock bounds. Use the projected survey grid without a geodata argument.

This final field uses the original Vesdre survey without `next_north`.
Keep the ordinary detail mask on the fresh side of the join. Adding even
`next_north: false` would request a different fade from the one reviewed
above. The opening still supplies its existing worked edge.

## Ground review

The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000015 units.

Private evidence, SHA-256:

- Required clean parent TED: `2e12c615e10467d88bfdb5fba1fd039de9a2210222958c5d681d735cf5ac6995`
- Stock style reference: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `8ba7c5a7feaefe8543d58ade40f6dfbb9ab69c9b2ede30f06d0f9c0fa27b46ab`
- Paint beside stock: `a1871d026edacf55684d95e514aad463eeeec9edf7904c4e3bbf88bc4f418971`
- Comparison sheet: `75ec39f976e4c51315c5bc60303cd1b6e539eb85a39ca337641463fe932d8d87`
- Strip, water, scenery and lanes: `c7d54bc9c7eddf60a84aee14734195fa34f78e690d9f22ab15fa58b33801a9e3`

Independent stock comparison by Claude, 1 January 2027, board 20477.
