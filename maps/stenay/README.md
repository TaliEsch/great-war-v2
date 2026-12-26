# Stenay · Meuse–Argonne

Region 33 starts German in both starts. The Allies advance from the SSE at 345° between the approaches from Sainte-Menehould and Verdun. The region lock is `FAR_22X25_MAP_01`, not the survey's provisional Verdun match. Keep one layout at each depth for both sides, all dates and every visit.

- **Chassogne.** Push along the farm ridge or climb the east spur instead of following the hollow. The west wood screens the farm approach; the small hollow stand breaks the view across the middle. Aincreville lies on the stock side: do not rebuild it. Its ridge road (R01) turns onto W3 below A; the hollow lane (R05) turns onto E1 south of the paired fork. The east spur (R06) leaves the field below the Villers road. These bends adapt the staff sheet to the captured roads.
- **Villers-devant-Dun.** Take the village streets and paired ridge tracks, or use the long valley road to outflank them. Leave the meadow open; small stands beyond the village and on the eastern shoulder screen the lateral move.
- **Bois de Tailly.** Defend three objectives instead of two. Follow the Anelle meadow past Petite Cense or take the eastern ride. Keep the wood between them broken into stands, with the knoll and the transverse ride open. The Étaillon on D1's west margin and the western tributary at the D3 meadow fork are shallow, nonblocking drainage, not barriers. Keep the Anelle crossings open, including the paired tracks at the meadow fork.

## Reproduction

IGN Carte de l'État-Major (1820–1866, `GEOGRAPHICALGRIDSYSTEMS.ETATMAJOR40`) for roads, farm courts and woods; IGN RGE ALTI for relief (Licence Ouverte 2.0). Modern names, channels and cut checks: © OpenStreetMap contributors, ODbL. Follow the period lines, not modern road numbers or subsequent reforestation. The road sources and `dN-places.json` identify the individual traces. `dN-roads.json` gives branch, end and receiving road. A documented seam endpoint need not taper: carry matching wheel tracks across it.

Project the three survey windows from the recorded Lambert-93 origin, 10 units/m, local +Y along the advance. The 745 × 838 raster has a 31-cell rim. The 777 stock Y samples include the end vertex: ±15,520 spans **776** cells. Shift 560 rows each time; predecessor rows 560–806 become 0–246 up to Y −6,880. Use the immediate predecessor's final road crossings and north HQ, not the next survey's proposed sites. Keep 1,040 back and 1,120 side strips (80/40 west/east trench gaps). Every one of the eight entrances needs its spawn zone.

Run the layout checker with the continuous region mask trimmed around sites and roads, then with the generated movement grid. Read these figures in depth order:

- Buildable Allied/German cells: 181,379/178,101; 178,527/179,914; 174,564/165,471. Front gaps 5,720–5,840; 5,680–5,800; 5,720–5,760. Nearest flag setbacks 1,700/3,520; 1,440/2,080; 1,560/2,720.
- Mean height on **new** Allied/German ground in metres: 226/273; 307/285; 284/274. Survey woodland 5.60/5.50/24.95%; paper canopy retained 1.30/1.63/9.45%, including blocking 1.30/1.46/7.64%. Blocking in midfield 1.87/1.63/14.71%; largest patch 13.94 ha.
- HQ spans 24,258; 26,229; 24,019. Rear offsets 6,340/3,100; 5,540/3,900; 4,740/2,300. Only the first inherited distance is exceptional (23 Dec region-table decision, production plan line 23): 15,520 + 13,220 − 22,400 = 6,340. It is not permission to move or flatten that HQ.

## [Pre-editor checks](../../docs/designs/map-layout.md#checklist-before-the-map-editor) · paper only

1. Carry: no movement difference on the shared playable interior. Preserve Brush but not Dense on the arrival strip. Recheck all saved layers later.
2. Joins: no ridge or modern cut flagged; IGN scan-line noise is not an earthwork.
3. Sources: one dated sheet series, same attacking side and locked field throughout.
4. Turns: no raw turn ≥50°. Continue six stock tracks, then three and four road axes respectively; preserve the gravel partners.
5. Ends: the starts of R01 and R05 share the fourth knots of W3 and E1 respectively. Check those junctions after smoothing and seam alignment: the upper ends of both feeders already use `meet` in the opposite direction. R04 ends in the Chassogne yard; other free ends reach the rim.
6. Forks: keep the farm turn, both village cross streets and meadow branches. Duplicate stock ruts converge on W1 and E2.
7. Wear: D3 new-land local slope variation 0.539 against minimum 0.540 remains a rendering hold. No hand edits.
8. Access: all arrivals reach every HQ and flag by foot and tank, with 1,600 clear inward. Each site has separate 11-cell and 5-cell approaches at midfield. Saved mesh and play untested.
9. Carry envelope: 976/918/949 trench candidates fit; 181/169/173 stay behind whole. No conflicts, HQ spans fit. No emplacement or wire carry; return restoration untested.
10. Reviewed road overlays against the staff sheet and the three ground overviews. For the legacy D1 result and separate stock HQ check see [worker report](../../workers/W107-report.md).
11. Water: use `d3-water.json` in place of the D3 stream list. The État-Major line bends west at the join, but Villers (D2) is dry. Take the bend slightly north through the RGE ALTI hollow, south of the Allied west entrance. L’Anelle enters at (−13,660, −6,131), crosses R11 near (−10,294, −1,426) and resumes the original line at (−9,640, −400). Keep the same shallow width past Petite Cense and Le Fourneau to the north edge (+586, +15,520). No water in the overlap, no inland end.
