# Compiègne · from the Divette to the Thiescourt ridge

Region 24 starts Allied. The German advance from Noyon runs south to north on screen (+Y, bearing 215°). The approach to the Oise lies in tributary country, not on the main river. Take the Thiescourt houses by the mill stream or turn the wood on the spur; beyond the crest the two ridges overlook a new spring. **Paper layouts only.**

## Interface

Use [the common field recipe](../production.md#inputs) with `compiegne-d0.json` through `compiegne-d2.json`, in order, the opening-field `--geodata` index and private survey masks. No parent on d0 (formerly random); on each advance use the preceding `clean/` and `--roads maps/compiegne/dN-roads.json`. Style `FAR_20X25_MAP_05_1916` only. No stock ground or shared field.

Survey 2 d1/d2 fix the origin and bearing. Subtract one advance for d0: centres −6400 / 16000 / 38400. Sample one south-first 1958×683 corridor at 4 m using the layout projection. Apply `survey_lib.extract_etatmajor_wood_mask` and `copse.select` once, then export 838-row windows starting at 0 / 560 / 1120. For the paper estimates use the smoothed roads with `meet`, reserve, survey masks, common wood protection and scalloped margins, inheriting the prior strip. Use `checker.check_layout` with the previous north works and `streams.trace` with the prior survey.

© IGN RGE ALTI and Carte d’État-Major 1820–1866 (Licence Ouverte 2.0), manifest SHA-256 prefixes `68d06d0c9017` / `323a88e421ea`, full coverage including rims. © OpenStreetMap contributors (ODbL), modern exclusions only: the extract covers 65.6% of d0 play (62.8% including rim), all d1/d2. The unsurveyed part of the approach has no OSM cross-check.

## Invariants · d0 / d1 / d2

1. **Capture.** Copy `[591:807]` to `[31:247]` (−22400). Both north HQs become south HQs at y=−10780. Home boundaries S/N: −7240/9280, −6880/9820, −6880/8880; 3/2/3 flags per side in numbered sectors.
2. **Relief.** Raw HQ heights in metres 55→89 / 89→177 / 177→150. Check finished joins. The d1 raw survey flagged a possible 492 m cut/fill. The production review found no linear or quarry detections on the finished d1 surface.
3. **Period.** Keep Dives, the Thiescourt streets and the two ridge approaches. Bois de Thiescourt is generalised: pale crest woodland reads open in places; valley vegetation may include wet pasture. No compensating paint.
4. **Roads.** Carry R02/04/18 (260/250/240 gravel) and R24/27/32 (140 tracks); next R41/43/48/51 and the outer R44 (140). Smoothed paper chord offsets ≤2.1 units, no turns ≥50° at 250 units. Bind to actual parent splines in production.
5. **Ends.** Meet another road, the rim or the inherited road. R44 continues entirely outside play from x=−13389.2 to the west rim. No tapers.
6. **Forks.** Keep the mill and orchard branches, farm links and ridge forks. The junction recipes seat branch tips before capture. On d2 the house group and mill fork support R65 as a minor settlement road (240 gravel, inferred). It crosses R64, takes the R66 spur and reaches R41/67. These adjoining tracks retain their widths.
7. **Wear.** Shell holes, banks, texture, seasonal appearance and relief matching await terrain generation.
8. **Access.** Classified→blocking wood % 9.21→4.82 / 11.88→3.68 / 10.85→3.03; middle 10.93→6.95 / 6.67→1.98 / 9.54→3.64. Largest stand 11.58 ha. Build ratios 1.021 / 1.001 / 1.059; gap 5760. All 24 entries reach all sites on their field; each site has separate foot and tank lanes. D0 German west / Allied east probes stay 477 / 971 units clear of banks through 1600 units inland.
9. **Works.** Paper firing and communication works fit whole: 4172/5073 then 3979/4947, remaining 901 / 968 left behind whole. Both captured HQs fit. No wire or weapon positions carried.
10. **Overlay.** Reviewed three private period overlays with deployment, reserve and captured ground. Recheck actual roads, crowns, banks, approaches and minimaps after generation.
11. **Water.** Open channels. First join: mill branch x=720 width 40 and Thiescourt brook x=3440 width 60. Both bank traces agree. The ravine head (8040,9440) moves to (8040,−12960) inside the captured hollow, short of the second seam. The farm spring (−920,6800) drains separately; the mill brook crosses the far corner.

**German 02 paid starts.** The d0 right boundary is 3500; the d2 left boundary is −6300. At the measured centres (1940,−6780) and (−4780,−3580), the entire 960-unit half-span plus bank and raster allowance now belongs to B. Checked X samples: 600…3320 and −6120…−3400. No flags moved. Recheck with actual scenery and movement after generation.

## Side effects

Data only. No terrain, saved mesh, navigation or play claim.
