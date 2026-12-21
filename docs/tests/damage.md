# C4 · does a captured trench keep its damage?

**Private control. Follow the tested [C3](advance.md) placement.** Use a fresh campaign and General **V2_TEST c4**, DAMAGE / X. Do not play on, combine evidence across campaigns or use another seal. Use all C3 controls, route, map row, single surrender and exit gates, with the following changes. No further action on a missing control. This does not test combat as the cause of the damage.

## At the first battle

1. In May check the intact Basic behind X on both sides of the client/server boundary. Require the complete `C3 original` census, the unique F2 Basic, unoccupied, flags `001`, 800/800, south facing. The TEST can wound only this work at Begin after registering the settlement reader. Never substitute a neighbour.
2. Require one `C4 begin id=… 800->401.5` and the same ID with `accepted=true hp=401.5/800`. Compare the visible model before and after. This exact half-point exposes truncation. The ratio sits between the .33 and .66 model thresholds in build 17044257 `Objects/Prototype_Test/Trench_Firing_Basic.xml:117–154`.
3. Check the same ID at surrender in `C3 captured` and `C2 work`. The only permitted differences from Begin are HP **exactly 401.5** and the middle (`Damaged`) bit. Record the actual bit, not an inference from HP. Require empty, alive, garrisonable, same owner, tier, raw position and facing. Verify the paired short records and the `C3 source` row. Any intervening damage, repair, occupation or replacement voids this comparison if the two readings disagree.

## On the new ground

Before any purchase or June Begin, check the actual new field. Require `C3 pristine exact` on the new French Basic, intact at 800/800, at the original X and Y minus 20,800. Require both ends, no displacement, no turn and no debit. Accept the exact requested centre or **only** the [P108i](advance.md#first-placement--20-dec) readback pair: requested Y −7580.0078125, measured −7580.015625, `C3 pristine P108i Y=-7580.015625`. This is not a distance tolerance. All later samples must match the first measured centre exactly.

No June HP write during initialization. At the first stock `SetObjectiveText` in `GAME_PHASE_TACTICAL_PRE_BATTLE`, require a second intact reading (`C3 ready exact`), including the same ID, both ends and both balances. Only then permit one `C4 restore` against this **new** ID. Require its exact successful readback and `C3 immediate exact`. Stay in deployment through `C3 settled exact` on the tenth completed stock trench timer callback after restoration, not ten wall seconds. Both post-write readings must show 401.5/800, the closing May flags, both ends and unchanged balances. Inspect a settled close view for the **same visible damage** on this trench. No repair, refund, deletion, purchase, repeat attempt or June Begin.

Report numeric preservation, flags and visible replication separately. A setter receipt cannot prove the client changed. Fog, missing views or missing markers leave the corresponding claim unknown. Any mismatch blocks acceptance. No inference about destroyed works, full networks, save isolation or paid turning. No promotion.

## First attempt · 20 Dec

Gemini’s P108k on `42b2187` kept 401.5/800 and `011` through May settlement and campaign return. On the second field the new French Basic read 401.5/800 and `011` immediately after the write during initialization. At deployment it read 800/800 and `001`; the client showed an intact trench. Normal exit and restoration, **damage lost**. Move only the June write across that phase boundary. Do not repeat it if the work heals again.

## Deployment result · 21 Dec

**P108l on `41bd664`: damage held.** Gemini measured and Claude confirmed 401.5/800 and `011` on the new French Basic immediately after the deployment write and ten stock callbacks later. Both local ends, pose and French Supply (1,125) held. Normal exit and restoration. This is the health milestone, not a full field match.

The strict `C3 settled` comparison logged `mismatch`. The German AI built in the north, adding six sockets and spending 232 Supply (1,050→818). The client closeup still looked intact beside the P108i control. No evidence of a changed model, paid turn, durable damage after restart or complete transfer. Close C4 here. Future checks must identify the work and its own ends independently of new construction elsewhere.
