# C2 · first Thionville firing-trench report

**Private control only.** Can the campaign receive one complete list of firing trenches from before the engine prunes its cache? [P107e/f](token.md#result--20-dec) proved short-row storage, not the timing or contents of this report. P108a classified the return as a manual load. P108b distinguished the two paths, not trench data. Check stale stock copies separately in [C1](revisit.md).

## One battle, one record

Require a fresh Allied 1916 campaign and independent evidence of the [19 → 32 order](E100.md), both command trenches and the 1916 Allied leaf, region 32, zero previous battles, age 17. The same leaf serves other fronts. Depth 1 is the controlled opening, **not** inferred from date or visit count.

- Keep both sides. A row is `local ID|variant|side|flags|occupied|X|Y|facing|HP|max HP`. `B` is Basic, `A` Advanced, with optional variant 01–05. `F1`/`F2` are current factions. Flags are Dead, Damaged, CanGarrison in that order. Positions are logical centres, not render coordinates. Decimals must round-trip without rounding to HUD precision. IDs are evidence for this battle, never reusable handles.
- The transient packet starts with `C2:ticket:instance:region:depth:age:previous:count:bytes:check` and LF. Each row ends with LF. Bytes and rolling check cover the body including those terminators. The check catches accidental edits; it does not identify the battle. Require the exact ticket from the campaign and a confirmed, single-use battle return. Do not import on manual load.
- [Carry](../../mod/Data/luaversions/current/lua/V2/Mechanics/carry.lua) re-encodes before acceptance. Require 1–128 records of at most 127 bytes each and at most 16 KiB including framing. Never skip an invalid work, infer zero from failed observation or truncate to fit. Duplicate IDs or centres, holes, unsupported variants, invalid health, outside positions, excess fields or a second report cannot replace a valid field.
- Only decoded short rows and the field identity/count reach Store via Core. No joined string in a save. Run `tools/lua/front.lua` under the heavy scheduler for synthetic first-field, corruption, wrong-return and reload checks. That replay does not serialize a game save.

## Private kit and readings

`python3 -B -m tools.finish --TEST carry` seals **General V2_TEST carry**, FIRST / REPORT. No live release here. The archive reuses [E62](E62.md)’s TEST surrender offer at stock ×11, not [E72](E72.md)’s ownership edit. Only the A entry attaches the census. Use one fresh Allied Trainee May, one manual 19 → 32 Engage and the regular infantry placement from E62. Never stage another battle. Require explicit German offer, acceptance, stock sweep, debrief, 4→3 with no flip, healthy controls and full logs through the return. Separate approval for the exact private save and restart control.

1. `C2 pending R32_…` on fresh campaign. The tag identifies this first campaign VM only, not a persistent battle ID. Clear transient state first. At Begin require `C2 armed` with the same ticket. `Finish` checks mode, first engagement, roles, leaf and region. The ordered route must also be proved from the game; the leaf alone is ambiguous.
2. Before pruning, require exactly one `C2 field` header and `C2 work i ...` for **each** row. Require both [command centres](E100.md) in that scan. Unknown health, occupancy, facing, state flags, identity or faction invalidates the report. The offer proceeds even when measurement fails.
3. Only an affirmative, consumed, then cleared battle-return signal permits import. Match `C2 return` header and indexed rows byte for byte. On a separate full restart, `C2 load` must reproduce those rows, never a second import. A manual pre-battle load must say `C2 load empty` and never apply a pending packet. No `failed` marker, missing index, late-only count or mixed run may pass.

## What would count

Compare the pre-pruning report with the server's actual list by type, side and unrounded location, not the total after removals. [E62](E62.md) counted 95 firing trenches among 138 works. [E72](E72.md) found that a Basic could already have changed sides. Neither is an expected count or owner for a new run. Require the same records at campaign return and independently after save/reload before claiming durability.

The reader requests no placement, ownership change, repair, reversal or supply charge. No claim about communications, wire, connections, craters or destroyed works absent from the live set. Current side alone cannot distinguish captured German trenches from attacker digs. Only separately confirmed defender works in [Strip C](../designs/deep-front.md) may cross.

## First battle report · 20 Dec

Gemini ran the sealed control at `14b33b3`. Claude independently confirmed **P108d → P108f**. A May Great Victory (4→3) returned 96 firing trenches from the pre-pruning list, 24 occupied. All 96 records matched at return and after a full game restart. All showed 800/800 health. P108c did not exit cleanly and P108e stopped before the load. Neither contributes evidence.

This checks storage, not which works belonged to the old defender before capture. It does not test a damaged or destroyed trench, a different save, a joint, placement or a change of depth.
