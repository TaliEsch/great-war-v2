# thionville-d3 · SHARED Save As

`thionvilled/save` opens `V2_THIONVILLE_D3_GREMILLY_AZANNES_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `736a793e56b607c79cb062e649e841d3ee7e5858ab7eb2ae562f96d300905e10`.

1. Compare all layers against the previous field. The first new row is 247 (zero based).
2. No ridge or steep belt at the join. Stock profile: `FAR_20X25_MAP_02_1916`.
3. Attack north on screen. Keep the [survey roads, woods and villages](../thionville/README.md).
4. No unaccounted bend of 50° or more. Widths and surfaces continue at the join.
5. 5 side exits. No isolated new road end.
6. Checked period junctions and all paired road mouths. Keep inherited forks.
7. Small-scale relief RMS 8.96. Fixed relief and stock seasonal chain, no battle damage painted in.
8. 2 flags per side. Entrances reach the sites on the movement raster. All eight entrances and all sites lie on the main component on meshes 15 and 17.
9. Both banks have paid starts. Carry firing and communication trenches and HQs only, not wire or emplacements.
10. Claude reviewed the period overlay on 24 December at 21:29 UTC. No play claim.
11. Water check, 26 December: 19 traced reaches. Curémont and the Orne carry all seven wet cell centres from Ornes. Keep the western fork, and both outlets.

## Saved field · 26 December

`ridge-thionvilled`. [Six layer hashes](pre-grove.json). Mesh 15: 494,845 cells in the main open component.
The editor kept all 16 shared objects in place (maximum vertical change 0.009138 units).
The editor kept the source bounds. See [movement checks](../ridge-saves.md) before using this field.

SHARED SOB before Save As: `157e007401f807b01bd4b3a1d8bc18ecef52e15c54419c7deab12c57fb875aee`.
Raw saved SHARED SOB: `1d829b0e8e9e4fdf276a28e39a892c547b1509f3adb9dccf1318ba2973c525f6`.

## From the Orne meadows to the forest

Use the [revised Ornes](../ornes/revised.json) as the parent. For `--baked` copy the keys from [the original descriptor](../ornes/next.json) into a fresh private directory. Set `survey` to a file containing the four `previous.survey` hashes from [canopy.json](canopy.json), and `land` to the six revised hashes. Supply the matching six files from the editor export. Keep the original descriptor unchanged.

Verify the `gq-layout-meaux` d3 layout against `survey_sha256`. Set `region.previous_real_map_hashes` to the same four survey hashes. Use the [period mask procedure](../ornes/README.md#period-woods-on-the-campaign-route), `d3-join` and `d3-water` from [Thionville](../thionville/README.md). Of the 36.8% wooded on the period sheet, three stands survive the road, water, deployment and reserve clearances. Blocking woods cover 2.76% of the field and open trees 2.42%.

The revised field matches the 216 captured rows on all 13 terrain layers and preserves the Brush groups. Only 137 movement cells on the outside rim differ. The five road ends remain at the side boundaries. No unpaired road mouths or wet gaps. Both banks have paid starts. The small-scale relief RMS is 13.68. No new field visit.

## Saved field · 27 December

`grove-thionvilled`. [Six layer hashes](land.json). Mesh 15: 502,298 cells in the main open component.
The editor kept all 16 shared objects in place (maximum vertical change 0.009138 units).
The editor kept the source bounds. See [movement checks](../grove-saves.md) before using this field.

SHARED SOB before Save As: `6e8678fb0d8b9c5930aa302822b5e2140e19f9819b492aaeb3953d3c601c9d72`.
Raw saved SHARED SOB: `4127ff97d87696f35518b10e588c91ee02cb4dacd5826b9eb3c66f6dcb1d36b0`.

## Superseded input · 24 December

`thionvilled/save` opens `V2_THIONVILLE_D3_GREMILLY_AZANNES_1916` with a dry source triplet. [Procedure](../first-saves.md). TED `56767309ec27d83d0de0771231a60ee23375ccf0f648f337d3b85b2acc7bdbe9`.

1. All layers checked from the south to row 247 exclusive, preserving playable ground.
2. No join ridge or steep belt. Stock profile: `FAR_20X25_MAP_02_1916`.
3. Attack north. Period woods and village approaches retained. No new roadside building fits outside protected ground.
4. No bend of 50° or more. No width break at a paired mouth.
5. 5 road-end LOOKs at the side limits are map exits. No isolated fresh cut.
6. Period branches and shared mouths checked. Short inherited stubs remain stock.
7. Small-scale relief RMS 14.15. Fixed shell holes. Stock rain, summer and winter chains, 513 seasonal trees.
8. 2 flags per side. All sites connected at tank width on the movement raster. Saved meshes 15 and 17 reach all sites and eight entrances.
9. No new obstacles on captured ground. Only firing and communication lines and HQs carry, never wire or emplacements.
10. Claude accepted the period overlay on 24 December at 21:29 UTC. Claude checked the corrected road join at 23:00 UTC before the replacement save. No in-game crossing claimed.

### Saved field · 24 December

`road-thionvilled`. The 24 December pins are historical only. Mesh 15: 494,845 cells in the main open component. The editor kept all 16 shared objects in place (maximum vertical change 0.009138 units). No bounds correction.

At Côte 305, meshes 15 and 17 each cover 661 Brush cells in the lane 2 reserve. These cells carried both Brush and Movement in the parent. They no longer block movement. [Overlap check](../first-saves.md).

SHARED SOB before Save As: `c13cd97bb9f614629aecbd17e6588a8595c7a79a22e335fed9f0e3f03933c710`.
Raw saved SHARED SOB: `fb47c8764046d6414af3b0b2b0c95acf26c867f691899907210c03b5333e9ff2`.
