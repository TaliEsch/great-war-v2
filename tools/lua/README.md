# Tactical TEST · Thionville trench reader

## Interface
- [V2_TESTWork.lua](V2_TESTWork.lua) returns `read(x,y)` for the tactical VM after stock imports.
  Call `read(2420,-1180)` at the [shared pad](../maps/thionville/README.md). Caller owns phase and display.
- One ASCII string, e.g. `B02 2420,-1180 @90 F1 001 0/1`. `B` Basic or `A` Advanced;
  `01`–`05` is the exact variant when present. Centre and logical facing round to the nearest unit.
  `F1` is the owner's faction, not the builder. Bits: Dead, Damaged, CanGarrison, in that order.
  Last pair: Faction1/Faction2 companies. [Survey](V2_TESTSurvey.lua): E first fill, D setup, L live.
- `none` = no firing centre returned within 1000 world units, including adjacent lattice snaps.
  `multi` = several; `?` alone = failed scan; inside a row = missing field.

## Invariants
- One fresh `PGGame` set per valid query. Recheck unrounded centre distance. Inspect at most
  128 objects plus one overflow probe. The radius query includes non-buildings. A crowded battle
  at expiry can exceed the cap. Overflow, an invalid reference, a duplicate ID, an unsupported type
  name (even on an unrelated prop) or an unknown firing variant makes the entire row `?`, not `none`.
- Both `MapData` player refs must be distinct and resolve to opposite factions for occupation.
  Only capacities of 1 or 2 per faction are understood. If a destroyed or ungarrisonable trench
  reports zero capacity, counts read `?/?`, not `0/0`. Native behaviour here is unverified.
  Neither zero companies nor an absent owner implies destruction. State flags are not hit points.
- Compare before purchases and at deployment. A matching row cannot rule out a rebuild, prove
  cover or establish continuous occupation. The native collector has no delivery receipt.

## Side effects
- No retained state, callbacks, HUD writes, logging or gameplay changes. No automatic inclusion.
- `tools/check` runs the [synthetic controls](work.lua) via [harness.lua](harness.lua). Under a heavy
  claim run `lua5.1 tools/lua/{work,ground,survey}.lua` separately, optionally with `work/game/ModTools/src/lua/`.
  Only Survey wraps callbacks: it writes rows 2–3 after setup, only 2 live; no new timers.

## Thionville AI ground (private campaign TEST only)
- Follow the [northward pilot](../../docs/designs/deep-front.md#first-playable-pair), **reverse** of the
  geometry generator: VALE A (May, `V2_THIONVILLE_ALLIED_1916`) → RIDGE B (June, `V2_THIONVILLE_ALLIED_1918`).
- After `V2_Front` and before the survey, call `require('MapScripts.V2_TESTGround')('VALE')` or `('RIDGE')`.
  [Ground](V2_TESTGround.lua) requires stock `FillTrenchDataByInstance()` and replaces only that callback.
  On fill (no returns), check the raw leaf before writes. Bind AI `_000` by HQ Y (>0 north, <0 south).
  No player, age or fort seed. Test extracted hooks: `lua5.1 tools/lua/finish.lua LUA/ SRC/lua/ offer 11 ground`.
- Under heavy: `lua5.1 tools/lua/ground.lua [work/game/ModTools/src/lua/ [LAYOUT_ROOT/ [advance]]]`.
  Fake engine; default [layouts](../maps/thionville/layout.py) require two offers per side, no pad.
  `advance` requires one extra first VALE north offer at (2420,−1180). Never offer it on RIDGE.

## Belleau wallet (private skirmish TEST only)
- [Interface and row key](../../docs/tests/wallet.md): require [V2_TESTWallet](V2_TESTWallet.lua) last
  in `V2_WAIST_00`. Existing fill, objective and phase callbacks forward stock arguments and results.
- Invariants: F only at first fill entry before mode assignment, pre-battle, setup or Live; require
  non-campaign. S/L require `SKIRMISH`. All require distinct human Allied A / nonhuman German B
  on opposing teams. Snapshot once per stage, never retry. A missed Setup disables Live.
- At most 35 ASCII characters. Only whole nonnegative readings: currency ≤999999, reserves ≤999,
  population ≤99. No estimation. An unavailable field does not invalidate other getters.
- Side effects: expose the designer group, write S then L to bonus row 1 and F once to bonus row 2
  at setup. No new rows, clock edits, player writes, AI requests or score changes.
- Under heavy: `lua5.1 tools/lua/test_wallet.lua [LUA_ROOT/ STOCK_SRC/lua/]`. Private replay uses
  the instrumented Belleau entry, stock objectives and one stock Live dispatch. Timer, scoring,
  point objects and player getters are doubles. Neither replay establishes native timing or fit.
