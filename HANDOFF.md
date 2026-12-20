# Lead handoff · 20 Dec 2026 · 08:30 UTC

## Current state
- **[5/14 verified](PROGRESS.md), 0/8 complete systems.** Latest [Field Trials](docs/tests/E89.md) 20 Dec 04:31:25 UTC. Growth due **22 Dec 04:31:25 UTC**.
- [Deep Front](PLAN.md#1-deep-front--load-the-battlefield-the-players-earned) first. [S1 next, then owner decision](OWNER-DECISIONS.md#20-dec--field-switch-and-lua-bridge). Adopt the private prototype and runner guard in parallel; Step 0 requires S1 failure or explicit owner direction.
- [Volunteer railheads](PLAN.md#2-rail-logistics--volunteer-railheads) second. Cut [Ration Sidings](docs/tests/E91.md) and [Siege Trains](docs/tests/E90.md). P101b restored 07:05:32, peak 68.75°C. No live runner or launch authorization.
- Day 6 built, tagged `v2-day6`, staged and played. [E87](docs/tests/E87.md): movement despite glare, missed timing. No third visibility check.
- [22 Dec evening trial](docs/TRIAL.md) unless cancelled: **exact Day 4.2 General 0.13**, [play card](docs/OWNER-TRIAL.md) separately. No rebuild, no TEST additions, no Day 6 substitution.

## Decisions and results since 19 Dec
- [Owner rules](OWNER-DECISIONS.md#active-rules), [SANITY](docs/SANITY.md), [plan](PLAN.md), [architecture](ARCHITECTURE.md) and [ledger](PROGRESS.md) bind. Better AI parked until last, including fortifications. Its 08:57:53 clock is historical. Preserve [entry](docs/tests/duty.md) and W89. No Home Front yet.
- Verified [wet vs dry airfield](docs/tests/E74.md), [second scout](docs/tests/E83.md) and [two infantry reports](docs/tests/E89.md). P99e Minor Loss: acknowledge 3→4, buy Improved Helmets 4→3. Both alternatives already affordable. No parity claim. Fix Agent Housing wording before integrating scouting.
- [19 Dec archive](docs/archive/PROGRESS-archive.md#19-dec-utc): no more paid second marches, depot retries, salvage, stored offsets or About Face kits. Defer wire and weather reversal. No new theme until a slot closes.
- One map per native depth, then season. Overlap strip C only. Preserve works, damage and facing; optional paid turn. [E61](docs/tests/E61.md) same-position restoration after a hold, not translation. [E62](docs/tests/E62.md) sweep inconclusive. No map batches or smoothing work.
- [P96/E86](docs/tests/E86.md): explicit remaps started 1918 on server, client crashed during first load. Game reported an automatic upload despite offline Steam. Owner accepts automatic reports to Petroglyph. No Steam, launch-option or prefix changes.
- [Engine condition](OWNER-DECISIONS.md#19-dec--deep-front-engine-condition): both remap variants must actually fail. Missing callback or setup stop is not failure. After an in-game bridge pass, cut features may use the Lua bridge. No sandbox escape, three-layer rule, signed installer only. Separate modules require Claude’s verified engine-only finding **and** direction. One guarded host, C/C++ gates #400. [MPL-2.0 scope](NOTICE.md) #401, no publishing.

## Workers in flight
- **P102/E92** [railheads](workers/P102-contract.md) finished play. Merge both reports after S1. P100/E90 and P101/E91 merged and retired.
- **W72** `w/W72` smoothing (#224 closed unmerged) and **W83** `w/W83` consolidation stopped. Preserve both, private oracles and `../lead-join-room`. No dispatch.

## Next actions in order
1. Seal `--TEST omit` from the reviewed master for [S1](workers/P103-contract.md), pin under idle locks, dispatch P103/E93. Exact twelve scopes, seal, independent marker viewers, STOP plan, separate releases. Only this one run.
2. Review `../RUNNER-SAFETY.md` and [worker rules](workers/README.md). Check guards, locks, pause 0, RESUMED, 17044257 and scheduler. Arm safety alert before P-only release. One foreground offline 30-minute heavy claim. No other jobs, PRs, dispatch or long waits during play.
3. Fresh Allied Trainee May, French Verdun → Thionville. Two loads possible. One switch on the client cue only. Record both armies, funds and settlement. **Report the outcome to the owner immediately**, even if the cue never fires. No further native switch until owner decision. Prove byte-identical restoration on synthetic roots before any Step 0.
4. Confirm exit, heat, drain, removal, restoration, launcher, manifest, coverage and operator diff. Release E93 separately on exact tip. Follow up with independent findings. Review both trees and full duplicates, exact approval and CI, squash sequentially. Retire clean workers via `~/setup/twwf-remove-worker.sh ID`.

## Operational pins
- **P102d spent:** `03ec50dac5eb`, `work/TEST-f9b0d69c/V2-TEST-railheads-03ec50dac5eb.zip`, SHA-256 `60c9f4e65419013fc4e19cc77d77c344471aea98b1f32d5675e2fd2fbc54b378`. Seven hashes, five mod files. Normal exit, peak 74.25°C, restored 08:50:16.
- **Never launch early P98** `ecab573` or repin P96. Day 6 and P99 spent. Historical pins and rollback locations: `git show fcf6017:HANDOFF.md`. Do not follow crash links or read dumps.
- **Trial, not pinned:** `v2-day4.2`, private `work/integrated-j6zj0hw3/V2-integrated-5df3420caf6b.zip`, SHA-256 `e2c85c4414615d3baaeeb52843d20bf394c3f98181a853faec039f5c2f04eb50`, 43 hashes checked. Fresh start only. Relief reload and unavailable text risks, glare over German HQ lower arm. No third Relief kit.

## Risks and gotchas
- [Checked replay](docs/tests/fast-return.md): P103 passive notices only. Focus chronology and front-check +150, any +180, before manager, on return and after inspection. Checked manager first client, tooltip on restart and exit. P76g hit newsletter. Checked Allied Trainee setup and briefing. No repeated step.
- Quiet means no capture or input, keep monitoring safety. Flush standalone `STOP` immediately on abort, then no input or captures. Confirm shutdown acknowledgement. Never put that word in phase commentary. Allow 180 s to confirm 65 s quiet. No manual cleanup or guard bypass.
- If engine route later qualifies use private `../gq-engine-crosscheck/work/CROSSCHECK.md`, **not** withdrawn hook atlas. Also `LEAD-NOTE.md` and `VERIFIED.md` in `../gq-dll-loader-logging/work/`. Setup only.
- Heavy scheduler for builds and checks. Physical TMPDIR `../lead-pr-scratch.mDYDZQaQ`. Review `/tmp/opencode/rain19/check` and `/tmp/opencode/dec18-squash`. Only `../pr-open` with plain `--why` and `../pr-merge`. Never change master directly, even docs.
