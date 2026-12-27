# Thionville Depth 2 · Ornes, 1915–16

**One [layout](../../docs/designs/map-layout.md), not a playable kit.** A column advancing towards Ornes must choose between the high ridge on the west and a shorter, wet approach on the east. The ponds should turn troops aside, not just change the colour of passable fields. Keep the shallow stream crossings. Don't test a second layout unless this one fails.

## Ground and objectives

Use [advance.json](advance.json). The previous battlefield is the **actual [Bezonvaux export](../bezonvaux/network.json)**, not the first survey sketch. Advance 560 rows towards the north: subtract 22,400 from Y with no X shift. Rows 591–806 become 31–246, all 13 raster layers. At Y −6880 the new scene starts. Two roads join the earlier road ends (18 to 49, 21 to 50). Only the unbuildable outer strips change on the old ground: 4,293 dense wood cells become Brush, 225 fringe cells become clear, and every concealment group number stays the same. This does not decide which works survive.

|Site|X, Y|Ground height|Why here|
|---|---:|---:|---|
|S|4820, −9980|80|The captured HQ must stay on its old foundation, 5540 from the back edge.|
|N|6740, 12420|52|The dry plain behind Bois de Beuze keeps the German command out of the central pond, 3100 from the back edge.|
|A|−8140, −6100|209|The high western ridge watches the climb out of the captured ground.|
|B|9620, −4300|69|The forward flag in the eastern valley guards the approach to the ponds.|
|X|−5260, 7380|63|The Ornes crossroads controls the long route around the west.|
|Y|9140, 4820|62|The La Varisse clearing guards the way past the wood towards the German HQ.|

Both HQs sit on the east side. Unlike Bezonvaux, the south holds the highest ground. The east wood keeps the first stretch from Y narrow; allow a common start but require two approaches on opposite sides by midfield, at least 1280 apart, one 440 and one 200 wide. This geometry is not proof of pathfinding or balance. Two back entries and two flank entries per side, each with a protected spawn zone. Full no-build strips: 1040 behind each army and 1120 on each flank. The last horizontal trench leaves 80 on the west, 40 on the east. Running round the end of a full line remains a separate game question.

## Period woods on the campaign route

The early field put blocking woods in the wet meadows of the Orne. Leave that [played pair](../played-land.md) alone as a control. Use [canopy.json](canopy.json) and the [new front lines](revised-lines.json) to make a separate candidate from the **pre-editor** survey. Do not replace any `land.json` or campaign selection until a new Save As passes readback.

