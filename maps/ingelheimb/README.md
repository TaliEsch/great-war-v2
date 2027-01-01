# ingelheim-d1 · SHARED Save As

`ingelheimb/save` opens `V2_INGELHEIM_D1_APPENHEIM_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `c02b36e346ef411806d8fab0c146068b30d69a5bafc1555f8bbca27fbdb575a8`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_06_1916`.
3. Attack north. Keep the [roads, settlements and woods](../ingelheim/README.md).
4. No unexplained turn of 50° or more. Checked 12 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../ingelheim/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. [Worked ground at the join](../production.md#worked-ground-at-a-join), board 18424. Fade in from fresh row 1 to 9. Keep the ordinary rim (`next_north=False`). Relief standard deviation after subtracting the 31-cell box mean: 15.668284. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Follow the Welzbach towards Appenheim or strike across the open slope. Low banks are the only shelter on the ridge. No play claim.
11. 2 surveyed watercourses or branches. Keep the recorded widths and crossings.

## Ground review

Claude (Coordinator, independent of the layouts and author of the [comparison rule](../ground-review.md#stock-comparison--1-january)), 1 January 2027, 03:18 UTC (board 18438): approved this TED for appearance only. The fine relief returns sooner on the new ground. The join remains quieter than the rest of the field (0.262 to 0.3033 of median detail). Visibility in play is still open. Use only the physically saved and checked [parent](../ingelheima/README.md).

Round 4: No numerical style misses.

For the [repeat build](../production.md#worked-ground-at-a-join) use survey and settlement rules `6659eccd` with projection `generate.py` SHA-256 `3d87a3742fe999f5e0c91439f5c822d2ae2b17150df2acc645e490bdad45f4d3`.

Private evidence, SHA-256:

- Relief beside stock: `5b9e957b8179229a73ec97d5721a3cb8f46e66b072f283a0aed9850ca52b99dc`
- D0 and D1 share one overview beside stock. It shows roads, woods and paint, so a change to relief leaves it unchanged. Judge height on the relief sheet above: `908ce6a1daa8288c59f5b26f3156747ad7ce8bd4643f2f137eb338faf67d62aa`
- Round 4: `05fb41cad0bdae6a804678e96cb7ef49805344b913ba5f8270a83dc890960092`
- Bank report (surface detail and road mouths, by field ID): `8f557942a0ef9af7568bf55daf26a47b3d8e6f356b87bfd9f7e81996708d7072`

The repeat build through `production._landforms` matched the registered TED byte for byte. Private repeat log SHA-256 `21dd4dfb253f1acd4defce5fb8148f04e6b77a6b8e56e6d5066454cd92e746e8`.
