# W81 · Which rectangle did the battle load?

- After stock imports, `local read = require('MapScripts.V2_TESTBounds')`. Each `read()` makes one fresh query when available. One ASCII row (≤29 characters), `X<MinX>:<MaxX> Y<MinY>:<MaxY>` or `?`. No HUD or hooks.
- Build 17044257: `lua/MapScripts/FAR_20x22_MAP_03.lua:12` imports `Libs.PGGame`; `pglua/Libs/PGGame.lua:315` merges `TGWUtils`. `Libs/C/PGGame/CTGWUtils.lua:21` declares the no-argument call. `Libs/PGGame/TGWUtils.lua:136–147,193,214` exposes nil or four unscaled fields.
- Only stock Lua callers found: `pglua/Design/Misc.lua:117–128` and `pglua/AI/OffenseManager.lua:1252–1265` clamp targets in object XY world units before passability checks. Neither displays the rectangle. No stock Lua HUD readout found.
- [Reader](../tools/lua/V2_TESTBounds.lua) accepts whole, positive-area rectangles inside the centred [world](../maps/editor.json) (X ±13660, Y ±16760), not just the two planned windows. Unknown is not a mismatch.
- Heavy offline: `lua5.1 tools/lua/bounds.lua` and with `work/game/ModTools/src/lua/`, also via LuaJIT. [Controls](../tools/lua/bounds.lua) include both visits, Save As reset, unrelated bounds, invalid samples and recovery. Private run adds stock sandbox and public TGWUtils wrapper; native call and unpack are doubles.
- Only if needed after evaluation: lead can display on untouched deployment for both visits. Native readings and HUD fit unverified. Test construction rights and edge travel separately.
