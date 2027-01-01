# Maps desk · 31 December 2026

**75 of 248 battlefields saved**, not 75 regions tested. The tracker counts 50 advances; another 25 openings are recorded in the first advance notes. Maps owns 104 fields: 35 saved, two approved for the editor, six more built and signed offline, 16 on paper and 45 held. No final game sample yet.

## What survived review

- Batch 3 is backed up and bound (#1036). Batch 4 layouts (#1045, `bec6cdba`) and nine Save As recipes (#1098, `993f5014`) merged. The lead signed all 36 starts. Keep the approved inputs; do not regenerate them for scenery.
- **Four new saves:** Charleroi D0 and D1, Mazerny D0 and D1. The accepted two-depth runs have six layers per field, visual reviews, navigation checks and matching joins. D1 Charleroi used the accepted D0, not an intermediate save. Private manifest prefixes: `2fb68754`, `9b719756`, `f1b31514` (both Mazerny fields).
- **Haguenau D0–D2:** 18 final layers and nine editor files checked against a restored backup. **Laon D0–D1:** a process check interrupted the first save. No credit or reuse of partial files. Keep Laon’s natural scarp and the routes around it.
- Pontoise, Formerie and Langres each passed offline at both depths. Keep the signed starts and 247 inherited rows including the skirt. These are sparse approaches, not village centres. Feuquières has a bare junction at the rear edge: no protected plot fit. Charmes stands back from the road; the lake is not a ford.

## Corrections and open faults

- Metz D1: separating the two trench buffers alone placed **no** buildings. With whole footprints, actual access and signed starts, the in-memory revision found one House04 at Vionville and one west of Flavigny. The closer Flavigny plot conflicts with a paid start. Neither an intact pair nor a second building fit. The western house reads as an outlying farm.
- Compare both villages with road 118 in `FAR_20X25_MAP_04_1916` (341/388) and the isolated house on road 1 in `FAR_20X22_MAP_05_1916` (487). Apply that comparison across generation. Preserve roads, foundations, trenches, capture access and joins. Use the [corrected control](maps/hq-approaches.md) and [six current pins](maps/metzb/land.json), not the old N2 survey or a terrain repaint. No revised save or play claim.
- **Eight D1 registrations, 1 January:** [Five numerical misses, eight quiet joins](PROGRESS.md). Approval for appearance only, not visibility in play. Follow the [worked-ground recipe](maps/production.md#worked-ground-at-a-join). Save and verify each opening field before using it for the second.
- **Nine D0 registrations, 1 January:** Eight on [independent visual review despite numerical failures](PROGRESS.md). Below the former 0.510 floor: Homburg (0.479), Bastogne (0.508), Birkenfeld (0.486), La Roche (0.482) and Saarbrücken (0.474). Ingelheim D0 passed numerically. No new saves.
- **1 January:** Follow the [stock comparison](maps/ground-review.md#stock-comparison--1-january) for all style warnings. Keep the earlier results and shared recipes. No field is registered by this decision.
- **31 December (historical):** Homburg and Montreuil failed relief. Keep the original failures. Under the [31 December slope rule](maps/ground-review.md#slope-comparison--31-december), Montreuil D0 (0.531) needs a named visual review. D1 still fails the hard ring (0.236 against 0.21 maximum). Homburg still lacks flat ground. Fix shared recipes, never tune a field or move another limit. Other holds include inherited rivers, disputed road crossings, Calais rear slope and Paris overlap.

## Custody and publication

- Maps owns whole assigned regions, shared map tools, tracker and production plan. Lead owns campaign bindings, both editor roles and game runs. Coordinator reviews sheets and backs up assets. No claims, workers, launches, bookings or approvals transfer. Preserve failed evidence and the rejected archive intact.
- Local only: preserve `lead/maps-frontage` `73c0846b`, `lead/maps-storage` `9d084ff7`, `lead/maps-streets` `5ca2b017` and combined `lead/maps-live-ssd` `7fcaa2bb`. The editor uses a separate checkout at `9d084ff7`; dry production requires `7fcaa2bb`, not the handoff checkout. Focused checks and production receipts do not replace full author checks.
- Also local only: regional road branches and `lead/maps-<region>-registration` for Pontoise `3df662d5`, Formerie `bec3a0e4` and Langres `2b770bc4`. No open Maps implementation PR. This handoff alone goes for documentation review from `ebd0c0ce`; no asset or binding changes.

## Next actions

1. Confirm custody against the private assignments, production plan, desk notes and board. Check current capacity. Sandboxed map editors can run alongside games, checks and each other, limited by heat, memory and disk. The lead books and operates both W4 roles. No assumed cleanup credit. Do not delay testers.
2. Save Laon D0 then D1. The other seven fields stand. Check each reopened field, all 13 meshes, starts, exits and joins. Count only fully released saves. After all nine and a separate verified 54-file backup, submit the nine pin files and nine readme updates. Lead binds after merge.
3. Arrange separate native, tools and guarded submission windows for the local source branches. Recheck the exact integrated tips. Start the next untouched dry chain at Sarrenbrucken only after release and a fresh read of the current [layout rules](docs/designs/map-layout.md).
4. In a separate Metz window, reopen D1 and D2. Compare original and revised views beside named stock for each village, report counts and locations, and verify meshes 15 and 17, paid offers and joins. Keep game testing to the final sample.
