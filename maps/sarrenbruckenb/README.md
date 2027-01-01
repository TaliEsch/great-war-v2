# sarrenbrucken-d1 · SHARED Save As

`sarrenbruckenb/save` opens `V2_SARRENBRUCKEN_D1_PUETTLINGEN_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `3518898272c12354855f58cc776073b468f6c1000d027ff9c6cf68b99791f4b6`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../sarrenbrucken/README.md).
4. No unexplained turn of 50° or more. Checked 12 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../sarrenbrucken/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 17.898901. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Narrow valleys divide the wooded heights. Advance from clearing to clearing or follow the winding streams beneath the trees. No play claim.
11. 6 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.303 to 0.3072 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../sarrenbruckena/README.md).

Round 4: `landform_full.flat_lt003_pct` 13.25 (min 15.5), `landform_full.s_loc_cv` 0.527 (min 0.54), `landform_247.flat_lt003_pct` 13.62 (min 15.5).

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `6659eccd` with projection `generate.py` SHA-256 `e18dfae2e35b0f5cbf1da34807660722b911c8040f646e8d58b52edb67da88ac`.

Private evidence, SHA-256:

- Relief beside stock: `20df7b95c7b12b3c7d5bb3e811554867082144a0d16a4e0e3377fab2d39a7ecc`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `cb60ec10aaa06a64144a1dbcc5ba50c6ca216efeeff111adc4f0659d53a80555`
- Round 4: `9f6452d8f567b7e143cad63663d9afa6374de575b97314ad4810eeba99a98fcb`
- Bank report (surface detail and road mouths, by field ID): `666e63c8581f9216b886c2938493702fb98e7d30fccf18866ecb4e3a776d70c2`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `0df226b9ed0d53b171c501e10ff59f14ffa16f76ce3abf6c074deb54e907df1e`.
