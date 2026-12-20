# Lead handoff · 20 Dec 2026 · 08:30 UTC

## Current state
- **[5/14 verified](PROGRESS.md), 0/8 complete systems.** Latest [Field Trials](docs/tests/E89.md) 20 Dec 04:31:25 UTC. Growth due **22 Dec 04:31:25 UTC**.
- [Deep Front](PLAN.md#1-deep-front--load-the-battlefield-the-players-earned) first. [Field-switch tests cleared](OWNER-DECISIONS.md#20-dec--field-switch-and-lua-bridge). No engine work authorized.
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
- **P102/E92** [planned](workers/P102-contract.md). No release. P100/E90 and P101/E91 merged and retired.
- **W72** `w/W72` smoothing (#224 closed unmerged) and **W83** `w/W83` consolidation stopped. Preserve both, private oracles and `../lead-join-room`. No dispatch.

## Next actions in order
1. Under idle locks deploy the reviewed `game-key` for the westward view. Seal Volunteer railheads from master. Recheck locks and pin, then dispatch P102 and E92. Independent eight-blob agreement, seal, original text and PNG viewers and separate releases. Fresh folder and agreement for any recovery.
2. Review `../RUNNER-SAFETY.md` and [worker rules](workers/README.md). Check guards, locks, pause 0, RESUMED, 17044257 and scheduler. Arm safety alert before P-only release. One foreground offline 30-minute heavy claim. No other jobs, PRs, dispatch or long waits during play.
3. New Allied 1916 Soldier. Verify three empty towns, buy Volunteers. Check the British corps at Abbeville, preview both routes, move it to Amiens. Confirm lock, empty origin and empty Labuissière.
4. Verify exit, heat, drain, removal, restoration, launcher, physical manifest and coverage. Check operator diff. Then authorize E92 on exact tip and original evidence only. Only E grades/promotes. Review both trees and full duplicate reports, exact approval and CI, squash sequentially. Retire clean workers via `~/setup/twwf-remove-worker.sh ID`.
5. Owner cleared the switch. Revisit [timing](ARCHITECTURE.md#switch-timing) and private `../gq-switch-after-load/work/REPORT.md` §4. Fresh omitted-remap seal and contract after client cue, never `Main()` timing. Check both armies, funds and settlement. Keep daily integrated builds, tags and contracted runs going.

## Operational pins
- **P101b spent:** `a219f2215531`, `work/TEST-az_0u5kf/V2-TEST-sidings-a219f2215531.zip`, SHA-256 `fcad7a13dda21fc43fee6beca36122cfaa588ba13a0143c0af054374dcdb20c8`. Seven hashes, five mod files. P100 history at `a7415d0`.
- **Never launch early P98** `ecab573` or repin P96. Day 6 and P99 spent. Historical pins and rollback locations: `git show fcf6017:HANDOFF.md`. Do not follow crash links or read dumps.
- **Trial, not pinned:** `v2-day4.2`, private `work/integrated-j6zj0hw3/V2-integrated-5df3420caf6b.zip`, SHA-256 `e2c85c4414615d3baaeeb52843d20bf394c3f98181a853faec039f5c2f04eb50`, 43 hashes checked. Fresh start only. Relief reload and unavailable text risks, glare over German HQ lower arm. No third Relief kit.

## Risks and gotchas
- [Checked replay](docs/tests/fast-return.md): P102 passive notices only. Focus chronology and front-check +150, any +180, before manager, on return and after inspection. Checked manager first client, tooltip on restart and exit. P76g hit newsletter. Checked Allied Soldier setup and briefing. No repeated step.
- Quiet means no capture or input, keep monitoring safety. Flush standalone `STOP` immediately on abort, then no input or captures. Confirm shutdown acknowledgement. Never put that word in phase commentary. Allow 180 s to confirm 65 s quiet. No manual cleanup or guard bypass.
- If engine route later qualifies use private `../gq-engine-crosscheck/work/CROSSCHECK.md`, **not** withdrawn hook atlas. Also `LEAD-NOTE.md` and `VERIFIED.md` in `../gq-dll-loader-logging/work/`. No implementation now.
- Heavy scheduler for builds and checks. Physical TMPDIR `../lead-pr-scratch.mDYDZQaQ`. Review `/tmp/opencode/rain19/check` and `/tmp/opencode/dec18-squash`. Only `../pr-open` with plain `--why` and `../pr-merge`. Never change master directly, even docs.
