# Shared V2 tools · offline and private editor
## Interface
- Import `tools.twwf` modules from the checkout root. Example: `mapio.recipe('bourlon/height')` returns a validated Job, not a launch. `mapio.py` reads `maps/editor.json`, pins steps and handoffs, prepares overlays and checks reopened evidence. `mapio.directory(path)` yields a directory fd without following links.
- `mapio.position` places a marker or child and its +75 parent with elevations from the caller; `inventory` checks explicit playable bounds or the default full field.
- `isolate.main(tag, name, version=None)` is internal to `tools/editor/launch`; the wrapper owns the editor slot. `held(pid)` checks both slots independently for an exclusive flock. `drive.validate(text, mode)` checks editor commands. Only the isolated driver executes them.
- `thermal.sensor()` locates CPU Tctl. `read(path)` raises on refusal; `allowed(mC)` checks a sample in millidegrees.
- `screen.py` measures masks and alignment; `python3 -B -m tools.twwf.screen --root DIR baseline/view candidate/view` compares the second view with the first.
- [TEST panel](../../docs/tests/panel.md): `python3 -B -m tools.twwf.panel --TEST P12 map M04a` emits one private frame row on stdout, never input or gameplay.
- `validation` provides `SEATS`, `require`, `number`, `integer`, `label`, `unique`, `one` and `text`; `tools.sim.data` re-exports them.
- `python3 -B -m tools.twwf.game_data` reads private `--stock work/game/ModTools/src --manual work/web/manual.txt` by default. CI `--project-only` checks XML links and Lua API usage against declared project imports only. Both use luacheck’s parser, never execute or copy game code.
- `variant.forecast(xml, visit, multiplier=None)` reads private XML by directory (`str` or `Path`); [CLI](../../docs/tests/selector.md) returns candidates, never proof.
- `sim.probe(model, case, radius)` scores paired routes for a `Scenario`; the model supplies the solver. `economy.Account` models paid orders, attacks and research; `holdings` projects local stocks after one loss. Hypothesis checks these offline assumptions, not game behaviour.
- `package.english_table(strings)` writes ordered IDs with English in all 20 locale columns. `package.archive_check(files, out, basename, validate)` seals a normal ZIP; `player_only` excludes TEST code and clock overrides on write and read.
- `python3 -B -m tools.finish --TEST clock --multiplier 11` (or 40) uses `package.finish_archive`: TEST-only May clock, not `--TEST attacker --scale 1` (forced). No install.
- `--TEST hq --multiplier 40` (or 11) requests only opposing HQ destruction. `--TEST offer` requests German surrender at ×11. Like `--TEST wallet` it takes neither parameter. `package.wallet_archive` seals the [Belleau budget observer](../../docs/tests/wallet.md) only.
- `package.front_daily(rev,first,second,tile,description)` adds one battle-age scalar and two tactical bindings. `package.front_stock(src)` checks the private baseline; `verify_front(files,first,second,rev)` checks registrations, probe blobs and both byte-pinned solo kits. Rebuild and re-pin after formatting their Lua.
- `package.memory_observer(rev,tile,receipt=False)` checks literal flags independent of spacing; `verify_memory` checks the full campaign registrations.
  `python3 -B -m tools.observer --receipt` opts into one diagnostic dialog, never region writes.
- `package.rebuild_fragment(rev)` returns offline XML roots by registration kind. Never installed.
- `game.install(pin)` checks a daily ZIP and returns a new, uninitialized scratch prefix. See `tools/daily.py`.
- `mapio.evidence(work, tag, step=None)` defaults to height; pass a registered local step for a layer run.
- `screen.stepped(before, after, stands, colors)` returns solid and full masks from exact half-open strip unions, one calibrated RGB per stand.
  `screen.strips(stands, inset=0)` names paired viewport actions; positive inset targets one interior Brush point per stand.
  Probe two sits below the overlap; author drags split button release into a bounded command.
- `python3 -B -m tools.twwf.ledger [--at YYYY-MM-DDTHH:MM:SSZ]` reports count and clocks. `--check` checks PROGRESS; only `--write` refreshes its summary line.
- `ledger.check_changes(previous,current,branch)` takes parsed ledgers and a verified PR ref (`--base SHA --branch REF` in CI); only same-repo `w/E<number>` can promote.
## Invariants
- One cutoff: refuse or stop at Tctl ≥92°C. Require a valid positive reading. No separate cooldown threshold. Host admission, namespace watchdog, sparse evidence and legacy smoke guard share `thermal.py`.
- Fail closed on lost sensors. An editor abort exits the driver; the namespace reaps its children.
- Require a private physical work directory, slot and prefix lock, reviewed binaries, and read-only Data. A field recipe is data, not an arbitrary script path. Keep handoffs immutable and use fresh run tags.
- Only `author` can edit a sparse duplicate. `layer` names an earlier save with two digest pins; reopen on a fresh copy read-only via both mount paths. Retry gates are not proof.
  Author and pinned reopen require the private run copy. Sparse `steps` reuse requires same field and digest, no alias chains.
- `Scenario` requires two ordered objective pairs. Route scores and masks are not game results. `sweep(path, goal, full=False, *, size, pixel, band, radius, clear)` binds the five grid options by name only.
- Seal only reviewed members; never install over another tree. No Steam, personal profile or real-game operations.
- `features.json`: new credit needs matching evaluator ID and evidence UTC in the linked `docs/tests/*.md` note or simple heading section. P5 alone predates evaluation. `pending_tests` tracks original implementation UTC until real test or explicit cut. Both clocks show overdue, not a merge failure.
## Side effects
- Before editor launch, `isolate.inkling` can stop an active `llama.service` in user and system managers. It does not restart it.
- The editor wrapper starts isolated processes and writes private working files, traces and images. Its namespace links NumPy's BLAS and LAPACK alternatives to read-only `/usr` libraries.
- `thermal.safe(path)` prints samples; `monitor` terminates the editor driver on refusal.
- Map staging, simulator exports and packaging write selected private outputs, never tracked game files.
- `tools/check` exercises [offline controls](tests/README.md). See [architecture](../../ARCHITECTURE.md).
