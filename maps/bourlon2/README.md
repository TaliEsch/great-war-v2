# Bourlon · layout variants and route experiments

## Interface
- [options.json](options.json) overlays [baseline geometry](../bourlon/README.md).
  [scenarios.json](scenarios.json) defines seats, reserve origins, named cases and a holdout.
  [tools.maps.bourlon2.terrain](../../tools/maps/bourlon2/terrain.py) loads both at import.
- Example: `from tools.maps.bourlon2 import terrain as t, control`;
  `t.plan('saddles')` returns a copy; `t.check('saddles')` returns placements and relief stats.
- `t.surface('saddles', t.CASES['plain'])` gives a cost raster; `control.scenario(case)`
  maps exits and reserves to a [tools.twwf.sim.Scenario](../../tools/twwf/sim.py).
- [control.py](../../tools/maps/bourlon2/control.py) as `python3 -B -m tools.maps.bourlon2.control TAG`
  compares all variants on named cases. Append variant names to run **only** the holdout.

## Invariants
- `lane` drops the west plug and retains `_00`. `saddles` drops both plugs for `_01`;
  `rides` also reshapes stands and changes lateral exit Y coordinates. Never edit `D` in place.
- Preserve ordered seats Allied AB, Central XY. `fixed` removes side exits; `short` removes
  e1 and e4. Otherwise a lost claim switches its attached exit, not all origins.
- Zero cost marks a block; factors 1–9 weight woods. Labels 10–13 mark terminal pads,
  not through routes. `porous` removes hard plug blocking, not the village buffer.
- Reject invalid cases, changed roles and blocked starts; only the holdout permits unavailable
  reserves. [Tests](../../tools/maps/bourlon2/test_field.py) cover g26, corners, pads and transfers.

## Side effects
- The JSON writes nothing. Under a heavy claim, comparison compiles a temporary grid solver
  and writes mesh and 40/80-unit grid results and checksums under `tools/maps/bourlon2/.private/TAG`.
  Require an owned physical 0700 parent and a new tag. [build.py](../../tools/maps/bourlon2/build.py)
  separately writes a Saddles source kit, not native terrain or installed content. Its input list
  includes the [relief recipe](../cambrai/relief.json), generator, sample spacing and raster dimensions.
- See [research](../../docs/research/bourlon2.md) and [experiment limits](../../docs/tests/bourlon2.md).
  Model costs are neither observed travel times nor win rates.
