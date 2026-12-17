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
  128 objects plus one overflow probe. Reject invalid references, repeated IDs and unknown firing types.
- Both `MapData` player refs must be distinct and resolve to opposite factions for occupation.
  Neither zero companies nor an absent owner implies destruction. State flags are not hit points.
- Compare before purchases and at deployment. A matching row cannot rule out a rebuild, prove
  cover or establish continuous occupation. The native collector has no delivery receipt.

## Side effects
- No retained state, callbacks, HUD writes, logging or gameplay changes. No automatic inclusion.
- From the root under a heavy claim run `lua5.1 tools/lua/work.lua` for [synthetic controls](work.lua)
  via [harness.lua](harness.lua). Optional argument `work/game/ModTools/src/lua/` uses the stock
  restricted environment with the same fake getters. Neither replay launches the game.
