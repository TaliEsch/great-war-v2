# Compiègne · from the Divette to the Thiescourt ridge

Region 24 starts Allied. The German advance from Noyon runs south to north on screen (+Y, bearing 215°). The approach to the Oise lies in tributary country, not on the main river. Take the Thiescourt houses by the sheltered mill stream or cross the open Prés des Bailleurs; beyond the crest the two ridges overlook a new spring. **Paper layouts only.**

## Interface

Use [the common field recipe](../production.md#inputs) with `compiegne-d0.json` through `compiegne-d2.json`, in order, the opening-field `--geodata` index and private survey masks. No parent on d0 (formerly random); on each advance use the preceding `clean/` and `--roads maps/compiegne/dN-roads.json`. Style `FAR_20X25_MAP_05_1916` only. No stock ground or shared field.

Survey 2 fixes the EPSG:2154 origin and bearing. Use the checked État-Major woodland outlines, not the colour scan. Join three south-first 838×683 windows at 4 m, centres −6400 / 16000 / 38400. All 278 overlapping source rows agree. On the 1958×683 corridor, union `ford.shallow` beds at row offsets 0 / 560 / 1120. Exclude the beds and five cells of dilation from dense and open trees.

Keep the approved d0 selection. On d1/d2 reserve roads, arrivals, sites, paid firing banks and approach lanes first. Split eligible woodland along real tracks, thin within connected stands and retain passable edge trees on the slopes. Select the crest once for both fields. `paper_pct` reports the protected 776×621 window and its central 250 rows, not generator targets or tree counts. Totals are rounded independently.

© IGN RGE ALTI and Carte d’État-Major 1820–1866 (Licence Ouverte 2.0), manifest SHA-256 prefixes `68d06d0c9017` / `323a88e421ea`, full coverage including rims. © OpenStreetMap contributors (ODbL), modern exclusions only: the extract covers 65.6% of d0 play (62.8% including rim), all d1/d2. The unsurveyed part of the approach has no OSM cross-check.

## Invariants · d0 / d1 / d2

1. **Capture.** Copy `[591:807]` to `[31:247]` (−22400). Both joins match blocking wood, brush context, open fringe and road centres. Both north HQs become south HQs at y=−10780. Home boundaries S/N: −7240/9280, −6880/9820, −6880/8880; 3/2/3 flags per side in numbered sectors.
2. **Relief.** Raw HQ heights in metres 55→89 / 89→177 / 177→150. Check finished joins. The d1 raw survey flagged a possible 492 m cut/fill. The production review found no linear or quarry detections on the finished d1 surface.
3. **Period.** Keep Dives, the Thiescourt streets and the two ridge approaches. Thin the Bois de Thiescourt along its rides. Plémont, chapel 157 and ridge strips 160 and 171 stay open. Orchards and wet pasture are not forest; the checked copses take precedence over the broad Divette meadow outlines.
4. **Roads.** Carry R02/04/18 (260/250/240 gravel) and R24/27/32 (140 tracks); next R41/43/48/51 and the outer R44 (140). Smoothed paper chord offsets ≤2.1 units, no turns ≥50° at 250 units. Bind to actual parent splines in production.
5. **Ends.** Meet another road, the rim or the inherited road. R44 continues entirely outside play from x=−13389.2 to the west rim. No tapers.
6. **Forks.** Keep the mill and orchard branches, farm links and ridge forks. The junction recipes seat branch tips before capture. On d2 the house group and mill fork support R65 as a minor settlement road (240 gravel, inferred). It crosses R64, takes the R66 spur and reaches R41/67. These adjoining tracks retain their widths.
7. **Wear.** Dives: finished local slope variation 0.502–0.520 against the 0.54 minimum. Accepted on 26 December as a small difference for this field only. No threshold, generator, height or front change.
8. **Access.** Blocking + open wood (%): 0.69 + 0.11 / 7.06 + 5.79 / 10.32 + 7.73. Largest stand 17.80 ha. Build ratios 1.004 / 1.080 / 1.001; front gap 5760. All 24 entrances have clear 1600-unit exits and reach every site on their field. All 22 sites have separate infantry and vehicle approaches at midfield.
9. **Works.** Paper firing and communication works fit whole: 4659/5663 then 4068/4915, remaining 1004 / 847 left behind whole. Both captured HQs fit. No wire or weapon positions carried.
10. **Overlay.** Compared the period outlines with the protected layouts. The old crest wood shelters the captured HQ; larger stands flank the hollow without closing either ridge way. Recheck actual roads, crowns, banks, approaches and minimaps after generation.
11. **Water.** Open channels. Zero blocking or fringe cells on beds or their five-cell margins after reshaping. First join: mill branch x=720 width 40 and Thiescourt brook x=3440 width 60. Both bank traces agree. The ravine head (8040,9440) moves to (8040,−12960) inside the captured hollow, short of the second seam. The farm spring (−920,6800) drains separately; the mill brook crosses the far corner.

**Paid firing positions.** All 16 previously selected positions still fit together on paper, including their banks. German B stays at (1940,−6780) on d0 and (980,−3580) on d2. Recheck against final terrain and scenery.

## Side effects

Data only. No terrain, saved mesh, navigation or play claim.
