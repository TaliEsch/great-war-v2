# V2 architecture · 16 December 2026

**One runtime, one toolchain, many data sets.** This is the target contract and migration order, not a claim that today's prototypes already implement it. [SANITY](docs/SANITY.md) and the [feature ledger](PROGRESS.md) govern acceptance. Consolidation comes before new campaign code.

## Player runtime: `mod/Data/luaversions/current/lua/`

`MapScripts/` is the engine-facing boundary. A thin entry loads the stock script once, forwards its lifecycle and passes a field ID to **one `V2/Core.lua`**. The existing `V2_Field.lua` is the tactical adapter to migrate, not a second campaign store. A VM owns one core instance; a tactical VM and a strategic VM do **not** share Lua memory.

`stock callback → V2/Hooks → core dispatch → enabled mechanics → validated intents → engine adapter → result event`

* `V2/Hooks.lua` owns subscriptions, callback order, stock forwarding and cleanup. Convert engine references to facts; preserve unknowns. Only documented engine reports cross VM boundaries. No mechanic installs callbacks, patches globals or calls the engine directly.
* `V2/Store.lua` owns namespaced, versioned state, new-game reset, expiry, save/load and migrations. Persist only bounded plain values via supported game callbacks, never profile strings, external files, closures, handles or manual save edits. No claim of persistence until an authorized reload proves it. Unavailable or incompatible data disables affected effects, not stock play.
* `V2/Config.lua` owns defaults, enablement and shared limits. `V2/Log.lua` emits concise, non-personal feature/result markers. `V2/Util.lua` holds small pure operations used by multiple modules. Keep helpers narrow; domain rules belong to mechanics.
* `V2/Mechanics/<id>.lua` returns `{id, version, events, valid, step}`; `valid(state, config, round, util)` checks private state after each step and on restore; its sibling `<id>Data.lua` owns defaults, IDs and tables. `step(previous, event, config) → next_state, intents`. The core supplies only that mechanic's state, normalized read-only facts and its config. No sibling imports, shared mutable tables, wall clock or hidden random draws. Cross-mechanic dependencies use explicit facts, never another store key. Missing required evidence → unchanged state, no intents.
* Events carry `kind` and only known facts (`round`, `region`, `side`, `source`, `dest`, `object_type`, `count`, `id`, `result`, `payload`). An intent names `kind`, stable `id`, recipient, bounds, expiry and cause as applicable. The core dispatches in fixed order, validates and deduplicates, enforces shared budgets, then applies accepted operations once. Only a confirmed result authorizes a charge, bonus or success. An unacknowledged request is not a result. No implicit region-to-front or team-to-owner conversion.

First strategic slice: `MapScripts/V2_Campaign.lua` → `V2/Core.lua` → `V2/Mechanics/front_memory.lua` plus `front_memoryData.lua`. See the [core](mod/Data/luaversions/current/lua/V2/README.md) and [mechanics](mod/Data/luaversions/current/lua/V2/Mechanics/README.md) contracts. `tools/observer.py` is the CLI for the separate private observer, not a daily feature. `tools/twwf/package.py` owns selection and sealing. No native effect adapter in that artifact; simulated responses only in the harness.

## Developer tools: `tools/twwf/`

`maps/<field>/*.json or XML + scenario/recipe data → validated map model → editor / simulator → private export → package → isolated trial`

Run from the repository root. Public commands are thin entry points; Python imports use `tools.twwf`, not `sys.path` edits or imports from a sibling map. One implementation per responsibility:

| Module | Responsibility and boundary |
|---|---|
| `isolate` | Private roots, namespace, lock, process/service checks, thermal guard, timeout and teardown. Uses `thermal.py` (refuse/abort at ≥92°C or missing). Sole editor launcher for `drive`. No game launch or map logic. |
| `drive` | Interpret validated editor actions, wait for observed states, emit evidence. `screen` reads images, transforms coordinates and compares masks; never launches or clicks. |
| `mapio` | Read, validate and write original map inputs and editor outputs. Map dimensions, palettes, steps and geometry are data, not Python branches per field. |
| `sim` | Consume the map model and explicit inputs, return paired results. Route and experiment *screens* belong here, not in UI `screen`. No launching, packaging or result promotion. |
| `package` | Combine selected XML, text, Lua and approved field exports into one installable ZIP. No edits to worker inputs, Steam or owner folders. |
| `art` (optional, after trial) | Shared `tools/twwf/art.py` only if stock scenery is unsuitable. Original decorative meshes via headless Blender → FBX → private 2alo under `isolate`; `package` consumes private exports. No shipped or third-party assets, textures or binaries in git. |
| `game` | Offline file-install rehearsal only, in a fresh uninitialized private prefix. No play. Game play-tests use ../real-game-run from a play-test worker (see AGENTS), not the editor namespace (same 92°C cutoff before and during play). |

Keep tests beside the shared package under `tools/twwf/tests/`. `tools/lua/` contains harness fixtures, not another runtime. `tools/check` is the pre-merge gate. `work/` holds ignored private inputs, environments and output; never a Python dependency or a source of personal data. Shipped mod never imports development tools.

## Migration and review

W33 replaces the editor forks and retires superseded workflows. Preserve tested CLI behaviour through thin delegates only where needed. Migrate remaining active tooling by responsibility; never rename a fork and count that as consolidation. A new map means a data file and an existing command. New feature briefs name reused and extended modules, data paths and regression checks. Helpers require short docstrings. No new top-level tool directory without adding its role here first.

Lead runs `tools/check` on master and the proposed merge tree, records counts in `PROGRESS.md`, and inspects the diff for reuse, dependency direction, dead code and equivalent behaviour. Reject new duplicates and bypasses. No direct merge on worker results alone. Counts are maintenance signals, never game proof.

### Check environment

Run `tools/check` at the repo root under a heavy claim. Before creating the venv in a new checkout, run `mkdir -m 700 work`; an existing `work/` must be a real directory owned by you with mode 0700. `work/checks` is an ignored venv (`uv venv --system-site-packages --python /usr/bin/python3 work/checks`, then `uv pip install --python work/checks/bin/python pylint==4.0.5`). For the editor regressions, the `python3` on PATH must also import NumPy and Pillow. CI adds `$TWWF_CHECK_ENV/bin` to PATH and installs `numpy==2.3.5 Pillow==12.1.1` in that venv alongside pylint; locally use the same versions in the host Python or activate an equivalent venv. Extract the host distro's `lua-check`, `lua5.1`, `lua-argparse` and `lua-filesystem` packages, verified against the signed apt index, into that directory with `dpkg-deb -x`, not a system install. `TWWF_CHECK_ENV` may point to an equivalent absolute local environment; it need not be writable. The gate creates a private 0700 `work/` if absent, then separate `work/check-report.*/` output/cache per invocation. Stage deletions before checking. Pylint's `symilar` reports existing duplicate blocks across tools and maps rather than failing on legacy debt. Compare `duplicates.txt` before and after, not just the exit status. Luacheck checks a conservative subset of the shipped sandbox, with narrower globals for mechanics and negative controls for host APIs and hidden RNG; the core tests are offline only.
