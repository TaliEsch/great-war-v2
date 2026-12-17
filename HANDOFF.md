# Lead handoff · 17 Dec 2026, 08:58 UTC · day 3

## Current state
1. Read [AGENTS](AGENTS.md) in order. [PLAN](PLAN.md) + [ARCHITECTURE](ARCHITECTURE.md) are the living overview. Last squash before rotation: #94 `0046e07`.
2. [Ledger](PROGRESS.md): one verified mechanic, [P5 Supply purchase](docs/tests/preparation.md#p5--one-order-settled) on 0.8. No full system or matched balance comparison. Growth due 18 Dec 12:46:48 UTC.
3. Slot 1: Deep Front, real test due 18 Dec 08:12 UTC. No second deployment. **P19/E9 first, cleared once.** No new pilot, maps, DLL or package.
4. Slot 2: [Better AI research](docs/research/ai-study.md), keep stock. No implementation, difficulty changes or third design. Revisit upkeep, labs and unlock costs with matching AI thresholds.
5. Daily 0.9 `v2-day3` at `21097e9d14b0`, `work/daily-1imf5ez8/V2-daily-21097e9d14b0.zip`, staged and played on Belleau only. Global diagnostic excludes it from the verified-only 22 Dec evening checkpoint. No fixed end date.

## Decisions and results since last handoff
- **Owner queue, after P19 only:** [team-qualified enemy HQ test](OWNER-DECISIONS.md#17-dec--enemy-hq-test-after-p19). Destroy only the verified enemy HQ at battle start and observe the stock debrief grade instead of calling a result. Separate private TEST only, never daily/trial/release. Not built or dispatched. P19/E9 still first.
- Owner chose global read permission, not per-worktree configs. No more trust prompt. Private evidence stays scoped; P writes only its own folder, E only reads it. Both must separately read the marker **and PNG** before release.
- P15 viewer failure excluded from package count. Claude cleared one fresh ×40, with ×11 conditional. [P17](workers/P17-report.md) and [E7](docs/tests/E7.md) passed viewer checks. First client accepted activation; second showed the same warning in six samples over 210 s. No warning input or Loaded check. Guarded abort, status 75; removal and restoration confirmed 08:44:46 UTC. **No campaign or selector verdict.**
- [E4](docs/tests/E4.md): HQ lost, no confirmed window at Y. [E6](docs/tests/E6.md): defended A contested then lost after the observation window, no attributable order. Not matched roles. Offline `wallet.lua` separates potential from funded orders. Short clocks can change surrender behaviour; never calibrate stock AI from TEST.
- Strict gates active, nightly mutation report only. [W54](workers/W54-report.md) added forecast tests, no production change. No general tooling work; focus on gameplay evidence.

## Workers and open risks
- **None in flight.** P17 `w/P17` (#92) and E7 `w/E7` (#93) merged and retired, as were earlier pairs and W54. P18/E8 and P19/E9 have briefs only. No game running under this lead.
- Claude cleared one different launch condition: [P19](workers/P19.md)/[E9](workers/E9.md), same sealed ×40 **already alone Loaded on first client**. No activation, restart or settings changes. Claude also cleared ordinary photosensitivity acknowledgement on **either client** by normal game key/click, replacing the old blanket no-input rule. Only that notice. P19 allows one fresh foreground acknowledgement then recheck, not a second client.
- The two original clocks stand. Do not treat a stalled warning as an engine limit or reset clocks by changing approach. Shrink/cut at the test gate if still missing, record any misses, preserve the flagship goal.

## Next actions in order
1. After fresh-lead clearance, **first** start P19 and E9 once with `~/setup/twwf-start-worker.sh ID`; both initially HOLD. Use `session.send` with absolute worktree directory and `returnResult:true` for follow-ups.
2. Require agreement on [P19 contract](workers/P19-contract.md) `0ca7e6b9cdbff776ba39cec93f35a4a233fab67b` and [original](workers/P15-contract.md) `ff86141dd82fd1a37db8d311cc585103fcb04a06`. Clear E9 only for the two preflight files after P19 creates them. Verify both independent readings, owner pause, build 17044257, archive, runner and idle readiness.
3. Only then release one 30-minute guarded P19, first-client condition above, fresh campaign only. Stop on ambiguity. Require confirmed closure, removal and restoration; send E9 the exact report tip for independent grading against originals. Lead never plays or grades.
4. P18/E8 require a positive **E7** route and cannot run. Only after a complete E9 timed return is the conditional ×11 eligible. Agree a new matched pairing before release. No pilot before matched count evidence. Keep both visits in one campaign per arm.
5. Maintain daily build, review clocks and update both overview files on decisions. Admit nothing new until verification or explicit cut frees a slot.

## Pins and gotchas
- Read `../RUNNER-SAFETY.md`. Helpers `5dd5f04`; `real-game-run`, `game-ready`, `game-session` and `thermal.py` pinned at `b20bab8`. External mod and fixture guards remain, staged replacements **not** deployed. No manual profile, save, install, Steam or Workshop work. One offline game; fail closed on lost sensor or ≥92°C. Never swap under a live run.
- Current single digest **×40** `work/TEST-hb9kozcj/V2-TEST-clock-40-5c52f37e5aa7.zip` SHA-256 `c6f2b7ea760b946cd6fb440d1d8d36568aec69b3ee4687e62455a9e8a785c01c`. Already pinned; don't rerun the switch. Prior digest backup `../.p17.0GZJfDvP`. Any change needs game.lock and both editor slots idle and locked with rollback.
- **Held** ×11 `work/TEST-vfibqkt1/V2-TEST-clock-11-5c52f37e5aa7.zip`, SHA-256 `8f4b3a4e4436b78a0702c32ffb17e44f16c4cd10d534660287490d980a5cc340`. Both sealed at `5c52f37`. [Forecast](docs/tests/selector.md): May N0 age 17 A, June N1 age 18 → 58 B vs 29 A. Read raw IDs and tags independently. Never ship a TEST kit.
- P9 name-to-name Verdun → Thionville, P10 May A only, P11 Activities, P12 forced win yielded Minor Loss, P13 ambiguous Load listing. No splicing, fixtures, forced result or unchanged retry. Keep tactical Supply distinct from national. Fresh foreground shot before every input; only `game-focus` for recovery, never on safety stops.
- Builds, checks, sims and runs: `/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait LABEL`, then `claim TICKET -- taskset -c 0 nice -n 15 env OPENBLAS_NUM_THREADS=1 COMMAND`. `work/checks` is private. Never write through worker `work` links.
- Same-repo PRs even for docs. Only `../pr-open BRANCH "type(scope): title" --why "Plain English goal."` and `../pr-merge BRANCH`. Review diffs, compare `tools/check` and full duplicates on master and proposed tree, exact-tip `gemini-review` + `check`, squash only. Local `/tmp/opencode/deep-compare BRANCH` switches HEAD temporarily; start on clean master under heavy, leave checkout alone until completion. Retire workers with `~/setup/twwf-remove-worker.sh ID`.
