# St Quentin editor · portal and Bellicourt recipes

## Interface
- Use the [shared registry and launcher](../../README.md). Example: `from tools.maps import mapio`;
  `mapio.recipe('quentin/crossground', 'visual')` returns a read-only Job for the painted copy.
- `init` checks readiness in a fresh private prefix. `create`, `generate`, `reopen` operate
  on `V2_QC_PORTAL` (BASE then SHARED). These are not a Bellicourt field generator.
- Field recipes use `V2_BELLICOURT_00`. `control` saves CENTRAL_CTRL; `first` through
  `homes` work towards SHARED. `crossing` instead saves ALLIED_CTRL from SWNE.
- `crosscheck`, `crossground`, `crossheight` inspect grid, movement/regions and height.
  `dress` imports Harvest; `artcheck` exports colour for [comparison](../../../tools/maps/studio/scenery.py).

## Invariants
- [mapio.py](../../../tools/maps/mapio.py) selects by policy, not by filename alone. Portal
  creation refuses an existing portal; field mode also requires the portal SHARED set.
  Supply complete SOB/CPD/GPD input layers and fresh Save As names.
- Inspection recipes (`artcheck`, `forest`, `seasons`, `triangle`, `vertex`) require version
  `visual`. The three crossing checks accept that version with adjusted dialog timing.
- Mode `visual` is **not** read-only by default. `dress` takes no version and requires the
  pinned terrain and Harvest hashes. `pocket` and `forest` modes use read-only map copies;
  only `pocket` allows the calibrated seam. `woodcheck` and `woodpair` use forest mode.
- See [policy tests](../../../tools/maps/tests/test_isolate.py) and [layers](../../../tools/maps/studio/test_layers.py).

## Side effects
- Execution writes `runs/TAG` traces, frames and requested exports under the selected root:
  `work` for init/portal/field, `work/lead-editor` for crossing/visual/forest/pocket.
- Writable recipes can save terrain or native layers in the private prefix or visual copy.
  A snapshot alone does not establish persistence. See [landscape evidence](../../../docs/tests/bellicourt-landscape.md)
  and [export checks](../../../docs/tests/bellicourt-exports.md); no game activation here.
