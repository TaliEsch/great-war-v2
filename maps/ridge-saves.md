# River fields · 26 December

Use the [first Save As procedure](first-saves.md), with the [eleven checks](../docs/designs/map-layout.md#checklist-before-the-map-editor) before the editor. The water check includes shallow channels that do not cut the terrain. Compare the water region in both SHARED object files after moving the previous field by the campaign step. A source can start inside the new field. The banks and the paid trench starts matter more than small departures from the period sheet.

## Batch

These are `ridge-` receipts, not the dry layouts or the earlier `wave-` and `road-` saves. Read the first entry in each field record. No game or launch approval follows from a Save As.

- [Hardécourt](peronneb/README.md) → [Maurepas](peronnec/README.md) → [Combles](peronned/README.md).
- [Pargny](soissonsb/README.md) → [Chemin des Dames](soissonsc/README.md) → [Aizy-Jouy](soissonsd/README.md).
- [Chassogne](stenayb/README.md) → [Villers-devant-Dun](stenayc/README.md) → [Bois de Tailly](stenayd/README.md).
- Château-Thierry [D1](chateauthierryb/README.md) → [D2](chateauthierryc/README.md) → [D3](chateauthierryd/README.md). These replace the December 24 fields, including the inherited ground at D3.
- Thionville [D3](thionvilled/README.md) after Ornes. The Orne and its approaches replace the earlier input.

## Movement

At Péronne the stock terrain described a longer map than the object layers. The editor restored the long rectangle on the first attempt and changed 6,230 movement cells outside the short rectangle on the second. Keep both trials out of the campaign. Use the short rectangle for the TED and the movement template before generating all three fields. No widened tolerance, repainted terrain or edited save.

The third Hardécourt save kept the bounds at ±15,520 and returned an identical CPD.
Use the [same component test](first-saves.md#navigation-evidence-not-a-play-result)
as before. Count a covered Brush cell as excluded, even where the stock mesh
covers it. Inspect the overlap separately. Do not remove the brush to improve
the count.

At Hardécourt, every such cell is in the copied ground. At the same column,
560 rows farther up the stock grid, the movement byte is also Brush alone.
The open ground changes sides of the reserve boundary (context 0 to 1):

- Meshes 15 and 17 each cover 763 Brush cells. All 763 were covered in stock.
- Meshes 14 and 16 each cover 763. Stock covered 47; the other 716 left lane 2 for lane 0.
- Meshes 13 and 18 each cover 675. Stock covered 28; the other 647 made the same lane change.

This is different from Vionville, where the reserve cells lost a movement
block. Neither case justifies accepting an overlap on new ground.

Maurepas returned no overlaps. At Combles meshes 15 and 17 each cover 2,987
Brush cells on rows 33–54. Every one matches a blocked Maurepas cell 560 rows
farther up: Brush plus movement block (36) became reserve Brush (32), lane 0
became 2. The brush context stayed 30 or 31. No other overlap.

### Soissons

Use the **Linked** stock movement grid (`03_V1_SHARED`), not the Split
version. At Pargny, compare each overlap with the cell 560 rows ahead in
that grid. All are behind row 247. None is a Pit or an outside cell.

- 13 and 18 each cover 2,982 inherited Brush cells, 14 and 16 each 3,104.
  All moved from lane 2 to 0 and context 0 to 1.
- 15 and 17 each cover 8,699. Of those, 3,104 made that same lane change,
  3,081 kept Brush, lane 2 and context 2, and 2,514 went from blocked to
  reserve Brush (36 to 32) without changing context. These are **grid**
  comparisons, not claims about stock mesh coverage.

The road check excludes all movement flags. On meshes 13–18 the dry R13
approach from (−12400, 720), both R03 crossings and the road as far as
(−10360, 4600) stay on the main component. Farther out at (−12640, 720)
the ground is clear but only 15 and 17 still cover the road. The other
four meshes stop five or six cells short there.

At Chemin des Dames, 15 and 17 each cover 621 reserve Brush cells that
were blocked at Pargny. Context 14 or 15 stayed the same.
The same test at Aizy-Jouy found 574 per mesh, all previously blocked at Chemin des Dames with context 28. No other overlap on either field.

### Stenay

At Chassogne, no overlap. On meshes 15 and 17 at Villers-devant-Dun,
each of the 210 overlaps matches blocked Brush on the preceding field:
188 in context 6 and 22 in context 5. At Bois de Tailly, 80 per mesh in
context 28. All kept their context and went from movement 36 to 32,
lane 0 to 2, at the same column 560 rows ahead on the previous grid. No other overlap.

The editor viewport was black on these three saves. The interface and
file names remained visible. The preceding and following valleys showed
terrain. The heights at centre are about 462, 485 and 592 game units.
That puts the centre at or above the default unlocked editor camera's
vertical offset (805 at 35 degrees). The land battle camera has a larger
minimum offset (4,000 at 15 degrees). See build 17044257 `Cameras.xml`.
This may explain the difference but the editor and navigation checks do
**not** establish what a player sees. Check the ridge view in the final
appearance pass. Keep the original terrain and raw saves.

### Château-Thierry

No Brush overlap on any of the three fields. Use the short campaign
step here (480 rows, not 560). The 16-unit change in the object bounds
is within half a cell. As for the first saves, restore only the original
bounds for the package; do not move any object or alter the movement grid.

### Thionville

At Grémilly, 15 and 17 each cover 661 reserve Brush cells on rows 33–54.
All match movement 36 on the pinned Ornes grid 560 rows ahead. All 661
kept their context (19–22) and moved to lane 2. No other overlap.
