# Lead handoff · 20 Dec 2026 · 14:29 UTC

## Current state
- **[6/14 verified](PROGRESS.md), 0/8 complete systems.** Latest [Volunteer railheads](docs/tests/E92.md) 20 Dec 08:47:12 UTC. Growth due **22 Dec 08:47:12 UTC**.
- [Deep Front](PLAN.md#1-deep-front--load-the-battlefield-the-players-earned) first. [P103b/E93](docs/tests/E93.md): two fields, opponent missing on the second. Owner notified. [P104c](OWNER-DECISIONS.md#20-dec--owner-rulings-afternoon) passed Step 0 after #447. Freeze entry. Gemini owns DLL runs. Lead owns Lua/XML, map data, Strip C and non-DLL play. No more native switches.
- [Volunteer railheads](PLAN.md#2-rail-logistics--volunteer-railheads) verified. Second slot open. [P85 and P85b](docs/tests/E75.md) both reached the May comparison, neither reached End Turn. No third weather attempt. Cut [Ration Sidings](docs/tests/E91.md) and [Siege Trains](docs/tests/E90.md). P101b restored 07:05:32, peak 68.75°C. No further railhead runs.
- Day 6 built, tagged `v2-day6`, staged and played. [E87](docs/tests/E87.md): movement despite glare, missed timing. No third visibility check.
- [22 Dec trial cancelled](OWNER-DECISIONS.md#20-dec--owner-rulings-afternoon). Preserve the candidate as an archive only; keep making daily integrated builds.

## Decisions and results since 19 Dec
- [Owner rules](OWNER-DECISIONS.md#active-rules), [SANITY](docs/SANITY.md), [plan](PLAN.md), [architecture](ARCHITECTURE.md) and [ledger](PROGRESS.md) bind. Better AI parked until last, including fortifications. Its 08:57:53 clock is historical. Preserve [entry](docs/tests/duty.md) and W89. No Home Front yet.
- Verified [wet vs dry airfield](docs/tests/E74.md), [second scout](docs/tests/E83.md) and [two infantry reports](docs/tests/E89.md). P99e Minor Loss: acknowledge 3→4, buy Improved Helmets 4→3. Both alternatives already affordable. No parity claim. Agent Housing wording corrected in source. Check it against Shadows in the Night before integrating scouting.
- [19 Dec archive](docs/archive/PROGRESS-archive.md#19-dec-utc): no more paid second marches, depot retries, salvage, stored offsets or About Face kits. Defer wire. No new theme until a slot closes.
- One map per native depth, then season. The receiving strip C copies the old C exactly. Only the defender’s works cross. Reject even one collision; no pre-placed works in the new C. Preserve damage and facing; optional paid turn per trench. Carry-over work waits for Step 2. [E61](docs/tests/E61.md) same-position restoration after a hold, not translation. [E62](docs/tests/E62.md) sweep inconclusive. No map batches or smoothing work.
- [P96/E86](docs/tests/E86.md): explicit remaps started 1918 on server, client crashed during first load. Game reported an automatic upload despite offline Steam. Owner accepts automatic reports to Petroglyph. No agent Steam or launch-option changes. No manual prefix access. Guarded fallback B only if the owner’s setting does not load the library. Missing evidence does not qualify.
- [Engine condition](OWNER-DECISIONS.md#19-dec--deep-front-engine-condition): the owner accepted the two failed remap variants. Missing callback or setup stop is not failure. After an in-game bridge pass, cut features may use the Lua bridge. No sandbox escape, three-layer rule, signed installer for players. Owner-only builds may use the guarded local install. Separate modules require Claude’s verified engine-only finding **and** direction. One guarded host, C/C++ gates #400. [MPL-2.0 scope](NOTICE.md) #401, no publishing.

## Workers in flight
- W90, P104 and E94 finished. [No receipts under the old method](docs/tests/E94.md). Do not replay it.
- **P103/E93** [S1](workers/P103-contract.md) lost focus 09:27:22 before selecting forces. No Engage or switch. E93 confirmed independently. Owner authorized P103b only, now spent. P100–103 and E90–93 merged and retired.
- **W72** `w/W72` smoothing (#224 closed unmerged) and **W83** `w/W83` consolidation stopped. Preserve both, private oracles and `../lead-join-room`. No dispatch.

## Next actions in order
1. [Deep Front](OWNER-DECISIONS.md#20-dec--owner-rulings-afternoon): the [Lua rule](ARCHITECTURE.md#deep-front) distinguishes a first return after a hold from a settled advance offline. No live binding. Require the native history and real selection before making any gameplay claim. The existing Slice 2 is not a carry-over bake. No manual install, registry edits, sandbox escape or binaries in git or mod archives.
2. No more native switches. Keep [option A](OWNER-DECISIONS.md#20-dec--field-switch-and-lua-bridge); only the owner controls it. Only the Step 2 result goes to WhatsApp.
3. Every lead play-test requires fresh P/E agreement, separate releases, locks, guard, pause, build, seal and independent original marker viewer checks. One isolated offline foreground heavy claim. No concurrent work during play. Check exit, peak, drain, removal, restoration, launcher, manifest, coverage and report before grading release.

## Operational pins
- **P85/P85b spent:** `504d052aee54`, `work/TEST-j_i5qe61/V2-TEST-rain-504d052aee54.zip`, SHA-256 `7de99e86fb25b74315e465e9643e064e3e469dd5077f419fadd8888c2571fae7`. Both stopped safely on unread events. P85b already Loaded, restored 13:49:38 UTC, peak 84.25°C, 66/66.
- **P104c spent:** `a78e1ce`, owner reports two receipts for two starts, clean withdrawal and restore. No map or gameplay claim.
- **P104b spent:** same libraries and ZIP. Already Loaded. One observed open flag (entry), none for marker, host or module. Zero receipts. Normal exit, peak 82.5°C, all four additions withdrawn, restored 12:23:28 UTC, 66/66 logs.
- **P104 spent:** external load-only kit `f13385d7`. Day 6 `8591ad762981`, SHA-256 `7907adcdfacc2b82594728f89fcc12b0c5e21b5de3f205397319de0280c2a24f`. Activated once, normal exit, peak 76.125°C, all four additions withdrawn, restored 11:38:16 UTC, 66/66 logs. No server receipt. No inference about launch options.
- **S1 spent:** `f57e723`, `work/TEST-i5i3ckta/V2-TEST-omit-f57e7234231f.zip`, SHA-256 `dbc119ce1355e35e9359d648d6cc757f8c2985ea212aeb07d760f44cbdaf3cb6`. Twelve hashes. Operator stop, acknowledged, guard exit 75, peak 74.25°C, removed and restored 09:28:30. No crash observed. P103b normal exit 0, peak 75.625°C, restored 09:55:45, 66/66 logs.
- **P102d spent:** `03ec50dac5eb`, `work/TEST-f9b0d69c/V2-TEST-railheads-03ec50dac5eb.zip`, SHA-256 `60c9f4e65419013fc4e19cc77d77c344471aea98b1f32d5675e2fd2fbc54b378`. Seven hashes, five mod files. Normal exit, peak 74.25°C, restored 08:50:16.
- **Never launch early P98** `ecab573` or repin P96. P99 and the Day 6 glare check are spent. Only the Step 0 menu check reuses Day 6. Historical pins and rollback locations: `git show fcf6017:HANDOFF.md`. Do not follow crash links or read dumps.
- **Cancelled trial, not pinned:** `v2-day4.2`, private `work/integrated-j6zj0hw3/V2-integrated-5df3420caf6b.zip`, SHA-256 `e2c85c4414615d3baaeeb52843d20bf394c3f98181a853faec039f5c2f04eb50`, 43 hashes checked. Fresh start only. Relief reload and unavailable text risks, glare over German HQ lower arm. No third Relief kit.

## Risks and gotchas
- [Checked replay](docs/tests/fast-return.md): P103 passive notices only. Focus chronology and front-check +150, any +180, before manager, on return and after inspection. Checked manager first client, tooltip on restart and exit. P76g hit newsletter. Checked Allied Trainee setup and briefing. No repeated step.
- Quiet means no capture or input, keep monitoring safety. Flush standalone `STOP` immediately on abort, then no input or captures. Confirm shutdown acknowledgement. Never put that word in phase commentary. Allow 180 s to confirm 65 s quiet. No manual cleanup or guard bypass.
- For Deep Front use private `../gq-engine-crosscheck/work/CROSSCHECK.md`, **not** withdrawn hook atlas. Adopt from `../gq-deep-front-dll-prototype/work/` on the cleaned loader. No dumps or binaries in source. Use only guarded deployment. `6bf097b` deployed `guard_files.py`; `0a07cf5` updated `game-session` and `game-extension` with rollback. The external mod guard is unchanged.
- Heavy scheduler for builds and checks. Physical TMPDIR `../lead-pr-scratch.mDYDZQaQ`. Review `/tmp/opencode/rain19/check` and `/tmp/opencode/dec18-squash`. Only `../pr-open` with plain `--why` and `../pr-merge`. Never change master directly, even docs.