1. Authenticate all four dry layers and the old layout at `976bcb7a`. The editor rewrote the shared objects, not the terrain or movement. Verify the separate six-file control with `advance.baked`. Keep both sets. The current rules apply to the new candidate.
2. Use the two full-size period masks from `gq-woods-built`. Read the game grid south first. Join on the 560-row advance before `copse.select`, padding the far end only for the three-field frame. On the receiving field take the first 247 rows and every old Brush group unchanged from the dry survey. The new canopy may not enter `woods.corridors`, the water region and its five-cell bank, the reinforcement strips, or the clearings for the four paid lines, six sites and eight entrances.
3. On fresh ground only, `woods.paint` numbers stands after the captured groups. Keep stock margins and Pits. The period woodland lies outside the available clearings: remove 13,248 misplaced blocking cells in the valley, 239 tree props and the forest floor under the old stands. Use the original palette. No new heights, roads, villages, craters or flags.
4. Removing the false woods gave one side 16% more building ground. Apply `lines` in the new recipe to bend the western front around the ridge. Leave the played `advance.json` alone. Check `advance._paint` by reopening the objects: 11,498 changed claims, 166,549 and 180,025 buildable cells (1.081:1), fronts 5480–5960 apart. Copy the [brook](../bezonvaux/README.md#brook-at-the-ornes-join--campaign-candidate-only) across the entire strip. Only its water bit changes at this step.
5. Compare the 216 captured rows in all 13 terrain layers. Check both armies with `advance.layouts`, including [the southern offers](south.json). The [52 recorded works](../played-land.md#do-the-trenches-we-fought-in-still-fit) kept their movement clearances along every line and throughout every bounding box. The 197 Bezonvaux context changes are the same as in the control. Never move a recorded trench to make it fit.
6. Keep the `dry` digests separate from any editor output. Recheck the period overlay, all routes, both meshes and the two armies’ templates before using the field. Carry this export into Grémilly rather than copying the old valley woods.

## Private reproduction

Follow the [source and attribution notes](../bezonvaux/join.md). `opening.ted`, `opening.cpd`, `opening.sob` are the terrain and two shared layers from Bezonvaux. Use the five unbaked Ornes survey layers (terrain, CTRL and SHARED objects and passability), IGN RGE ALTI `survey.tif` and the OpenStreetMap contributors’ `paths.json` (ODbL); match all ten hashes. These are private inputs, not supplied by this repository. Keep the period roads, woods and village sites, not modern installations. The bearing is 27°, with 4 metres per cell. Regenerate with the shared operations in [mapformat](../../tools/maps/mapformat/README.md): `advance.draft(raw, parts)`, `advance.layouts(spec, layers, size)` with the stock construction reference, then `plan.overview(spec, layers, caption)` for the north-up sheet. `raw` is the recipe bytes and `spec` its parsed object. No game files belong in git.

Road check against IGN État-major (1820–66), same Lambert-93 bounds, 2407 × 3284. `magnets` translates the survey’s eight consecutive suffixes into the original eight entrance roles.

Keep the main road north-east from the fork above Bezonvaux. Although it is missing from the earlier sheet, [Verdun nord est 1917, carte 5, annotated by Col. de Vial](https://commons.wikimedia.org/wiki/File:Verdun_nord_est_1917_5_carte_annot%C3%A9e_de_la_main_du_Colonel_de_VIAL_positions_des_adversaires.jpg) shows spline 19 bending back north-west past spot height 257, as well as track 23. Scan by Arnauddevial, 2014. The other main roads follow the staff map, notably 22 and 25 east and west of Ornes. These sources establish routes, not exact centre lines. Revisit the 1917 sheets for trenches, light railways and banks in the later ground detail pass.

Inside the new ground require a mapped water area **and** `Region_Water_00`, outside the road corridors and reinforcement strips, for a pond. Leave isolated slivers under 80 cells open. Mark deeper basins blue-grey on the wet bed and use pure Pit with no concealment. Shallow streams stay open, including through woods. Trim the Brush fringe on the banks; give separated stands different groups. The [Bellicourt probes](../../docs/tests/bellicourt-layers.md) associate Pit with 64. Stock 04 has pure 64 but not at its water markers. Neither observation proves what the commander can reach.

Measured before export: 160,789 Allied and 172,979 German build cells (1.076:1), fronts 5480–5960 apart, HQs 22,482 apart. Marked movement covers 7.15% overall, 4.39% in the middle band. The two ponds near B split an eastern attack around the water. The chain in the north covers the western approach to the German rear, leaving the road crossings open. Eight pond patches (6052 cells); the other 3908 marked water cells are open. Nearest pond cell centre is 300 from the front at its X. A legal Basic trench at (−11500, −3580) leaves the wider 80-unit end gap. Test that side with one squad ordered directly behind it. A bypass is a strip finding.

## Checks before export

1. All 13 terrain layers match, including the heights, across the 216 captured rows.
2. Worst root mean square ridge error 1.4; no belt of steep ground after the join.
3. Use the two dated sources above. In particular, keep the main road shown on the 1917 sheet even though the older sheet lacks it.
4. No new turn of 50° or more over 250 units on each side. Both crossings meet the old road mouths with matching surface and width.
5. Spline 13 leaves the west edge below A. Spline 28 leaves it farther north. Farm track 17 ends in fields at (−11, 11309), node 0 of way 240675159. The south arm of 30 fades over its last 345 units to width 6 at the bank (−6350, −6860): no matching road in the captured strip. Do not cross the cut.
6. The former corner at (1848, −2644) is a crossing of two 120-wide tracks. Take 23 north past hill 257 to the fork, 29 west via spot height 329 to the edge, and 30 from the bank through 329 to 13. Both sheets show the west arm.
7. Roughness 1.3 against 1.9 on the captured ground. Add detail after the return journey, not a new bake now.
8. Two approaches to each site; no pond touches the roads or arrival strips. Require mesh readback after editor export, then actual troops at a pond in play.
9. Preserve the foundation at S and the old ground for trenches and links. No transfer of guns or wire; this field alone cannot prove a transfer.
10. Compared the roads against both private overlays. Replaced the two-arm corner, checked the new crossings and retained the unchanged pond, wood and entry masks.
11. For the campaign copy, take the entire [Bezonvaux brook](../bezonvaux/brook.json) into the overlap. It crosses the cut near X 5847. No new blocking cells. Retain the ponds and the two channels into [Grémilly](../thionvilled/README.md).

Layout rule SHA-256 `8e6c109bcaa46be736a0a35b82bba0d6a924e5180caecefddd3cb81099395239`. Draft fingerprints, before the editor:

```text
CTRL.cpd 1167809 807aed8e5f7cad3689b9c7ac98d529ecd2b8ad351db684b1ec4892be0b8bebf4
CTRL.sob 10043208 9104d96ed32b8b69d6c4c693350c9249b1fdd24a9a9be51fe30a0e76207d0542
SHARED.cpd 1178964 b0bde5c2a465a67a260ad4effe9f8a1f754869e77dc505724f5eaed2ddcdd5c3
SHARED.sob 10175867 13433577c079c9a6e5dcc3ba1c6d2c3ff022fb5f8cfbb8f0e181af43b19fc5b6
next.ted 3815774 9356afff61813364a3c93b9427e91eb3fe80a3bcc5328103cab31f032d6582be
```

## Saved field · 22 December

One recorded SHARED Save As, 20:35 UTC, after a separate clean editor start. [Six private files](battle.json), independently checked by Claude. The terrain is byte identical. The editor clamped 29 heights above 1000 in the non-playable southwest corner to 1000. No movement, brush or lane changes. All 39 objects and all claims retained; maximum object height change under 0.01. Sea level −9 to 33, minimum playable ground 33.7. Use this same export in skirmish and campaign. No second pass.

- All 13 meshes link both HQs and four flags. Five also connect all eight exits (1, 2, 15, 17, 20), as on stock ground. The two wide approaches to N narrow on some meshes, not 1, 19 or 20. Watch troops leaving N.
- The zero-based order in build 17044257 `xml/Enum/PassabilityClassType.xml` and masks in `PassabilityClassTypeDefs.xml` match the saved geometry. All 6,052 Pit centres are on meshes 2 (Flying) and 21 (Undermine), 174 on 3 (Structure), none on the other ten. In `Objects/Misc/Company_Objects.xml` and `Objects/Prototype_Test/Formation_Agent_Objects.xml` ordinary infantry formations use CompanyNormalSpawnZone (20) then CompanyNormal (19). Neither mask admits Pit. These are file inferences, not troop observations.
- Of 3,908 open stream cells, mesh 20 covers 3,535 and 15 and 17 cover 2,921 each. Check the actual path at water. Report any crossing of a pond, not a silent rebake. [First skirmish](../../workers/P129-contract.md): water and the outer trench gap are observations, not reinforcement gates. A skirmish cannot establish a campaign return.

## One Save As, SHARED only

Use the [Meuse procedure](../meuse/README.md#side-effects) with a new lead-only room, `ornes-init` and `ornes-save`, the Ornes hashes and [steps](editor/save.steps). Independent dry GPD **input** `c0421e36dc06311a74b93c9b97fa23705e57ac33129e7882fc0b83f0406d59ec` only. Stop if the editor presents a warning or a different title. Check both locks and the game, take one editor slot under heavy. No concurrent launches. Record the editor views, file digests and temperature, require no unplanned output or changed input, verify the new triplet against eight entrances (not seven), six sites, every claim and all four strips. Require unchanged passability and heights. No terrain save or second pass. A load still needs a separate agreement.

## Saved field · 27 December

`grove-ornes`. [Six layer hashes](revised.json). Mesh 15: 498,208 cells in the main open component.
The editor kept all 39 shared objects in place (maximum vertical change 0.009924 units).
The editor kept the source bounds. See [movement checks](../grove-saves.md) before using this field.

SHARED SOB before Save As: `c88a6d719f60e650ab165a0a61d9dec099432f519853ce00a9c6ae39e4f7e963`.
Raw saved SHARED SOB: `931236a66ee3da45e826711d9f0d38daee00fd972af28969273c78eb0eb16b17`.
