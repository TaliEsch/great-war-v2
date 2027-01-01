# luneville-d1 · SHARED Save As

`lunevilleb/save` opens `V2_LUNEVILLE_D1_EMBERMENIL_PARROY_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `b5882e7483e0e5d4fb0d4a7f18aff2fd1fc8b8d151142d957d8bbe6c90f73cc4`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [period roads, settlements and woods](../luneville/README.md).
4. No unexplained turn of 50° or more. Checked 16 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../luneville/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Small-scale relief standard deviation 14.75. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Retain the Parroy crest and the opening below it between the wood and the village. No play claim.
11. 8 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Round 4: 12 passes, no warnings or failures. The join passed. Slope above 0.15: 15.5% (range 14.5–38.0%). Small dark specks: 111 (<= 1120). Claude approved the painted comparison for the TED above on 1 January (decision 19153) and accepted the measured relief without a second sign-off.

Private evidence, SHA-256:

- Shaded heights beside stock: `698832c14f34d7f76565a7cd58deba212bed12eaa7765c9020c741c896112a74`
- Painted overview beside stock: `1718df62de2e0682b1091206cdc38931c88f716ca304490c9e5149b7ef1fe9b4`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4, including limits: `68f9a49690c61a64c7538466afcb2b538f574b7fae1cf2a7fd6944adb5c34c05`
- Bank report for the three depths: `0ffb783290467ebf277d6f1a87d226de8492767131a17f02387fb0d83d5b211c`

## Reproduction

This is an editor registration of the signed December series from `79e4806ae92aea9329966d6a2fffcc8f4ca9e728`, not new terrain (decision 19172). Keep `next_north` and `yard_fringe` absent to reproduce those bytes under the [original recipe](../production.md).

SHA-256:

- Projection module manifest: `0702f5578c953d77ee26c40c10c94aeb884fba23d680a6c8255d2573c650b3e7`
- Region parameters: `7a89e304cd4cb29184cb1364c548cace29bec76320fdfaa403dcd710f55853db`
- Input layout: `4475812cc8d179ee0ecd154dc11c4d6ff027303ce9ba5fe21929ab6437bb6290`
- Field masks: `aea396207893d08515fa44249b17c6e977bdb933ace70ee977600db07ea58da9`
- Clean triplet manifest: `755fd5a75d4303117e4894c11c747124f21e1985fd49de3b6af27372378c0aaf`

Use `--places d1-places.json` (`584eab27b2ef0df15bcc068f69ee844ffec03df5a6f029a3be81f212f0025e7d`) with the stock prop inputs in [production](../production.md).
