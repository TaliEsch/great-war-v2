# ypres-d1 · SHARED Save As

`ypresb/save` opens `V2_YPRES_D1_PASSCHENDAELE_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `6f8b455388f8cc10c3cb46c4d160a93a922119cd6758055f26782a8cedadcd31`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [period roads, settlements and woods](../ypres/README.md).
4. No unexplained turn of 50° or more. Checked 22 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../ypres/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Small-scale relief standard deviation 16.54. Keep the turf intact. No extra damage layer.
8. 3 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Keep the village on the open ridge. Leave the approaches from Molenstraat and the Mandel distinct. No play claim.
11. 3 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Round 4: 12 passes, no warnings or failures. The join passed. Slope above 0.15: 17.19% (range 14.5–38.0%). Small dark specks: 182 (<= 1120). Claude approved the painted comparison for the TED above on 1 January (decision 19153) and accepted the measured relief without a second sign-off.

Private evidence, SHA-256:

- Shaded heights beside stock: `752cffc91345d6c7e5abb317bcba718f0b7ad157aa3f5d86a44fb68aa8877f92`
- Painted overview beside stock: `8edc3a989dc5cfa92ebae59210a24349952ce33c391cc2ffc4bcb5e1cb4cadbf`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4, including limits: `c35738317578e58552dacfd68f5965458cd90664f3acbe66cf70e1d36cd08a6f`
- Bank report for the three depths: `1fdd458e170f16a5bf6d162993257429cfdf3c6d72ae494cc3e80eeb8f3117ac`

## Reproduction

This is an editor registration of the signed December series from `79e4806ae92aea9329966d6a2fffcc8f4ca9e728`, not new terrain (decision 19172). Keep `next_north` and `yard_fringe` absent to reproduce those bytes under the [original recipe](../production.md). Only the reported dense and open tree percentages changed in the published layout.

SHA-256:

- Projection module manifest: `0702f5578c953d77ee26c40c10c94aeb884fba23d680a6c8255d2573c650b3e7`
- Region parameters: `e6633d1c7ea15ed6e1de718c50b68f53235084c6bf460165e8d14e8f4b080a1f`
- Input layout: `3d275c94e664089eb1ad1e3496fab39565c22e66bfb1f0289662906eb9de544d`
- Field masks: `4fe90dba5b5bb2ff2abc1dfe9a459f3d7a34c9413d72f5bcca63c59e472a5514`
- Clean triplet manifest: `89dc4a316f4995ef6b22363e0105c22708b1951d1e8f1566f35087c6262afc04`

Use `--places d1-places.json` (`2f166d67b7d1a1f3d890c70611ea771f5523f1f000532bb7a2fbbda794c28441`) with the stock prop inputs in [production](../production.md).
