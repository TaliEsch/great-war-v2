# epinal-d1 · SHARED Save As

`epinalb/save` opens `V2_EPINAL_D1_MONPLAISIR_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `c106323e47cdc0ae8e6feba14498a6d1c9c7ab4e58be61c6538d513cf32eb819`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../epinal/README.md).
4. No unexplained turn of 50° or more. Checked 14 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../epinal/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 13.95. Keep the turf intact. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. At Monplaisir the Bruyères road follows the Arentèle. The French can reach the crossings from the Prés de la Bouillante while the Germans descend from the Bois de Fouchons. No play claim.
11. Surveyed watercourses or branches: 4. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) with the bank mask recipe in this revision (yard fringe enabled) with this survey’s unchanged calibration, generation modules `0702f5578c953d77ee26c40c10c94aeb884fba23d680a6c8255d2573c650b3e7`, projected parameters `3ed2964b644c2a135fd771bfc095145ffaa76ce410ad905953ea4c0af38c3a48`, wood and channel mask `b7441f9dec63ba3bbdacd17d1beceef5374b747114ef888a60370bc0b5fb57fe`. Pass the survey geodata. Pass `--places ../epinal/d1-places.json` (SHA-256 `9996ffb3a6366aebb96e8bed7bea6dfa895d7787efb3575010be7fea7f0835ae`) with the stock donor and bounds files. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Independent review by Claude (Coordinator), 1 January 2027, board 19698. All nine accepted: rolling relief, credible lanes and woods beside stock. Keep the Seine bend at Fontainebleau. Both Dinant style warnings accepted. Blocking wood covers 12.68% of the middle band. All lanes and flag approaches are open. The signed survey is the reference for relief and roads. Recheck the saved parent before advancing. No play claim. No Round 4 failure. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Height beside stock: `c62c03bd1ae9a3d4e3fdf395fd6c9e4265e7cdc47895103468b5a81ab1627d4d`
- Painted overview beside stock: `58f8c8232130dd3191d80947abb003f90511fbfe78786b53554a27dc6c798407`
- Stock terrain: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Reviewed sheet: `80c88b062265b29337ab9bd60b3fdacb3bce42bbbdac12da89598e2197a94756`
- Survey layouts: `d6592a0f5d87898fb6b221ddcd2d34f5a02402a2365a945cd125a1eca552a162`
- Round 4: `3535e5803880ba72ad86e94ce4634dad36d472a9ca58c4f1cb652286c7139cc3`
- Surface and banks by field: `884c3fa136f8bf55530743a60ec6ee968ffb2623842ecda0bf801930c41f06e7`
