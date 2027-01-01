# dinant-d2 · SHARED Save As

`dinantc/save` opens `V2_DINANT_D2_MELIN_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `ba9dcdaa6879e32b96800244af57d4dda4b781b1c2c896b60fd7f361f9018167`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../dinant/README.md).
4. No unexplained turn of 50° or more. Checked 8 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../dinant/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 16.36. Keep the turf intact. Retain the reviewed surface variation. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. The old Roman road leads down from the crest. Secure the high ground on either side before advancing beyond Melin. No play claim.
11. Surveyed watercourses or branches: 0. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) with the bank mask recipe in this revision (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `41a381a7b5634ed0809486d61903e351e449b2bd610657c5da399b6976d37858`, wood and channel mask `021419b4d8f1c2b8979a58686f39593b1b1ebef986b603f9928d73e6dc4de93d`. Use the local survey in the projected grid. Export the layout’s `places` array to a JSON file and pass it with `--places` and the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Independent review by Claude (Coordinator), 1 January 2027, board 19698. All nine accepted: rolling relief, credible lanes and woods beside stock. Keep the Seine bend at Fontainebleau. Both Dinant style warnings accepted. Frame coherence `p8_rect_frame_coherence` 0.607 against a maximum of 0.600. Blocking wood covers 5.84% of the middle band. All lanes and flag approaches are open. The signed survey is the reference for relief and roads. Recheck the saved parent before advancing. No play claim. Retain the surveyed slope. Stock comparisons flagged variation in visual_look, not a blocked approach. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Height beside stock: `44b56f7859fac5f0f1c968e635d54a39c511d9893ef10385b844bf5cbaf8588c`
- Painted overview beside stock: `e9bec6411fecf2b6e5fd48cb5550776ff6fd28006aa96e49eeaa64916dc2420d`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Reviewed sheet: `80c88b062265b29337ab9bd60b3fdacb3bce42bbbdac12da89598e2197a94756`
- Survey layouts: `d475c7c005c06e994fcb16f9b145551f381a460697330671152164ae18ddeff0`
- Round 4: `88e7a274bc74dab5b75c484e91469033c63f8d300e3366c8122462281aa99926`
- Surface and banks by field: `7db18f4cb003f10e18c7734d7fe3bedd8dbf11b2579a858503511747ffb6da4b`
