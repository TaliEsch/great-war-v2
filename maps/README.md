# Field inputs and editor registry

## Interface
- Apply the [eleven flag moves](hq-approaches.md) to older survey inputs before using them as the current control positions.
- [editor.json](editor.json) is read at import by [tools.maps.mapio](../tools/maps/mapio.py). `configuration(doc)` checks the registry and returns it as `MODEL`.
- Example from the repo root: `from tools.maps import mapio, drive`; `job = mapio.recipe('bourlon/height')`; `drive.validate(job.steps, job.mode)` returns action lines.
- `recipe(name, version=None)` returns a Job with field, mode, steps, options and version. Use `field/step`; the legacy `tools/editor/STEP.steps` spelling aliases `quentin/STEP`. Version selects an allowed overlay, not a map revision. `author` writes only a new sparse duplicate. Optional `layer` pins an earlier run tag and its SHARED CPD/GPD byte counts and digests; use `sparse` for the matching read-only reopen.
- [Thionville](thionville/README.md) records exact tags, portal transport, both layer saves and readback.
- [Bezonvaux](bezonvaux/README.md) (`bezonvaux/save`) is the archived skirmish. [Meuse](meuse/README.md)
  (`meuse/save`) is its campaign advance. [Ornes](ornes/README.md) (`ornes/save`) is the next field.
  Each uses one SHARED Save As in its own lead-only crossing prefix.
- [Belleau](belleau/README.md) and [St Quentin](quentin/README.md) own separate designs.
  [Cambrai relief](cambrai/README.md) combines with the [Bourlon baseline](bourlon/README.md)
  to model [variants](bourlon2/README.md). A design is not a native field or a registration.
- [First saves](first-saves.md): the first fourteen fields, ten still current.
- [River fields](ridge-saves.md): four replacements and nine more western fields, each with its own six-layer pins.
- [Wooded approaches](grove-saves.md): ten saved fields including the Loos spoil banks, plus five separate corrections.
- [Kemmelberg and Longwy](crest-saves.md): five fields across two ridges, with three inherited strips.
- [Played land](played-land.md): campaign input pins and trench checks for the detailed Bezonvaux and Ornes layers.

## Invariants
- Default calibration is 27320 × 33520 (not the 29800 × 33520 Bezonvaux world). [screen.py](../tools/maps/screen.py) uses calibrated panel crops,
  camera, palette and stroke controls; the display is 1600 × 1050 or 1600 × 1600 (`tall` first).
- Keep `files`, sector labels, handoff rows, modes and pins in sync with reviewed inputs.
  Only registry entries authorize actions; `recipe_path` can also read historical evidence.
  A pinned sparse reopen can set `steps` to an unlayered sparse control in the same field
  with the same SHA256. No paths, chained aliases or height-export aliases.
- Unknown recipes, incompatible overlays and changed step hashes fail before execution.
  Validate the entire action list, including its single final `end`, before starting the editor.
- Change the affected contract with any interface or behaviour change. See [architecture](../ARCHITECTURE.md)
  and [recipe and isolation controls](../tools/maps/tests/test_isolate.py).

## Side effects
- Registry lookup reads local data; it neither prepares a prefix nor executes a step.
- Only assigned editor work uses `tools/maps/studio/launch TAG field/step [version]` under a heavy claim.
  The wrapper takes the editor slot; use an independent private prefix and read-only game Data.
  Host preflight can stop an active `llama.service`; resolving a recipe never calls it.
- Require valid positive readings throughout; stop on Tctl ≥95°C immediately or ≥92°C continuously for 10 seconds ([policy](../docs/SANITY.md)).
  Keep traces, exports and native layers private. Editor evidence does not establish gameplay.
