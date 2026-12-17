# Bourlon editor · height and controlled layer readback

## Interface
- [height.steps](height.steps) reopens `V2_BOURLON_01.ted`
  and its SHARED layer, records movement and height views and exports `out.png`.
- Example: `from tools.maps import mapio`; `mapio.recipe('bourlon/height')` returns a
  read-only sparse Job. No version argument. `bourlon/init` uses the shared init steps.
- `mapio.sparse(work, create=True)` prepares the private checkpoint and overlay once;
  `mapio.sparse(work)` verifies them and returns the sorted file digest listing.
- After an authorized run via the [shared launcher](../../README.md), use
  `from tools.maps.fields import bourlon_sparse`; `bourlon_sparse.bank(work, tag)` checks and
  preserves that run against `terrain.check('saddles')`, not the older baseline.
- `bourlon/noop` saves a disposable copy; `patch` and `swatch` are separate controls.
  `control` reads the sparse Brush background. Run only via the shared launcher, with
  no version argument; see [evidence and limits](../../../docs/tests/bourlon-layer.md).
- **Quarantined**: [north.steps](north.steps) is historical only, unregistered after
  the 240 s alarm during Save. Do not launch or use its output.
- Planned readbacks `traffic` (reuses `control.steps`) and `classes` use pinned
  `patchb` copies, not live or mutable authoring inputs.
- `mapio.evidence(work, tag, step)` checks the trace against the named recipe.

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
  drift in the 30 saved objects. See [field binding](../../../tools/maps/fields/bourlon_sparse.py),
  [transfer](../../../tools/maps/fields/relief.py) and [isolation tests](../../../tools/maps/tests/test_isolate.py).

## Side effects
- Preparation copies into `work/checkpoint` and `work/sparse`. Execution writes fresh
  `work/runs/TAG` evidence. Banking creates `work/height/{out.png,proof.json}` read-only;
  it does not replace previous evidence or authorize staging, play or a balance claim.
- [Earlier surveys](../../../docs/tests/bourlon-finish.md) are evidence, not launch instructions.

## W72 · movement class control (not a new Bourlon field)
- After [private runtime setup and marker verification](../../sample/README.md), same empty Documents maps:
  `python3 -B -c 'from tools.maps import mapio; mapio.sparse(mapio.ROOT / "work", create=True)'` with umask 077.
- Under heavy, run `tools/maps/studio/launch reserve-control bourlon/still` then `tools/maps/studio/launch reserve-edit bourlon/spawn`.
  Independent `author` copies: select the same reserve swatch; only the second sends the W26 rectangle.
  Check `selected`, `back`, `complete` and each receipt. Compare all files including GPD with
  `python3 -B -m tools.maps.mapformat inventory work/runs/reserve-{control,edit}/copy`.
  No default generation. A dark-blue preview alone cannot identify a stored bit or prove reinforcements.
