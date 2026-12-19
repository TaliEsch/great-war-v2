# Private host runner · migration contract

## Interface
- Read `../../../RUNNER-SAFETY.md` on the host and the [owner rules](../../OWNER-DECISIONS.md#evening-16-dec-2026--lead-owns-runner-and-testing).
- `../real-game-run --mod <pinned ZIP> [fixture option] [minutes]` owns game.lock and both editor slots. `game-session` is internal. Minutes: 1–30 (default 15); exactly 45 only with lead approval for two battles on sealed Ground, Dig or [the P87 salvage return](../../workers/P87-contract.md) (`d1bebe5d19f1` only), no fixture. No extension, no idle time.
- `game-ready` requires a resident Steam client (not its transient launch wrappers), current-session offline UI startup including Success, Logged Off connection history without reconnect, no contradictory sync flags, owner pause clear and a safe sample from pinned `thermal.py`. Only a dispatched P worker runs a cleared test. The lead coordinates; only the independent evaluator grades and promotes.
- `game-shot <out.png>` observes the whole desktop. Use a fresh simple name in `play-evidence/<run>/` beside the invoked entry, e.g. `../game-shot ../play-evidence/P1/A.png`.
- `game-key esc|enter|space|assign-one|select-one|pan-south` and `game-click X Y [left|right]` take one action. `game-click --hover X Y` moves without clicking and still confirms the same foreground window. Never combine it with a button. Use canonical decimal X=1..1279 and Y=1..719. Invalid input exits 2 before motion.
- In a confirmed tactical view only, `assign-one` (Ctrl+1) and `select-one` (1) each send one fixed group action in one request. P86b alone may use `pan-south` on the strategic map before selection: one fixed Down press and release, 160 ms delay, no caller timing. Verify movement visually. A successful command does not prove movement or group membership. No retries or separate modifier actions.
- `game-front-check` and both inputs exit 1 on focus refusal (`BLOCKED`). An input command error exits 3: outcome unknown, stop and report, **no recovery**.
- `game-focus` (no arguments) recovers the game. Exit 0: inspect a fresh shot; 1: screenshot/report, no input; 2: no matching game window, stop; 3: bad usage.
- Runner-only `game-markers <parent-pid>` logs UTC transitions; PID changes log exit before restart.
- `game-replay P<number>[suffix] notice|manager|belleau|infantry|campaign|soldier|continue|briefing|front|return`: one [segment](../../docs/tests/fast-return.md#checked-route-to-battle) inside a live run. 0 inspect (notice already past on IWM/menu: no input), 1 mismatch, 2 bad arguments, 3 guard/error: never repeat. Fixed private references, one-use `auto-*.png` pairs and UTC stdout. Only frame mismatches get up to five observations over about eight seconds; never repeat an action.
- `game-replay P<number>[suffix] campaign --side allied --year 1916 --difficulty trainee|soldier` starts at the **main menu after** P verifies the kit and closes the manager. For Central Powers use `--side central --year 1916 --difficulty trainee` only. Check faction before choosing the year and starting. All three options in order; bare legacy routes still start in specific managers. Inspect handoff.
- Bind stdout directly to `../play-evidence/P<number>[suffix]/runner.log` beside append-only `phase.log` (owned 0700 directories, private regular 0600 files). A standalone `STOP` anywhere in the phase record, evidence loss or 225 seconds without new phase bytes requests guarded shutdown (75), not a normal exit.
- No recovery option. Never reuse a retained snapshot. A surviving mod journal blocks cleanup confirmation even if removal reported success.
- See [staged migration](../../ARCHITECTURE.md#runner-ownership-and-migration); activate only a pinned reviewed snapshot while idle, with rollback available.

## Invariants
- Before first launch require the offline login sequence and logged-off connection history. If no Great War or login markers exist in the cloud log, require it to begin with sync initialization; local cache activity afterward is not offline evidence. `game-session` adds `--launched UNIX_SECONDS` to `game-ready --track TOKEN` at first client detection or after ten seconds, whichever comes first. Require the current launch’s Great War offline failed sync, not a prior game or exit. Retain the check through restarts and drain.
- Private offline single-player only. No login, secret, Steam settings or Cloud changes.
- One game or editor at a time. Stop or refuse on missing/invalid readings, Tctl ≥95°C immediately or ≥92°C continuously for 10 seconds. `game-ready --track TOKEN` returns a sample and the next monotonic token on success. `game-session` retains it across all admissions, restarts and drain, logs samples and peak. A readiness failure skips the normal termination grace period. No CPU changes.
- Guard restores saves and verifies cleanup; player settings and remotecache persist. A stale marker blocks new runs. Use a separate `.game-session-snapshot` and retire its proof only after cleanup. Allow 180 seconds for shutdown only, not extra play. Uncertain closure after a bounded drain blocks live restoration. No manual access.
- Migration targets below are not drop-in replacements for existing external mod/fixture helpers.
- `game-fixture import|capture NAME ZIP`: gated runner only, one exact-build TEST fixture.
  Requires `TWWF_GUARDED_RUN=1`, absolute `TWWF_GUARD_U`, `TWWF_GUARD_S` (plus `.ok`), `TWWF_FIXTURES`, `TWWF_ACF`; exits 0 verified copy, 2 usage, 3 refusal.
- `real-game-mod install ZIP|remove`: runner only, under the game lock with `TWWF_GUARDED_RUN=1`. No direct writes to game paths. The player-only scan also excludes surrender event shortcuts.
  Use physical absolute paths for ZIP, `RGM_MODS` and `RGM_STATE` (persistent journal outside Mods). Reserve `.stage` and `.prior` journal siblings.
  Mods and journal must share a filesystem with existing parents owned and writable only by the runner user.
- Only exact two-field daily (`V2`) or TEST (`V2_TEST`, state on both leaves, finish or clock only on A; clock tag must match XML, no fixtures) layouts. Reject clock overrides in V2. Verify revision, manifest and readback.
- Runner must match logged SHA-256 to the approved pin before launch. Run `remove` on recovery and teardown to restore prior mods; stop on error.
- [Desktop policy](../../OWNER-DECISIONS.md#17-dec--dedicated-desktop) allows replay, typing and recovery. Take evidence at checkpoints, not per click. Never touch Steam controls or credentials.
- Shared guard requires closed Activities and a stable active XID with an exact game WM_CLASS field. Recheck the same XID after motion. These samples are not atomic.
- Recovery only requests Shell overview close and one game activation; no keys, clicks or fallback. Missing, ambiguous or timed-out probes cannot clear input.
- No helpers, test shortcuts, logs or fixtures in any player build. No publication.
- CI and worker tests use synthetic data and fake commands, never the real desktop.

## Side effects
- No automatic install, game launch, input or changes to host entry points on checkout.
- After confirmed drain and cleanup attempts, `game-logs RUN START_NS` uses the host `.game-log-source` pin (0400, physical directory relative to home, attest before release) to copy the installed `log/` read-only into private `RUN/log/` with `engine.sha256` (flat regular `.txt` files including numeric rotations, ≤2 GiB, 45 s timeout). No links or overwrite. Copy errors return runner status 75. Keep any partial data private; do not infer absence from it.
- `runner.log` lists UTC-window counts, not raw messages. Separate probes, binary opens and alternate resolutions. Copied histories can span runs. All evidence stays outside git.
- Shot requires an owned, non-shared-write root and 0700 run; no links or overwrites. Host `~/bin/claude-screenshot` and ffmpeg produce private 0600 `-full.png` and 1280×720 preview files. Only synthetic commands in `test_runner_input.py`.
- Python 3 input helpers load the resolved sibling guard. Desktop calls time out at 3 s each (15 s per capture/resize); marker output excludes titles and other app names.
