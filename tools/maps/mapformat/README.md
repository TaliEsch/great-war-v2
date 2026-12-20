# Offline map layers
## Interface
- `route.assemble(rev, folder, src)` checks a [closed eight-file field](../../../docs/tests/route.md), offers and spawner positions for a private skirmish. `route.clear` requires a single expected owner and a free cell. `replay` uses stock Lua with synthetic company reads.
- `python3 -B -m tools.maps.mapformat.render FIELD ABS_DIR [STYLE ...]` writes `design.design(FIELD)` height PNG and graph, or `paint.layers` TGAs for named styles. See [recipes](../../../workers/W83-report.md).
- `evidence.recipe(policy)` loads `editor/reopens.json` via the handoff registry. It checks two ordered runs per wing, card text, target geometry and paired height/command pins and frame/detail counts; `read` verifies single-token views and receipt members without following links. `classes` compares authenticated label crops before full-pane or paired measurements. Read-only; never approves staging.
- Lead only: `python3 -EsB -m tools.maps.mapformat.prepare SOURCE` provisions fresh scratch. `python3 -B -m tools.maps.mapformat.reopen SAMPLE [--variant combined|shared] [--verify TAG]` stages or verifies the [isolated overlay](../../../maps/sample/README.md) offline.
- [Trials and tests](../../../workers/W72-report.md): under a heavy claim use `python3 -B -m tools.maps.mapformat` with:
- `inventory [--layout] [PATH ...]` emits identities and layout probes (JSON lines). Defaults: `work/game/{SampleMods,TerrainEditorData/ModSampleFiles}`. `trace [PATH ...]` probes CRC32 and up to eight chunk boundaries. Probes bound the first stored part (32 MiB inflation limit); these are not integrity validators.
- `ranges PATH ...` probes body then directory CRC; `residuals PATH ...` compares alternatives (needs libxxhash.so.0).
- `sob`, `cpd`, `gpd` or `terrain` with `[PATH ...]` verify exact reconstruction and inventory decoded fields.
- `move FILE ID AXIS VALUE` edits one top-level coordinate. `clear FILE NAME COLUMN ROW` removes one declared region bit. `Objects.bounds(pair)` replaces two horizontal bounds and verifies the reparse.
- `paint FILE X0 Y0 X1 Y1` sets [movement](../../../workers/W72-cpd-report.md) 0→4; `reserve` paints MapSpawnZone 0→2. `calibrate PATCH.cpd` stages W20 and compares predicted paint to W26 patchb byte-for-byte.
- `unflag FILE MESH X Y LAYER TRIANGLE` sets a navigation flag 1→0. `mesh-diff BEFORE AFTER` separates links; checks zero signs.
- `occupancy CPD GPD [--before CPD GPD] [--reference CPD GPD]` counts centres on/in triangles per lane pair. `border VALE|RIDGE CPD GPD` checks ring and lanes. `transfer SLICES` checks [exact VALE→RIDGE translation](../../../workers/W72-report.md#dry-transfer) and synthetic heights, not pathfinding.
- `bump FILE PLANE X Y` adds one height unit. `Terrain.with_heights(donor)` replaces all four 820 grids only. `tint FILE X Y R G B` changes RGB only. Edits accept `--output DEST`.
- `texture FILE X Y INDEX` sets a zero-based material. `terrain` checks surface grids. `contours TED SHA [--holdout TED SHA | --copies FIELD]` scores [dry 38 and 821](../../../workers/W72-report.md#dry-contours), testing column pass limits through 600 and optionally comparing aligned [copies](../../../workers/W72-report.md#dry-copies) with identical imported relief. No writes.
- `diff BEFORE AFTER` compares bytes without realignment; `cpd-diff` compares lanes, `terrain-diff` compares same-layout leaves.
- `zones SOB CPD` checks magnets; `registration SOB CPD TED` compares heights, cyclic ±1 offsets (dy,dx), bands and regions.
- `waist SOB CPD SOUTH NORTH [--cut CTRL.sob]` surveys Basic midpoints; `--cut` removes full-width claims, not CPD.
- `elevation SLICES CHECKPOINT [--candidate]` compares native dry CPD/GPD or fingerprints the [VALE control](../../../workers/W72-report.md#dry-elevations). [relief](../../../maps/elevation/README.md) stages only those four pinned files to empty scratch; `--compare` checks native CPD and mesh differences, accepting only one exact timestamped SOB duplicate in an optional post-save Backup.
- `quartet SAMPLE MODE` audits [Skirmish](../../../workers/W72-report.md#skirmish-ctrl--carriage-only) in memory. `quartet.build(mode, parts)` takes `stock(sample)` suffix→bytes (`shared=True` for `shared-stock`/`shared`, adding both SHARED navigation files). `verify(mode, parts)` checks `pins(mode)` and signed zeros.
- `elevation.shared_ground(recipe, parts)` takes [JSON and four pinned byte strings](../../../maps/bezonvaux/join.md#campaign-candidate--1916-art-no-placement-approval). Returns a new TED and two CPDs in memory only. No site or navigation checks. `advance.recipe(raw, parts)` pins five [field inputs](../../../maps/meuse/README.md); `draft(raw, parts)` returns the new TED, two CPDs and two SOBs. `layouts(spec, layers, size)` checks controls and straight arrival lanes before generating templates, not legal construction.
## Invariants
- `Design.graph` samples north-up uint8 `[838,683]` rasters. Preserve recipe rounding, seeded draw order and distinct output basenames. Paint is not passability.
- `ted.Terrain(data)` validates five pairs of CH segments, two interleaved zlib streams, CRCs, trees and 13 raster leaves. Read-only `[y,x]` grids: `heights[36..39]` signed × 0.048828125, `bgra`, `material` (palette index).
  `with_elevation_grids({plane: z})` edits only selected heights: finite real arrays in world units, south first, truncate toward zero; no clipping.
  `with_shared_end(donor, rim=…, shift=…, resume=…)` copies every raster over the north→south intersection of equal grids with matching palettes. Only height corrections taper beyond the overlap. CPD alignment is separate. `scene.advance(old, base, spec)` uses `reframe` to extend the advance in whole rows, rebuilds prop and road records, checks exact donor rasters and rejects disconnected clips. No navigation generation.
  `textures(raster)` takes uint8 indices, rejecting surface changes and edits where either 824 raster disagrees.
  `colour(rgb)` takes uint8 in stored order, south first. Preserve alpha, scene records and unknowns. No derived updates.
- `gpd.Navigation(data)` checks stored CH, metadata, slots, v7 triangles and polygons. `clear` edits flags; `signed_zero` marks one +0 vertex.
- `cpd.Passability(data)` validates single-part CH, CRC32(stored then header[12:28]) and canonical zlib.
  Read-only `[x,y]` primary/secondary records have 9/5 bytes. `paint` changes primary lane 1, `reserve` lane 2.
  Bounds are zero-based, half-open. `lower_ulp` marks one secondary float32. `elevations` and `with_elevations(z)` use finite `<f4` `[y,x]` for replacement. No GPD regeneration.
- `sob.Objects(path, bytes)` uses `tools.maps.editor.parse_sob`; `serialize()` rebuilds vectors and Raw text
  preserving unknown spans and formatting. Read-only uint64 `cells[row,column]` uses `slots` for bit indices. `regions(cells)` only clears declared bits. No build permission inferred. [Thionville](../thionville/territory.py).
## Side effects
- `render` accepts any existing private physical 0700 directory. Creates new 0600 files only; discard partial output on failure.
- `edge.files(rev, src, dig=False)` authenticates [Ground](../../../maps/thionville/ground.json), validates regions, windows and digests; uses the pilot layout and readback adapters pending W83 and joins their private controls. Use `dig=True` for the stock-age player control. `edge.replay(lua, root, src, dig=False)` checks the extracted scripts, never installs.
- `calibrate` temporarily stages an authenticated independent W20 checkpoint. Offline edits emit a new 0600 layer in fresh scratch under `/tmp/opencode`, or `--output` an absent absolute file in a private physical 0700 subdirectory there.
- `carriage.files(game)` returns the private [Layers](../../../docs/tests/layers.md) kit. `check(root)` verifies the extracted set, including SHARED navigation. Keep outputs private; no CLI launches, installs or packaging.
