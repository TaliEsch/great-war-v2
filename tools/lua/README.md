# Tactical TEST · Thionville trench reader

## Interface
- [V2_TESTWork.lua](V2_TESTWork.lua) returns `read(x,y)` for the tactical VM after stock imports.
  Call `read(2420,-1180)` at the [shared pad](../../maps/thionville/README.md). Caller owns phase and display.
- One ASCII string, e.g. `B02 2420,-1180 @90 F1 001 0/1`. `B` Basic or `A` Advanced;
  `01`–`05` is the exact variant when present. Centre and logical facing round to the nearest unit.
  `F1` is the owner's faction, not the builder. Bits: Dead, Damaged, CanGarrison, in that order.
  The last pair counts companies for Faction1/Faction2, regardless of side order, owner or team.
- `none` = no firing centre returned within 1000 world units, including adjacent lattice snaps.
  `multi` = several; never pick the nearest. `?` alone = failed scan; inside a row = missing field.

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
  claim run `lua5.1 tools/lua/work.lua` alone. Optional argument `work/game/ModTools/src/lua/` uses the stock
  restricted environment with the same fake getters. Neither replay launches the game.

## Thionville AI ground (private campaign TEST only)
- After `V2_Front` and before the survey, call `require('MapScripts.V2_TESTGround')('VALE')`
  (A, 1916) or `('RIDGE')` (B, 1918). [Ground](V2_TESTGround.lua) replaces `FillTrenchDataByInstance()` only (no returns).
- At entry both players are known. Keep the raw leaf and bind [AI offers](../../maps/thionville/layout.py)
  `_000` only. Stock selects by absolute HQ Y: German >0 north, Allied <0 south. No fort call, player template
  or age seed. This neither requests nor certifies native restoration. No automatic packaging.
- Under heavy run `lua5.1 tools/lua/ground.lua [work/game/ModTools/src/lua/ [LAYOUT_ROOT/]]`.
  Optional private replay uses fake engine calls; the second argument loads generated `TrenchTemplates/`.
