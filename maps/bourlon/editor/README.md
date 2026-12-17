# Bourlon editor · height and controlled layer readback

## Interface
- [height.steps](height.steps) reopens `V2_BOURLON_01.ted`
  and its SHARED layer, records movement and height views and exports `out.png`.
- Example: `from tools.maps import mapio`; `mapio.recipe('bourlon/height')` returns a
  read-only sparse Job. No version argument. `bourlon/init` uses the shared init steps.
- `mapio.sparse(work, create=True)` prepares the private checkpoint and overlay once;
  `mapio.sparse(work)` verifies them and returns the sorted file digest listing.
- After an authorized run via the [shared launcher](../../README.md), use
  `from tools.maps.fields import survey`; `survey.bank(work, tag)` checks and
  preserves that run against `terrain.check('saddles')`, not the older baseline. `python3 -B -m tools.maps.fields.survey sparse` checks the four views, not heights. `runs` gives two [x,y,bend] fronts per wing in ABXY order; −1 bends west, +1 east.
- `bourlon/noop` saves a disposable copy; `patch` and `swatch` are separate controls.
  `control` reads the sparse Brush background. Run only via the shared launcher, with
  no version argument; see [evidence and limits](../../../docs/tests/bourlon-layer.md).
- **Quarantined**: [north.steps](north.steps) is historical only, unregistered after
  the 240 s alarm during Save. Do not launch or use its output.
- Planned readbacks `traffic` (reuses `control.steps`) and `classes` use pinned
  `patchb` copies, not live or mutable authoring inputs.
- `mapio.evidence(work, tag, step)` checks the trace against the named recipe and snapshots against the last confirmed map title.

## Invariants
- [mapio.py](../../../tools/maps/mapio.py) authenticates the W20 manifest, eight native files
  and four views (grid, movement, vehicle, regions). The overlay omits the preview TGA.
- Require independent files, exact private modes (0700 directories, 0600 inputs), empty
  prefix maps and read-only Data and map mounts for `height`. `author` always uses an independent
  writable `runs/TAG/copy`; full inputs, never backups. Replay of an earlier layer
  requires both SHARED companion pins. Never edit files in place outside the editor.
- Only a clean return with unchanged sparse hashes earns `complete`. Banking also checks
  the steps, driver trace, temperature samples, window titles, images and height transfer.
- Keep SHARED rows `ABCXYZSN` including unused entries. Reject role, attachment or height
  drift in the 30 saved objects. See [reopen recipe](reopens.json), [survey](../../../tools/maps/fields/survey.py),
  [transfer](../../../tools/maps/fields/relief.py) and [isolation tests](../../../tools/maps/tests/test_isolate.py).

## Side effects
- Preparation copies into `work/checkpoint` and `work/sparse`. Execution writes fresh
  `work/runs/TAG` evidence. Banking creates `work/height/{out.png,proof.json}` read-only;
  it does not replace previous evidence or authorize staging, play or a balance claim.
- [Earlier surveys](../../../docs/tests/bourlon-finish.md) are evidence, not launch instructions.
- [Map-format controls](format.md) use disposable copies only.
