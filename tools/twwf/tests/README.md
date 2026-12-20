# Shared tools · offline controls
## Interface
- [Token](../../../docs/tests/token.md) checks one isolated Allied restart binding over Day 6 doubles. Reject changed start data and inclusion in a player build.
- `test_package.py` checks the isolated rain seal, single blocked tier, registration, text and daily rejection. It also checks the isolated Reserve Trains seal, both list overrides and refusal on a changed stock tier table. Check Intel’s one-start setter against the unlimited baseline, Agent Housing against the P93 objective and About Face’s single upgrade against stock options, prices and brushes. `test_game_data.py` rejects non-settable attributes and unknown blocked structures.
- Run `tools/check` at the repository root under a [heavy claim](../../../ARCHITECTURE.md#check-environment); likewise for focused runs such as `python3 -B -m unittest tools.twwf.tests.test_thermal`. `registered(*cases)` checks discovery counts without changing order or filters.
- `test_thermal.py` exercises admission, monitoring, spikes, continuous heat across restarts, sparse evidence and lost sensor readings. `test_game_session.py` checks token handoff, peak and post-cleanup reporting with inert commands. `test_game_logs.py` checks private copies, launch boundaries, redaction and link refusals in fake homes.
- `test_mutation.py` checks the nightly queue, pauses, cleanup and replay outcomes with fakes only; no real mutation campaign in CI.
- See [map controls](../../maps/tests/README.md) for editor, field and selector coverage.
- `test_sim.py` supplies alternate geometry. `test_economy.py` uses Hypothesis 6.151.9 for deterministic reserve costs, order limits, capture conservation and bounded RP; compare [P5](../../../docs/tests/preparation.md) separately.
- `test_panel.py` covers exact glyphs, phase separation, filtered tactical rows and private TEST paths using only synthetic frames.
- `FinishTest` uses synthetic AI pointers to check M1 source pins, exact payload, path edits and TEST isolation, including the isolated flat tactical-only comment, server spellings, XML delegates, data and commander imports and unchanged Belleau readings. The Approach kit must contain only the passive tactical entry, its stage witnesses, unchanged block modules and packaging. `march` must preserve the route, reject a binding collision and replay the extracted reader. Also checks the 11/40 clock and HQ pairs, the fixed ×11 surrender offer and its delayed-event checks, isolated X capture leaf and ownership setter exclusion, fixed TEST payload, choices, exclusion from normal builds and scratch rejection. `tools/lua/finish.lua` tests both sides and scales, phase order, command trench identity, ownership, HUD status and refusal. `test_state.lua` checks text fallbacks. Sites keeps only the A deployment reader and stock-age bindings; check every path and both entries. Sealing checks cloned PG flags and both HUDs.
- `test_game_data.py` rejects unscoped HQ garrison reads and missing private exports even for the declared handover entry.
- `test_game_data.py` supplies synthetic XML, pglua exports and manual headings; checks ID namespaces, unresolved references, lexical bindings, callbacks, aliases, dynamic keys and absent inputs.
- `test_package.py` and `test_game.py` exercise config spacing, archive selection, sealing and scratch install. `SkirmishDailyTest` rejects both depot packages and a stray campaign registration in the trial pair.
- `test_runner_ready.py` checks resident vs transient launch identities, offline and thermal refusal. `test_game_session.py` exercises relative paths, import, flock, stale journals, failed snapshots, restart, P64 operator STOP, silence, evidence loss, heat during drain, the exact salvage return filename and 45-minute cutoff, bounded teardown and cleanup using fake commands only; no desktop or deployment. A fake retained transaction must refuse the retired P77c option even with matching files. A residual journal after nominal removal blocks subsequent runs.
  `test_runner_input.py` checks focus and input guards, including motion-only tooltip reads, fixed strategic and research taps and exact group 1 events without retries; `test_replay.py` checks bounded observation retries without repeated actions, campaign options, optional notice, bounded routes, wrong date, difficulty, map and loadout selection, preview and screens, lost focus, guards and pins with generated pixels; `test_runner_fixture.py` round-trips a synthetic save against a sealed `finish_archive` ZIP. `test_runner_mod.py` checks swapped scalars, mismatched clock tags, ZIP staging, rollback and prior-mod restoration. `test_runner_engine.py` verifies Step 0 staging, interrupted withdrawals, byte restoration and session guards on disposable roots without launching the game.

## Invariants
- `test_quality.py` uses mock formatters in a temporary Git repo and checks installer guard failures without downloads and read-only lint scope.
- `test_ledger` uses disposable Git repositories, synthetic notes, UTC edges and PR identities to check independent clocks, drift, proof, role changes and the exact historical exception.
- Only an independent evaluator grades gameplay, never the lead or tests.
- Shared fixtures use synthetic inputs, mocks and tracked sources. Legacy field, editor, simulator and map suites run separately. Only local checks compare the private placement radius, skirmish and historical examples; no live game, editor, desktop or personal files.
- A recorded refusal is not a launch. Count samples at both admission checks and exercise the independent running watchdog.
- Exercise 91,999 and 92,000 millidegrees explicitly, not values derived from the implementation.
- Check lost and malformed inputs before child creation as well as during a run. No unconditional test skips.
- `CombinedTrialTest` checks both pins, sealing, guide, collisions and member changes. Require the new tile in the selector projection. The separate day kits remain controls.
- `DepotTest` retains the historical delay controls and rejects mismatched base pairs. `SiteTest` checks the site, both faction appends, ordered unlocks, locale rows and exact readback without the delay.
- `DepotStockTest` mutates synthetic tier, price, build, discount and research inputs, including the three canteen baselines. `test_ration_sidings` matches each tier to its tooltip without price or unlock overrides. `test_volunteer_railheads` checks the stations, descriptions and exact pair for each side. `ReferenceTest` resolves variants, modifications, upgrades, build lists, faction unlocks and generated text.
- `FrontTest` checks the battle-age scalar, registrations, all missing/colliding inputs, Lua bindings, text width and both pinned fields.
  `tools/lua/front.lua` supplies independent count, raw ID and entry cases, including contradictory reports.
- `ReliefTest` rejects missing or altered scripts, additional registrations and routing to a different tactical map. Check archive replay paths, sealed guide and separation from the default daily without launching.
- Receipt tests reject mismatched dialog mode, captions and manager label. Reject extra members, nested overrides, missing scripts and duplicate campaign settings.
- Test the forbidden Lua tokens inside an allowed member separately from the file list.
- Both observer modes reject injected supply-order and regional XML. `RebuildTest` follows the offline region → state → avatar generator → basic price and tooltip links, not engine behaviour.
- Observer packaging reads committed inputs from HEAD; use a tip containing the tested mod sources.

## Side effects
- Temporary directories hold fake archives, mounts, logs and scratch prefixes. Tests clean them up.
- CLI tests spawn local Python interpreters. The separate smoke guard fixture uses short inert child processes.
- `tools/check` writes private reports under `work/`. No result certifies gameplay or hardware behavior.
