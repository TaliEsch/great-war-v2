# Thionville · where can a returning army enter?

The [first advance](../../maps/bezonvaux/join.md#campaign-candidate--1916-art-no-placement-approval) must preserve the ground the defender built on. We cannot just translate the two skirmish starts: a trench would land on B. Before laying out the new HQ and exits, measure what the May campaign actually loads. [E62](E62.md) saw two commands and four flags after victory. P103b’s opening log listed ten reinforcement magnets but did not give us their positions or the playable rectangle.

**Ordinary TEST only.** Under heavy on clean master, `python3 -B -m tools.finish --TEST sites`. [P110](../../workers/P110-contract.md) alone, build 17044257, fresh Allied 1916. FIELD / SITES, General **V2_TEST sites**, 12 mod files, 14 hashes. Same [leaf overrides](../../mod/Data/XML/V2_FrontLeaves.xml), no map assets, campaign rule, change of age, switch, extra timer or result shortcut. Leave before Begin. No daily or player kit.

## Reading the first deployment

Expect `DF A R32 N0 Age17`, `FAR_20X25_MAP_02_000_ALLIED_1916`, [May balances](E72.md) and the clock still at 30:00. At objective setup record one [rectangle](../../tools/lua/V2_TESTBounds.lua) and one [Building census](../../tools/lua/V2_TESTWork.lua). During deployment only, rows two and three replay the [same snapshot](../../tools/lua/V2_TESTSites.lua) every four completed stock trench timer ticks per page. No sequence number is a new reading. Record the raw signed numbers from the original frames, not inferred minimap positions.

1. `Sites M10` and `Xmin:max Ymin:max` in world units. Compare with the candidate’s X ±13660, Y ±15520. Report differences; never stretch a reading to fit.
2. `P x,y` and `G x,y`: distinct `PLAYER_COMMAND_TRENCH` and `GERMAN_COMMAND_TRNCH` IDs found again in that same set.
3. `AL1` and `AL2`: `Capture_Point_Allied_01` and `_02`. Compare as a pair with (−9569,−11572), (9614,−390).
4. `DE1` and `DE2`: corresponding German types. Compare with (2890,12417), (−4780,−361). Do not infer icon letters from type order. Expect P (8180,−12380), G (−7660,12420). Check each expected site within one unit per axis, with no reuse.
5. Five pairs `M1`…`M10`: every reported `Reinforcement_Spawn_Point_Magnet_Object`, sorted by Y then X before rounding to nearest unit. **Not** an assigned side, destination, route, legal reinforcement or usable exit. A different count is a mismatch, not a truncated list.
6. `Sites / setup` with the original `V2_TEST T0 Y? M0 local A/B 1253/1195`. Year unavailable is normal. An absent, clipped or `?` measurement is unknown. The census rejects malformed or duplicate records, >512 buildings or missing command identity rather than keeping a prefix.

**Build references, not live evidence.** `lua/lua/MapScripts/FAR_20x22_MAP_03.lua:137–156,1906–1920,2674` names the sites and schedules both callbacks. `lua/pglua/Libs/PGGame/TGWUtils.lua:140–147` yields four edges. `xml/Objects/Structures/Capturable/Capturable_Strategic_Location_Marker.xml:5,66,186,246` and `xml/Objects/Misc/Reinforcement_Marker_Objects.xml:9` classify the targets as buildings. The rectangle is not a build boundary. Even a complete reading cannot authorize a bake or establish clearance of trenches or routes.
