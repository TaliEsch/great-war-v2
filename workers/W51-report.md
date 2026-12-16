# W51 · nightly reports (inactive)
- Lead: [setup and limits](../tools/lint/nightly.md). No activation, live lock access, game/editor run or PR mutation gate.
- Persistent startup + 03:00 local wake; dated backlog while paused, two active hours per night, no morning cutoff. Only complete/no-change moves the revision.
- 22 synthetic scheduler/scope/replay controls; Ruff 0.14.10, symilar and offline `systemd-analyze --user verify` with a private stand-in HOME. Live user-manager sandbox not exercised.
- Staged private pilot on master `447f458`: fake game lock → clear → 85°C stop → resume. 132 serial Python/Lua mutants, 23 survivors, ~10 active seconds; queued follow-up reported no changes.
- Survivor tasks: probe `Util.lua:12` inclusive bounds, `Util.lua:23` 128-byte limit and `validation.py:26` blank/200-character labels. Check equivalence before adding assertions.
- Review rerun `2f9bfdc`: same counts and no-change follow-up. Mutant CPU timeouts count and continue; baseline timeout and external kill retain the revision. SIGTERM cleans up stopped workers.
