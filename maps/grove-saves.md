# Four campaign approaches · 26 December

Use the [isolated procedure](first-saves.md) with the [eleven checks](../docs/designs/map-layout.md#checklist-before-the-map-editor) for each field. These are dry inputs, not played ground. The four approaches start at D0, not at a copy of the old random field. On every advance, match all 13 terrain layers and Brush context on rows 591–806 of the old field and 31–246 of the new field. The rest of the old field stays behind. Do not generate a second version for the return journey.

- **Villers-Bretonneux.** [Bois du Sart](villersbretonneuxa/README.md) → [Bayonvillers](villersbretonneuxb/README.md) → [Lamotte-en-Santerre](villersbretonneuxc/README.md). The screen breaks at the road. The orchard track ends in the field, as on the period map. There is no river to cross.
- **Sainte-Menehould.** [Cheppy](saintemenehoulda/README.md) → [Vauquois](saintemenehouldb/README.md). Leave the supply lane behind the village open. The Buante and the hollow both continue across the join. A company can cross the hollow without using a road.
- **Labuissière.** [Loos-en-Gohelle](labuissierea/README.md) → [Double Crassier](labuissiereb/README.md). Follow the gap between the spoil banks. The two low ridges on the 1915 sheet are not the modern cones.
- **Compiègne.** [Dives](compiegnea/README.md) → [Thiescourt](compiegneb/README.md) → [the crest](compiegnec/README.md). The mill branch and the brook continue up the hollow. Leave two ways to the crest through the wooded shoulders.

## Five replacement exports

- [Barcy](meauxc/README.md) and [Louvemont](verdund/README.md) take their woods from the period masks. For Louvemont count the shared rows from the **north**. Keep the failed south-edge comparison in the record.
- [Bezonvaux](bezonvaux/README.md) adds the passable brook. [Ornes](ornes/README.md) takes the brook and clears the Orne meadows. Leave both played controls in place. Reread the saved pair against the actual works before using it in campaign.
- Only then start [Grémilly](thionvilled/README.md), using the new Ornes export. Its shared ground must show the same meadow. Do not reuse the old dry parent or infer a survey hash from the editor output.

## Before the editor

The dry fields have firing positions for both armies. The wood clearings include the full span of the trench, not just the centre. Compare the *finished* roads with the period sheets. A diagram of newly drawn streets omits those copied from the preceding field.

The local slope variation check failed on Cheppy (0.519) and Dives (0.532) over the whole field and on the new ground in the two following Thiescourt fields (0.539 and 0.538). The minimum remains 0.540. The low values do not mark steep joins. Keep the measured relief and the failures in the reports. Do not steepen the valley floors or change the threshold.

## Movement

Compare the movement bits separately from the terrain. At Bayonvillers 3,838 former wood cells now lie in the rear reserve. The Brush context survives while the movement block clears. At Vauquois the reserve releases 119 wet cells. Its outside edge also changes in 137 cells. Neither count is a navigation result. After Save As, check every site and all eight entrances on meshes 15 and 17. Inspect every overlap against the preceding field as for the [river fields](ridge-saves.md#movement).
