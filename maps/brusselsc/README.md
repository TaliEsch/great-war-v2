# brussels-d2 · SHARED Save As

`brusselsc/save` opens `V2_BRUSSELS_D2_WOESTIJN_1916` from the dry source. [Procedure](../first-saves.md). TED `786ea3986e48027d21adac4457c223077b3b012ab759e2dee672416ddebe8480`.

1. Use the accepted [brussels-d1](../brusselsb/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (-8620, -9980). The Allies remain south and the Germans north.
4. Retain the [surveyed roads](../brussels/README.md) without adding tracks across the join.
5. Preserve the captured brush and 522 inherited props. Blocking woodland covers 6.67% of the middle band.
6. Keep the Prindaalbeek open and narrow. Its head in the eastern wood is inferred, no spring symbol on the map. The survey drops from 52.86 m to 48.67 m in the first 400 m. Omit the short unconfirmed rills.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The chapel road runs down the ridge between two woods to Woestijn. East of the hamlet, the Prindaalbeek flows south to the farms below Neigem. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean brussels-d1 directory. Use the registered layout, yard fringe, survey mask `55238818fede0eba9f913a3766dfb12a3ca59fc07d923cc6b1a70d7c322bc5e0` and projected styles `f01ddae5624ebc199fddd188f5bae126a205ed1c43676e41ca6663112c1d2671`. Use stock bounds without a places file. Use the projected survey grid without a geodata argument.

## Ground review

The dry check connected 142 points including 132 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000053 units.

Private evidence, SHA-256:

- Required clean parent TED: `384d84c67377dc0acf688f98aa838d8bf32743916be0ae2fb1d2910f3866866b`
- Stock style reference: `23f6ec49949de2be757ce99ceb7fd889b9dd1df48606dddeb0ffbdab214e3c3e`
- Relief beside stock: `d0ac8ca34210afbcd9c9d75a4ad010a8a24417a0085b721022777dac8de709d1`
- Paint beside stock: `373781273dc3787e7adaaff5b9e16ef18b3d858636cb2ade159078673301c9cf`
- Comparison sheet: `cb2375e09dcada500895eacbf1cbb5aef8cd391bf017de6ec5a2ef115d8a97b6`
- Strip, water, scenery and lanes: `d9930b8232737f36402be1c890b834986849353147b6465dddb26587ff38cc08`

Independent stock comparison by Claude, 1 January 2027, board 20290. Keep the surveyed ground.
