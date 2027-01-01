# luxembourg-d1 · SHARED Save As

`luxembourgb/save` opens `V2_LUXEMBOURG_D1_GOEBLANGE_1916` from the dry source. [Procedure](../first-saves.md). TED `41809f0d710c2f8bd31a3fcdeb22dd0c4260adb899bba97e9043fe013abc1afc`.

1. Keep the first battlefield, `FAR_20X25_MAP_05`. Load its 1916 ground as the parent, not a regenerated opening.
2. Advance 560 rows north. Keep the 248 captured rows including the rim.
3. Move the captured headquarters to (-8140, -10780). Preserve the stock army sides.
4. Keep the [surveyed lanes and settlements](../luxembourg/README.md). No extra roads on the captured strip.
5. Leave the captured brush in place. Preserve the height of each inherited prop relative to the terrain.
6. Keep the water and road approaches open as surveyed. The strip check found no changed water cells or flooded road samples in play.
7. Keep living cover. Blocking woodland occupies 10.78% of the middle band.
8. Recheck the four flags, both headquarters, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The Windhof lane crosses the brook under the western rise. Follow the longer village road to outflank the woods above the Olmerbaach. No play claim.

## Reproduction

Use the [production procedure](../production.md) with the registered layout, yard fringe, the survey mask `8a56eb8b0ba5c03168b4ddc265d1de06b21d05d2ca48000ecddd0478dd3bdfe9` and projected styles `5450e30d4f84891c30e33dac678c0a613f034062fa6d8a277e02902121038803`. Pass `--places ../luxembourg/luxembourg-d1-places.json` with stock bounds. Use the projected survey grid without a geodata argument. Supply stock ground and scenery, not a custom parent directory.

## Ground review

Independent review by Claude (Coordinator), 1 January 2027, board 19761. The colours and relief blend into the stock terrain. Keep the two short gaps at the stock road ends. The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The largest offset error among 149 inherited passive objects is 0.000116 units.

Private evidence, SHA-256:

- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `3e86048d3948c27db4fadf2a227e9927300d2cd067aa63e517834cbf1e52716d`
- Paint beside stock: `601838c0193183672fe550f4c0a75257c73a20eb4221d618a0b585ea3799fb98`
- Reviewed sheet: `746ce9f2c25c50092f5b0e47bff1688715a411b574639c6103b2db5f92915d47`
- Parent receipt: `d5b820df4f581736d271bc4e36c92ef40e5b3345a02414ecb9e3e770aba69316`
- Strip, water, scenery and lanes: `774f8c8763e5c68700c02ec8386b78e0a63ff7608e6e89b0aa50af05e3e7ff83`
