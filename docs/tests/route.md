# Bezonvaux · can a company cross the join?

**Private TEST only. No permission to launch.** One Allied skirmish, build 17044257. Pick `V2 | Bezonvaux: Beyond the ridge`. The first strip repeats terrain from the undated stock Thionville map. March from the trench by the eastern Allied flag onto the new ridge. A route arrow isn't enough: watch the same infantry get there.

**P67 only:** `python3 -B -m tools.finish --TEST march` packages the same field, entry and reader with the [empty tactical opponent](silent.md). General 0.1 `V2_TEST march` only. This global TEST override disables normal opposition: never play another field, a campaign or a save with it. Check the engine open and report any opposition separately. Require the [crossing contract](../../workers/P67-contract.md); the earlier `route` package below is retired after [combat interrupted P63](E53.md).

## Read the march

- British, Early War, Summer, Soldier, Infantry, 20 minutes. Accept the provided layout. Match both commands and both pairs of flags to the preview. Use the **map's** north, not screen up. Watch for broken slopes, scenery, wire, river approaches, incomplete works or entry through the wrong rear. Record what is visible; do not assume the painted river blocks movement.
- Deploy one regular British infantry company in the straight trench by east Allied flag B. No other purchases. Look for `Route: one regular in B trench`. At Begin the reader binds the sole living British regular near the trench. It never sends orders or chooses a substitute. `R` is a reading number, `#` the game object ID. X and Y are rounded map coordinates, not pixels. `Route lost` ends tracking. The clock can pause under attack while play continues.
- At normal speed, select the actual company. Move on clear ground toward the eastern enemy flag; aim short of enemy works but well onto the new slope. Look for increasing serials on one ID: Y below −5000, then between −3000 and 0, then above +3000, with X between +4800 and +8200. The [last copied row](../../maps/bezonvaux/join.md) is at −4040, the blend ends at +1960. Getting as far as the road mouth is not crossing. Watch for clipping, impassable ground and discontinuities. No victory, bridge, full-field pathing or campaign claim.

## Private seal

- Lead only under heavy. No concurrent game/editor. [One SHARED Save As](../../maps/bezonvaux/README.md); use only the reviewed eight [pinned files](../../maps/bezonvaux/route.json) as independent flat copies in physical `work/route` mode 0700, files 0600. One TED and preview, pinned CTRL objects and pathing, native SHARED objects and pathing. No study XML, carryover, variants or engine changes.
- `python3 -B -m tools.finish --TEST route` from clean master creates a `V2_TEST route` ZIP, **not** a daily. Only the runner and designated P worker can launch under an agreed [contract](../../workers/P63-contract.md). Never install by hand. No other map registrations. No AI script, Relief, save or campaign changes.
- Reuse the four-claim entry and offer one paid straight trench per flag. The trench at (+7220,−7580) is 1,600 units behind B (+7220,−5980). It has no bend: both alternatives led out of sector or onto blocked ground. The other three have one connected bend each. The private adapter writes only designer row 1 using existing phase and timer calls. Check terrain and anchors offline and replay the extracted HUD under the stock sandbox with synthetic reads. That does not prove placement, live tracking or pathfinding. Terrain credits and limitations: [source and join](../../maps/bezonvaux/join.md).

## Save As review

18 Dec 09:40 UTC · Build 17044257. One isolated editor initialization, one recorded SHARED save. Ready, terrain, SHARED and completion views retained privately. No warning on the captured editor screens. Peak 65.750°C at initialization and 55.875°C for Save As. The independent input and native triplet stay private. No second save or post-save edits.

- [Input identities](../../maps/bezonvaux/inputs.sha256) and [copied rows](../../maps/bezonvaux/join.md) rechecked. Playable bounds still ±13660, ±15520. Same region slots and cells, object IDs, parent links, names, commands and flag anchors. CPD identical. GPD metadata and 13 mesh keys retained, eight meshes changed geometry. Each of ten reinforcement magnets had one owner and a reserve mark. A changed mesh or a magnet is **not** a tested route. Some meshes did not cover the reserve band; traversal roles unknown.
- **Census stop reviewed before accepting the output.** The SOB is not byte identical. 43 position vectors changed by <0.001 horizontally and <0.01 vertically. 36 offsets changed by ≤2.29, nine headings by <0.000014°. Default custom colour 0 and VTOL sea level 0→−9. All 23 destroyable scenery objects changed allegiance from environment to enemy, not spawners or magnets. There is native precedent for that allegiance on sandbags, not proof of harmlessness for other props. Check selection, fire and obstructions. Keep the native output intact for this test only. No claim about water, construction, destruction or air units.

## Background diagnostics

P67 asks about movement and script integrity, not an error-free graphics log. In the final client of **both** P66 and P68b the lead found:

- Two instance startup APFINFO failures (`InstanceServerErrorLog_Client0.txt:738–739` and `744–745`) **plus** a later client pair (`LogFile_0.txt:783,787` and `669,673`). These are separate attempts. [E58](E58.md) failed its original two-per-launch criterion. Do not regrade.
- Ten `AddHDRIRT0.xml` PostFx misses (`LogFile_0.txt:8512–8529` and `8414–8429`); lookups for Belleau's `Resource_Overlay` and `Faction1` textures (`Missing_Textures_0.txt:80–81` in both). Neither exercise established a visible effect. Check for missing surfaces and overlays on this field, not just these names.

Report renderer, archive, cursor, lobby and packet diagnostics separately, including any new ones. Do not discard unknowns. No inference that these searches are harmless. Require actual script integrity, usable terrain, functioning display and intact controls throughout. Fail on missing required assets, a visible loading or rendering fault, script or runtime failure, unexpected warning or uncertain operation. No change to STOP or cleanup rules.
