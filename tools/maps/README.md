# Map tools · offline and isolated editor

## Interface
- `variant.neighbours(xml)` validates the same reciprocal [fronts](../../docs/tests/quartermaster.md) as `forecast` and returns directed number pairs, including fronts without an instance. It cannot read current ownership.
- [Relief](../../maps/elevation/README.md) permits only `elevation/save` on four authenticated scratch inputs.
- Import `tools.maps` modules from the checkout root. Example: `mapio.recipe('bourlon/height')` returns a validated Job, not a launch. `mapio.py` reads `maps/editor.json`, validates the single crossing field, pins steps and handoffs, prepares overlays and checks reopened evidence. `mapio.directory(path)` yields a directory fd without following links. [meuse/save](../../maps/meuse/README.md) gives the adjacent campaign leaf its own editor stem; never save over the archived crossing.
- `mapio.asset(filename)` maps one bare TED, CPD, GPD or SOB name to a game-relative art path.
- `grid` shares the 683×838 editor workspace, dry-layer checks, pixel projection and start lattice. `pixel` rounds to a north-up height sample, not a territory cell. `fort_grid.span` returns both horizontal HQ sockets or Basic tips.
- `mapio.position` sets a marker or child and its +75 parent at supplied elevations. `inventory` validates explicit play bounds or full field. `territory_payload` validates region declarations and dimensions before allowing access to the raster.
- `isolate.main(tag, name, version=None)` is internal to `tools/maps/studio/launch`; the wrapper owns the editor slot. `held(pid)` checks both slots independently for an exclusive flock. `drive.validate(text, mode)` checks editor commands. Only the isolated driver executes them.
- `screen.py` measures masks and alignment; `python3 -B -m tools.maps.screen --root DIR baseline/view candidate/view` compares the second view with the first.
- `variant.forecast(xml, visit, multiplier=None)` reads private XML by directory (`str` or `Path`); [CLI](../../docs/tests/selector.md) returns candidates, never proof.
- `mapio.evidence(work, tag, step=None)` defaults to height; pass a registered local step for a layer run.
- `screen.stepped(before, after, stands, colors)` returns solid and full masks from exact half-open strip unions, one calibrated RGB per stand.
  `screen.strips(stands, inset=0)` names paired viewport actions; positive inset targets one interior Brush point per stand.
  Probe two sits below the overlap; author drags split button release into a bounded command.
- `mapgate.py` checks offline fields. `editor.py` reads SOB, not the launcher. `studio/` holds editor CLI adapters.
- `fields/`, `woodland/`, `bourlon2/` and `historical/` consume field inputs for rehearsal, validation or export. `python3 -B -m tools.maps.fields.survey {sealed,sparse}` checks [paired](../../maps/belleau/editor/README.md) or [single](../../maps/bourlon/editor/README.md) authenticated reopens in physical scratch.
- `python3 -B -m tools.maps.mapformat.render FIELD ABS_DIR [STYLE ...]` draws [Cambrai](../../maps/cambrai/README.md) or [Quentin](../../maps/quentin/README.md) inputs. [Thionville](thionville/README.md) owns the two proposed windows.
- [Format reader](mapformat/README.md) handles stock-preserving edits, not installation. [Sample reopen](../../maps/sample/README.md) stages pinned marker, quartet or SHARED changes for a read-only editor run.
- Keep map data and registered recipes in [maps](../../maps/README.md); see [tests](tests/README.md).

## Invariants
- Stop at Tctl ≥95°C immediately or ≥92°C continuously for 10 seconds. Reset the interval below 92°C. Require a valid positive reading. No separate cooldown threshold. Host admission, namespace watchdog, sparse evidence and legacy smoke guard share `tools.twwf.thermal`.
- [SHARED-FOLDERS](SHARED-FOLDERS) is the PR precheck allowlist (one name per line, `#` comments). Propose new shared folders in the same PR. Except in tests and fixtures, new shared files cannot be named after `maps/<name>/` directories. Keep field values and recipes there, not in shared code.
- Fail closed on lost sensors. An editor abort exits the driver; the namespace reaps its children.
- Before starting X, `drive` checks the effective private tmpfs directories by mount ID, device, available bytes and inodes. These are minimum-free checks. Host admission must count 512 MiB on top of editor RAM: `/tmp` (256 MiB, 4096 files), `/run` (64 MiB, 1024) and `/dev/shm` (192 MiB, 2048; normally on private `/dev`) once in total. The checks neither allocate nor cap the mounts and do not measure peak use.
- Require a private physical work directory, slot and prefix lock, reviewed binaries, and read-only Data. A field recipe is data, not an arbitrary script path. Keep handoffs immutable and use fresh run tags.
- Only `author` can edit a sparse duplicate. `layer` names an earlier save with two digest pins; reopen on a fresh copy read-only via both mount paths. Retry gates are not proof.
  Author and pinned reopen require the private run copy. Sparse `steps` reuse requires same field and digest, no alias chains.
- Use only `tools/maps/studio/launch TAG FIELD/STEP` under heavy. Sandboxed map editors can run alongside games, checks and each other, limited by heat, memory and disk. Never call the driver directly.
- `fields.stage` requires clean tools, maps, mod and guide. Both receipts must resolve under the supplied physical work root. Do not write through worker work links. An offline edit or editor reopen is not a game test.

## Side effects
- Before editor launch, `isolate.inkling` can stop an active `llama.service` in user and system managers. It does not restart it.
- The editor wrapper starts isolated processes and writes private working files, traces and images. Its namespace links NumPy's BLAS and LAPACK alternatives to read-only `/usr` libraries.
- Only isolated jobs operate the editor. Offline inspection, prediction and validation do not change live files.
- `render` creates original images and graphs only, never replaces a file. Use fresh physical 0700 directories; discard partial output on failure.
- Keep exported native files and images private. No mod install or promotion.
