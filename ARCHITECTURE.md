# V2 architecture · 16 December 2026, evening

**One Lua runtime per VM, one shared development toolchain, many data sets.** Read with [PLAN.md](PLAN.md). These are the project overview: update both at each change of plan or structure, not only at handoff. The [owner decisions](OWNER-DECISIONS.md) and [SANITY](docs/SANITY.md) bind. [PROGRESS](PROGRESS.md) records which parts have real-game proof.

## What exists now

| Boundary | Implemented | Does not imply |
|---|---|---|
| Integrated daily 0.9 probe | Two pinned skirmish kits plus a global battle-age multiplier and two leaf witnesses. | Not a moving front. No new field, economy change, AI change or observer. |
| Separate strategic observer | Default-off Core and `front_memory`; private silent and receipt builds. | No game write adapter or verified handoff of captured works. |
| Offline only | `crises`, `preparation`, `orders`, dormant rebuilding XML and `tools/lua/` replays. | Not registered in the daily. Synthetic responses are not native receipts. |
| Authoring | W33 consolidated shared Python tools; original map inputs and private editor exports. | No per-field tool forks, shipped game files or automatic campaign binding. |

## Player runtime: `mod/Data/luaversions/current/lua/`

`MapScripts/` is the engine-facing boundary. A thin entry loads the stock script once, forwards its lifecycle and passes a field ID to **one `V2/Core.lua`**. The existing `V2_Field.lua` is the tactical adapter to migrate, not a second campaign store. A VM owns one core instance; a tactical VM and a strategic VM do **not** share Lua memory.

`stock callback → V2/Hooks → core dispatch → enabled mechanics → validated intents → engine adapter → result event`

* `V2/Hooks.lua` owns subscriptions, callback order, stock forwarding and cleanup. Convert engine references to facts; preserve unknowns. Only documented engine reports cross VM boundaries. No mechanic installs callbacks, patches globals or calls the engine directly.
* `V2/Store.lua` owns namespaced, versioned state, new-game reset, expiry, save/load and migrations. Persist only bounded plain values via supported game callbacks, never profile strings, external files, closures, handles or manual save edits. No claim of persistence until an authorized reload proves it. Unavailable or incompatible data disables affected effects, not stock play.
* `V2/Config.lua` owns defaults, enablement and shared limits. `V2/Log.lua` emits concise, non-personal feature/result markers. `V2/Util.lua` holds small pure operations used by multiple modules. Keep helpers narrow; domain rules belong to mechanics.
* `V2/Mechanics/<id>.lua` returns `{id, version, events, valid, step}`; `valid(state, config, round, util)` checks private state after each step and on restore; its sibling `<id>Data.lua` owns defaults, IDs and tables. `step(previous, event, config) → next_state, intents`. The core supplies only that mechanic's state, normalized read-only facts and its config. No sibling imports, shared mutable tables, wall clock or hidden random draws. Cross-mechanic dependencies use explicit facts, never another store key. Missing required evidence → unchanged state, no intents.
* Events carry `kind` and only known facts (`round`, `region`, `side`, `source`, `dest`, `object_type`, `count`, `id`, `result`, `payload`). An intent names `kind`, stable `id`, recipient, bounds, expiry and cause as applicable. The core dispatches in fixed order, validates and deduplicates, enforces shared budgets, then applies accepted operations once. Only a confirmed result authorizes a charge, bonus or success. An unacknowledged request is not a result. No implicit region-to-front or team-to-owner conversion.

Existing private observer: `MapScripts/V2_Campaign.lua` → `V2/Core.lua` → `V2/Mechanics/front_memory.lua` plus `front_memoryData.lua`. See the [core](mod/Data/luaversions/current/lua/V2/README.md) and [mechanics](mod/Data/luaversions/current/lua/V2/Mechanics/README.md) contracts. `tools/observer.py` is the CLI for the separate private observer, not a daily feature. `tools/twwf/package.py` owns selection and sealing. The current Core accepts only `region` intents on contiguous round advances. No native effect adapter in that artifact; simulated responses only in the harness. New intent types require explicit validation, a supported adapter and tests before registration.

## Feature boundaries

The [plan](PLAN.md) sets admission. The following describes **where work belongs**, not what the daily already does. Only Deep Front and Better AI research occupy slots. No new runtime or per-feature toolchain.

### Deep Front

