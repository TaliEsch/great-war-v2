# Lead handoff · 19 Dec 2026 · 05:25 UTC

## Current state
- No game or editor running. P79 closed normally at 05:23 UTC, status 0, peak 68.5°C, TEST removed, restoration confirmed, 66 hashes checked. No campaign.
- [Ledger](PROGRESS.md): 2/14 verified (P5 order, [Relief](docs/tests/E47.md)), 0/8 full systems. **Growth due 20 Dec 07:17:44 UTC**, at risk. No clock reset.
- Slot 1 [Deep Front](PLAN.md) remains first. Slot 2: incoming lead chooses the cheapest measurable campaign mechanic. Better AI parked at the end, not cut.
- [Day 5](docs/tests/E68.md) launched. Keep the actual [Day 4.2](docs/TRIAL.md) archive for 22 Dec evening unless cancelled. No rebuild, TEST, publishing or third Relief package.
- [Plan](PLAN.md) and [architecture](ARCHITECTURE.md) reflect the rotation. The 19 Dec instructions below supersede older priorities. No follow-up started.

## For the next lead

Docs diet at this handoff (also add the 4-question decision model from ~/setup/playbooks/agent-project-harness.md as ~60 words at the top of docs/SANITY.md, replacing overlapping rules): put a short "Active rules" section (max ~300 words) at the top of OWNER-DECISIONS.md and move superseded entries to docs/archive/; leave ARCHITECTURE.md as reference but add a 10-line summary at its top. New leads read only the summaries plus what their task needs.
Macros: owner made checked playback high priority 17 Dec, but P66-P73 click menus->campaign start by hand (~4 min/run); game-replay is used only for briefing/front. Owner 18 Dec: add tolerance. game-replay checks each screen ONCE and stops on the first mismatch (no wait while panels fade/shift). Fix: re-check each step up to ~5 times over ~8 s before "wrong screen" (keep thresholds; add a disambiguating region for difficulty), make it programmable as building blocks: game-replay P<n> campaign --side allied --year 1916 --difficulty soldier, each option a short recorded step; record only options tests actually use (add one when first needed); default use with a hand fallback. Small job, not a general bot.

OWNER DECISION 19 Dec: move Better AI to the END of the plan (least measurable). Park it, don't cut it: keep the E56/E58 entry route and findings, finish only an open PR. Record it in OWNER-DECISIONS.md. New growth target by 20 Dec 07:17: the cheapest measurable campaign mechanic (e.g. depot_delay or frontline_upkeep); Deep Front stays slot 1.

Faster tests (owner 19 Dec: runs too slow, ~20 min + ~25 min write-up, ~80 hand clicks): list all yes/no questions before each run; have the test mod log the values you check so one run answers them by grep; script the whole run (game-replay + timed waits) instead of click-by-click; check whether a prepared save or faster game speed skips setup.

