# Private host runner · migration contract

## Interface
- Read `../../../RUNNER-SAFETY.md` on the host and the [owner rules](../../OWNER-DECISIONS.md#evening-16-dec-2026--lead-owns-runner-and-testing).
- The external `../real-game-run --mod <zip> [minutes]` remains the play-test boundary.
- Only a dispatched P worker may run a cleared test; the lead reviews private evidence.
- `game-shot` is observational. Only `game-focus` may recover from lost focus.
- `game-front-check` guards every `game-key` and `game-click` (twice for a click).
- [Worker protocol](../../workers/README.md) covers current external commands and statuses.
- The reviewed migration is staged, not automatic deployment. See [architecture](../../ARCHITECTURE.md#runner-ownership-and-migration).

## Invariants
- Private offline single-player only. No login, secret, Steam settings or Cloud changes.
- One game or editor at a time. Stop or refuse on missing heat reading or Tctl ≥92°C.
- Guard restores saves; player settings and remotecache persist. No manual access.
- `game-fixture import|capture NAME ZIP`: gated runner only, one exact-build TEST fixture.
  Requires `TWWF_GUARDED_RUN=1`, absolute `TWWF_GUARD_U`, `TWWF_GUARD_S` (plus `.ok`), `TWWF_FIXTURES`, `TWWF_ACF`; exits 0 verified copy, 2 usage, 3 refusal.
- `real-game-mod install ZIP|remove`: verified temporary staging with rollback only.
- Verified temporary mod staging only. Clean up on exit; no direct writes to game paths.
- Diagnostics never authorize input. If in doubt about foreground, do not send input.
- No helpers, test shortcuts, logs or fixtures in any player build. No publication.
- CI and worker tests use synthetic data and fake commands, never the real desktop.

## Side effects
- No automatic install, game launch, input or changes to host entry points on checkout.
- Approved run logs, screenshots and fixtures stay in private evidence outside git.
- Activate only a pinned reviewed snapshot, while idle, with rollback available.
