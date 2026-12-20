# Campaign restart · private TEST only

Can a new Allied campaign remember **one string and one 16 KiB field** after the game closes? A process-local value, a return from battle or the same server loading twice cannot answer this. This is a storage control, not evidence of persistent trenches.

`python3 -B -m tools.finish --TEST token` authenticates Day 6 and checks build 17044257’s Allied 1916 instance before sealing **General V2_TEST token**. Keep the two existing registrations. Add one `Modify` binding to [V2_TESTToken](../../tools/lua/V2_TESTToken.lua). Forward the stock strategic `Main` once, then observe. No orders, gameplay edits, save-file I/O or player-build dependency. The separate link is experimental. Never install by hand. Only the assigned guarded test may use a new disposable campaign and its own identified save. No other saves, battles or turns.

## Evidence for the assigned test

Use the identical seal for both sessions. Require stock campaign startup, a distinct new server after full shutdown, explicit load of that test save, normal controls, both sets of receipts and clean removal and restoration. Match each `P107` line to the correct campaign start. Do not assume console output reaches the logs.

- **New:** `new=P107_SAVED_OK`, `bytes_16384_exact=true`, `ping=ok`, `info=table`, `clear=true`, `set=true`, `after=P107_SAVED_OK`.
- **Reload:** `load=P107_SAVED_OK`, `bytes_16384_exact=true`, `ping=ok`, `info=table`, `before=nil`, `set=true`, `after=P107_SAVED_OK`. Observe the empty key before writing. No clear on load. A missing token, stale key, error or wrong return count cannot authorize a refill.

Require both full sequences without errors. Separate the saved string, exact field comparison and RAM refill. Missing or conflicting evidence is not success. On load the reader neither repairs the strings nor copies them from RAM. It regenerates an independent comparison string: 128 different synthetic trench records of 128 bytes each, including LF. Equal length with different contents fails. Only the short token goes through transient storage. No claim about a whole campaign’s capacity, placement, ownership, damage, other saves or real works.

`front_memory.lua` with `token` replays the sealed script in the shipped sandbox with the stock strategic entry and host doubles. `test_token.lua` copies plain strings between fresh environments and checks truncation, corruption, stale RAM and missing or failed reads. No actual serialization or game runtime in that replay.
