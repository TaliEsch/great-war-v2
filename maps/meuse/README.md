# Thionville · the first campaign advance

## Interface
**[C3 test field](../../docs/tests/advance.md), no campaign credit.** Fresh Allied 1916, Verdun (19) → Thionville (32) only. `lua5.1 tools/lua/front.lua --depth-table` emits schema 1 and `32,2,ALLIED,V2_THIONVILLE_EXT_SLICE2_ALLIED_1916,-1`. Keep the stock start marker. The row names the [instance](../../mod/Data/XML/V2_Advance.xml), not the attack route or result. It cannot distinguish a real push from a test substitution. Require the [settled star change](../../docs/archive/PLAN-2027-01-02.md#1-deep-front--load-the-battlefield-the-players-earned) for earned ground.

Lead only, heavy scheduler, physical private scratch. `raw` = [advance.json](../bezonvaux/advance.json) bytes. `parts` = five authenticated byte strings: dated `opening.ted` from build 17044257, intermediate `next.ted` and `CTRL.cpd` from the [296-row join](../bezonvaux/join.md#campaign-candidate--1916-art-no-placement-approval), `CTRL.sob` and `SHARED.sob` from [pinned staging](../bezonvaux/inputs.sha256). Keep attribution and originals intact. No study code or registry.

- `tools.maps.mapformat.advance.recipe(raw, parts)` verifies the input hashes. `draft(raw, parts)` returns the following private layers. Use `layouts(spec, layers, deploy.reference(src))` with that recipe, the returned layers and private ModTools `src`. Check the four emitted Lua files with `lua5.1 tools/lua/ground.lua STOCK_LUA/ EXTRACTED_LUA/ second`.
- `next.ted` 4103884 bytes `9e3eb1a8d08941d371e0402558bc4657d7b50cd786728c756941c99c8987211c`
- `CTRL.sob` 10043211 `ffd2770250170631760f00ae8ba250627ea46284ec9d746d6a3d908ec811c1a3`
- `SHARED.sob` 10164265 `adcaf32a7f19794926965948af73b7a68137eec22a49690df2a1785ca116f8a7`
- `CTRL.cpd` 1289142 `ab8f6ae5781376af7ed3549dac613068ea82203a3df2733ebe05c1aba28583f9`
- `SHARED.cpd` 1290214 `a66679a07bba2c214fd2eb0f838484664ca91cb5e0e03d180f7cdb16fcd57f28`

## Invariants
- [E100](../../docs/tests/E100.md) measured X ±13,660 and Y ±15,520. The nominal 12-step join would put a communication endpoint at Y −15,580. Use **13 grid periods**, no rotation. Subtract 20,800 from Y. Copy `[551,807)` → `[31,287)` over all 745 columns on 13 rasters. This preserves 256 of 776 playable rows. Only the approach beyond C changes scale. Three roads meet their old mouths. Verify rendering, not just samples.
- C is the old north `[5280,15520)` and new south `[−15520,−5280)`. Allied HQ takes the old German site (−7660,−8380). M7 and M8 become side arrivals (−13180,−11794) and (13100,−9231). No rear reserve band across old trenches. M9/M10 would be internal. Both new Allied flags are beyond C. Five northern entries remain. Check the two allied side routes in play. A clear CPD line is not movement evidence.
- The [TEST binding](../../tools/lua/V2_TESTGround.lua) uses `ADVANCE` after the stock front entry. Northern templates offer two Basics and two bends, southern tables are empty. No player layout or forced purchase. No proof of live AI selection.
- Offline screen: four stock `FAR_20x25_MAP_02_TMP_NORTH` layouts, **194 of 304** Basic/communication centres in C, counting repeated offers. Rounded grid endpoints clear the rear by ≥740 and side reserves by ≥360. Not a collision certificate. The two old HQ sockets touch communications. A work centred at (−4300,5220) reaches into C. Check the real connected footprint, not only the centre. Do not silently cut a connection, move an old trench or erase another depth's history.
- Require **zero conflicts** against the full eligible defender inventory including links, variants, damage, facing, obstacles and legal exits. Any conflict blocks carry-over. Never substitute this template sample for that check. No attacker works across the cut.

## Side effects
- In memory only until a private editor export. Use the [isolated setup](../bezonvaux/README.md) through `prepare`, `quentin/init`, ready readback and the six-root move, with a new room and new tags. Never reuse the archived room. Require the editor slot and an idle peer. No game. No host prefix or Steam. Abort on a warning, thermal event or changed input.
- Stage only `LEAF.ted` and `LEAF_SRC_SHARED.{sob,cpd,gpd}` as independent 0600 files, LEAF = the full instance name. Use the matching draft above and **dry input only** GPD `c0421e36dc06311a74b93c9b97fa23705e57ac33129e7882fc0b83f0406d59ec`. Record all four hashes. Embedded names remain final. One `tools/maps/studio/launch advance-save meuse/save` ([steps](editor/save.steps)), no painting or terrain save.
- Require `mapio.readback` with verified images, clean titles and peak, identical inputs and only the fresh `LEAF_SHARED` triplet (allow one identical timestamped backup). Compare object identities, sites, claims, CPD bytes, plane 36, seven magnets, 47,758 reserve cells and native mesh coverage as for [the crossing](../../docs/tests/route.md#save-as-review). Keep originals. Review any bounds reset before accepting even a corrected copy. No dry navigation in a play kit. No editor pass implies game clearance.

## Editor result · 20 Dec

One isolated Save As. Peak 74.625°C. Four inputs unchanged, one identical backup. [Six final pins](field.json) for `work/advance/`: unchanged TED, CTRL objects, native SHARED triplet and preview. No borrowed navigation. The preview uses the [staged](../bezonvaux/inputs.sha256) 1024² RGBA TGA. At north-up pixel centres sample 40 cells farther north up to row 287, taper to zero at row 468, linear vertical interpolation on the 838-row world. Preview only.

- Native SHARED: same bounds, claims, 37 IDs, names and parents. Seven magnet lanes and templates rechecked. Maximum horizontal change <0.001, vertical <0.01. Nine facings changed; 23 destroyables changed from environment to enemy as on the [crossing](../../docs/tests/route.md#save-as-review). Sea level 0→−9. Check appearance and allegiance in play.
- CPD unchanged. GPD has 13 meshes, eight changed geometry. Five cover all seven arrival centres, eight cover none. Unknown roles. Movement and entry still unproved.
- P108d: 31 of 96 firing centres in C, all F2 at settlement, five occupied. Projected firing boxes and tips clear both exits, reserves, one another and HQ offline. No Begin owners or communications in those rows. Two outside centres reach in. Not approval for a full transfer. C3 checks only one unchanged empty Basic and its two ends.
