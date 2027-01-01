# troyes-d1 · SHARED Save As

`troyesb/save` opens `V2_TROYES_D1_HEIGHTS_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `109fd56db275baaa592ee72d9e9afcb69f5eb8e36e8db1b41ffd31f7d1c6037b`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_06_1916`.
3. Attack north. Keep the [roads, settlements and woods](../troyes/README.md).
4. No unexplained turn of 50° or more. Checked 8 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../troyes/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 15.02. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The lane on the left stands 18 metres above the crest on the right. Which flank will you take first? No play claim.
11. Surveyed watercourses or branches: 0. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) at `fbfd528e` with this survey’s unchanged calibration, generation modules `d43014fb66713ca2de3526e48db74fc77ab3503e98957a863981dd9eaf7c772b`, projected parameters `0cf7d3243a6fc456b5bdacdfa9019779b9b184cb72fcbb36abb917863b3aa3b4`, wood and channel mask `e56ddefea0c9965525027556ad7afa42c7d3f28b87a4dfdf2a68413e018f2f76`. Pass the survey geodata. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Claude (Coordinator), 1 January 2027, 06:01 UTC (board 18709). Approved for appearance beside stock, not for play. No Round 4 failure.

Private evidence, SHA-256:

- Height beside stock: `0c6c132953e99af246801f0e16c127c4c2bcce9d38d4f34f7dfeb758c0a8700a`
- Painted overview beside stock: `e56e99ff7d8f1c47fafb570976bc823531f716da54f75b618a079908b4bcadc9`
- Stock terrain: `ca400043bdd71371fac0d546d2fbe72b31d6afc37fba5fea7581813c0296c1e9`
- Round 4: `3cedee3347871e2e34e9c48d1c63e5f12ca0499c9786830b1b58cbec24fe619a`
- Surface and banks by field: `4bc3331c98f56cd31011dfc620f12ae865c6b2394274e2a3c6226340c9bf3f87`
