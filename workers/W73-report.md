# W73 · Thionville AI bindings · offline only

- `V2_Front` → [Ground](../tools/lua/V2_TESTGround.lua) → survey. VALE A/1916 then RIDGE B/1918, scheduled, not outcome-selected. Stock fallback on these raw leaves offered unrelated FAR_20x22_MAP_03 even at N1. No stock name tag; DF and raw ID still displayed.
- `Design/Misc.lua:173–184,1064–1123` checks **absolute** command Y. Allied/German markers: VALE −12380/+1220; RIDGE −1180/+12420. Two negative HQs sent SOUTH to Germany; zero gave no dispatch. Verify actual spawned positions.
- `PLAYER_COMMAND_TRENCH`, `GERMAN_COMMAND_TRNCH` and `CAPTURE_POINT_{ALLIED,GERMAN}_{01,02}_000` registered six, 3/6 each. Late flags gave 1/2: need references at import. AI profiles also list absent 03s ([W69](W69-report.md)).
- [Replay](../tools/lua/ground.lua): fake engine, real stock scripts. Both CPU seats × attack/defend × N0/N1 × both leaves. At fill entry both players known, before AI dispatch. Correct `_000` reached `TGWAI.LoadTrenchData`; no player/fort seed even at calculated age 27. Stock Trainee timer 1800 s.
- Under heavy: `lua=work/checks/usr/bin/lua5.1; $lua tools/lua/ground.lua; $lua tools/lua/ground.lua work/game/ModTools/src/lua/ "$LAYOUT_ROOT/"` (`layout()` relative paths); `tools/check`. LuaJIT also exercised a synthetic extra (2420,−1180) offer on VALE north, rejected on RIDGE.
- Stops before AI purchases. No evidence of native handoff, restoration, placement or continuity. Check the survey **before** buys and compare to deployment and live battle.
