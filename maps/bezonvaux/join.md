# Where infantry must cross

**Reference.** Build 17044257, unchanged `DATA\ART\MAPS\FAR_20X25_MAP_02.TED`, not `_1914`, a dated alternate, V1, Map 06 or the old VALE trial. Both private MAPS.MEG copies: offset 249640173, 4438421 bytes, SHA-256 `7085818de9836c5eddc43101a3d49fad30df789d5b95f9b4dc72d0fe82e5e5fd`. Recheck with `dd if="$SOURCE/game/Data/MAPS.MEG" iflag=skip_bytes,count_bytes skip=249640173 count=4438421 status=none | sha256sum`. The undated stock skirmish instance references this TED; the region pool does not guarantee a specific campaign draw.

**Geometry.** Both TEDs: 745 columns × 838 rows, 40 units/cell, world 29800 × 33520. South first; terrain sample `Y = 40 × (row − 419)`. Staged CTRL and SHARED both X ±13660, Y ±15520, playable 683 × 776 cells. Same as the build manifest's stock assumption and Vimy sample, **not** independently recovered Map 02 SOB bounds. Ignore the geodata manifest's old VALE/RIDGE window fields. The build uses +Y along bearing 27° in EPSG:2154, 4 m per cell, centre 49.227108 N 5.455972 E, relief scale 0.16. Sources fetched 17 Dec 2026: © IGN RGE ALTI and Carte d’État-Major 1820–66 (Licence Ouverte 2.0), © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) (ODbL 1.0); derived terrain, not a surveyed 1914 road map.

- Direct `ted.Terrain.layers` comparison: all 13 arrays equal across full width, stock `[511:799]` → extension `[31:319]`, no turn or X shift, ΔY −19200. Last copied sample +15160 → **−4040**. Row 319 (−4000) differs in 724/745 base heights. Transition to row 468 (+1960); on `[469:807,31:714]`, 230853/230854 plane-36 heights differ from same-index stock. The finish is on new relief: +4000 would map to stock +23200, well beyond even the +16760 world edge.
- **Owner limitation:** 288/776 rows copied (37.11%); nominal window intersection is 296/776 (38.14%). Eight northern stock rows 799–806 already blend on Slice 2. All 196704 copied cells inside the proposed bounds are Allied claims (114744 home, 39925 A, 42035 B), none German. Claims extend past the cut. Neither claims nor river/reserve cells prove diggability; no proof the overlap is exactly the former German build zone. This test cannot certify a campaign slide.

**Proposed P/E witness (agree before launch).** Allied seat, +Y toward Central. Register the view on both flag pairs: west (−6220,−5980) → (−6700,+6020), east (+7220,−5980) → (+6740,+6020). Confirm starts (−4300,−10780) and (+4820,+10820). Don't assume screen north or reuse the narrower default minimap scale.

1. Track one identifiable Allied infantry company within 800 units of the east Allied flag on copied ground. The eastern gravel exit near (+5715,−4097) is still **south** of the seam. Follow the connector toward (+6235,+1960); these are build-manifest cues, not proof of a rendered path.
2. Record actual positions in sequence, X +4800…+8200: below −5000, between −3000 and 0, then beyond +3000 toward the east German flag (e.g. +6740,+4000, sampled height ≈185). Prefer TEST state text; otherwise require continuous calibrated frames with uncertainty clear of each threshold. No credit for orders, camera pans, a replacement unit, a flag change, the road mouth alone or stopping in the blend.
3. Separately check build previews on each side of the cut, reserve entry, rear river/bridge access, wire, floating trees, visible steps and texture seams. Both CPDs have 93619 movement-byte 8 cells, not all zero as the study suggests; SHARED water bits are empty. Don't infer river behaviour or pathfinding from the dry donor. Record the last position and obstruction if blocked.

## Campaign candidate · 1916 art, no placement approval

The [May attack](../../docs/tests/E59.md) used 1916 art, **not the skirmish TED above**. Feed the following private bytes to `elevation.shared_ground(campaign_json, parts)` under a heavy claim. `campaign_json` is the content of [campaign.json](campaign.json). Check all four input digests there before decoding. Keep [source attribution](#where-infantry-must-cross) and the original staging area unchanged.

- `opening.ted`: build 17044257 `FAR_20X25_MAP_02_1916.TED` in the private `Data/MAPS.MEG` at byte 140739493, length 4534886. Same geometry, 96 matching palette entries.
- `next.ted`: `$s/${n}_1916.ted` using the [private handoff](README.md) names. `CTRL.cpd` and `SHARED.cpd`: `$s/Passability/${n}_CTRL.cpd` and `${n}_SHARED.cpd` there. Use the study only as data. No SOB, GPD, templates or XML from that export.

The staged relief began blending eight rows too early. **296 of 776** rows overlap under the proposed bounds. On all 13 rasters, copy `[511,807)` to `[31,327)` over all 745 columns. No rotation. Subtract 19,200 from world Y on advance, add it on return. Last shared sample: +15480 → −3720. On new ground only, taper each height grid's correction from row 326 to zero at 469, where the existing unblended terrain resumes. No change to the other layers beyond C.

**20 Dec offline readback.** All 13 shared ranges now match byte for byte, including 5,816 previously different base heights. On columns `[31,714)` the maximum plane 36 step at rows 326→327 is 5.127 world units. Both CPDs needed 116,279 elevations changed; both now match plane 36 everywhere, with all other lanes preserved. Private output SHA-256:

- `next.ted` 4140186 bytes `403e624a60ff707c283eebfdb42af6ad57a8e69a6404ae9333e5bc8f7db7a125`
- `CTRL.cpd` 1325332 bytes `a821fbb464ce173c58faf43c6e0e6f1de5ab1356768f6631b16a60d46bd0854b`
- `SHARED.cpd` 1328325 bytes `52d22045e77bc97d5a5397947a4082bd155b25fbe07208aba4b3bab5cd8ea3a5`

**Do not bake or package this yet.** This covers the nominal overlap, not proven build limits. Surface tags still disagree with some palette entries on both inputs. Check actual water, objects, paths, control and reinforcement sites separately. The [P69 comparison](../../docs/designs/deep-front.md#production-plan) puts an old trench on top of the skirmish B start. Do not inherit that start or any pre-placed work inside C. Require the original defender area, reserved sites and zero footprint conflicts before accepting a layout. No new navigation, Save As or play evidence.
