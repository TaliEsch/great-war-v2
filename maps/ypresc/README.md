# ypres-d2 · SHARED Save As

`ypresc/save` opens `V2_YPRES_D2_GRAVENSTAFEL_ZONNEBEKE_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `395aa12a684df93a42a92a4a4a6ed166e0d9019616e93e32a9c3a4b8a6af3781`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [period roads, settlements and woods](../ypres/README.md).
4. No unexplained turn of 50° or more. Checked 22 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../ypres/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Small-scale relief standard deviation 15.30. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Preserve the crossing of the Nieuwebeek and the road from ’s Gravenstafel to Zonnebeke. No play claim.
11. 4 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Round 4: 12 passes, no warnings or failures. The join passed. Slope above 0.15: 15.92% (range 14.5–38.0%). Small dark specks: 165 (<= 1120). Claude approved the painted comparison for the TED above on 1 January (decision 19153) and accepted the measured relief without a second sign-off.

Private evidence, SHA-256:

- Shaded heights beside stock: `752cffc91345d6c7e5abb317bcba718f0b7ad157aa3f5d86a44fb68aa8877f92`
- Painted overview beside stock: `8edc3a989dc5cfa92ebae59210a24349952ce33c391cc2ffc4bcb5e1cb4cadbf`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4, including limits: `daf2ce2487e1195ae96db4f3dc87b6ab3af356dc1556887ebbe0170577fdd788`
- Bank report for the three depths: `1fdd458e170f16a5bf6d162993257429cfdf3c6d72ae494cc3e80eeb8f3117ac`

## Reproduction

This is an editor registration of the signed December series from `79e4806ae92aea9329966d6a2fffcc8f4ca9e728`, not new terrain (decision 19172). Keep `next_north` and `yard_fringe` absent to reproduce those bytes under the [original recipe](../production.md).

SHA-256:

- Projection module manifest: `0702f5578c953d77ee26c40c10c94aeb884fba23d680a6c8255d2573c650b3e7`
- Region parameters: `e6633d1c7ea15ed6e1de718c50b68f53235084c6bf460165e8d14e8f4b080a1f`
- Input layout: `10f79f048815ff1446be0948adbfdb345e08aec7d4a533bf8a066805e758c082`
- Field masks: `fe595ab2c98713fa158f7030eb0be474d7d429f1f80682a3c2990fd592970d96`
- Clean triplet manifest: `ff2a26713bfc0619038e6d0468035ece71080848d99300196fa1d78809da01b7`

Use `--places d2-places.json` (`4490ed1e25b20f5f973983d6ca32d759b029e12d7d502f80ebd5f5923a2c890a`) with the stock prop inputs in [production](../production.md).
