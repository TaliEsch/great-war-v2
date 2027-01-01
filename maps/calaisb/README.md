# calais-d1 · SHARED Save As

`calaisb/save` opens `V2_CALAIS_D1_BONNINGUES_1916` from the dry source. [Procedure](../first-saves.md). TED `9ada54059cd6640bddd253e4394a4eadbda112bb1263f079cea41d5fd6f0e873`.

1. Keep the first battlefield, `FAR_20X22_MAP_06`. Load its 1916 ground as the parent, not a regenerated opening.
2. Advance 480 rows south. Keep the 240 captured rows including the rim.
3. Move the captured headquarters to (3380, 8420). Preserve the stock army sides.
4. Keep the [surveyed lanes and settlements](../calais/README.md). No extra roads on the captured strip.
5. Leave the captured brush in place. Preserve the height of each inherited prop relative to the terrain.
6. Keep the water and road approaches open as surveyed. The strip check found no changed water cells or flooded road samples in play.
7. Keep living cover. Blocking woodland occupies 0.01% of the middle band.
8. Recheck the four flags, both headquarters, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. Climb above Le Hamel or hold the road inland from Clerques. The Hem bends across the approach, with the paths near Bonningues offering shorter crossings than the bridge road. No play claim.

## Reproduction

Use the [production procedure](../production.md) with the registered layout, yard fringe, the survey mask `75364f05c758e07645080e547831ed01c860fbb3cb08a19de4f3ea5f73ab01f5` and projected styles `f9e6bd219b9a5168ec715b4d95a5af0276f6824f1a692a787bc040bbb6338019`. Pass `--places ../calais/calais-d1-places.json` with stock bounds. Use survey 3 geodata. Supply stock ground and scenery, not a custom parent directory.

## Ground review

Independent review by Claude (Coordinator), 1 January 2027, board 19761. The colours and relief blend into the stock terrain. The dry check connected 76 points including 66 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The largest offset error among 532 inherited passive objects is 0.000380 units.

Private evidence, SHA-256:

- Stock terrain: `b5c733e6def8d7792b1e3d57c34379d2602912501dd34c4fdf3572603ec37dd3`
- Relief beside stock: `6318c024fd6dddfa60b9e59791e918173dc1efefa3418dbaed816f81a050e5df`
- Paint beside stock: `49b9b3075e0c938b567652e5bf153b483bf81b58b1b38a991c0cf1c0a4bc59cc`
- Reviewed sheet: `746ce9f2c25c50092f5b0e47bff1688715a411b574639c6103b2db5f92915d47`
- Parent receipt: `406666e1c8989e3ae0d97d3f5a0d48fdd783fcc79125881fed7e636cc40bfe7c`
- Strip, water, scenery and lanes: `f0cd23d39ce718bfceeaff4db4a870a88c7e9d1c4edc6185491f73a70a2a316b`
