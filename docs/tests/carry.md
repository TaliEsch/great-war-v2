# C2 · first Thionville firing-trench report

**Offline only.** Can the campaign receive one complete list of firing trenches from before the engine prunes its cache? [P107e/f](token.md#result--20-dec) proved short-row storage, not the timing or contents of this report. P108a classified the return as a manual load. Wait for the corrected baseline. Test stale stock copies on a deeper field separately (C1).

## One battle, one record

Require a fresh Allied 1916 campaign and independent evidence of the [19 → 32 order](E100.md), both command trenches and the 1916 Allied leaf, region 32, zero previous battles, age 17. The same leaf serves other fronts. Depth 1 is the controlled opening, **not** inferred from date or visit count.

- Keep both sides. A row is `local ID|variant|side|flags|occupied|X|Y|facing|HP|max HP`. `B` is Basic, `A` Advanced, with optional variant 01–05. `F1`/`F2` are current factions. Flags are Dead, Damaged, CanGarrison in that order. Positions are logical centres, not render coordinates. Decimals must round-trip without rounding to HUD precision. IDs are evidence for this battle, never reusable handles.
- The transient packet starts with `C2:ticket:instance:region:depth:age:previous:count:bytes:check` and LF. Each row ends with LF. Bytes and rolling check cover the body including those terminators. The check catches accidental edits; it does not identify the battle. Require the exact ticket from the campaign and a confirmed, single-use battle return. Do not import on manual load.
- [Carry](../../mod/Data/luaversions/current/lua/V2/Mechanics/carry.lua) re-encodes before acceptance. Require 1–128 records of at most 127 bytes each and at most 16 KiB including framing. Never skip an invalid work, infer zero from failed observation or truncate to fit. Duplicate IDs or centres, holes, unsupported variants, invalid health, outside positions, excess fields or a second report cannot replace a valid field.
- Only decoded short rows and the field identity/count reach Store via Core. No joined string in a save. Run `tools/lua/front.lua` under the heavy scheduler for synthetic first-field, corruption, wrong-return and reload checks. That replay does not serialize a game save.

## What would count

Compare the pre-pruning report with the server's actual list by type, side and unrounded location, not the total after removals. [E62](E62.md) counted 95 firing trenches among 138 works. [E72](E72.md) found that a Basic could already have changed sides. Neither is an expected count or owner for a new run. Require the same records at campaign return and independently after save/reload before claiming durability.

No placement, ownership change, repair, reversal or supply charge. No claim about communications, wire, connections, craters or destroyed works absent from the live set. Current side alone cannot distinguish captured German trenches from attacker digs. Only separately confirmed defender works in [Strip C](../designs/deep-front.md) may cross.
