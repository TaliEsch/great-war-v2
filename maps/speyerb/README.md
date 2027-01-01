# speyer-d1 · SHARED Save As

`speyerb/save` opens `V2_SPEYER_D1_EICHIG_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `6e04a9b7e96eb99e9a33cf4832417807b9b041d74013d98699f69561b0875215`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../speyer/README.md).
4. No unexplained turn of 50° or more. Checked 6 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../speyer/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 16.511034. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Between the arms of the brook the ground is open. Hold the tracks through the Eichig to turn the far end of the line. No play claim.
11. 3 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.320 to 0.3268 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../speyera/README.md).

Round 4: No numerical style misses.

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `6659eccd` with projection `generate.py` SHA-256 `e18dfae2e35b0f5cbf1da34807660722b911c8040f646e8d58b52edb67da88ac`.

Private evidence, SHA-256:

- Relief beside stock: `61db540f1b708549f6333a7db436e836d48d18b925cebec3564abea57ff3468c`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `2779b5e9e929280b435b97635e7a8b8d85b1cb1a8f85b8b1b10b43a6bb89f433`
- Round 4: `f1e8ca4e092e0183783cbc31a1495db16818294721c89b485167e759dcd73d7b`
- Bank report (surface detail and road mouths, by field ID): `66843a1ae2a38f321d5aafc4d807da79ead1586512aced2c19fd8acf4be009c2`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `bd84394ea003a85e0eb7c220cb94121b8b6948239a22be59ffc7fca43419c4bf`.
