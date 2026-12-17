# W74 · read before the rebuild

- TEST only: load [survey](../tools/lua/V2_TESTSurvey.lua) after Front + Ground, before Finish, with Work and without State. [HUD key](../docs/tests/deep-front.md#thionville-test--read-before-building): E frozen before ground setup, D/L every two completed stock checks. No added timer or row.
- [Replay](../tools/lua/survey.lua): Lua 5.1 and LuaJIT, standalone and with `work/game/ModTools/src/lua/` (17044257). Synthetic world, ground and timers; both entry tags, stock phases, objective rows, recurring hook and clock initialization. Checks argument/return holes, failed reads and HUD, row handback and score calls.
- Lead: include both replays in `tools/check`. P/E still need to see changing serials, the paid work live, then its earliest untouched return. A late match alone cannot distinguish reconstruction.
