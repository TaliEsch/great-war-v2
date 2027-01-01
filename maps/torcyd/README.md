# torcy-d3 · SHARED Save As

`torcyd/save` opens `V2_TORCY_D3_CROSSROADS_1916` from the dry source. [Procedure](../first-saves.md). TED `0f354d099737d6ac31e0d6ef9adc14dddce77cd83d2487370c5f796566b87a31`.

1. Use the accepted [torcy-d2](../torcyc/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (500, -12380). The German side remains south and the Allied side north.
4. Retain the [surveyed roads](../torcy/README.md) without adding tracks across the join. Keep R09 on one line through the town, not two one-way streets.
5. Preserve the captured brush and 105 inherited props. Blocking woodland covers 0.00% of the middle band.
6. Below the confluence, keep the wider Marsange blocked except at the R07 and R12 roads and the two R14 contacts. Leave its narrower tributaries open.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The lane on the left stands 16 metres above the riverbank on the right. Which flank will you take first? No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean torcy-d2 directory. Use the registered layout, yard fringe, survey mask `286557656679ca656e1200098b9014509de5667ac302d0b9d898debc3032fbab` and projected styles `6f9a2e53e177419df95ea2d92e5235f5285cd21c483dab1eb09fb06d93470114`. Pass `--places ../torcy/torcy-d3-places.json` with stock bounds. Use survey 10 geodata.

## Ground review

The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000135 units.

Private evidence, SHA-256:

- Required clean parent TED: `10e69d6e66c0fb93aacef284b5d90fcb251a740318cd7a9e4fb24876e418d2b9`
- Stock style reference: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `898f1a782691d97480c7780cc77a8e6c93a0f19e19a7458fb8362fa61e46512f`
- Paint beside stock: `d86f8621f3a72a0ca9e0d9efe184f38809eef4a9f06d4ba186721ae0bbdd6c80`
- Comparison sheet: `428cccea68296209dab5f41f3815ea61f7826b0ffc689e262bfae6e74b5d93c5`
- Strip, water, scenery and lanes: `78390db18fd775d2656b9a4a0e55206dab5b60061e9d35a790b157ba92712374`

Release of the single town road by Claude, 1 January 2027, board 20394. Keep the surveyed ground.
