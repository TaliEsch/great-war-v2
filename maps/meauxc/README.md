# meaux-d2 · SHARED Save As

`meauxc/save` opens `V2_MEAUX_D2_BARCY_CHAMBRY_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `e30af8efd72b4d985d70702beb109176e980db225af74e541b897ef6ddf12d6a`.

1. All layers checked from the south to row 247 exclusive, preserving playable ground.
2. No join ridge or steep belt. Stock profile: `FAR_20X25_MAP_05_1916`.
3. Attack north. Period woods and village approaches retained. No new roadside building fits outside protected ground.
4. No bend of 50° or more. No width break at a paired mouth.
5. 5 road-end LOOKs at the side limits are map exits. No isolated fresh cut.
6. Period branches and shared mouths checked. Short inherited stubs remain stock.
7. Small-scale relief RMS 16.45. Fixed shell holes. Stock rain, summer and winter chains, 714 seasonal trees.
8. 3 flags per side. All sites connected at tank width on the movement raster. Saved meshes 15 and 17 reach all sites and eight entrances.
9. No new obstacles on captured ground. Only firing and communication lines and HQs carry, never wire or emplacements.
10. Claude accepted the period overlay on 24 December at 21:29 UTC. No in-game crossing claimed.
11. The Canal de l’Ourcq crosses the cut near X −12050. The same 40-unit open channel enters and leaves at the western edge. No missing shallows or changed cells on the overlap.

## Saved field · 24 December

`wave-meauxc`. [Six layer hashes](pre-grove.json). Mesh 15: 449,262 cells in the main open component. The editor kept all 16 shared objects in place (maximum vertical change 0.009374 units). Restored the source bounds after 20 units of editor rounding.

SHARED SOB before Save As: `3831e01f58fda8b94870ab3d9352f006c74b4c18563d85559f86ff2ccdd44e05`.
Raw saved SHARED SOB: `20ed8803076e9262bf6acd770b9974ee6fef38c00f755bd53050a651d2b9afea`.

## 26 December · Barcy wheat fields, dry candidate

Keep the saved control above. Use the [new survey](canopy.json) with `gq-layout-meaux-2` and the [production procedure](../production.md). The period mask `wood_em` in `gq-woods-built` has **zero** woodland inside the playable boundary. The 5% in the old generator's descriptive field is a default, not a measurement. Use the empty mask, not that number, for the new ground. Keep the existing `d2-roads` and `d2-places` inputs.

Use `copse.select` on the south-first study grid with empty trailing windows, label the blocking patches and pass the blocking, context and open masks to production. Run the proof modules with the new masks only, not the old cached masks. Authenticate the four source layers of Étrépilly and pass its six [saved layers](../meauxb/land.json) as `--baked`. All 13 terrain layers, movement and brush match across 216 rows. No change to the water connections. Both sides have paid starts. Navigation follows below. No player visit claimed.

## Saved field · 27 December

`grove-meauxc`. [Six layer hashes](land.json). Mesh 15: 477,714 cells in the main open component.
The editor kept all 16 shared objects in place (maximum vertical change 0.009222 units).
Restored the source bounds after 20 units of editor rounding. See [movement checks](../grove-saves.md) before using this field.

SHARED SOB before Save As: `95dbcf686c53b74b8f6109f494ee43788ad4decfb5ebb86047155e1ed4d9a347`.
Raw saved SHARED SOB: `12230d25cb3858327d5f3a3831fb76a61aae9affb0efb568cd4c89a664b67f01`.
