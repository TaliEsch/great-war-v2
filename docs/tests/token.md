# Campaign restart · private TEST only

Can a new Allied campaign remember **one short token and a 16 KiB field of 128 rows** after the game closes? A process-local value, a return from battle or the same server loading twice cannot answer this. This is a storage control, not evidence of persistent trenches.

`python3 -B -m tools.finish --TEST token` authenticates Day 6 and checks build 17044257’s Allied 1916 instance before sealing **General V2_TEST rows** (SAVE / ROWS). Keep the two existing registrations. Add one `Modify` binding to [V2_TESTToken](../../tools/lua/V2_TESTToken.lua). Forward the stock strategic `Main` once, then observe. No orders, gameplay edits, save-file I/O or player-build dependency. The separate link is experimental. Never install by hand. Only the assigned guarded test may use a new disposable campaign and its own identified save. No other saves, battles or turns.

## Ordinary first save

**Do not use the previous single-string kit.** P111b reproduced a first-save crash with no link. The new kit stores the same field bytes in `V2_TESTSave.field` as an array. Each string is 128 bytes including LF. [P112](../../workers/P112-contract.md) tests only the first autosave, not the procedures below. On an ordinary launch only the first two new-campaign lines are possible. Neither a menu nor a client save event is evidence of completion.

## Evidence for the separate restart test

Use the identical seal for both sessions. Require stock campaign startup, a distinct new server after full shutdown, explicit load of that test save, normal controls, both sets of receipts and clean removal and restoration. Match each `P107` line to the correct campaign start. Do not assume console output reaches the logs.

- **New:** `new=P107_SAVED_OK`, `bytes_16384_exact=true`, `ping=ok`, `info=table`, `clear=true`, `set=true`, `after=P107_SAVED_OK`.
- **Reload:** `load=P107_SAVED_OK`, `bytes_16384_exact=true`, `ping=ok`, `info=table`, `before=nil`, `set=true`, `after=P107_SAVED_OK`. Observe the empty key before writing. No clear on load. A missing token, stale key, error or wrong return count cannot authorize a refill.

Require both full sequences without errors. Separate the saved string, exact field comparison and RAM refill. Missing or conflicting evidence is not success. On load the reader neither repairs the strings nor copies them from RAM. It regenerates all 128 expected records independently and checks the complete index set and every byte. Missing, extra, reordered, truncated or corrupt rows prevent refill. Only the short token goes through transient storage. No claim about a whole campaign’s capacity, placement, ownership, damage, other saves or real works.

`front_memory.lua` with `token` replays the sealed script in the shipped sandbox with the stock strategic entry and host doubles. `test_token.lua` copies the token and row array between fresh environments and checks truncation, corruption, stale RAM and missing or failed reads. No actual serialization or game runtime in that replay.

## Result · 20 Dec

[Ordinary saves](E102.md) completed; the operator stopped on exit trouble. In a **separate** guarded pair Gemini saved the short-row field in P107e, then loaded that save in P107f after a complete restart. Claude independently confirmed both. The token and all 16,384 bytes matched. RAM was empty before the reload refill. This is not evidence for real works, multiple fronts or recovery from a different save. Never reuse [the long-string build](E101.md).
