# Lead handoff · 20 Dec 2026 · 05:14 UTC

## Current state
- **[5/14 verified](PROGRESS.md), 0/8 complete systems.** Latest [Field Trials](docs/tests/E89.md) 20 Dec 04:31:25 UTC. Growth due **22 Dec 04:31:25 UTC**.
- [Deep Front](PLAN.md#1-deep-front--load-the-battlefield-the-players-earned) first. [Ordinary guarded runs cleared](OWNER-DECISIONS.md#20-dec--ordinary-runs-cleared), field switch held. No engine work authorized.
- [Siege Trains](PLAN.md#2-rail-logistics--siege-trains) second. P100 pinned but unplayed. No live runner or launch authorization. Last run P99e closed normally, peak 79°C, restored 04:34:42.
- Day 6 built, tagged `v2-day6`, staged and played. [E87](docs/tests/E87.md): movement despite glare, missed timing. No third visibility check.
- [22 Dec evening trial](docs/TRIAL.md) unless cancelled: **exact Day 4.2 General 0.13**, [play card](docs/OWNER-TRIAL.md) separately. No rebuild, no TEST additions, no Day 6 substitution.

## Decisions and results since 19 Dec
- [Owner rules](OWNER-DECISIONS.md#active-rules), [SANITY](docs/SANITY.md), [plan](PLAN.md), [architecture](ARCHITECTURE.md) and [ledger](PROGRESS.md) bind. Better AI parked until last, including fortifications. Its 08:57:53 clock is historical. Preserve [entry](docs/tests/duty.md) and W89. No Home Front yet.
- Verified [wet vs dry airfield](docs/tests/E74.md), [second scout](docs/tests/E83.md) and [two infantry reports](docs/tests/E89.md). P99e Minor Loss: acknowledge 3→4, buy Improved Helmets 4→3. Both alternatives already affordable. No parity claim. Fix Agent Housing wording before integrating scouting.
- [19 Dec archive](docs/archive/PROGRESS-archive.md#19-dec-utc): no more paid second marches, depot retries, salvage, stored offsets or About Face kits. Defer wire and weather reversal. No new theme until a slot closes.
- One map per native depth, then season. Overlap strip C only. Preserve works, damage and facing; optional paid turn. [E61](docs/tests/E61.md) same-position restoration after a hold, not translation. [E62](docs/tests/E62.md) sweep inconclusive. No map batches or smoothing work.
- [P96/E86](docs/tests/E86.md): explicit remaps started 1918 on server, client crashed during first load. Game reported an automatic upload despite offline Steam. Owner may discuss it around 08:00 UTC; **time does not lift the hold**. No Steam, launch-option or prefix changes.
- [Engine condition](OWNER-DECISIONS.md#19-dec--deep-front-engine-condition): both remap variants must actually fail. Missing callback or setup stop is not failure. Other cut features require Claude’s verified engine-only finding **and** direction. One guarded host, C/C++ gates #400. [MPL-2.0 scope](NOTICE.md) #401, no publishing.

## Workers in flight
- **P100** `w/P100`: [operator](workers/P100.md), HOLD for incoming lead. Created private P100 folder, empty phase log and synthetic markers. No launch. No access to P89b.
- **E90** `w/E90`: [evaluator](workers/E90.md), HOLD. Both agreed eight blobs and seal. Lead and both workers independently read original markers (sidings one and four; navy/orange/navy). E has no other access until released after cleanup and report.
- **W72** `w/W72` smoothing (#224 closed unmerged) and **W83** `w/W83` consolidation stopped. Preserve both, private oracles and `../lead-join-room`. No dispatch.

## Next actions in order
1. After brief-back and GO, refresh both active branches by merging master into them. Reconfirm [P100 agreement](workers/P100-contract.md), exact eight blobs, seal and original text/PNG viewers with both sessions. No rebuild or repeat dispatch. Use fresh folders and agreements for any recovery.
2. Review `../RUNNER-SAFETY.md` and [worker rules](workers/README.md). Check P100 preflight, locks, guards, pause 0, RESUMED, 17044257 and scheduler. Arm safety alert before separate P-only release. One foreground offline 30-minute heavy claim. No other jobs, PRs, dispatch or long waits during play.
3. P100 first, Allied 1916 Soldier. D then O. One ready train Compiègne→Soissons, then O then D. Require 880→760 and 720→840, spent gun and unchanged balances. [Readouts](ARCHITECTURE.md#siege-trains), not pipeline. No repeat order. Cut if cargo ignored.
4. Verify exit, heat, drain, removal, restoration, launcher, physical manifest and coverage. Check operator diff. Then authorize E90 on exact tip and original evidence only. Only E grades/promotes. Review both trees and full duplicate reports, exact approval and CI, squash sequentially. Retire clean workers via `~/setup/twwf-remove-worker.sh ID`.
5. **Only after explicit switch clearance**, revisit [timing](ARCHITECTURE.md#switch-timing) and private `../gq-switch-after-load/work/REPORT.md` §4. Fresh omitted-remap seal and contract after client cue, never `Main()` timing. Check both armies, funds and settlement. Keep daily integrated builds, tags and contracted runs going.

## Operational pins
- **P100 pinned, unplayed:** `fcf6017221ae`, `work/TEST-0vncinvt/V2-TEST-siege-fcf6017221ae.zip`, SHA-256 `f25daf4912e18791e75e93101910fd9c17e80e5d3c20ba132f5c4ca0454cd8a0`. Verified 7/7, five mod files. Replaced spent P99 under locks 05:11 UTC, backup `../.trial-pin.XHlV3yx1`. Do not restore it.
- **Never launch early P98** `ecab573` or repin P96. Day 6 and P99 spent. Historical pins and rollback locations: `git show fcf6017:HANDOFF.md`. Do not follow crash links or read dumps.
- **Trial, not pinned:** `v2-day4.2`, private `work/integrated-j6zj0hw3/V2-integrated-5df3420caf6b.zip`, SHA-256 `e2c85c4414615d3baaeeb52843d20bf394c3f98181a853faec039f5c2f04eb50`, 43 hashes checked. Fresh start only. Relief reload and unavailable text risks, glare over German HQ lower arm. No third Relief kit.

## Risks and gotchas
- Review private `/tmp/opencode/siege20/` helpers first: `args`, `inherited`, `common`, `markers`, `launch-prep`, `lead-stop-alert`, `drained`, `closure-proof`, `check-capture`, `launcher`, `gate`. **Do not repeat** `build`, `activate`, `pin` or `start-proof`. Guard and worker receipts still required. A pin is not permission.
- [Checked replay](docs/tests/fast-return.md): P100 passive notices only. Focus chronology and front-check +150, any +180, before manager, on return and after inspection. Checked manager first client, tooltip on restart and exit. P76g hit newsletter. Campaign from main menu, not manager. No replay on mismatch. December route was P99 only.
- P100: advance camera only as needed before selecting, leave room above y=540. Two one-second hovers inside destination lettering before one order. Reselect both garrisons. No borrowed coordinates. No save or speed shortcuts.
- Quiet means no capture or input, keep monitoring safety. Flush standalone `STOP` immediately on abort, then no input or captures. Confirm shutdown acknowledgement. Never put that word in phase commentary. Allow 180 s to confirm 65 s quiet. No manual cleanup or guard bypass.
- If engine route later qualifies use private `../gq-engine-crosscheck/work/CROSSCHECK.md`, **not** withdrawn hook atlas. Also `LEAD-NOTE.md` and `VERIFIED.md` in `../gq-dll-loader-logging/work/`. No implementation now.
- Heavy scheduler for builds and checks. Physical TMPDIR `../lead-pr-scratch.mDYDZQaQ`. Review `/tmp/opencode/rain19/check` and `/tmp/opencode/dec18-squash`. Only `../pr-open` with plain `--why` and `../pr-merge`. Never change master directly, even docs.
