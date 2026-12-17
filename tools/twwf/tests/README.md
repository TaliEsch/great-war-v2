# Shared tools · offline controls

## Interface
- `test_mapformat.py` pins synthetic object and region edits, byte preservation and independent output. Local checks also pin the stock Skirmish marker change.
- Run `tools/check` at the repository root under a [heavy claim](../../../ARCHITECTURE.md#check-environment); likewise for focused runs such as `python3 -B -m unittest tools.twwf.tests.test_thermal`. `registered(*cases)` checks discovery counts without changing order or filters.
- `test_thermal.py` exercises admission, monitoring, sparse evidence and lost sensor readings.
- `test_mutation.py` checks the nightly queue, pauses, cleanup and replay outcomes with fakes only; no real mutation campaign in CI.
- `test_isolate.py` checks pinned recipes and SHARED digest pins, mounts, links, admission order and coordinator teardown.
  It covers independent edits, changed-input refusal, author and pinned reopen evidence, shared control steps and drag timeout headroom.
- `test_editor_imports.py` compares legacy script and module CLIs in fresh Python processes.
- `test_masks.py` and `test_reopen.py` supply synthetic pixels; `test_sim.py` supplies alternate geometry. `test_thionville.py` checks the height bytes, shared landmarks, placement grades and two-way approaches. `test_economy.py` uses Hypothesis 6.151.9 for deterministic reserve costs, order limits, capture conservation and bounded RP; compare [P5](../../../docs/tests/preparation.md) separately.
- `test_panel.py` covers exact glyphs, phase separation, filtered tactical rows and private TEST paths using only synthetic frames.
- `FinishTest` checks the 11/40 clock and HQ pairs, fixed TEST payload, choices, exclusion from normal builds and scratch rejection.
  `tools/lua/finish.lua` tests both sides and scales, phase order, command trench identity, ownership, HUD status and refusal. `test_state.lua` checks text fallbacks. Sealing checks cloned PG flags and both HUDs.
- `test_game_data.py` supplies synthetic XML, pglua exports and manual headings; checks ID namespaces, unresolved references, lexical bindings, callbacks, aliases, dynamic keys and absent inputs.
- `test_variant.py` uses temporary synthetic XML for `tools.selector` and `variant.forecast` (string or Path). Check monthly starts, conditioned pool output and CLI refusal on missing XML.
- `test_package.py` and `test_game.py` exercise config spacing, archive selection, sealing and scratch install.
- `test_masks.Stepped` rejects holes, touching or missing strips, stray marks, wrong colours and retry probes sampling a previous strip.
- `test_runner_ready.py` checks resident vs transient launch identities, offline and thermal refusal. `test_game_session.py` exercises relative paths, import, flock, stale journals, failed snapshots, restart, bounded teardown and cleanup using fake commands only; no desktop or deployment.
  `test_runner_input.py` checks focus and input guards; `test_replay.py` checks optional notice, bounded routes, wrong date, difficulty, map and loadout selection, preview and screens, lost focus, guards and pins with generated pixels; `test_runner_fixture.py` round-trips a synthetic save against a sealed `finish_archive` ZIP. `test_runner_mod.py` checks swapped scalars, mismatched clock tags, ZIP staging, rollback and prior-mod restoration.

## Invariants
- `test_quality.py` uses mock formatters in a temporary Git repo and checks installer guard failures without downloads and read-only lint scope.
- `test_ledger` uses disposable Git repositories, synthetic notes, UTC edges and PR identities to check independent clocks, drift, proof, role changes and the exact historical exception.
- Only an independent evaluator grades gameplay, never the lead or tests.
- Shared fixtures use synthetic inputs, mocks and tracked sources. Legacy field, editor, simulator and map suites run separately. Only local checks compare the private placement radius, skirmish and historical examples; no live game, editor, desktop or personal files.
- A recorded refusal is not a launch. Count samples at both admission checks and exercise the independent running watchdog.
- Exercise 91,999 and 92,000 millidegrees explicitly, not values derived from the implementation.
- Check lost and malformed inputs before child creation as well as during a run. No unconditional test skips.
- Compare age-only, native and probe at both visits with direct bases and aliases. Reject mixed XML, malformed rows, inherited dates, broken aliases, pairs, edges and non-strategic objects; never assign an unknown pool member. Check unsigned ASCII, signed 32-bit bounds and 200-character labels independently of bucket exhaustion.
- `FrontTest` checks the battle-age scalar, registrations, all missing/colliding inputs, Lua bindings, text width and both pinned fields.
  `tools/lua/front.lua` supplies independent count, raw ID and entry cases, including contradictory reports.
- Receipt tests reject mismatched dialog mode, captions and manager label. Reject extra members, nested overrides, missing scripts and duplicate campaign settings.
- Test the forbidden Lua tokens inside an allowed member separately from the file list.
- Both observer modes reject injected supply-order and regional XML. `RebuildTest` follows the offline region → state → avatar generator → basic price and tooltip links, not engine behaviour.
- Observer packaging reads committed inputs from HEAD; use a tip containing the tested mod sources.

## Side effects
- Temporary directories hold fake archives, mounts, logs and scratch prefixes. Tests clean them up.
- CLI tests spawn local Python interpreters. The separate smoke guard fixture uses short inert child processes.
- `tools/check` writes private reports under `work/`. No result certifies gameplay or hardware behavior.
