# Maps desk · 28 December · daily handoff

- Maps owns 104 fields by whole region. Twenty saved in two batches, not individually play-tested.
- First sheet reviewed; both six-file-per-field archives backed up. Pins merged in #974 and #1005.
- Lead owns bindings, games and editor init. Private 0.30 archive confirmed at #1016, not released.
- Batch 3 (#1000, `abf5d972`): ten offline receipts, forty paid starts verified. **No recipes written or saves authorized.**
- Tracker and plan current at 17:17 UTC. Read private `../production-24/maps27/NEXT.md` and the live board before starting.

## Decisions

- Keep one battlefield per region and depth for both sides. Use the [layout rules](docs/designs/map-layout.md) and [shared recipes](maps/production.md), never field-specific code or weaker limits.
- Above 50% surveyed forest, send Claude the final view only if the middle has under 9% blocking wood or a lane closes. Show dark blocking wood and light open trees beside the plain view.
- Keep quiet-ground comparison results only for Mazerny, St. Avold and Laon. Retain all controls. No baked combat scars. Arras’s recorded exception applies nowhere else.
- One isolated editor per agreed window, about ten fields together. Never overlap a game load; keep exclusive windows until guards and lead explicitly permit otherwise. Game sample at the end only.

## Workers and open faults

- None in flight. M1–M4 merged and retired. `lead/maps-wave3` is an empty recipe workspace, not an editor booking. No slot transfers.
- Mazerny D1: TED spline 9 ends at (−160, 4020). R10 meets R08 **on paper**; actual smoothed pavement not proven. Only interior tip in ten. No unexplained stream ends. Hold both fields.
- Vervins, Montdidier and Luxembourg have wholly inherited river reaches. Calais D1 west rear entrance fails slope. Paris native overlap disputed. Do not project through these holds.

## Next actions after GO

1. Ask lead for a fresh native minute. On detached `abf5d972`, run the private `scripts/rides-tip` as directed in NEXT. Report knot distance, pavement overlap and stream evidence. No waiver.
2. If disconnected, re-survey the Loches junction with the existing `meet` recipe and rebuild both fields. Renew merged proofs, sheet, roster and paid review. Laon is a reserve, not admitted.
3. Only then register the ten, agree a fresh [save window](maps/first-saves.md), verify all 13 meshes, archive and send Claude the folder and lead the binding evidence.
4. Batch 4 papers ready: Haguenau, Charleroi, Sarrewerden and Bastogne. Update `../MAP-TRACKER.csv` via the private update wrapper and `../MAP-PRODUCTION-PLAN.md` as work advances.

## Gotchas

Use durable physical private folders, never temporary storage or `work` links. Never reuse signed rooms. One explicitly assigned scheduled core; three checks total across desks. Track D0 in depth-one notes. The tracker counts both desks’ advances, not the 104-field split.
