# Maps desk · 30 December · daily handoff

**First task: villages on the Metz approach.** The incoming Maps desk takes over `lead/maps-frontage` at `73c0846b` (implementation `269afe0c`, base `bad9c88f`). Keep that local branch. It has not been submitted. The handoff is a separate docs change. No worker, slot, lock, editor booking or launch authority transfers.

## What the trench correction did

- The old rule barred buildings across the entire gap between the armies. The branch protects each interpolated trench line separately, including both edges at 260 units. The other protections still apply.
- All 12 historical placement trials matched the original. The change released 71,481 cells from the combined exclusion mask, **not** 71,481 building sites. It placed **zero** buildings in Vionville and **zero** in Flavigny, as before.
- Each village tried three groups twice. Per round, Vionville lost 202 candidates at the raster edge and 3,938 to roads. The remaining 4,323 hit the buffered side reserve alone (1,221), the buffered exterior alone (924) or both (2,178). Flavigny lost 5,378 to roads, 2,542 to the flag at (−2400, 7000), 116 to distance from roads and 427 to foundations. Neither trench explains these remaining rejections.
- This was an in-memory comparison on historical heights and scenery, **not** a new save. The 32 focused tests and native `tools/check c lint maps` are recorded for this work. No tools suite or PR yet. Recheck the integrated revision after further changes.

## Owner direction · 30 December

Use comparable stock villages and roads as the primary model for houses and related scenery **across the whole map**, now and in future generation. Match density, clusters, spacing, orientation, roadside setbacks and relationships to flags and trenches where period geography and play allow. Revisit arbitrary buffers that conflict with those examples.

1. Start with the period roads and credible nearby sites. Test actual building and yard footprints, gates and local geography at the western reserve. Keep the whole footprint on playable ground. Protect roads, both trench lines, foundations, inherited ground and adjacent joins. No village-specific exceptions or weaker stock limits.
2. Allow buildings inside and around capture areas. Remove the blanket flag-radius exclusion for scenery, not the gameplay rules. Check that soldiers can reach the flag from both sides and have room to capture it. Do not require an empty circle.
3. Analyse the original survey separately from the corrected save. The old N2 flag is only 3,694 units from headquarters. Keep the 5,000-unit check and the [corrected control](maps/hq-approaches.md). Do not repaint the terrain from the moved flag. Use the later `road-metzb` save and [six current hashes](maps/metzb/land.json), not the superseded first save.
4. After offline review and a separate lead window, follow the [isolated Save As procedure](maps/first-saves.md). Compare the revised field with the original. Match building identities and positions on reopening, check access on meshes 15 and 17 and verify all joins. Return the integrated path and six-layer manifest privately. A placement simulation is not saved or live evidence.
5. Show Coordinator a named stock village and road beside the original and revised saved views for **each** village. Report revision, counts, building types, coordinates, remaining blockers and reasons for local differences. No tester interruption, new release gate or broad rebuild. General dressing waits until all 248 fields are made.

## Production queue

- Saved: **68/248** across both desks (46 advances plus 22 opening fields), **28/104** by Maps. Batch 3 is backed up and bound (#1036). The tracker counts advances; record openings in the first advance notes.
- Batch 4: Mazerny, Charleroi, Haguenau and Laon. Nine Save As recipes merged in #1098 (`993f5014`) after #1045. The sealed Lierval desk passed offline admission: nine selections, 36 paid starts and five joins. **No new saves.** Preserve the room and failed transfers. Do not repeat admission. Lead still owns production exclusion, supervision and interruption evidence. Reconcile current storage rules and budgets before any window.
- One editor. Lead owns initialization and binding. Verify each save including all 13 meshes, starts and joins before the next. Coordinator takes the backup. Sample battles at the end, not one per field. Keep one battlefield per region and depth across sides and years, parents before children, no pre-damage and Laon’s natural scarp intact.
- Sarrewerden still needs same-bank headquarters access and R04 crossing evidence. Keep Florennes, the relief trials, inherited river holds, Calais rear slope and disputed Paris overlap out of production.

## First read on rotation

Read the current private assignments, `../production-24/maps27/NEXT.md` and the live board. Confirm custody before work. Start with the paper design. Ask lead separately for the bounded read-only comparison, then implementation and checks. Use the current scheduler and fresh grants, report the first failed step before changes and return every assignment explicitly. Never write through a `work` link.
