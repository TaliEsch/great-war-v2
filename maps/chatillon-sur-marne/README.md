# Châtillon-sur-Marne · Jonquery to Cuisles

Region 15, Allied at the opening. Germans come from the NNE (game south, +Y advances on 200°). Replace the random draw with D0, not a stock parent. `FAR_20X25_MAP_02_1916` supplies the frame and style only. On D0 the open climb to the Signal competes with covered approaches along the Gruerie and Bonval spurs. On D1 the same Olizy roads lead into the Cuisles hollow or past La Maquerelle on the higher flank.

## Reproduce the paper layout

- Survey 10 for the corridor and D0, survey 2 for D1. © IGN, Licence Ouverte 2.0: RGE ALTI and Carte d’État-major 1820–1866 (SHA-256 prefixes `27d32fbf7652`, `2928ddf1a366`). Full coverage. The modern survey screens out recent buildings and service lanes; it is not road evidence.
- Sample once with `compute_en_grids` and `_sample_raster_en`, EPSG:2154 origin in the JSON, 4 m cell centres, 1398×745 south first, centre +4800. Slice `[0:838]` and `[560:1398]` (centres −6400, +16000). Full heights 113.37–249.60 / 89.71–238.93 m; playable 115.62–249.60 / 89.71–233.36 m. Set **one** datum below the second hollow with at least 10 height units spare; never clamp D1 to D0’s minimum.
- Join the reviewed `wood_em` masks (`0ee6c47928f1`, `81349396f004`) at +560 rows, retaining D0 on overlap. Append 560 blank rows for `copse.select` only, then discard the padding. On both tree layers clear the union of both fields’ strips, fronts ±280, HQ/flag/arrival radii 2040/1080/1000, firing pads and ways. Stroke roads and water at half width rounded up plus five cells, then expand one cell. Split only after clearing.

## Both armies · paper only

Two flags and four protected entrances each. The side arrivals stand ahead of their flags, ≥800 behind the front. Keep the 1040 back strips and 1120 sides (last trench gaps 80/40). Front gap 5760. HQ separation 24475 / 24928; nearest flag–HQ pairs X–N 8067 / Y–N 7363. Free cells south:north 169476:172109 / 181521:182139; mean heights 212:195 / 176.2:177.8 m. The D0 height advantage is real; check the counterattack from Olizy in play.

Each `firing_banks` entry reserves a horizontal Basic in its own numbered sector. All eight pads clear both tree layers to ±46 columns and ±22 rows inclusive. Both halves of each ±34×10 core miss the buffered water; maximum grade 0.1223 at 2.4 units/m. No special start requested. Recheck paid formations after scenery.

## Eleven pre-editor checks

1. **Capture.** D0 `[591:807]` becomes D1 `[31:247]`, −22400 units. All 278 common raster rows agree in the four paper masks. Verify generated layers separately.
2. **Relief.** Peak raw scaled grades beside the two cut lines 0.0751 and 0.0989. No steep belt. Seven playable D0 cells exceed 0.154 elsewhere; none on the banks.
3. **Period ground.** Use the olive plateau woods, not the blue meadows or vines. Place Jonquery, Olizy and Violaine once on D0; Cuisles and La Maquerelle only on new D1 ground.
4. **Roads.** No turn reaches 50°. Eight road lines in the overlap agree in course, width and surface. R12 through Bonval and R15 above La Maquerelle are interpretations of faint rides, kept as 160-unit tracks.
5. **Ends.** Every road leaves play or meets another road. At the forward cut R01/02/03/04/07 continue into D1, including the turn from Violaine. R14 at Olizy ends on R05 and R06, only 340 and 100 units from the east edge. Mark both knots on both fields to prevent rim extension. Only the two through routes leave the field there; no width taper.
6. **Forks.** Keep both Olizy village arms and their link (R05/06/14), R02 to Violaine and R07 uphill, Jonquery’s mill and ridge branches, and both mill approaches R08/09 at Cuisles.
7. **Surface.** Apply the common ground treatment on new land; inspect wear and ruts across the transfer after generation.
8. **Cover.** D0 real/blocking/open 15.087/4.584/1.366%, midfield 11.965/3.324/1.242%, largest stand 15.29 ha. D1 zero throughout. All entrances and sites connect at five-cell clearance, with two midfield approaches per site and a dry central HQ route.
9. **Works.** Captured HQ (−3340,11620) → (−3340,−10780). Test whole firing and communication works on generated ground; leave out wire, emplacements and any cut work.
10. **Overlay.** Compared roads, brook and building groups with the dated sheet across both windows. The scan splice at Cuisles is not a lane.
11. **Water.** Follow the wet meadow below Jonquery to the far edge through Cuisles. The open 64-unit brook crosses the two cuts at X −11542.9 and −11377.6, unchanged. Give Étang du Moulin near D1 (−7232,8998) a shallow pond **look**, not a Pit: the sheet shows a mill pool along the wet bottom, not a deep barrier across the valley. Inspect that widening in production.
