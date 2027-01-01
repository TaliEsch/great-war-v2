# kreuznach-d1 · SHARED Save As

`kreuznachb/save` opens `V2_KREUZNACH_D1_BOTZBACH_1916` from the dry source. [Procedure](../first-saves.md). TED `a1307b7e6382ba6b9230d1de5ec6cd02e7dfa9790ee845f873b1abff757d4fa0`.

1. Keep the first battlefield, `FAR_25X22_MAP_01`. Load its 1916 ground as the parent, not a regenerated opening.
2. Advance 480 rows north. Keep the 240 captured rows including the rim.
3. Move the captured headquarters to (20, -8380). Preserve the stock army sides.
4. Keep the [surveyed lanes and settlements](../kreuznach/README.md). No extra roads on the captured strip.
5. Leave the captured brush in place. Preserve the height of each inherited prop relative to the terrain.
6. Keep the water and road approaches open as surveyed. No occupied water cells changed. HQ separation 21,466.25 units keeps the captured HQ and shift fixed. Approved distance exception (19698).
7. Keep living cover. Blocking woodland occupies 13.56% of the middle band.
8. Recheck the four flags, both headquarters, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The Botzbach ravine divides the western spurs from the high ridge track and the eastern valley road. No play claim.

## Reproduction

Use the [production procedure](../production.md) with the registered layout, yard fringe, the survey mask `c64a4e427b2406fc045460905ad3d3e7e2e5454362c4018aea35e680a10cfd2d` and projected styles `16e5d25ca5c1b79d832ddf5a734f40c2464024101a9b132b2aa89dfc9cdbdf98`. Use stock bounds without a places file. Use the projected survey grid without a geodata argument. Supply stock ground and scenery, not a custom parent directory.

## Ground review

Claude compared both relief and paint against stock on 1 January (19807). The wide smooth band at the Kreuznach join and straight colour step at the Montmorency join are accepted visual differences. The dry check connected 138 points including 128 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The largest offset error among 407 inherited passive objects is 0.000218 units.

Private evidence, SHA-256:

- Stock terrain: `81b79b89f282fd66301fff280146f9e4a5c57fe40bd14768d003c85a8f4f4a9b`
- Relief beside stock: `7a0f2d2dbf7cb66d7a52cae3c945be443048fb57b854a7d319f19cc0e8d0448e`
- Paint beside stock: `2c9f03bf426fefbfa9eeaa2e295a74a9275c63df62c22a50185faf7ce924b442`
- Reviewed sheet: `a5ed7d086bcb21ab6bf227716b3b7ac79cf4d25865f54e4821aab0d37701fef9`
- Parent receipt: `f4cff7af81e8a417441248c2e1f87bb750f0f749c86a6913667b7616c3cd26d4`
- Strip, water, scenery and lanes: `6b0d2cf262ed6c7bd9024a73f10a3c48d083cb66717ce89d58daada1e4bae5d1`
