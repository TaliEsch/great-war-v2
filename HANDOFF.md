# Lead handoff · 19 Dec 2026 · evening checkpoints

## Current state
- Start at [active rules](OWNER-DECISIONS.md#active-rules), [SANITY](docs/SANITY.md), [ledger and clocks](PROGRESS.md), [next actions](PLAN.md) and [architecture](ARCHITECTURE.md). Read `../RUNNER-SAFETY.md` before runner work. A handoff is **not** clearance to launch.
- [19 Dec requests](OWNER-DECISIONS.md#19-dec--campaign-first) recorded. Better AI parked **until last**. Keep its original timestamp and entry findings. Do not repeat the depot methods. No Home Front yet. [Growth met](docs/tests/E74.md): German Air Field I blocked in rain, built for 300 on dry ground. No weather reversal, AI or parity claim.
- [Faster tests](docs/tests/fast-return.md): checked Soldier and Trainee paths for authorized 1916 starts. [P80b](docs/tests/E70.md) reached the Allied setup in 22 seconds. No 1914 campaign macro. Check contract-specific timing before any input. No load or speed shortcut.
- [P82](docs/tests/E72.md) transferred an empty German Basic before removals, [P87c](docs/tests/E77.md) found it occupied. Close X. [P88/E78](docs/tests/E78.md) found the paid Basic at source only after expiry, missed the immediate result. Retire the hold. Last offset kit [P90/E80](workers/P90-contract.md), December surrender, not a hold. Keep both sites clear of Begin. Cancel each active placement tool immediately, never Esc in another mode. Aim for eight minutes left at campaign exit; seven required. Native restoration precedes tactical Lua; a campaign JSON store remains unproven.
- [P86e/E76](docs/tests/E76.md) paid at departure, [P89b](docs/tests/E79.md) at empty Sézanne. The corps showed cooldown after one leg. Cut Reserve Trains. No replay. Next: [one scouting choice](workers/P91-contract.md), P91/E81. Allied May 1916 Soldier. Inspect both offers on both fronts before paying once at Verdun. No automatic credit for a stock purchase.
- [Day 5](docs/tests/E68.md) launched. Keep [Day 4.2](docs/TRIAL.md) for 22 Dec evening unless cancelled. No rebuild of that candidate, TEST, publishing or third Relief package.

## Decisions and evidence since the last handoff
- Relief handover and expiry passed independently. Combined 0.13 passed both and Central movement at Bellicourt and Belleau ([E48–51](docs/TRIAL.md)). Day 5 has identical gameplay files, but glare and slow preview cancellation prevent full certification.
- One fixed map per region and native capture level, **then** stock season. Only strip C overlaps. Preserve facing and damage; turning captured works is optional and paid. [Production plan](docs/designs/deep-front.md#production-plan) only. No batch build or second Save As.
- [E57](docs/tests/E57.md) verified a crossing, not a slide. [Date and fixed selection cut](docs/tests/deep-front.md#one-battlefield-per-capture-level): neither responds to a push. No third Ground kit. Conditional selector fallback only at project end, no DLL now. Held Ground parked.
- [E61](docs/tests/E61.md) saw a paid trench recreated on another dated terrain at the same position, same controller; assertions failed the run. [E62](docs/tests/E62.md) saw 74 removals, total still 144. No proof of either site’s fate. End the observation-only route.
- [E56](docs/tests/E56.md) flat XML selected tactical Lua; [E58](docs/tests/E58.md) empty army. Neither clean run passed. Ordinary roles passed separately, [E59](docs/tests/E59.md) and [E65](docs/tests/E65.md). No strategic entry proof. No third M1 kit.
- [W89](workers/W89-report.md) reviewed offline only. [E66](docs/tests/E66.md) found an empty server mod log after settlement. [E67](docs/tests/E67.md) direct tactical exit preserved payment then mismatch, no paid ID or order. No active diversion or growth. Preserve the pending ledger timestamp; no more AI work.

## Workers in flight
- W72 smoothing (#224 closed unmerged) and W83 consolidation stopped. Preserve both, private oracles and `../lead-join-room`. No restart without a demonstrated player defect.

## Next actions in order
1. Consult current P/E briefs and the ledger, not archived launch instructions. New agreements, named blobs, exact seal, independent fresh synthetic text/PNG viewers, guard clearance and explicit release **every time**, including a recovery. No hot retries.
2. Check pause 0, RESUMED, 17044257, locks, guards and scheduler. P alone uses one foreground guarded heavy claim. No other jobs, PRs, dispatch or long waits during play. No changes to Steam or the owner's profiles or saves.
3. Verify shutdown, removal, restoration and manifest before explicit evaluator access to named originals and report tip. Only E grades. Inspect diffs, check both trees and full duplicate reports, exact-tip gate, squash sequentially and retire via `~/setup/twwf-remove-worker.sh ID`.
4. Two active mechanics, no extra weather run while full. Keep both overviews and ledger current. New daily integrated archive from clean master each day; tag and launch under contract.

## Operational pins
- **December offset, P88 (spent, no replay):** `1618c5117ca3`, `work/TEST-p228l2l2/V2-TEST-offset-1618c5117ca3.zip`, SHA-256 `5911aa1a77d006aef9631095304c9cdb4474a8ca5343ee9fcb101501e94becc1`. All 21 hashes checked.
- **Reserve Trains, P86 (spent, no replay):** `36a3cb12c0ce`, `work/TEST-jxg5yyq3/V2-TEST-reserve-36a3cb12c0ce.zip`, SHA-256 `60f0f6fbf57594a37f8d812149cf772963a56f97c45e5aaffec2628e94641c01`. Eight hashes checked. Verify the live guard before any run. Do not reuse a prior agreement.
- **Parked HQ shadow, not pinned** (rollback `../.trial-pin.1g86Xp8o`): `7a5117da591f`, `work/TEST-y_9iqa59/V2-TEST-approach-7a5117da591f.zip`, SHA-256 `c043fccf3efc1eae7e27f4b6a3188a4ba6ba3c7f1d8d022bd49636a1e5801053`. 39 hashes, tactical entry with diversion disabled, 22 inert stage files. No campaign or map edits.
- **Day 5, not pinned:** `v2-day5` General 0.13, `1202e87e472f`, `work/integrated-mvjo65o3/V2-integrated-1202e87e472f.zip`, SHA-256 `dbc745f57fb5cab24726783d80ab8e43c62855c0f7415d584dd178903bbf183e`. 43 hashes checked. Only revision and checksum records differ from the trial kit.
- **Thionville return, retired, rollback `../.trial-pin.zaLXtWfJ`:** `1350991b736d`, `work/TEST-gzewf0u1/V2-TEST-offer-11-1350991b736d.zip`, SHA-256 `40732e8944c3e7f47f752b8c52fbcce4941d586f0e1581c073a0c73202d14fcd`. Same 13 hashes as P72.
- **Trial selection, not pinned:** `v2-day4.2` General 0.13, `5df3420caf6b`, private `work/integrated-j6zj0hw3/V2-integrated-5df3420caf6b.zip`, SHA-256 `e2c85c4414615d3baaeeb52843d20bf394c3f98181a853faec039f5c2f04eb50`. Build 17044257. All 43 hashes checked. A pinned digest never authorizes launch.
- Older seals (including skirmishes `v2-day4`, Relief `v2-day4.1` and the isolated crossing): `git show ec9db51:HANDOFF.md`. Digest is not authorization. Pin only under all idle locks. `game-session`, `game-ready` and checked replay as of `451ef76`; `game-key` as of `f50fb95`, `game-logs` at `c12477a`. P77c was recovered without launch after a late client; recovery option retired. Shutdown allows 180 s to confirm 65 s quiet. No manual cleanup.

## Risks and gotchas
- First look +150 s per client, unchanged notice +180 stop. Checked notice once total only if contracted. P76g hit newsletter by mistake. Checked manager only, explicit restart and exit tooltips. Capture previews inside 15 s before reading. Never reconfirm pending. Cancel purchase preview immediately.
- Flush standalone STOP immediately on abort, no more input or captures. Never put that word in timing notes. Confirm shutdown. Guard heat through drain. No Steam, host settings, profile, install, credentials or Workshop access. No change to safeguards for speed.
- Use heavy scheduler for checks. Physical TMPDIR `../lead-pr-scratch.mDYDZQaQ`; review `/tmp/opencode/rain19/check` and `dec18-squash` before use. Only `../pr-open` with plain `--why` and `../pr-merge`, exact approval and CI. No direct master edits.
