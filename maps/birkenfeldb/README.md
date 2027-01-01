# birkenfeld-d1 · SHARED Save As

`birkenfeldb/save` opens `V2_BIRKENFELD_D1_DAMBACH_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `dc536064db2259ee974ebc77fc343284328bbf9db55ae46461451cc2f495b449`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_06_1916`.
3. Attack north. Keep the [roads, settlements and woods](../birkenfeld/README.md).
4. No unexplained turn of 50° or more. Checked 10 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../birkenfeld/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 16.985836. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The bare hill above Dambach overlooks the open fields. Keep the flank secure against an advance out of the Ellweiler woods. No play claim.
11. 4 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.308 to 0.3386 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../birkenfelda/README.md).

Round 4: No numerical style misses.

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `b16ce610` with projection `generate.py` SHA-256 `3d87a3742fe999f5e0c91439f5c822d2ae2b17150df2acc645e490bdad45f4d3`.

Private evidence, SHA-256:

- Relief beside stock: `adc8f984a913326833cafbdd49fc38e0e6265a01b4bc14c3ee500858621cb7d2`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `01a83fdb57139d93d40df0ff1842758321cbed94a532dfb80ca9bc8ea95044bd`
- Round 4: `46d60c2236be166b49362af9b4bdb56a5999c5c9f586a5c1477c7d9dd83024df`
- Bank report (surface detail and road mouths, by field ID): `9a6753cfd4b3bf5b72f1561912dc023e166d261024ed0315451bcb08702d8d57`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `4af66208f78964069a31f027c596d7723e339da017e90f4b784045734a6aaa04`.
