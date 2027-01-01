# homburg-d1 · SHARED Save As

`homburgb/save` opens `V2_HOMBURG_D1_MOERSBACH_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `56fb3473cf85bcfd97c882043b3f18df0b9cbf4460b9616d85ebceb18581b560`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_06_1916`.
3. Attack north. Keep the [roads, settlements and woods](../homburg/README.md).
4. No unexplained turn of 50° or more. Checked 6 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../homburg/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 17.799870. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The plateau offers firm ground all the way to Mörsbach. Watch for troops coming up from the ravines on both flanks. No play claim.
11. 3 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.252 to 0.2715 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../homburga/README.md).

Round 4: `landform_full.flat_lt003_pct` 15.33 (min 15.5), `landform_full.s_loc_cv` 0.532 (min 0.54), `landform_247.flat_lt003_pct` 15.05 (min 15.5), `landform_247.s_loc_cv` 0.535 (min 0.54).

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `7fcaa2bb` with projection `generate.py` SHA-256 `3d87a3742fe999f5e0c91439f5c822d2ae2b17150df2acc645e490bdad45f4d3`.

Private evidence, SHA-256:

- Relief beside stock: `ad834cd870207dae0ba328a49596ec0c5ae01440f2fea59b16757db7668f64cd`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `871411c79d8aefffe9303ae80daa1f7aa063537ddccdaae2b5caf6d1773525bc`
- Round 4: `5f768517301d1c8e406fa995889104c8b9049b741e20ea4975759c3913d78abf`
- Bank report (surface detail and road mouths, by field ID): `e5ac2136604739eeeb03ad476e09b37b3ba28b2892c5475f583671ce612abe0c`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `959f9ee47a8723c894a011f1498f402f50e639f4ec8b59b5bee4c4c6d96eda79`.
