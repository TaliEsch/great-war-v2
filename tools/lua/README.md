# Private campaign and tactical TEST · Thionville and Belleau
## Interface
- [Switch](../../docs/tests/switch.md): private A entry only. Select the explicit or omitted call once from the sealed entry. No selection means no call. Request B before stock startup. On refusal run stock, echo bounded status in row 2. `test_switch.lua [LUA_ROOT/ STOCK_SRC/lua/ [omit]]` exercises dispatch and fallback, not engine delivery.
- [Forward block](../../ARCHITECTURE.md#forward-block): `lua5.1 tools/lua/block.lua [STOCK_SRC/lua/ [EXTRACTED_LUA/]]` replays shadow and active allocations through Core. With private sources also exercise stock DefenseUpdate, allocation, behaviour and reservation. Engine, timing, geometry, payment and sight are fixtures, not evidence of movement.
- [Approach](../../docs/tests/approach.md) wraps the two public stock calls in shadow mode only. Inert stage imports, console and first two designer rows; no new timer or order. Replay the extracted entry against stock scripts and engine doubles.
- [Route](../../docs/tests/route.md) wraps stock skirmish setup, phase and the existing tick. Only HUD row 1 changes. `test_route.lua [LUA_ROOT/ STOCK_SRC/lua/ ID X Y R]` checks one live ID, serial positions and loss without replacement.
- [M1](../../docs/tests/ai-entry.md): `test_entry.lua [LUA_ROOT/ STOCK_SRC/lua/]` exercises two wrappers and a shared receipt. Stock first, once per init. At most one objective request per role on fresh play; no load or policy. Offline doubles cannot prove UI delivery.
- HQ relief, under heavy: `lua5.1 tools/lua/handover.lua [LUA_ROOT/ [work/game/ModTools/src/lua/]]`. Use the extracted directory containing `MapScripts/` and `V2/`.
- Relief CI doubles the host; private mode loads the stock sandbox and objective setup. Both simulate timers, objects and callback delivery. No game writes or proof of timing or visibility.
- [Offset](../../docs/tests/offset.md) shares the private Settlement bootstrap, single-use completion wrapper and fresh readback. At HUD setup, Begin and settlement `read(low,high,true,visit)` enumerates every reported Building (ID, name, X, Y); discard partial results on `?`. Only after a clear site, same detached southwest end, isolated paid layout and 3:3 expiry or accepted 6:0 surrender may Offset request one Y change on an empty centre before forwarding scoring. `offset.lua [LUA_ROOT/ STOCK_SRC/lua/]` tests the rule, synthetic holds and refusals. Add `sweep` to exercise the stock-length offer; compare ID census with fresh range read, never retry. With stock sources also check campaign startup defaults and a real HUD timer tick against a simulated clock.
- **Salvage (private only)**: wrap Offer before the stock timer binds. After the accepted sweep, test one enemy Basic at X with `read(x,y,false,visit)`. One fresh reference in a radius-80 query, then require the centre within one unit per axis. No fallback or wider claim. Only a positive Core decision permits one owner request. A new read must agree on reference, ID, variant, centre, facing, flags and empty counts. Try a bounded console line and HUD row 1 independently. Neither proves persistence. Always forward stock scoring.
- [Work](V2_TESTWork.lua) returns `read(x,y)` for stock tactical Lua. [Survey](V2_TESTSurvey.lua) calls it at the [pad](../maps/thionville/README.md) (2420,−1180).
- `B02 2420,-1180 @90 F1 001 0/1`: Basic (A Advanced), optional variant 01–05, rounded centre and facing, owner's faction, Dead/Damaged/CanGarrison, companies F1/F2.
- `none`/`multi`: zero/several centres returned within 1000. `?`: failed field or scan. Errors `?set` collection, `?id` invalid, `?dup` duplicate, `?cap` overflow, `?pos` type or centre, `?api` exception.
- On a scan error only, append `/` and one independent radius-80 read. Its result **never** resolves the larger disc. No recursion or handle reuse.
- [Dig](../../docs/tests/ground.md#player-dig-control) calls `read(low,high,true)` instead. One `Building` set, at most 512 objects and one overflow probe; no radius fallback. `?hq` if either named HQ lacks a distinct valid ID or is missing from the returned set. Filter by **unrounded** Y `[low,high)`, never by faction or payment.
## Invariants
- Per radius: fresh set, unrounded distance check, 128 references plus one overflow probe. Unsupported firing types or malformed names invalidate the sample. Require Building case-insensitively (`Design/Misc.lua:649`, `TWG_TestMap_02_NoTrenches.lua:150`).
- Occupation needs two distinct player refs with opposite factions and capacity 1 or 2. Zero capacity gives `?/?`. Neither zero companies nor an absent owner implies destruction. Flags are not hit points.
- No native delivery receipt. Even a matching centre cannot prove cover, payment, continuity or absence of a rebuild. A reported rectangle does not prove movement or construction rights.
## Side effects
- For Work and Dig only Survey wraps display callbacks. Bind `require('MapScripts.V2_TESTSurvey')(require('MapScripts.V2_TESTBounds'))` after Ground; Dig passes `(bounds, low, high)` instead. No new timer, game writes or logs.
- Row 2: D setup, L live. Row 3 **only** in deployment: alternate frozen first fill E with the [loaded bounds](V2_TESTBounds.lua) every two samples. See [timing](../../docs/tests/deep-front.md#thionville-test--read-before-building).
- `tools/check` runs synthetic controls via [harness](harness.lua). Under heavy run `lua5.1 tools/lua/{work,bounds,survey}.lua` separately, optionally with `work/game/ModTools/src/lua/`.

## Thionville AI ground (private campaign TEST only)
- Follow the [northward pilot](../../docs/designs/deep-front.md#first-playable-pair), **reverse** of the geometry generator: VALE A (May, `V2_THIONVILLE_ALLIED_1916`) → RIDGE B (June, `V2_THIONVILLE_ALLIED_1918`).
- After `V2_Front` and before the survey, call `require('MapScripts.V2_TESTGround')('VALE')` or `('RIDGE')`. [Ground](V2_TESTGround.lua) requires stock `FillTrenchDataByInstance()` and replaces only that callback. On fill (no returns), check the raw leaf before writes. Bind AI `_000` by HQ Y (>0 north, <0 south).
  No player, age or fort seed. Test extracted hooks: `lua5.1 tools/lua/finish.lua LUA/ SRC/lua/ offer 11 ground`.
- Under heavy: `lua5.1 tools/lua/ground.lua [work/game/ModTools/src/lua/ [LAYOUT_ROOT/ [advance]]]`.
  Fake engine; default [layouts](../maps/thionville/layout.py) require two offers per side, no pad.
  `advance` requires one extra first VALE north offer at (2420,−1180). Never offer it on RIDGE.

## Belleau wallet (private skirmish TEST only)
- Private `test_wallet.lua LUA_ROOT/ STOCK_SRC/lua/ duty` also loads the [passive tactical entry](../../docs/tests/duty.md) with import doubles. Replay both delegates, direct and data imports plus empty server files; refuse recursive entry. Never call AI callbacks.
- [Interface and row key](../../docs/tests/wallet.md): require [V2_TESTWallet](V2_TESTWallet.lua) last in `V2_WAIST_00`. Existing fill, objective and phase callbacks forward stock arguments and results.
- Invariants: F only at first fill entry before mode assignment, pre-battle, setup or Live; require non-campaign. S/L require `SKIRMISH`. All require distinct human Allied A / nonhuman German B on opposing teams. Snapshot once per stage, never retry. A missed Setup disables Live.
- At most 35 ASCII characters. Only whole nonnegative readings: currency ≤999999, reserves ≤999, population ≤99. No estimation. An unavailable field does not invalidate other getters.
- Side effects: expose the designer group, write S then L to bonus row 1 and F once to bonus row 2 at setup. No new rows, clock edits, player writes, AI requests or score changes.
- Under heavy: `lua5.1 tools/lua/test_wallet.lua [LUA_ROOT/ STOCK_SRC/lua/]`. Private replay uses the instrumented Belleau entry, stock objectives and one stock Live dispatch. Timer, scoring, point objects and player getters are doubles. Neither replay establishes native timing or fit.
