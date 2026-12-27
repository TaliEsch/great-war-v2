# Vouziers · the climb to Monthois

Region 21 replaces a random draw with two linked fields. At two stars, the Allies can climb from Marvaux onto the bare chalk spur, or come up from Vieux by the Bouillon bridge. At one star, the captured German command looks down towards Monthois. The western lane follows the Dues valley; two small woods screen the eastern approach. The blue-green meadows are open.

## Interface

Use `vouziers-d0.json` then `vouziers-d1.json` with the [common inputs](../production.md#inputs) and matching private masks. Start without a parent; inherit D0's clean field on D1. `FAR_20X25_MAP_02_1916` gives style and frame only. Allied south, German north; +Y bears 20° clockwise from grid north. EPSG:2154 origin (823300.450, 6912477.945), centres −6400 / 16000 game units. Each cell is 40 units (4 m).

- Regional card A, surveys 7 (corridor) and 2 (second window). IGN RGE ALTI `257e9f14703f` and État-major 1820–1866 `385111c4ebf2` cover both windows. Survey hydrography and modern exclusions: © OpenStreetMap contributors, ODbL `cc76ea789614`. Road numbers identify routes, not evidence for later construction. Omit silos, memorials, driveways and the later railway. `places` locate building groups, not footprints.
- Stack south-first replacement `wood_em` masks `8898e514c019` and `8107ff0a489e` at rows 0 and 560. Append 560 empty north rows only for `copse.select`, then discard them. Clear both windows' strips, fronts (280), HQs (2040), flags (1080), entrances (1000), bank boxes and road/stream buffers on the joined selection before slicing. For each line use half-width rounded up to cells plus five, round ends and one extra surrounding cell.

## Invariants · paper review, D0 / D1

1. **Capture.** Each 838×745 grid plays 776×683. Move `[591:807]` to `[31:247]` (−22400); all 278 overlapping rows match for the wood and water masks including rims. North HQ (−2380,11620) becomes (−2380,−10780) at 163.21 m. Copy all built layers in production.
2. **Relief.** Playable 113.25–190.19 / 106.30–183.10 m. Use one datum across the full 106.20–194.45 m raster. Overlap DEM difference 0 m. At 2.4 units/m, peak grades near the two cut lines are 0.1251 or less. Mean available ground south/north: 148.6/136.1 and 127.0/111.9 m.
3. **Period.** Retain Marvaux's church lane, Vieux's château group, the Monthois street fan and the two east and northeast copses. Ignore the horizontal sheet join above Marvaux.
4. **Roads.** Nine shared lines match in path, width and surface. At D0 y=15520 (D1 −6880), D15, D306 and D982 continue at x=−7085.5, 3796.7 and 10520, widths 280, 280 and 320. Also shared: R13/14/24/25/26/30. No turns ≥50° on the paper lines. Recheck smoothed ruts.
5. **Ends.** All interior road ends meet another road. D15 enters the strip from the west, D982 from the east; do not extend either to the south edge of D1.
6. **Forks.** Keep the Marvaux street loop off R01, the Vieux R18/19/20 approaches and R32–18–23 around B. At Monthois keep the western lanes R34–36 into R02/R03, R04 to the east and the separate southern R01/R03/R09 fork. R33 crosses the road north of town.
7. **Wear.** Carry the same fixed relief detail across the scarp; inspect banks, ditches and crater wear on generated ground, not just the sheet.
8. **Access.** Real/blocking/open wood (%): 0/0/0 then 0.868/0.493/0 (middle 1.213/0.467/0); largest retained patch 2.90 ha. No Pit. All eight arrivals and six sites per field share a clear component. Each site has 11-cell tank and 5-cell foot ways 1280 units apart at midfield. A dry tank route also links both HQs west of the Bouillon head, then between the Dues and Monthois.
9. **Works.** Both HQ spans fit. Each `firing_banks` centre reserves a horizontal Basic, both halves clear of buffered beds (±34×10 cells) and trees (±46×22 inclusive). Max south/north grades 0.1045/0.1183 then 0.0216/0.0170. Carry only whole eligible firing and communication works and HQs; no wire or emplacements. Verify the built spans and links.
10. **Overlay.** Reviewed period and deployment sheets together. HQ gaps 24172 / 22482; nearest flags X–N 7483 / A–S 7908. Front gap 5760, buildable south:north 181853:181807 / 181365:179681. Four protected arrivals each, flank entrances ahead of their flags and ≥800 behind the line. Rear/side strips 1040/1120, end gaps west/east 80/40.
11. **Water.** Open 80-unit brooks. R01 crosses the Bouillon at (1320,−3220) between the Vieux fork and the climb; R18 crosses the Cheppe at (10880,−11580) between the château lane and R22. Both rise in wet meadows. R02 crosses the Dues between R14 and R30 at (−12040,12940), inherited at y=−9460. Keep both banks clear on each road. The Dues continues at x=−11397.9 across the new-ground seam. The Cerisier skirts the northwest corner.

## Side effects

None. Paper reservations only. Use ordinary starts; verify paid deployments, props, canopy, movement and crossings after generation. No editor or play evidence.
