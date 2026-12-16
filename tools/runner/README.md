# Private host runner · migration contract

## Interface
- Read `../../../RUNNER-SAFETY.md` on the host and the [owner rules](../../OWNER-DECISIONS.md#evening-16-dec-2026--lead-owns-runner-and-testing).
- The external `../real-game-run --mod <zip> [minutes]` remains the play-test boundary.
- Only a dispatched P worker may run a cleared test; an independent evaluator grades it.
- Under the game lock only: `real-game-mod install ZIP` or `real-game-mod remove` with `TWWF_GUARDED_RUN=1`.
- Supply physical absolute paths for ZIP, `RGM_MODS` and `RGM_STATE` (persistent journal file outside Mods).
- Mods and journal must share a filesystem, with existing parents owned and writable only by the runner user.
- Reserve the journal’s `.stage` and `.prior` siblings. Run `remove` on recovery and in teardown; stop on error.
- `game-shot` is observational. Only `game-focus` may recover from lost focus.
- `game-front-check` guards every `game-key` and `game-click` (twice for a click).
- [Worker protocol](../../workers/README.md) covers current external commands and statuses.
- The reviewed migration is staged, not automatic deployment. See [architecture](../../ARCHITECTURE.md#runner-ownership-and-migration).

## Invariants
- Private offline single-player only. No login, secret, Steam settings or Cloud changes.
- One game or editor at a time. Stop or refuse on missing heat reading or Tctl ≥92°C.
- Guard restores saves; player settings and remotecache persist. No manual access.
- `game-fixture import|capture NAME ZIP`: gated runner only, one exact-build TEST fixture.
- Only exact two-field daily (`V2`) or #48 TEST (`V2_TEST`, state on A and B, finish only on A) ZIP layouts.
- Staging verifies revision, manifest and readback. Runner must match logged SHA-256 to the approved pin before launch.
- No direct writes to game paths. Journalled rollback restores prior mods; unexpected content blocks reuse.
- Diagnostics never authorize input. If in doubt about foreground, do not send input.
- No helpers, test shortcuts, logs or fixtures in any player build. No publication.
- CI and worker tests use synthetic data and fake commands, never the real desktop.

## Side effects
- No automatic install, game launch, input or changes to host entry points on checkout.
- Approved run logs, screenshots and fixtures stay in private evidence outside git.
- Activate only a pinned reviewed snapshot, while idle, with rollback available.
