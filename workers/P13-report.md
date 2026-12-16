# P13 · May checkpoint discovery · 16 Dec 2026 UTC

- Goal: load a clean May checkpoint and see whether the same route changes in June after either settled result.
- One guarded offline import on build 17044257, pinned TEST revision `5dd5f0420cd8`; archive digest and internal manifest matched. Runner verified staging.
- O01a–h: no warning observed; only `V2_TEST attacker 1` Loaded, TEST tile present. No reactivation or restart. Startup focus returned on its own (22:25:42–44), before input.
- O02d–e: campaign poster opened the current campaign panel, not the Continue action. Allies, May 1916, Trainee, 6,000 Gold and 2,000 Supply shown there only.
- O03a: Load Different Game showed a matching entry, but not an isolated list. Stopped before selecting any slot; no Continue or retry.
- No actual load, map, order, settlement or deployment observed. No state rows. Discovery alone does not establish checkpoint usability or a return result.
- O10a: the privacy mask left no clear exit control. No further input; left shutdown to the runner.
- Runner stopped the client at its time limit (exit 4), removed TEST and confirmed restoration with settings retained.
- Next: establish whether a guarded import can present only the test entry before planning another load.