**Selection precedes observation.** The campaign engine selects the front and tactical instance before the tactical map script runs. The first experiment uses only two date variants of one existing field. It is not a Lua map loader or an implementation of sliding terrain.

`tools.daily` → `tools.twwf.package.front_daily` combines `V2_FrontAge.xml` (global multiplier 11 → 40) with `V2_FrontLeaves.xml` (only two leaf script bindings). `verify_front` compares the XML shape, committed probe inputs and both pinned kits; `package.front_stock` checks the private stock dates, maps and parent. The engine, not Lua, decides the variant. `MapScripts/V2_FrontA` and `V2_FrontB` pass constant A/B identities to one read-only `V2_Front` adapter. It forwards stock setup and exposes the tag, raw instance ID and native region, count and age in the objective list. No new mechanic state or stock file copy. The [witness card](docs/tests/deep-front.md) separates script dispatch, instance identity and terrain. This diagnostic never infers one from another.

1. **Native selector, return unproven.** [P10](docs/tests/deep-front.md#p10--daily-09) confirms the A entry and raw `_1916` getter, not B or the global scalar. Require [one continuous campaign](docs/tests/fast-return.md) spanning both deployments, excluding any intervening engagement on that edge. Runner focus markers are sampled, not proof of uninterrupted play or permission for input; use the [fresh-frame rule](docs/tests/startup.md#p10--a-missing-marker-is-not-permission-to-act). Stock `GameConstants.xml:2863–2901` describes `battle age = front age + prior battles × BattleAgeBattleCountMultiplier`. Age buckets map to effective dates; `Instances.xml:13148–13238,14294–14300` uses `AlternatesByDate`. The [Verdun → Thionville candidate](docs/designs/campaign-fronts.md#a-matched-pair-for-the-first-persistence-check) maps initially to `FAR_MAP_I_NORMAL_SIDE_A`. Its Allied family has `_1916` and `_1918` variants with different terrain references and the same control layout. Effective date, calendar year and suffix are not interchangeable. A global multiplier can affect **other fronts**; isolate it in the probe, never ship it as a regional rule.
2. **Evidence at load.** The [MapScripts boundary](mod/Data/luaversions/current/lua/MapScripts/README.md) may read the loaded instance, `PGServer.Get_Current_Front_Battle_Count()` and `Get_Current_Front_Age()` where supported. Capture identity before any base-name normalization. Zero count can mean unavailable. Match actual variants to independent visible landmarks, direction, ownership and both visits. Exclude a date-only switch: the second age without the extra battle must still select the first bucket. A HUD label computed from count is not proof of the engine's choice. No new objective, payment or forced result.
3. **State only after the gate.** The engine owns campaign control, stars, battle history and native saved works. Count is **not** victory, depth or ownership. A later pilot may extend `V2/Mechanics/front_memory.lua` and its data with an explicit front identity, orientation, bounded slice index and last confirmed result, validated by `Store`. Require an authoritative outcome and a proven way to select the next slice. No tactical globals as a campaign database, no move on an ambiguous result. Prevent duplicate result processing and test reversal, boundary cases and reload separately.
4. **Map data, not duplicated code.** After proof, put the one pilot's overlapping slices, orientation, shared landmarks and coordinate correspondence in [map data](maps/README.md). Extend shared `mapio` and `package`, not per-slice scripts or tools. Protect native restoration. Aggregate built/captured/destroyed reports cannot establish positions or final ownership. Never recreate or recharge surviving works from counts. Any defender compensation needs demonstrated displacement onto undug ground, both roles and a confirmed single grant through the economy boundary.

The retired [receipt experiment](docs/OBSERVER.md) only observed strategic reports. Its missing popup establishes neither support nor failure for this selector. Do not import it into the probe.

### Supply and research

**Historical 0.8 path (`v2-day2.2` only):** `tools.daily` → `tools.twwf.package.supply_daily` → [registered XML](mod/Data/XML/README.md) → native purchase and settlement. `verify_supply` checks the selected change. The 0.8 order changes one amount, not conversion rates or AI policy. [P5 and P7](docs/tests/preparation.md) distinguish a paid global purchase from local depot capacity. The 0.7 delay is cut; ordinary depot behaviour remains stock.

**[Upkeep cut](docs/designs/upkeep.md):** no authoritative shared quote and confirmed once-only payment. To revisit, strategic adapters must provide confirmed balances, role, region ownership and connectivity to Hooks. A pure upkeep rule would calculate a pre-action estimate and an itemized obligation from the same facts. Keep Gold, national Supply, regional capacity, local stock and tactical deployment resources distinct. `FactionSupplyLineRegionsMap` identifies source candidates, not actual connectivity or payable distance. Unknown reachability, stale funds or a missing settlement acknowledgement cannot authorize a debit or retry. No new payment adapter exists today.

Use the same quote, eligibility, affordability and settlement rules for human and AI. Inspect `TGWStrategicAI.lua:2391–2412`: its own conversion amount and local bookkeeping are not proof of a native payment. Core must prevent duplicate spending across upkeep, attacks, depot relief and any later unlock fee. The engine remains the currency authority. Do not layer a Lua charge over a stock charge. Check [campaign recovery and the 100-Supply attack budget](docs/designs/campaign-v2.md#one-campaign-economy) before retaining a change.

**Deferred:** [XML-only rescaling fails AI parity](docs/research/scale-parity.md). Future [research conversion](docs/designs/research.md#scale-audit-before-a-build) belongs in validated XML/data selection and matching AI thresholds, not an independent RP wallet. Apply one common integer factor once to RP amounts and costs, including start banks, income and awards; preserve zero, multipliers and percentages. Prove no-lab parity before a +1 scaled lab. **[Unlock fee cut](docs/research/unlock-payment.md):** no shared gate found. A Supply fee requires one engine-authoritative atomic pre-unlock gate for both buyers, fresh balances and a confirmed national debit alongside RP. A post-research notification cannot enforce a fee. The offline `preparation` fixture supplies neither ability.

### Better AI and fair difficulty

**[W39 study](docs/research/ai-study.md), no module activated.** The tactical message path lacks proof of initialization and live setting readback. A send is not a decision or execution. Separate existing scouts, a defensive delay and actual action in stock observations. Fair difficulty remains queued. Carry the research alongside implementation. Compare concrete Lua options in matched games before choosing policy. Owner examples are hypotheses, not a fixed response tree. One independent design review precedes AI implementation. Recheck upkeep, labs and unlock costs against the AI buyer when matching thresholds are available.

- **Tactical decisions:** `TGWAI.lua`, mode data, events and stock managers are candidate integration points, not files to fork. Distinguish an opportunity, a requested order and a confirmed result. No two controllers for the same action. Future rules use normalized facts, private state, explicit replayable variation and the shared adapter boundary. Preserve stock control on missing facts.
- **Campaign decisions:** `TGWStrategicAI.lua` owns native planning and budgeting. Feed it only proven front and economy facts through supported adapters. AI uses player-equivalent eligibility, costs and consequences. Inspect the same resource limits before and after changing decisions. Do not infer strategic outcomes from tactical requests.
- **Difficulty data:** resolve actual menu → `ProgressiveCampaignDifficultyInfo` and `AI/Difficulty/*Difficulty.xml` bindings separately. Isolate approved budget, progression or cap changes from policy experiments. Do not conceal damage or health advantages in behaviour. Use [matched controls](docs/research/ai-opponent.md) and bounded non-personal traces; label inaccessible facts unknown. A simulation is not an in-game comparison.

### Conditional engine fallback

**Outside the XML/Lua/editor mod boundary. No current implementation.** Only a recorded two-slice test demonstrating a native limitation permits parking that part of Deep Front for end-of-project engine work. Document expected versus observed selection, exact build and evidence, remaining ambiguity and nearest native alternative. A stalled launch or absent observation does not qualify.

The [standing approval](OWNER-DECISIONS.md#evening-16-dec-2026--deep-front-sliding-battlefield) is specific to Deep Front; no second owner decision is needed once its conditions hold. The lead then builds the guard in the runner. Only that guard may back up, install, verify and always remove a DLL. Never by hand, never left installed, never in the mod ZIP or git. Offline single-player only; no multiplayer or publishing. Re-check after every game update. Same review, testing, cadence and profile protections. An AI engine limitation goes to Claude first; it does not inherit this authorization.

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

Keep tests beside the shared package under `tools/twwf/tests/`. `tools/lua/` contains harness fixtures plus one isolated TEST-only adapter, not another player runtime. `tools/check` is the pre-merge gate. `work/` holds ignored private inputs, environments and output; never a Python dependency or a source of personal data. Shipped mod never imports development tools.

## Runner ownership and migration

The lead owns the private **host** tooling, not a second mod runtime. `tools/runner/` is reserved for reviewed sources, a short module contract and offline fake-root regressions. Keep existing `../real-game-run`, `../real-game-mod`, `../editor-lock` and `../game-*` entry points stable. No live mutation of those tools during a run. Migrate to a pinned reviewed snapshot, not a moving worktree: switching branches for review must never change an in-flight cleanup. Validate and roll back outside the game install. No copied game content, personal paths/identifiers from saves, credentials, binaries or evidence in git. Limit workers to assigned modules. Claude audits only.

`/home/tali/Tali/AI/GreatWar/RUNNER-SAFETY.md` and [the owner record](OWNER-DECISIONS.md#evening-16-dec-2026--lead-owns-runner-and-testing) govern all seven boundaries: offline admission without reading credentials or changing Steam settings; exclusive game/editor lock and 92°C cutoff with no idle game; guarded profile snapshot, save restoration and fixture staging (`Player_settings_*.bin` and `remotecache.vdf` persist; no direct access); only verified logged temporary install with unconditional removal; hard foreground-only input; private offline single-player with no publishing, spending or logins; no TEST features in player archives. Runner code never enters mod packages. No real-data negative tests. The existing external `twwf-userdata-guard` remains the profile boundary, not an invitation to inspect profile files.

## Build and play boundary

`python3 -B -m tools.daily --install` under a heavy claim builds from a clean master revision, checks the selected archive and stages a private **uninitialized** scratch prefix. `tools/selector.py` checks registrations; `tools.twwf.package` owns selection and sealing. Use the [tools contract](tools/twwf/README.md), [test contract](tools/twwf/tests/README.md) and [daily guide](docs/DAILY.md). Tag the exact commit. Never install `mod/` wholesale. The separate observer is not a daily or blanket permission to launch.

Only a dispatched play-test worker runs `../real-game-run --mod <tagged-daily.zip>` following [AGENTS](AGENTS.md) and the [worker rules](workers/README.md). The runner owns staging, locks, profile protection and cleanup. No manual installation, profile access or Steam changes. `twwf-play` is parked. Keep frames outside git; the lead independently checks them. Separate diagnostic kits need explicit clearance. The [ledger](PROGRESS.md) records launches and outcomes, not just ZIP generation.

**Focus boundary.** `game-shot` is observational: [P workers](workers/README.md) may inspect full-desktop frames and retain diagnostic ones privately. A sampled window class is context, never authority for input. Only the foreground game accepts a click or key after a fresh visual check. The runner’s `game-focus` alone handles recovery; no window management in V2, route code or worker scripts. `game-click` and `game-key` block while Activities is open or the game is inactive, including a second check after pointer movement for clicks. A refusal is not permission to bypass the guard. Require fresh confirmation after recovery. No recovery on a safety stop.

**Save boundary.** The runner's mutually exclusive `--capture-fixture` and `--save-fixture` options are limited to dispatched TEST runs. The lead-owned runner owns the private fixture metadata, exact archive/build and integrity checks, staging and profile restoration. Workers report [Load visibility and verified state](docs/tests/fast-return.md#fixture-contract) separately. No save or cache code in mod or shared Python tools.

## Migration and review

W33 consolidated the editor tools. Keep superseded workflows retired. Preserve tested CLI behaviour through thin delegates only where needed. Migrate remaining active tooling by responsibility; never rename a fork and count that as consolidation. A new map means a data file and an existing command. New feature briefs name reused and extended modules, data paths and regression checks. Helpers require short docstrings. No new top-level tool directory without adding its role here first.

Lead runs `tools/check` on master and the proposed merge tree, records counts in `PROGRESS.md`, and inspects the diff for reuse, dependency direction, dead code and equivalent behaviour. Reject new duplicates and bypasses. No direct merge on worker results alone. Counts are maintenance signals, never game proof.

### Check environment

Run `tools/check` at the repo root under a heavy claim. Before creating the venv in a new checkout, run `mkdir -m 700 work`; an existing `work/` must be a real directory owned by you with mode 0700. Create the ignored venv with `uv venv --system-site-packages --python /usr/bin/python3 work/checks`, then run `uv pip install --python work/checks/bin/python3 pylint==4.0.5 numpy==2.3.5 Pillow==12.1.1 hypothesis==6.151.9`. CI installs the same pins and checks the NumPy, Pillow and Hypothesis imports. `tools/check` uses `$TWWF_CHECK_ENV/bin/python3` (default `work/checks/bin/python3`) directly; no activation or host install is needed.

Extract the host distro's `lua-check`, `lua5.1`, `lua-argparse` and `lua-filesystem` packages, verified against the signed apt index, into that directory with `dpkg-deb -x`, not a system install. `TWWF_CHECK_ENV` may point to an equivalent absolute local environment; it need not be writable. The gate creates a private 0700 `work/` if absent, then separate `work/check-report.*/` output/cache per invocation. Stage deletions before checking. Pylint's `symilar` reports existing duplicate blocks across tools and maps rather than failing on legacy debt. Compare `duplicates.txt` before and after, not just the exit status. Luacheck checks a conservative subset of the shipped sandbox, with narrower globals for mechanics and negative controls for host APIs and hidden RNG; the core tests are offline only.

## Test acceleration boundary

Three parallel tools serve [one return question](docs/tests/fast-return.md), not three mechanics. No test helper is a deliverable for players.

- `tools/selector.py` is the CLI boundary; shared `tools.twwf` resolves native data, dates, orientation and explicit unknowns offline. Predict against the same stock data and selected override; do not derive the prediction from the in-game witness. Simulator output is never promotion evidence by itself.
- `tools.finish --TEST attacker|defender --scale 1|2` selects `package.finish_archive`, a fixed `V2_TEST/` kit with no player fields. Only its A entry requires `tools/lua/V2_TESTFinish.lua`, once after the shared witness. The hook follows the stock phase callback, checks the May first-visit facts, and requests one signed result. No tactical origin getter is assumed: the worker must first confirm the pending edge. No action on the B leaf. `tools/twwf/package.py` must enforce mutually exclusive file sets and validation; `tools/check` must exercise exclusion and negative controls including helper code hidden in normal members. Reuse the tactical observer without modifying its daily implementation. Limit the test intervention to the authorized campaign edge and phase; unsupported context means no action. A chosen winner is a request, not a record of the result. No direct state edits, profile I/O or bypass of normal campaign settlement. Never put TEST helpers into a trial, daily, preview or release.
- Only lead-owned `real-game-run` may optionally stage/export a private, build-bound fixture under the userdata guard, restoring on exit. Not a Python game installer or worker responsibility. Recorded routes name screen checkpoints, not blind key streams. A P-worker uses a fresh foreground capture per input and the approved game helpers; no battle bot. One game, standard lock, offline, temperature and cleanup rules unchanged.

## Test evidence boundary

[Owner practice](OWNER-DECISIONS.md#evening-16-dec-2026--evidence-and-recovery): add filtered state rows to TEST builds only, preserving unknowns and independent screenshots. P tester and E evaluator agree criteria before launch; evaluator alone checks original evidence and promotes `features.json`. Calibrate with P9/P10. Derive the PROGRESS count and 48-hour deadline from the ledger. [Reflection and handoff thresholds](AGENTS.md) apply to all workers.

### Automated quality gate · rollout

[tools/lint](tools/lint/README.md) owns pinned formatter and static analysis entry points, not gameplay. The PR helper runs the master formatter on an isolated export of a clean, checked-out author branch, committing only its formatting delta (`style: format`). The rollout uses an isolated rehearsal to start the single cleanup pass before review completes. `tools/check` independently checks formatting and runs strict Ruff, sandbox luacheck/selene, LuaLS and symilar for CI and local feedback. Tool environments and reports stay private. No skip lists, suppressions or diagnostic baselines. See [rollout](PLAN.md).

[Shared tooling](tools/twwf/README.md) owns game-data/API validation and economy simulation; CI uses synthetic controls and project data only. The mandatory private check reads the official private copy, never uploads it. `tools/lint/` owns dead-code/clone drivers and a separate incremental mutation timer. Nightly runs from pinned tracked code in private scratch without game data, checks game/editor locks and the **nightly-only** 85°C pause threshold. Wait without holding locks, pause/resume only the mutation process group, never the game. Charge two hours of active time only, queue overlaps, persist one dated report per night even when it takes until after morning. Never block PRs. Use one worker per task below, not new mechanic modules.
