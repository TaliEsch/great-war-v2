# ypres-d0 · SHARED Save As

`ypresa/save` opens `V2_YPRES_D0_POTTEGEMS_GOED_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `4810a60fc2128aaebdf7918a346acaa60119e7e2804cf77069b7d0354297507a`.

1. First field. No inherited strip.
2. No inherited ridge. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [period roads, settlements and woods](../ypres/README.md).
4. No unexplained turn of 50° or more. No road join yet.
5. Keep the [surveyed ends](../ypres/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Small-scale relief standard deviation 15.75. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Keep the two passages through Pottegems Goed and the farm lanes beyond the Mandel. No play claim.
11. 3 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Round 4: 11 passes, no warnings or failures. No parent to check. Slope above 0.15: 17.85% (range 14.5–38.0%). Small dark specks: 127 (<= 1120). Claude approved the painted comparison for the TED above on 1 January (decision 19153) and accepted the measured relief without a second sign-off.

Private evidence, SHA-256:

- Shaded heights beside stock: `752cffc91345d6c7e5abb317bcba718f0b7ad157aa3f5d86a44fb68aa8877f92`
- Painted overview beside stock: `8edc3a989dc5cfa92ebae59210a24349952ce33c391cc2ffc4bcb5e1cb4cadbf`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4, including limits: `585830c8ec7dcd080540b37d0edb3f389a87d88627a26fdbe8e1f79eddf7adf1`
- Bank report for the three depths: `1fdd458e170f16a5bf6d162993257429cfdf3c6d72ae494cc3e80eeb8f3117ac`

## Reproduction

This is an editor registration of the signed December series from `79e4806ae92aea9329966d6a2fffcc8f4ca9e728`, not new terrain (decision 19172). Keep `next_north` and `yard_fringe` absent to reproduce those bytes under the [original recipe](../production.md).

SHA-256:

- Projection module manifest: `0702f5578c953d77ee26c40c10c94aeb884fba23d680a6c8255d2573c650b3e7`
- Region parameters: `e6633d1c7ea15ed6e1de718c50b68f53235084c6bf460165e8d14e8f4b080a1f`
- Input layout: `3c94f7c85790e70ee8b6cc052f01a217fecedb7ee4722f73990c3124f3d3576a`
- Field masks: `912dca42e35a053036e3f3d402a539c84474bc36d893edab03c69bf5790ac053`
- Clean triplet manifest: `fac7535b6df1a6147fab29cf8445249e4ce0b4c55ab4211c479ab71320842a4c`

Use `--places d0-places.json` (`bf31f2f9f5cacc2c53cc16075f5820f1277f6c7dc5a839741c9c70b635ffe32d`) with the stock prop inputs in [production](../production.md).
