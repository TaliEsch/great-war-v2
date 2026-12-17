# Offline map layers

## Interface
- Lead only: `python3 -EsB -m tools.maps.mapformat.prepare SOURCE` provisions fresh scratch.
  `python3 -B -m tools.maps.mapformat.reopen SAMPLE [--verify TAG]` stages or verifies the isolated overlay.
- `tools/check` discovers [SOB](../tests/test_mapformat.py), [CPD](../tests/test_cpd.py) and [GPD](../tests/test_gpd.py) tests from `tools/maps`; the private sample is optional.
From the repository root, under a heavy claim, use `python3 -B -m tools.maps.mapformat` with:
- `inventory [--layout] [PATH ...]` for byte identities and optional layout probes (JSON lines).
  Defaults to `work/game/{SampleMods,TerrainEditorData/ModSampleFiles}`; explicit paths are private files or trees.
  CH probes bound the first stored part (32 MiB inflation limit); a TED sync flush may end a part.
  These are not integrity validators. Trace lists at most eight complete candidate sections.
- `trace [PATH ...]` tests candidate CRC32 coverage and lists tentative chunk boundaries on binary layers.
- `ranges PATH ...` probes body then directory CRC; `residuals PATH ...` compares alternatives (needs libxxhash.so.0).
- `calibrate PATCH.cpd` uses [mapio](../mapio.py) to stage W20 and predict the pinned Bourlon paint, then compares W26 patchb byte-for-byte.
- `cpd [PATH ...]` checks exact reconstruction and counts movement values; `paint FILE X0 Y0 X1 Y1 [--output DEST]`
  sets [movement](../../../workers/W72-cpd-report.md) 0→4; `reserve` with the same arguments paints MapSpawnZone 0→2.
- `gpd [PATH ...]` verifies navigation; `unflag FILE MESH X Y LAYER TRIANGLE [--output DEST]` sets flag 1 to 0.
- `mesh-diff BEFORE AFTER` separates link churn from other tile changes. `zones SOB CPD` samples both grids at reinforcement magnets.
- `sob [PATH ...]` decodes, serializes and checks all ten sample SOBs by default.
- `move FILE ID AXIS VALUE [--output DEST]` edits one top-level leaf coordinate by editor ID.
- `clear FILE NAME COLUMN ROW [--output DEST]` removes one existing declared region bit at zero-based raster indices.
- `diff BEFORE AFTER` compares hashes, lengths and unequal offsets (including an unmatched tail, no realignment).

## Invariants
- `gpd.Navigation(data)` checks and rebuilds stored CH, metadata, slots, v7 triangle geometry and polygon fields.
  `clear(mesh_id,(x,y,layer),index)` preserves auxiliary blocks, including links. [Offline experiments](../../../workers/W72-report.md).
- `cpd.Passability(data)` validates single-part CH, CRC32(stored then header[12:28]) and canonical zlib.
  Read-only X-major primary and secondary records have 9 and 5 bytes per 40-unit cell. `paint` changes lane 1, `reserve` lane 2, primary only.
  Half-open index bounds; no GPD regeneration. `cpd-diff BEFORE AFTER` reports changed lanes, counts and bounds.
- `sob.Objects(path, bytes)` uses `tools.maps.editor.parse_sob` for semantic readback. `serialize()` rebuilds
  vector and Raw text while preserving unknown spans, whitespace, encoding and line endings. `move` and `clear` return new bytes.
- `cells[row,column]` is a read-only little-endian uint64 view; use `slots` for bit indices. Skirmish SHARED has
  capturable bits 20–27 and Water 28, not a proven construction switch. For designed territories use the stricter
  [Thionville](../thionville/territory.py) frame and declaration checks; stock has different rows.
- Reproduce the +40 X trial (Skirmish ALLIED_CTRL, 9,213,361 bytes, only offsets 1725–1726 differ):
  `python3 -B -m tools.maps.mapformat move work/game/SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects/PUB_20x25_MAP_01_00_ALLIED_CTRL.sob 3 x -8591.274414`
  Compare `inventory --layout` before/after. `TWWF_SKIRMISH_SAMPLE=work/game python3 -B -m unittest tools.maps.tests.test_mapformat` pins both hashes.

## Side effects
- `calibrate` temporarily stages an authenticated independent W20 checkpoint. In the offline CLI, only edits persist files: a new 0600 layer in a fresh directory under `/tmp/opencode`, or `--output` an absent
  absolute file in a private physical 0700 subdirectory there. Keep outputs and diagnostics private.
- No editor launch, packaging or game access. A decoded edit is not an engine result. Lead owns [scripted isolated reopen](../../../maps/sample/README.md).
