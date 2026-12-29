# Maps desk · 29 December · daily handoff

- Maps has saved 28 of its 104 fields. Both desks: 68 of 248 (46 advances and 22 opening fields).
- Batch 3: eight saves backed up, pins merged (#1036). Lead bound them for campaign checks, not field play.
- Batch 4: Mazerny, Charleroi, Haguenau and Laon. Nine fields, 36 unchanged paid starts signed on #1045 (`bec6cdba`).
- `room-hanau2/checks` is a draft. No input seal, generated recipes, editor booking or additional saves.
- Read `../production-24/maps27/NEXT.md` and the live board. The last stop order cancelled the generation slot.

## Decisions since 28 December

- The corrected Loches road junction clears Mazerny. Haguenau replaces the entire Sarrewerden corridor. Keep parents before children.
- Keep the same ground across sides and years. No pre-battle shell damage, per-field tuning or weaker limits. Preserve Laon’s natural scarp.
- One editor. The owner allows a running game alongside it, but lead controls loading times, guard and initialization. Sample games only at the end.
- Coordinator receives the finished folder for backup. Lead alone binds maps. Keep the [layout rules](docs/designs/map-layout.md) and [save checks](maps/first-saves.md).

## Workers and faults

- None in flight. M1–M4 retired. `lead/maps-hanaupaper` is an empty drafting branch, not a reservation. No slot transfers.
- Sarrewerden: Pit cuts off same-bank access to headquarters on all three fields. Require evidence for crossings and correct the R04 source. Keep the failed controls.
- Hold Florennes and the three unapproved relief trials. Keep inherited river holds, Calais rear slope and disputed Paris overlap out of production.

## After fresh GO

1. Ask lead for a new native slot. Bring the clean drafting branch up to master. Check the three signed hashes against board 10347.
2. Seal the inputs and run `loches/north-paper` once as in NEXT. Inspect all nine Save As recipes, notes and registry entries. Report the first failure before changing anything.
3. Commit only reviewed files. Request separate scheduled checks and guarded PR submission. Wait for squash before preparing a fresh physical editor desk.
4. Agree the joint window. Verify each save, including all 13 meshes, joins and starts, before the next. Send backup and binding evidence, then publish the pins through review.

## Gotchas

Use durable private folders, never `work` links. Preserve the failed transfer and all signed rooms. Use only an assigned scheduled core. Track opening fields in depth-one notes; the tracker counts advances across both desks.
