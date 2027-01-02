# montdidier-d2 · SHARED Save As

`montdidierc/save` opens `V2_MONTDIDIER_D2_BECQUIGNY_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `f35f728fc847cc2ef53c5bf287398f32ce1cbf3da15475805dd38648882bab6e`.

1. Shift the previous north bank south by 22,400 units. New ground starts at row 247.
2. No new ridge across the join. Stock style: `FAR_20X25_MAP_05_1916`.
3. Attack north. Keep the [roads, settlements and woods](../montdidier/README.md).
4. No unexplained turn of 50° or more. Checked 10 road mouths at the join. No unmatched widths.
5. Keep the [surveyed ends](../montdidier/README.md). Do not extend farm tracks to the nearest road.
6. Preserve the arms at each fork. No cut roads at the capture line.
7. Surface detail (standard deviation after subtracting the 31-cell box average) 15.20. Keep the turf intact. Retain the reviewed surface variation. No extra damage layer.
8. 2 flags per side. Recheck all entrances, headquarters and objectives on both principal meshes after saving.
9. Keep the paid firing positions clear on both banks. Carry only whole firing and communication trenches and HQs.
10. Leave the Avre at Becquigny and climb between the woods onto the plateau. The old railway gives cover across the open ground. No play claim.
11. Surveyed watercourses or branches: 1. Keep the recorded widths and crossings.

## Reproduction

Use the [production procedure](../production.md) with the bank mask recipe in this revision (yard fringe enabled) with this survey’s unchanged calibration, generation modules `595419e04ddb099eff8a39a55ef02c12feba124f17b045b8d9dde32532c2c0a4`, projected parameters `46d9d58e986d71fdbada771fa2d947166328fef1a80bf9109d10e40c60c2074d`, wood and channel mask `6cbca249c08ff48b7e629c4b41e67f2e3dbd5701cde1984207b7962b3add2fef`. Use the Montdidier survey (French sheet 7), scale 2.6 and datum −60.27997641722834. Use the layout’s places as the landmarks list against the stock bounds. Use the preceding `clean/` directory as parent. Compare the actual save before opening the editor.

## Ground review

Projection review, 2 January 2027. The signed survey is the reference for relief and roads. See the region notes for the crossings. Recheck the saved parent before advancing. No play claim. The comparison counted one isolated crater against a reference limit of zero. It does not mark a target or block an approach. No two distinct loose road tips come within 12 cells in play.

Private evidence, SHA-256:

- Reference stock TED: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Stock comparison: `d7b593e773232cffa10621615715034347e7e01e3668062556e5d9547a59fa38`
- Ground and paint: `010f40a5e9506686be437934cb4e429e390bf38176314074e82d21b44337b206`
- Review sheet: `399f461e9f27a2082c0a5e43bd0840095e3e5e9b1b9c8b9a2e57bf543dcc1656`
- Survey layouts: `ddd0e5b1ad65d31ab19f20299b14fe0214c888ce2f3f1f7b70a26a4a4c11be8f`
- Round 4: `0c926ab8eef63953dcca1723f7b811a315f39e67018e8b974e9b6471f32db81f`
- Surface and banks by field: `526376fef624d8d37c27b3ff127d1263eca04a5744b5bba14bd343472c8a3f15`

### Becquigny bridge road

Keep the paper controls in this revision for reproduction. The join reports
`R11: ignored captured redraw up to 977.5 from parent`. On occupied ground
it uses the actual Warsy road, not the earlier sketch on the Becquigny
sheet. The two diverge east of (6280, −12260). There the shifted Warsy
controls run through (8600, −12560), (9880, −12900), (10400, −13740) and
(11080, −14910) before meeting the old line at the south edge. There is no
second bridge. Replacing the survey knots removed the warning in a dry
comparison but also changed the paint on new ground. That build was not
signed and is not the field to save.
