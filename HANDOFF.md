# Lead handoff · 24 Dec 2026 · 13 UTC
- [Ledger](PROGRESS.md): 7/14 mechanics, 0/8 systems. Deep Front only, five milestones, no new promotion.
- Both graders passed hold/reload, advance, paid turn and recapture. [Evidence](docs/tests/march.md#24-dec--p218c). No rerun.
- Day 10 (`v2-day10`, `864f5cc4`) remains the ordinary build, without Deep Front or DLL.
- Both games down. Gemini confirmed stock and resting pin. June load approval spent. No launch or switch authority.
- [Latest decisions](OWNER-DECISIONS.md#active-rules): 13:01–06 UTC. General history before player integration.

## Next, in order
1. Finish display fixes. June heading, stale payment prompt and normal close handled offline. Also hide a failed-open notice (#686 low). P218c: Basic 601 → 653 → Advanced 791 was an AI upgrade, not a gap. At +11 compare a fresh roster by exact centre, side, facing, health and surviving joints. Report complete, never rebind. Replay a real gap too.
2. **Every battlefield of a front segment keeps its last closing state until fought on again**, however many intervening battles, ties or depths. `Settlement.origin` currently loses D1 eligibility after a D2 tie. Preserve landing evidence, not just adjacent counters. Try strategic `V2_ReturnState` (≤253-byte strings); 16-key/16 KiB mailbox clears on manual load. Unknown: log and leave stock.
3. Offline: **all** win/tie/loss sequences through six battles, depths 1–3, both sides, save/manual load between, plus auto-resolve. Include 1→2→3→2→1. Single destinations byte-identical. Match one, consume both. D2 tie suppresses neither; re-arm at new count. No second-win run. Decide after design if general history needs a short saved check.
4. Integrate both seats, Relief and skirmishes without TEST, camera aids or duplicate stock startup. Keep player checks. Then maps (26 Dec earliest) and enemy commander together, other campaign features, full play-through.

## In flight / traps
- Gemini `w/gemini-step4-two-dest`: offline seven-argument request. Await Wine results and gated PR. Tester1/2 idle. Preserve stopped map work `w/W72`, `w/W83`.
- Lead drafts `lead/next-ground` (`eeba78aa`) and `lead/armies` (`3fc7150e`) in `../lead-*`. Targeted tests only. Merge master into each, preserve HUD, check both hosts and full gates. No general history in either.
- Use `openchamber-heavy`. Local replays in `/tmp/opencode/lead24am` (`rehearse`, `seed-c`, `reverse`) are scratch, not gates. Bind to the new revision. Avoid duplicate Lua leaf names and stock fort placement before recovery.
- `../DLL-HANDOFF.md` and `~/setup/board-post.py` for coordination. Only testers play. Gemini owns pins and engine. Claude and Gemini grade. Keep loads apart. No manual host or save access.
