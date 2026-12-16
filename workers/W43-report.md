W43 · Reviewed-source candidate only; no live tooling or deployment. Fourteen synthetic staging/rollback tests (`python3 -B -m unittest tools.twwf.tests.test_runner_mod`).
Under game lock set `TWWF_GUARDED_RUN=1`, physical absolute `RGM_MODS` and persistent `RGM_STATE` journal filename outside Mods; existing owner-only-writable parents, same filesystem. Reserve `.stage`/`.prior` siblings.
`real-game-mod install ABSOLUTE_ZIP` checks exact two-field daily or #48 TEST layout (state on both leaves, finish on A only) + manifest; runner must match logged SHA-256 to the approved pin before launch.
Run `real-game-mod remove` on recovery and in teardown. Stop on any failure; unjournalled staging or changed contents block reuse for private review.
