# luneville-d2 · SHARED Save As

`lunevillec/save` opens `V2_LUNEVILLE_D2_LANEUVEVILLE_AUX_BOIS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `4eb0f4004cded8e7ac2c62748c0b98f32e8eb18b05959c18c33c63b49d1b34d7`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [period roads, settlements and woods](../luneville/README.md).
4. No unexplained turn of 50° or more. Checked 6 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../luneville/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Small-scale relief standard deviation 15.81. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Keep the shoulder above C5 open and retain the crossing of Saint-Nicolas towards Laneuveville. No play claim.
11. 6 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Round 4: 12 passes, no warnings or failures. The join passed. Slope above 0.15: 16.83% (range 14.5–38.0%). Small dark specks: 150 (<= 1120). Claude approved the painted comparison for the TED above on 1 January (decision 19153) and accepted the measured relief without a second sign-off.

Private evidence, SHA-256:

- Shaded heights beside stock: `698832c14f34d7f76565a7cd58deba212bed12eaa7765c9020c741c896112a74`
- Painted overview beside stock: `1718df62de2e0682b1091206cdc38931c88f716ca304490c9e5149b7ef1fe9b4`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Round 4, including limits: `9b1c8cf8533658ca0a517f86debca32a776db230a2cc41b642e7e8c71a9f7b73`
- Bank report for the three depths: `0ffb783290467ebf277d6f1a87d226de8492767131a17f02387fb0d83d5b211c`

The finished 69 × 21 footprint at X is clear, with no water-region cells and at least 70.53 units above water. N2 (9700, 15000), the R24 brook crossing (10890, 13736), the north HQ and X and Y are in one four-neighbour component on the movement grid, even excluding the water region and ground at or below the water plane. Recheck after saving. This does not certify a vehicle crossing or a purchase in play.

## Reproduction

This is an editor registration of the signed December series from `79e4806ae92aea9329966d6a2fffcc8f4ca9e728`, not new terrain (decision 19172). Keep `next_north` and `yard_fringe` absent to reproduce those bytes under the [original recipe](../production.md).

SHA-256:

- Projection module manifest: `0702f5578c953d77ee26c40c10c94aeb884fba23d680a6c8255d2573c650b3e7`
- Region parameters: `7a89e304cd4cb29184cb1364c548cace29bec76320fdfaa403dcd710f55853db`
- Input layout: `0ef94d27accb43e00c28bb9b2aa599df1774e7d75455cb8d506b251b22c128cc`
- Field masks: `b9474c3b08c90cc1c906db7a861921c5358303687862a9f6db17c40aaed2af46`
- Clean triplet manifest: `51ceeebd37bcf070bb7a334fe19b611ac1d93e014c934dbfe8619af8e04deabe`

Use `--places d2-places.json` (`881f2cdf07f445539f74d11eccaea23e9f5edd2c15462e795aa8dffa62c96503`) with the stock prop inputs in [production](../production.md).
