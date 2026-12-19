# Shared V2 tools
## Interface
- `tools.finish --TEST rain` seals [waterlogged airfields](../../docs/tests/rain.md); `--TEST reserve` checks the stock fares and movement tiers before sealing [Reserve Trains](../../docs/tests/reserve.md). `package.campaign_archive` registers one rule at a time. Check the extracted labels and object references against stock. Neither accepts scale, Lua or campaign binding.
- `tools.finish --TEST route` calls `package.route_archive` on the private [crossing](../../docs/tests/route.md). Encode reviewable UTF-8 `ID<TAB>English` TSV rows with `fallback_labels` and `english_table` only at seal. The flat room contains eight independent assets. Replay the extracted HUD before sealing. `--TEST march` sets `march=True`: the same field and reader plus the empty tactical opponent from `silent`. No campaign or player kit.
- For map authoring and forecasts see [map tools](../maps/README.md).
- `thermal.sensor()` locates CPU Tctl. `read(path, window)` raises on refusal. Share one `Window` through the run. `allowed(mC)` checks only immediate limits.
- [TEST panel](../../docs/tests/panel.md): `python3 -B -m tools.twwf.panel --TEST P12 map M04a` emits one private frame row on stdout, never input or gameplay.
- `validation` provides `SEATS`, `require`, `number`, `integer`, `label`, `unique`, `one` and `text`; `tools.sim.data` re-exports them.
- `python3 -B -m tools.twwf.game_data` reads private `--stock work/game/ModTools/src --manual work/web/manual.txt` by default. CI `--project-only` checks XML links and Lua API usage against declared project imports only. Both use luacheck’s parser, never execute or copy game code.
- Only `MapScripts/V2_Handover.lua` gets the extra campaign and garrison API declarations in project-only checks. Private checks still resolve the actual exported names.
- `sim.probe(model, case, radius)` scores paired routes for a `Scenario`; the model supplies the solver. `economy.Account` models paid orders, attacks and research; `holdings` projects local stocks after one loss. Hypothesis checks these offline assumptions, not game behaviour.
- `package.english_table(strings)` writes ordered IDs with English in all 20 locale columns. `package.archive_check(files, out, basename, validate)` seals a normal ZIP; `player_only` excludes TEST code and clock overrides on write and read.
- `python3 -B -m tools.finish --TEST clock --multiplier 11` (or 40) uses `package.finish_archive`: TEST-only May clock, not `--TEST attacker --scale 1` (forced). No install.
- `--TEST hq --multiplier 40` (or 11) requests only opposing HQ destruction. `--TEST offer` requests German surrender at ×11. `--TEST salvage` adds [one capture](../../docs/tests/salvage.md) on A via `package.salvage_archive`; check both the extracted offer and the isolated capture. Like `--TEST wallet` it takes neither parameter. `package.wallet_archive` seals the [Belleau budget observer](../../docs/tests/wallet.md) only.
- `--TEST duty` seals the [entry matrix](../../docs/tests/duty.md). Private Belleau only: three server names, two data paths, two XML delegates and the direct tactical script. Pinned stock inputs, inert imports, unchanged strategic binding.
- Private `--TEST silent` takes neither parameter. `package.silent_archive` adds only a comment-only tactical entry and the flat `Data/XML` personality override to the [Belleau wallet test](../../docs/tests/silent.md), with a distinct General TEST identity. No campaign use.
- `--TEST approach` seals [HQ shadow](../../docs/tests/approach.md) via `package.approach_archive`. Flat tactical binding and one passive rule. Replay the extracted wrapper. No strategic or player build changes.
- `--TEST entry` takes neither parameter. `package.entry_archive` checks all three stock digests, changes just the two active personality paths and seals the [passive witnesses](../../docs/tests/ai-entry.md). No policy, map overrides, activation or daily inclusion.
- `--TEST layers` takes neither parameter. `package.layers_archive` checks the [private sample edits](../../docs/tests/layers.md), not a player field.
- `--TEST ground` (or `dig` for the stock-age control) takes neither scale nor multiplier. `package.ground_archive` seals [one scheduled field pair](../../docs/tests/ground.md) from the checked editor workspace; unknown layers fail closed.
- `python3 -B -m tools.daily` seals the two authenticated skirmish kits only. Compare the extracted pair to both originals, check the selector on that tree and replay both entry scripts separately.
- `tools.daily --relief` **instead** seals [one campaign assignment](../../docs/RELIEF.md). `package.relief_files(rev,tile)` generates the single A binding; `verify_relief(files,rev)` requires exactly that registration and the nine reviewed Lua blobs. Replay from the extracted archive against stock.
- `tools.daily --integrated` seals [General 0.13](../../docs/TRIAL.md) from the exact played 0.6 and 0.12. `package.combine` and `verify_trial` limit changes to manager XML, art and registration. Validate the new tile and skirmish projection against both solos and replay the extracted campaign in place.
- Historical `package.depot_daily(rev,pair)` adds the 0.11 site to a 0.6 pair. `verify_depot(files,pair,sources,rev)` checks the extracted delta against both pinned controls. `historical=True` selects the separate 0.10 request in both functions, never in the daily CLI.
- `depot_stock(src)` checks stock Depot I, its price, both build lists, the original two unlocks and discount targets. Run the unmodified pair selector separately. No claim of in-game order or price.
- Historical `package.front_daily(rev,first,second,tile,description)` adds one battle-age scalar and two tactical bindings. `package.front_stock(src)` checks the private baseline; `verify_front(files,first,second,rev)` checks registrations, probe blobs and both byte-pinned solo kits. Rebuild and re-pin after formatting their Lua.
- `package.memory_observer(rev,tile,receipt=False)` checks literal flags independent of spacing; `verify_memory` checks the full campaign registrations.
  `python3 -B -m tools.observer --receipt` opts into one diagnostic dialog, never region writes.
- `package.rebuild_fragment(rev)` returns offline XML roots by registration kind. Never installed.
- `game.install(pin)` checks a daily ZIP and returns a new, uninitialized scratch prefix. See `tools/daily.py`.
- `python3 -B -m tools.twwf.ledger [--at YYYY-MM-DDTHH:MM:SSZ]` reports count and clocks. `--check` checks PROGRESS; only `--write` refreshes its summary line.
- `ledger.check_changes(previous,current,branch)` takes parsed ledgers and a verified PR ref (`--base SHA --branch REF` in CI); only same-repo `w/E<number>` can promote.
## Invariants
- Stop at Tctl ≥95°C immediately or ≥92°C continuously for 10 seconds. Reset the interval below 92°C. Require a valid positive reading. No separate cooldown threshold. Host admission, namespace watchdog, sparse evidence and legacy smoke guard share `thermal.py`.
- `Scenario` requires two ordered objective pairs. Route scores and masks are not game results. `sweep(path, goal, full=False, *, size, pixel, band, radius, clear)` binds the five grid options by name only.
- Seal only reviewed members; never install over another tree. No Steam, personal profile or real-game operations.
- `features.json`: new credit needs matching evaluator ID and evidence UTC in the linked `docs/tests/*.md` note or simple heading section. P5 alone predates evaluation. `pending_tests` tracks original implementation UTC until real test or explicit cut. Both clocks show overdue, not a merge failure.
## Side effects
- `thermal.safe(path, window)` prints samples; `monitor` terminates the editor driver on refusal.
- Map staging, simulator exports and packaging write selected private outputs, never tracked game files.
- `tools/check` exercises [offline controls](tests/README.md). See [architecture](../../ARCHITECTURE.md).
