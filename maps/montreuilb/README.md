# montreuil-d1 · SHARED Save As

`montreuilb/save` opens `V2_MONTREUIL_D1_SAINTDENOEUX_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `a22847136f231e2d4b261740fa1761b0d4248c84d821898af09af54f3957a67b`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../montreuil/README.md).
4. No unexplained turn of 50° or more. Checked 12 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../montreuil/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 15.521917. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. A dry valley cuts across the advance at Saint-Denœux. Climb to the windmill height to command the ways out of the village. No play claim.
11. 0 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.200 to 0.2286 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../montreuila/README.md).

Round 4: `visual_look.p8_hard_ring_score` 0.236 (<= 0.21).

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `7fcaa2bb` with projection `generate.py` SHA-256 `e18dfae2e35b0f5cbf1da34807660722b911c8040f646e8d58b52edb67da88ac`.

Private evidence, SHA-256:

- Relief beside stock: `36220454ee1e583eb391df9534480af6fd80410f0af5a1150d22d741595e209c`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `209528373e394c5463de0b163dc42a7d0bda01f76382e5e20cc8b40091160372`
- Round 4: `1132aa25a60f9331cdfce08a340a4f5f2eba538313b0a31265fe2e9f09a9dda6`
- Bank report (surface detail and road mouths, by field ID): `11dbc961dd32db49d5a214067ca1af78de1c106aa61fd19222ec0d99d8383947`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `4208ac742ae40928f1c2d6ad98835cc7b80770b2a21bd4c69db0b72fa91fae7b`.
