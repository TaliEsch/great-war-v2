# luxembourg-d3 · SHARED Save As

`luxembourgd/save` opens `V2_LUXEMBOURG_D3_ROODT_1916` from the dry source. [Procedure](../first-saves.md). TED `82da6e0868b1b96471363ed9deb2220f08cdab73f2bee633b469e33267765297`.

1. Use the accepted [luxembourg-d2](../luxembourgc/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (-5260, -10780). The Allies remain south and the Germans north.
4. Retain the [surveyed roads and buildings](../luxembourg/README.md) without adding tracks across the join.
5. Preserve the captured brush and 116 inherited props. Blocking woodland covers 10.85% of the middle band.
6. The Eisch crosses R09 at Roodt and R14 by the mill. The three R09 stations describe a single winding causeway. Keep the 2,431 Pit cells and the mill approach in the strip that will pass to D4. The water plane is −70 units. Both shoulders are dry: 3.22 and 3.07 cells at the ends of the Roodt crossing, 2.84 and 2.86 at the mill.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The Eisch cuts across the front and bends north below Bour. Turn the Roodt bridge from the open field or fight along the wooded bank towards the mill. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean luxembourg-d2 directory. Use the registered layout, yard fringe, survey mask `a337067b4937f1f37d5882ce48cbf845e9f79aad0d72d732e25454427a72ca3b` and projected styles `5450e30d4f84891c30e33dac678c0a613f034062fa6d8a277e02902121038803`. Pass `--places ../luxembourg/luxembourg-d3-places.json` with stock bounds. Use the projected survey grid without a geodata argument.

## Ground review

The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000267 units.

Private evidence, SHA-256:

- Required clean parent TED: `03056b6dea9d4553ee4654d04178d80f4fd89b8e6995effabc5eca439807f555`
- Stock style reference: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `a8e4555c8060b789dbcdb0ebfa2542d6811c9c1c04d7809e745ce73ec8ae2f85`
- Paint beside stock: `8c8f5ad4142c3e783b750e2e635ffca059de03ecbe42261261562b38badee43b`
- Paired sheet: `31a7ffc80b7aa2de477309966b78dc1a7833aead2bb227fdde1a697522fd7061`
- Strip, water, scenery and lanes: `b818f5bc995e021dc6c07887e5ba501e0abfb6e12833a053519cba07e8a51546`

Independent look by Claude, 1 January 2027: good country, the Eisch valley reads very well, two crossings, no seam.
