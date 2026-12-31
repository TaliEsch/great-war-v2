# Four campaign approaches · 27 December

Use the [isolated procedure](first-saves.md) with the [eleven checks](../docs/designs/map-layout.md#checklist-before-the-map-editor) for each field. All fifteen fields have a private editor export, not a play result. For the Thionville pilot the campaign uses `revised.json` and the controls keep `land.json`. For Barcy, Louvemont and Grémilly the campaign uses `land.json` and `pre-grove.json` preserves the original hashes. The four approaches start at D0, not at a copy of the old random field. On every advance, match all 13 terrain layers and Brush context on rows 591–806 of the old field and 31–246 of the new field. The rest of the old field stays behind. Do not generate a second version for the return journey.

- **Villers-Bretonneux.** [Bois du Sart](villersbretonneuxa/README.md) → [Bayonvillers](villersbretonneuxb/README.md) → [Lamotte-en-Santerre](villersbretonneuxc/README.md). The screen breaks at the road. The orchard track ends in the field, as on the period map. There is no river to cross.
- **Sainte-Menehould.** [Cheppy](saintemenehoulda/README.md) → [Vauquois](saintemenehouldb/README.md). Leave the supply lane behind the village open. The Buante and the hollow both continue across the join. A company can cross the hollow without using a road.
- **Labuissière.** [Loos-en-Gohelle](labuissierea/README.md) → [Double Crassier](labuissiereb/README.md). Follow the gap between the spoil banks. The two low ridges on the 1915 sheet are not the modern cones.
- **Compiègne.** [Dives](compiegnea/README.md) → [Thiescourt](compiegneb/README.md) → [the crest](compiegnec/README.md). The mill branch and the brook continue up the hollow. Leave two ways to the crest through the wooded shoulders.

## Five replacement exports

- [Barcy](meauxc/README.md) and [Louvemont](verdund/README.md) take their woods from the period masks. For Louvemont count the shared rows from the **north**. Keep the failed south-edge comparison in the record.
- [Bezonvaux](bezonvaux/README.md) adds the passable brook. [Ornes](ornes/README.md) takes the brook and clears the Orne meadows. Leave both played controls in place. On the saved pair, the [52 recorded works](played-land.md#do-the-trenches-we-fought-in-still-fit) retain their movement clearances on the lines and in their bounding boxes. The same 197 context changes at Bezonvaux remain.
- [Grémilly](thionvilled/README.md) continues from the revised Ornes. The meadow crosses the join. Do not reuse the old dry parent or infer a survey hash from the editor output.

## Before the editor

The dry fields have firing positions for both armies. The wood clearings include the full span of the trench, not just the centre. Compare the *finished* roads with the period sheets. A diagram of newly drawn streets omits those copied from the preceding field.

The local slope variation check failed on Cheppy (0.519) and Dives (0.532) over the whole field and on the new ground in the two following Thiescourt fields (0.539 and 0.538). Keep those original reports. The low values do not mark steep joins. Do not steepen the valley floors. Under the [31 December slope rule](ground-review.md#slope-comparison--31-december), Cheppy and Dives would need named visual reviews for a new registration. Both fresh-ground failures remain failures at 0.540.

## Movement

Compare the movement bits separately from the terrain. At Bayonvillers 3,838 former wood cells now lie in the rear reserve. The Brush context survives while the movement block clears. At Vauquois the reserve releases 119 wet cells. Its outside edge also changes in 137 cells. Neither count is a navigation result.

After Save As every command post, flag and all eight entrances on each field lie on the main open component of meshes 15 and 17. Each saved passability file matches its input. The editor changed no object’s horizontal position. Nine exports needed the 20-unit bounds correction. Keep their raw saves. The largest vertical adjustment to any object was under 0.010 units.

As for the [river fields](ridge-saves.md#movement), count conservative overlaps separately from routes. Four fields had Brush overlaps on each of 15 and 17, none on 13, 14, 16 or 18. The routes above exclude the overlapping cells.

- Bayonvillers 3,238, Thiescourt crest 1,852 and Ornes 3,636: every affected centre lies in the inherited strip. The previous movement byte was 36 and the new one 32. Lane 2 opens that part of the rear reserve. The Brush group stays unchanged.
- Bezonvaux 5,391: the played control has the same overlaps, at the same centres, in groups 2, 3 and 8 on lane 2. All 13 meshes match the control in geometry and centre coverage. The editor’s links need not be byte identical.

The other eleven fields had no overlap on these six meshes. Navigation does not establish where an ordered company will walk.
