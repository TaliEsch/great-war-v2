# calais-d2 · SHARED Save As

`calaisc/save` opens `V2_CALAIS_D2_LE_VAL_1916` from the dry source. [Procedure](../first-saves.md). TED `350694f12258efb27109f58cecde44ed9e251158a714d530b1840ac00d6e435a`.

1. Use the accepted [calais-d1](../calaisb/README.md) clean files. Do not regenerate the parent.
2. Advance 480 rows south. Keep the 239 captured rows including the rim.
3. Move the captured headquarters to (-7180, 8420). The Allies remain south and the Germans north.
4. Retain the [surveyed roads and settlement](../calais/README.md) without adding tracks across the join.
5. Preserve the captured brush and 95 inherited props. Blocking woodland covers 19.50% of the middle band.
6. Keep the Hem at 230 units and the Loquin at 130. Their centres cross the join at x = 10,700 and 11,476. Preserve the bend at Clerques and both approaches to the Val road.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. Move up from the bend at Clerques, where the routes fan out. The Val road divides the plateau. A screened lane on either side turns the high ground. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean calais-d1 directory. Use the registered layout, yard fringe, survey mask `a8c0823813f9115ff25c89adcf8132eff5c07d4cb219961358ba79baaa00e726` and projected styles `e57a75ce11e60f2cf86f40df1afb721a72b151a2ed995eda38b3019accb78780`. Pass `--places ../calais/calais-d2-places.json` with stock bounds. Use survey 3 geodata.

## Ground review

The dry check connected 76 points including 66 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000045 units.

Private evidence, SHA-256:

- Required clean parent TED: `9ada54059cd6640bddd253e4394a4eadbda112bb1263f079cea41d5fd6f0e873`
- Stock style reference: `b5c733e6def8d7792b1e3d57c34379d2602912501dd34c4fdf3572603ec37dd3`
- Relief beside stock: `367fbb358c71597bd3bdcc291f589ec4d7f650469241b24839c5c811084f3929`
- Paint beside stock: `99b315cef4cfa544b31174e30a1c2eda021e223bec05d2b3fea4d5107fc21f16`
- Paired sheet: `7012a3cf3277eb0bc55825bd07fe940636d6e725c51284326e51f44db7464c9d`
- Strip, water, scenery and lanes: `f9f5eb954fc25cc993f5320a846fb5eaf79822d9682ef8ac68affd862ef12953`

Independent review by Claude, 1 January 2027, 18:08 UTC: both fields read as real country beside stock. The joins are not visible, the lanes are clear and the ploughed fields at Calais fit the landscape.
