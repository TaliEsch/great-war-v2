# Belleau editor · original, duplicate and sealed views

## Interface
- Use the [shared registry and launcher](../../README.md) for `V2_WAIST_00` only.
  Example: `from tools.maps import mapio`; `mapio.recipe('belleau/south', 'sealed')`
  returns a read-only Job for the edited copy. Omit the version to inspect the original.
- `grid` opens ALLIED_CTRL. `finalcheck` and `heightcheck` open SHARED for movement,
  regions and height export. `close`, `corners`, `detail`, `scout`, `south` and `stripe` inspect views.
- [extend.steps](extend.steps) is the sole duplicate edit. `mapio.sealed(work, create=True)`
  checks the saved result and creates a separate set mounted read-only for later comparisons.
- Evidence only (not launchable): `create`, `generate`, `reopen`, `tint`, `control`, `first`,
  `second`, `zone`, `claims`, `north`, `east`, `homes`, `far`.
  `belleau/init` uses the shared init steps with Belleau's handoff policy.

- `python3 -B -m tools.maps.fields.survey sealed` checks both [reopens](reopens.json), including relief. `commands` uses saved S/N starts; `peak` is the UI reading and `elevations` pins RGB sample bytes, not PNG metadata. `runs` lists two [x,y,bend] fronts per wing in ABXY order; −1 bends west, +1 east. `targets` gives ordered W9 boxes, Brush contexts, independently measured colour chips and nearest inner claims.

## Invariants
- [Intake](../../../tools/maps/waist_finish/intake.py) checks the pinned W19 manifest, preview and
  seven map files. Keep the original field immutable and the prefix's map folder empty.
- Use tag `extend` for the edit; no version argument. Only the independent map copy is writable.
  The driver checks the calibrated view before the rectangle and the seal pixels before saving.
- Only the pinned SHARED CPD/GPD may differ. Reject any other changed input or unexpected
  sealed member. A failed run is not a substitute for a validated seal and fresh reopen.
- See [pixel controls](../../../tools/maps/tests/test_reopen.py) and [bind tests](../../../tools/maps/tests/test_isolate.py).

## Side effects
- Resolving a Job only reads data. Execution records the source, steps, console and frames
  under `work/runs/TAG`; height export writes `out.png` there, not into the map set.
- The edit writes `runs/extend/copy` under `work`; sealing creates `work/sealed` separately.
  [Reopen comparisons](../../../tools/maps/waist_finish/reopen.py) measure changes, not unit passage.
  The survey checks both class labels, the frame count and the south window. No staging or play claim.
  See [Waist evidence](../../../docs/tests/waist-finish.md) for the original experiment.
