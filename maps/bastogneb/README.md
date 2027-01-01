# bastogne-d1 · SHARED Save As

`bastogneb/save` opens `V2_BASTOGNE_D1_LUTREBOIS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `15794c3f046cc66bed23aebad457e35810635fdc5f881e9dd1d50ec41303be54`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../bastogne/README.md).
4. No unexplained turn of 50° or more. Checked 5 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../bastogne/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 16.199042. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. A force advancing through the stream valley can turn the road to Remoifosse. Hold both ways down to the village before attempting the far crest. No play claim.
11. 3 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.305 to 0.3313 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../bastognea/README.md).

Round 4: `visual_look.p8_hard_ring_score` 0.215 (<= 0.21).

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `2b799860` with projection `generate.py` SHA-256 `e18dfae2e35b0f5cbf1da34807660722b911c8040f646e8d58b52edb67da88ac`.

Private evidence, SHA-256:

- Relief beside stock: `94e90fad928b09fc82971abb48aeb004d108e5308c47fc377de64f46fce9bafc`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `aa7059671f168f1c7e0290735280e7471bba8108f955097ff1d9362217f3787d`
- Round 4: `61824640c0349375c9625cca31e285caa64b63139ac86f51f9fbd5aa91fd0645`
- Bank report (surface detail and road mouths, by field ID): `46e894d06f7eb2edd8132551cb8d9fdad98d4d09bf4216da0025a1887a5059be`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `fcb438c5a8fd9796d5e9c8bcd3ae4d9f09941471d1ada513be329c7612169bd9`.
