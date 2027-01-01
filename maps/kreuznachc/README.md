# kreuznach-d2 · SHARED Save As

`kreuznachc/save` opens `V2_KREUZNACH_D2_BERGWEG_1916` from the dry source. [Procedure](../first-saves.md). TED `ab5ddc55faa4b877fe0e3a91eeb5c54b0462cf2816a5e29ed055e44919c0b94e`.

1. Use the accepted [kreuznach-d1](../kreuznachb/README.md) clean files. Do not regenerate the parent.
2. Advance 480 rows north. Keep the 239 captured rows including the rim.
3. Move the captured headquarters to (-9580, -8380). The Allies remain south and the Germans north.
4. Retain the [surveyed lanes](../kreuznach/README.md) without adding tracks across the join.
5. Preserve the captured brush and 271 inherited props. Blocking woodland covers 15.02% of the middle band.
6. Keep the Botzbach at 100 units across the join at x = 2446.829. Entrance 000 moves 25 cells west on the same edge, clear of the inherited ground.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The gravel road climbs to a fork on the wooded ridge. A sunken path skirts the western outcrop, and the eastern stream bends through close country. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean kreuznach-d1 directory. Use the registered layout, yard fringe, survey mask `6783179481008b3024573cfad97f8ddcd585c3060a1d7797bfe0b0ec8cf742ed` and projected styles `8a87e39b77fd9eea4cc4d1a2844733621a45a5da78866ecfe063bf4b3c33f654`. Use stock bounds without a places file. Use the projected survey grid without a geodata argument.

## Ground review

The dry check connected 138 points including 128 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000179 units.

Private evidence, SHA-256:

- Required clean parent TED: `a1307b7e6382ba6b9230d1de5ec6cd02e7dfa9790ee845f873b1abff757d4fa0`
- Stock style reference: `81b79b89f282fd66301fff280146f9e4a5c57fe40bd14768d003c85a8f4f4a9b`
- Relief beside stock: `b73b95607dd59fccdb05fa34cb18dfff0e8bf64d1631e8dd86cdc1747d1879c6`
- Paint beside stock: `d0cb0dd252afd2d5da94633fdab3fc87fd8927bf55aff72c8bdd7eef985355eb`
- Paired sheet: `62ca0b437513bc54feb64213b0e622447ec295cfa5740d13653d7fdc79acf76d`
- Strip, water, scenery and lanes: `7b0646a076afcff8a3c12efd42708316360fed55e72d85893c158a35771d0cfb`

Independent review by Claude, 1 January 2027, 18:26 UTC: both fields read as real country beside stock. The roads are clear and the joins are not visible.