## Decisions and evidence since the last handoff
- Relief handover and expiry passed independently. Combined 0.13 passed both and Central movement at Bellicourt and Belleau ([E48–51](docs/TRIAL.md)). Day 5 has identical gameplay files, but glare and slow preview cancellation prevent full certification.
- One fixed map per region and native capture level, **then** stock season. Only strip C overlaps. Preserve facing and damage; turning captured works is optional and paid. [Production plan](docs/designs/deep-front.md#production-plan) only. No batch build or second Save As.
- [E57](docs/tests/E57.md) verified a crossing, not a slide. [Date and fixed selection cut](docs/tests/deep-front.md#one-battlefield-per-capture-level): neither responds to a push. No third Ground kit. Conditional selector fallback only at project end, no DLL now. Held Ground parked.
- [E61](docs/tests/E61.md) saw a paid trench recreated on another dated terrain at the same position, same controller; assertions failed the run. [E62](docs/tests/E62.md) saw 74 removals, total still 144. Only the next recreation pass can resolve the sites.
- [E56](docs/tests/E56.md) flat XML selected tactical Lua; [E58](docs/tests/E58.md) empty army. Neither clean run passed. Ordinary roles passed separately, [E59](docs/tests/E59.md) and [E65](docs/tests/E65.md). No strategic entry proof. No third M1 kit.
- [W89](workers/W89-report.md) reviewed offline only. [E66](docs/tests/E66.md) found an empty server mod log after settlement. [E67](docs/tests/E67.md) direct tactical exit preserved payment then mismatch, no paid ID or order. No active diversion or growth. Preserve the pending ledger timestamp; no more AI work.

## Workers in flight
- **P79 `w/P79`** · `dae6131`, report only, no PR. Activation consumed the opening window; waiting on fresh lead for P79b. **E69 `w/E69`** · HOLD, no grading access. Original agreement covered P79 only. IDs in `~/setup/twwf-worker-{P79,E69}-session-id`.
- **W72 `w/W72`** smoothing (#224 closed unmerged) and **W83 `w/W83`** consolidation stopped. Preserve both, private oracles and `../lead-join-room`. All other dispatched workers retired. No PR awaiting merge.

## Next actions in order
1. Read the note above, [AGENTS](AGENTS.md), [SANITY](docs/SANITY.md) and `../RUNNER-SAFETY.md`. Record the decisions and choose the new growth test immediately. Do not repeat depot 1A (instant capacity) or 1B (ordinary Depot I) or assume a common upkeep debit.
2. Before changing the current pin, finish the premeasurement recovery today: merge master into both worker branches. Same [P79 contract](workers/P79-contract.md), eleven scoped blobs, verify that Offer 11 alone remains Loaded on client one. Require new P79b directory, P and E independent agreements and real viewer readings of new markers. No reused evidence or clearance.
3. Check guards and all hashes, pause 0, 17044257, RESUMED, idle locks and scheduler. Release P alone for one isolated 30-minute foreground claim. No other jobs, PRs, dispatch or long waits during play. Require 23/17/13/10/7 minutes remaining. No measured retry.
4. Verify closure, removal, restoration, manifest and report before clearing E69 to grade originals from both releases separately. P extends the same report. Only E grades. Submit worker PRs, inspect diffs, run both trees and full duplicates, gate and retire with `~/setup/twwf-remove-worker.sh ID`.
5. Prioritize the chosen campaign change and real test. Two slots, two packages, one review. Keep the daily build and both overviews current. At most one general tooling worker, only for a named unblock.

## Operational pins
- **Parked HQ shadow, not pinned** (rollback `../.trial-pin.1g86Xp8o`): `7a5117da591f`, `work/TEST-y_9iqa59/V2-TEST-approach-7a5117da591f.zip`, SHA-256 `c043fccf3efc1eae7e27f4b6a3188a4ba6ba3c7f1d8d022bd49636a1e5801053`. 39 hashes, tactical entry with diversion disabled, 22 inert stage files. No campaign or map edits.
- **Day 5, not pinned:** `v2-day5` General 0.13, `1202e87e472f`, `work/integrated-mvjo65o3/V2-integrated-1202e87e472f.zip`, SHA-256 `dbc745f57fb5cab24726783d80ab8e43c62855c0f7415d584dd178903bbf183e`. 43 hashes checked. Only revision and checksum records differ from the trial kit.
- **Thionville return, CURRENT PIN, rollback `../.trial-pin.zaLXtWfJ`:** `1350991b736d`, `work/TEST-gzewf0u1/V2-TEST-offer-11-1350991b736d.zip`, SHA-256 `40732e8944c3e7f47f752b8c52fbcce4941d586f0e1581c073a0c73202d14fcd`. Same 13 hashes as P72.
- **Trial selection, not pinned:** `v2-day4.2` General 0.13, `5df3420caf6b`, private `work/integrated-j6zj0hw3/V2-integrated-5df3420caf6b.zip`, SHA-256 `e2c85c4414615d3baaeeb52843d20bf394c3f98181a853faec039f5c2f04eb50`. Build 17044257. All 43 hashes checked. A pinned digest never authorizes launch.
- Older seals: `git show ec9db51:HANDOFF.md`. Digest is not authorization. Pin only under all idle locks. `game-session` at `78f888e`, `game-logs` at `c12477a`. P77c was recovered without launch after a late client; recovery option retired. Shutdown allows 180 s to confirm 65 s quiet. No manual cleanup.

## Risks and gotchas
- Private `/tmp/opencode/return19/`: inspect `args`, `inherited`, `attest`, `daily`, `launch-prep`, `lead-stop-alert`, `closure-proof`, `check-capture`, `gate`. Adapt evidence suffix for P79b, **not** the worker IDs. Do not rerun `admit` or repin. Use `session.send` with `returnResult:true` for inherited sessions.
- First look +150 s per client, unchanged notice +180 stop. Checked notice once total only if contracted. P76g hit newsletter by mistake. Checked manager only, explicit restart and exit tooltips. No Soldier replay on current tools. Capture previews inside 15 s before reading. Never reconfirm pending. Cancel purchase preview immediately.
- Flush standalone STOP immediately on abort, no more input or captures. Never put that word in timing notes. Confirm shutdown. Guard heat through drain. No Steam, host settings, profile, install, credentials or Workshop access. No change to safeguards for speed.
- Use heavy scheduler for checks. Physical TMPDIR `../lead-pr-scratch.mDYDZQaQ`; review `/tmp/opencode/check-per-stable` and `dec18-squash` before use. Only `../pr-open` with plain `--why` and `../pr-merge`, exact approval and CI. No direct master edits.
