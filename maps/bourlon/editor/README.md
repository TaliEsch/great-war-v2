# Bourlon editor · sparse height readback

## Interface
- [height.steps](height.steps) is the only local recipe. It reopens `V2_BOURLON_01.ted`
  and its SHARED layer, records movement and height views and exports `out.png`.
- Example: `from tools.twwf import mapio`; `mapio.recipe('bourlon/height')` returns a
  read-only sparse Job. No version argument. `bourlon/init` uses the shared init steps.
- `mapio.sparse(work, create=True)` prepares the private checkpoint and overlay once;
  `mapio.sparse(work)` verifies them and returns the sorted file digest listing.
- After an authorized run via the [shared launcher](../../README.md), use
  `from tools.fields import bourlon_sparse`; `bourlon_sparse.bank(work, tag)` checks and
  preserves that run against `terrain.check('saddles')`, not the older baseline.

## Invariants
- [mapio.py](../../../tools/twwf/mapio.py) authenticates the W20 manifest, eight native files
  and four views (grid, movement, vehicle, regions). The overlay omits the preview TGA.
- Require independent files, exact private modes (0700 directories, 0600 inputs), empty
  prefix maps and read-only Data and map mounts for `height`. No editing recipe here.
- Only a clean return with unchanged sparse hashes earns `complete`. Banking also checks
  the steps, driver trace, temperature samples, window titles, images and height transfer.
- Keep SHARED rows `ABCXYZSN` including unused entries. Reject role, attachment or height
  drift in the 30 saved objects. See [field binding](../../../tools/fields/bourlon_sparse.py),
  [transfer](../../../tools/fields/relief.py) and [isolation tests](../../../tools/twwf/tests/test_isolate.py).

## Side effects
- Preparation copies into `work/checkpoint` and `work/sparse`. Execution writes fresh
  `work/runs/TAG` evidence. Banking creates `work/height/{out.png,proof.json}` read-only;
  it does not replace previous evidence or authorize staging, play or a balance claim.
- [Earlier surveys](../../../docs/tests/bourlon-finish.md) are evidence, not launch instructions.
