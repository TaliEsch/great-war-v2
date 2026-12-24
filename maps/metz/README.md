# Metz · advance from Vionville to Gravelotte

**Interim, not for Save As.** Region 20 starts German. Allies attack up the field (+Y, bearing 060°). Nancy and Bar-le-Duc name `FAR_20X25_MAP_06`, not Verdun's MAP_02. Use `FAR_20X25_MAP_06_1916` for d0 and style. Hold the captured HQ while the attack swings from the Flavigny valley to Rezonville's junction and then the wooded Mance crossing.

| Accepted layout (SHA-256 prefix) | Leaf | South → north HQ (x,y) | Flags per side |
|---|---|---|---|
| metz-d1.json `34b891f4e979be14` | `V2_METZ_D1_VIONVILLE_FLAVIGNY_1916` | −1420,−10780 → 5300,11620 | 2 |
| metz-d2.json `b57d23fa21abbc78` | `V2_METZ_D2_REZONVILLE_1916` | 5300,−10780 → −6220,11620 | 3 |
| metz-d3.json `16556315010a0eea` | `V2_METZ_D3_REZONVILLE_GRAVELOTTE_1916` | −6220,−10780 → 1940,12420 | 2 |

## Recipe

Use the [batch commands](../meaux/README.md#batch-commands) with the Metz layouts, smoothed Metz roads and stored corridor masks **including metz-d3.npz**, in order d1–3. For d1 omit `--parent-dir` but finish against stock d0. For d2 and d3 pass the preceding finished directory and its exact TED. Round 4, rules `6ed259b86bf2`, shared finish `c1d22392`. The fallback d3 failed crater row step (3.1 > 2.8); below, d3 uses the full-mask rerun and its own d2 parent.

## Before the editor · d1 / d2 / d3

1. **Capture.** 838×683, shift −560 rows (−22400 units): `[591:807]` → `[31:247]`, seam y=−6880. All 13 layers exact d2/3. Legacy d1 fails at stock wall: border paint from row 225, relief from 230 through 246 on non-buildable ground. Retained props by type and shifted XY: 66 / 33 / 0. All 6 HQs and 14 flags in the right SHARED regions.
2. **Join.** Round 4 accepts all three; legacy steep belts 10.36 / 10.71 / 9.94% fail. Full-mask d3 also trips ridge test at y=8000–10000 (RMS 14.21, rows 624/654 correlation 0.589); unresolved.
3. **Period.** IGN État-major: D 903 leads through the villages; open farms give way to the Jurée and Ognons woods. Keep tank gaps across the ravine.
4. **Continuity.** No flagged sharp turns. Gravel x at parent y=15520 → child y=−6880 (width): d1 none; d2 −8699.5→−8699.5 (400), 6632.1→6632.1 (240); d3 −3751.7→−3751.7 (400). Paired 150 ruts and all three 120 tracks continue. Duplicate gravel splines on captured land: d2 indices 0/6, 2/8; d3 0/10, 2/12, 4/14 plus track 7/17.
5. **Ends.** d1 path 21 and d3 19/20/23 leave at outer cell centres x=±13640; the two west exits trigger legacy straight-cut failure. **Open:** d1 R06 starts abruptly at (10450,−6860); stock has no mouth. The layout specifies a 510-unit taper to 6, but TED paths 22/23 start at 240/150.
6. **Junctions.** Rezonville's main arms are present; d3 eastern woodland fork and transverse paths appear incomplete on the overlay. Review before save.
7. **Wear.** New/captured roughness 14.6/13.4, 14.6/11.9, 14.6/13.8. Round 4 finds 69 / 108 / 65 visible craters. One 1916 look; retain seasonal trees and rain/summer/winter settings.
8. **Movement.** Period wood → measured blocking %: 5.31→2.32 / 7.79→0.59 / 18.90→5.43. Largest stand 12.98 ha; no road overlap, Pit or blocking water. All entrances reach all sites by infantry and tank. **Open:** d1 changes 3338 stock Dense cells in the actual reserve and leaves 135 Dense cells in the nominal arrival strip. Recheck after ring correction.
9. **Works.** Whole firing/communication works fitting out of candidates: 4367/4967 (includes stock templates), 4466/5492, 4652/5681. Others stay behind whole. Captured HQs fit, zero conflicts; no wire or emplacements transferred.
10. **Overlay.** Inspected TED roads against the period sheet at each depth. The full-mask d3 overlay is identical to the first. Regenerate minimaps with terrain or road changes. No saved mesh, final picture or play claim.
