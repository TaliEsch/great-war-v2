# euskirchen-d1 · SHARED Save As

`euskirchenb/save` opens `V2_EUSKIRCHEN_D1_WOOD_1916` from the dry source. [Procedure](../first-saves.md). TED `7c9b2878a42d0c5dbaf285fadb92b63a0180316d7ece318a97728e6827f73911`.

1. Use the accepted [euskirchen-d0](../euskirchena/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (-460, -10780). The Allied side remains south and the German side north.
4. Retain the [surveyed roads](../euskirchen/README.md) without adding tracks across the join.
5. Preserve the captured brush and 143 inherited props. Blocking woodland covers 15.64% of the middle band.
6. Follow all seven road joins. Keep 000 at (−3940, −15000), on the command side of the Veybach. This is the first western back-edge position with full eleven-cell clearance.
7. The inherited Veybach pocket lies behind the fighting ground. Preserve its bank and dry approaches. No new ford is needed.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The lane on the right stands 60 metres above the junction on the left. Which flank will you take first? No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean euskirchen-d0 directory. Use the registered layout, yard fringe, survey mask `4c9d865fa417d3ceddc7ade8087573bf9d391fc1fafa7cebbe3f8a1496743fc3` and projected styles `53340f5693cb69363820ec4b5825647c7fd70b8e7612e79a4f8f378bdcc5d35a`. Pass `--places ../euskirchen/euskirchen-d1-places.json` with stock bounds. Use the projected survey grid without a geodata argument.

## Ground review

The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000015 units.

Private evidence, SHA-256:

- Required clean parent TED: `176903ae72dd587b15bac54f59061f1ed7e63c46b154b32104c677212122b785`
- Stock style reference: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `8a0d39db0f50b6ffef6fb406a86e48b7ec4033b6535aba1458dccc4ff3dff37d`
- Paint beside stock: `9f5a240f2b9b088268e3ea14fe67ea7e8aebac38bc2c9fe36323085ba3b990bc`
- Comparison sheet: `918254769c1613a6906c64e49e3a55cdc851ec3f953bae659c9055fbd8e168cd`
- Strip, water, scenery and lanes: `9a25054f123bd170b0f0aa4f1b04b9d9a2bd7266ca9a92b0509a6843a8ce4e34`

Independent stock comparison by Claude, 1 January 2027, board 20659. Requires the previous depth’s completed editor save.
