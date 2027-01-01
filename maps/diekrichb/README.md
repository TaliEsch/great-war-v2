# diekrich-d1 · SHARED Save As

`diekrichb/save` opens `V2_DIEKRICH_D1_NIEDERFEULEN_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `7521f7c84d0666634bc4fada1d7d1d267dfe3447d9831fdfaf19751c864a99a4`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../diekrich/README.md).
4. No unexplained turn of 50° or more. Checked 16 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../diekrich/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 18.869645. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The roads divide under the slate ridge. Follow the stream or climb a wooded spur to command the valley from above. No play claim.
11. 3 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.292 to 0.3222 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../diekricha/README.md).

Round 4: `landform_full.flat_lt003_pct` 13.93 (min 15.5), `landform_full.quiet_patch_pct` 15.71 (min 16.0), `landform_247.flat_lt003_pct` 13.67 (min 15.5), `landform_247.quiet_patch_pct` 15.74 (min 16.0).

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `b16ce610` with projection `generate.py` SHA-256 `e18dfae2e35b0f5cbf1da34807660722b911c8040f646e8d58b52edb67da88ac`.

Private evidence, SHA-256:

- Relief beside stock: `abb4357822507f72e6cd7bc99c43351045c8a390c4d37e4c6f798157cdc15e4c`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `40e3f71706a9c2049ca882dfe8471456e1faf7558781febe2f6fb565e1d16737`
- Round 4: `c01cbe124ef5df2299576b76dcf57a53568be601f3c182933e3c79c336907804`
- Bank report (surface detail and road mouths, by field ID): `5468edcf10e8661f5b035aa0cd422508be72093f352d3464ef4bfbc17cd3f926`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `2aef9f723a0e4ff4ee5266cbfe04eaaea3703222729994ea7d9c804a2e9e5efa`.
