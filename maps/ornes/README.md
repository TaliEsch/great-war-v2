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

## Private reproduction

Follow the [source and attribution notes](../bezonvaux/join.md). `opening.ted`, `opening.cpd`, `opening.sob` are the terrain and two shared layers from Bezonvaux. Use the five unbaked Ornes survey layers (terrain, CTRL and SHARED objects and passability), IGN RGE ALTI `survey.tif` and the OpenStreetMap contributors’ `paths.json` (ODbL); match all ten hashes. These are private inputs, not supplied by this repository. Keep the period roads, woods and village sites, not modern installations. The bearing is 27°, with 4 metres per cell. Regenerate with the shared operations in [mapformat](../../tools/maps/mapformat/README.md): `advance.draft(raw, parts)`, `advance.layouts(spec, layers, size)` with the stock construction reference, then `plan.overview(spec, layers, caption)` for the north-up sheet. `raw` is the recipe bytes and `spec` its parsed object. No game files belong in git.

Inside the new ground require a mapped water area **and** `Region_Water_00`, outside the road corridors and reinforcement strips, for a pond. Leave isolated slivers under 80 cells open. Mark deeper basins blue-grey on the wet bed and use pure Pit with no concealment. Shallow streams stay open, including through woods. Trim the Brush fringe on the banks; give separated stands different groups. The [Bellicourt probes](../../docs/tests/bellicourt-layers.md) associate Pit with 64. Stock 04 has pure 64 but not at its water markers. Neither observation proves what the commander can reach.

Measured before export: 160,789 Allied and 172,867 German build cells (1.075:1), fronts 5480–5960 apart, HQs 22,482 apart. Marked movement covers 7.19% overall, 4.42% in the middle band. The two ponds near B split an eastern attack around the water. The chain in the north covers the western approach to the German rear, leaving the road crossings open. Eight pond patches (6227 cells); the other 3733 marked water cells are open. Nearest pond cell centre is 300 from the front at its X. A legal Basic trench at (−11500, −3580) leaves the wider 80-unit end gap. Test that side with one squad ordered directly behind it. A bypass is a strip finding.

Layout rule SHA-256 `f5ed7de134b85f086efda6acd86301762fcc7023f310223241c823d7e3a86ae8`. Draft fingerprints, before the editor:

```text
CTRL.cpd 1167809 807aed8e5f7cad3689b9c7ac98d529ecd2b8ad351db684b1ec4892be0b8bebf4
CTRL.sob 10043208 9104d96ed32b8b69d6c4c693350c9249b1fdd24a9a9be51fe30a0e76207d0542
SHARED.cpd 1178984 7f9c03ea8dca5bc65c712e10126dab7b20f5a16f68b3c2f4d4913704b6b29ae4
SHARED.sob 10175867 13433577c079c9a6e5dcc3ba1c6d2c3ff022fb5f8cfbb8f0e181af43b19fc5b6
next.ted 3815010 321f63c4c1f91728ee3d835179a2c5273212f50688ecef42afd97d2f89cc0889
```

Before play: one recorded private editor Save As, read back the actual six layers, check the ponds and streams against the movement meshes, and check every entrance against every flag and command. Report walkable ponds, don't rebake quietly. The skirmish must show troops going round a pond. It cannot establish a campaign return.

## One Save As, SHARED only

Use the [Meuse procedure](../meuse/README.md#side-effects) with a new lead-only room, `ornes-init` and `ornes-save`, the Ornes hashes and [steps](editor/save.steps). Independent dry GPD **input** `c0421e36dc06311a74b93c9b97fa23705e57ac33129e7882fc0b83f0406d59ec` only. Stop if the editor presents a warning or a different title. Check both locks and the game, take one editor slot under heavy. No concurrent launches. Record the editor views, file digests and temperature, require no unplanned output or changed input, verify the new triplet against eight entrances (not seven), six sites, every claim and all four strips. Require unchanged passability and heights. No terrain save or second pass. A load still needs a separate agreement.
