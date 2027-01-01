# brussels-d1 · SHARED Save As

`brusselsb/save` opens `V2_BRUSSELS_D1_NEIGEM_1916` from the dry source. [Procedure](../first-saves.md). TED `384d84c67377dc0acf688f98aa838d8bf32743916be0ae2fb1d2910f3866866b`.

1. Use the stock `FAR_20X25_MAP_04` 1916 ground. Do not regenerate the opening.
2. Advance 560 rows north. Keep the 248 captured rows including the rim.
3. Move the captured headquarters to (7700, -9980). The Allies remain south and the Germans north.
4. Retain the [surveyed roads and buildings](../brussels/README.md) without adding tracks across the join.
5. Preserve the captured brush and 267 inherited props. Blocking woodland covers 0.00% of the middle band.
6. Keep the southern Allied entrance 000 at (−5180, −15000), facing north. It is the nearest legal arrival on the main component.
7. Keep the same water region in the strip. All 15,364 occupied cells match. The 43 low road samples on stock splines 20, 29 and 31 are outside both Pit and occupied water. No new road dips below the plane.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The straight road through Neigem crosses the brook below the castle. The wood follows the northern bank; farm lanes cross the open slope to the south. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with stock ground and scenery, without `--parent`. Use the registered layout, yard fringe, survey mask `3e5c09f7a5647dc1b71160c4b2787441529848f16aa45c18a6ad953ee35ddd77` and projected styles `4d3d707389b95354ec57d4fdeb9bd1fc6c1c72f944d3d447d7adfa54fa68c021`. Use stock bounds without a places file. Use the projected survey grid without a geodata argument.

## Ground review

All eight arrivals, both headquarters, both paid sets and all flags share a 463,686-cell component. The dry check connected 142 points including 132 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000203 units.

Private evidence, SHA-256:

- Stock terrain: `23f6ec49949de2be757ce99ceb7fd889b9dd1df48606dddeb0ffbdab214e3c3e`
- Parent receipt: `9159d6482381e820ee03b90ef940552388a24d49ce214827b22d0c6fa5ac421d`
- Relief beside stock: `93a80c7984c166025a6fc9b8e037a74a396b9b3dd010b3fd39278db5d76214f0`
- Paint beside stock: `21f7c7c201775e42fdd0f814c65dab8f30aaede639d316e1458954f8518dcabc`
- Review sheet: `58879f789736bc8edf033e6345b6cad9491873aad2a91340b9a83b24372be5fc`
- Strip, water, scenery and lanes: `0cc9248a9b42c6eb9e8903f0c4d6f159f736d5a0f118e9c295b3876bddddd9f8`

Claude reviewed the sheet on 1 January 2027. The advance reaches open country beyond Brussels. The built-up strip in the south belongs to the original battlefield.
