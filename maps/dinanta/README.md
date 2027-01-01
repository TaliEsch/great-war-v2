# dinant-d0 · SHARED Save As

`dinanta/save` opens `V2_DINANT_D0_GERIN_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `82200a4df5c338d00dccba80aee560f15226be0f062d8744cd90be474dcc90f3`.

1. First field. No inherited strip.
2. No inherited ridge. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../dinant/README.md).
4. No unexplained turn of 50° or more. No road join yet.
5. Keep the [surveyed ends](../dinant/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 15.40. Keep the turf intact. Keep the surveyed relief despite the stock comparison warning. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The open crown commands the road to Gerin. Outflank it through the wood or push over the hill to the brook crossings. No play claim.
11. Surveyed watercourses or branches: 3. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) with the bank mask recipe in this revision (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `41a381a7b5634ed0809486d61903e351e449b2bd610657c5da399b6976d37858`, wood and channel mask `da68f014750f849dd8cd4dffd9139bfe50d8374e293dffeb2fd585bfc6ab8724`. Use the local survey in the projected grid. Export the layout’s `places` array to a JSON file and pass it with `--places` and the stock bounds. Begin without a parent.

## Ground review

Independent review by Claude (Coordinator), 1 January 2027, board 19698. All nine accepted: rolling relief, credible lanes and woods beside stock. Keep the Seine bend at Fontainebleau. Both Dinant style warnings accepted. Raw whole-field `s_loc_cv` 0.539 against 0.540–1.500 (LOOK, above the 0.510 floor). Blocking wood covers 1.80% of the middle band. All lanes and flag approaches are open. The signed survey is the reference for relief and roads. Recheck the saved parent before advancing. No play claim. Retain the surveyed slope. Stock comparisons flagged variation in landform, not a blocked approach. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Height beside stock: `44b56f7859fac5f0f1c968e635d54a39c511d9893ef10385b844bf5cbaf8588c`
- Painted overview beside stock: `e9bec6411fecf2b6e5fd48cb5550776ff6fd28006aa96e49eeaa64916dc2420d`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Reviewed sheet: `80c88b062265b29337ab9bd60b3fdacb3bce42bbbdac12da89598e2197a94756`
- Survey layouts: `d475c7c005c06e994fcb16f9b145551f381a460697330671152164ae18ddeff0`
- Round 4: `b05b425a5c41ec6e3104f0bcdfd996a3ac58d4464cf1acd95f0849a7768c6286`
- Surface and banks by field: `7db18f4cb003f10e18c7734d7fe3bedd8dbf11b2579a858503511747ffb6da4b`
