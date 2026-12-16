# Lead handoff · 16 Dec 2026, 08:56 UTC · day 2
## Current state (five lines)
1. Master: zero game-verified features, zero calibration battles. Daily 0.6 `v2-day2` at 331ec90, file-installed privately; no launch. See PROGRESS.md first.
2. Private standalone Belleau Waist and Bellicourt skirmishes built; Bourlon sparse terrain has W18+20 evidence, no working forest. None bound to campaign.
3. `work/daily-c1rnxrc7/V2-daily-331ec90f99d5.zip` combines Belleau Waist and Bellicourt. `work/private/daily-gyab2vgm` uninitialized prefix; 31 files checked, not game proof. Old 0.5 included two stock proxies, not Waist.
4. Architecture committed be429fc. Shared thermal policy 3531296. `tools/check` 59d6c1d merged 8e3289f; GitHub CI PR #1 merged 651f678; W33 consolidation in flight. CI dependencies PR #7 merged a00cb3d.
5. W24 absorbed by lead per 16 Dec CONTINUE; default-off Lua core and observer on `lead/front-memory` only (PR #8 7957f21, see PROGRESS). No live game processes launched this shift; isolated display/input proof only (docs/tests/lead.md 06:50).

## Decisions
- Read AGENTS.md in order. SANITY, owner decisions and architecture supersede stale brief dates/process. Dec 22 evening verified trial, Dec 29 freeze, Dec 30–31 integrate/test/fix/guide, Jan 1 2027 final. No unverified content in either handoff.
- All eight + maps; persistence first. MUST memory/orders/choices/prep; SHOULD seasons/AI/rail; COULD doctrine. See docs/designs/campaign-v2.md and docs/research/front-memory.md.
- W26 authorized on own map output only: 60 min patch differencing, then improved screenshot-driven automation. Not another context-readout retry or owner hand painting.
- One tagged daily installable master ZIP from a single command, staged and launched by authorized operator. Done requires visible, independently checked game proof. Two to three real short battles before trusting simulation.
- No new mechanics until W33 consolidation and one shared Lua core. Update old briefs to name shared modules. No tool forks. Max two packages per feature; worker reports ≤15 lines; commits every 60–90 min.

## Worker queue (lead manages; Claude creates/removes worktrees and forwards messages)
- W21 w/W21 f9f2857 returned **unchanged, unverified**. Three surveys never confirmed the territory overlay. No paint, no map candidate. Retain ordinary field, check native placement and M7 in play. No further editor attempt.
- W21/22/23 closed without merging. Preserve notes; no further slot needed.
- W22 w/W22 1333941 and W23 w/W23 fc56754 idle, acceptance notes only; no token or game. W22 removed standalone fork on request. Neither merged. Sessions ses_d826947afffePhGxFg3Az05cD2 and ses_d8268efdfffeQeOW3az9GLlZeF.
- W33 revised PR #9 at `4000674` after CHANGES-REQUESTED; lead inspected proposed tree (see PROGRESS). Worker owns editor consolidation; lead owns build/game CLI, checks and Lua core. W34 folder contracts ready immediately after consolidation. Hold W25–32 implementation for W33 and the Lua core. Max three workers.
- Use OpenChamber session.send with worker's absolute directory ../twwf-wt-Wnn, sessionId, returnResult:true. No Claude CLI. Do not poll. Ask Claude only for worktree operations, owner decisions or safety.

## Open risks
- **16 Dec REAL GAME RULES**: AGENTS and OWNER-DECISIONS at 0a0e875 replace private-only. See docs/DAILY.md, not the older guide in the tagged ZIP. Only `../real-game-run --mod <tagged ZIP> [minutes]` may stage, start and remove. No personal profile or save access even through a guard in this session. Current guard copies and restores actual userdata; asked Claude via wa for disposable identity and immediate thermal abort. No private retries, desktop input or game start pending those safeguards. Steam offline, Cloud off, stop on auth failure, no workaround.
- W33 contact: `ses_d822547f4ffeyrJ1jH2CWisrsD`, absolute directory `../twwf-wt-W33` resolved from checkout. PR #7 SHA sent; worker addressed decoupling of simulation and screen from field folders. All #9 findings sent to this session. Await Gemini on revised tip.
- Cross-battle signals give counts, not coordinates/final owner. No campaign verification possible on skirmishes alone. Workshop refresh HTTP 429; previous public-page audit in docs/01-modding-map.md. Never subscribe or publish.

## Next actions in order
1. W33 consolidation first. Review code via `/home/tali/Tali/AI/GreatWar/pr-open <branch> "type(scope): summary"` only. After any fixes commit and run `pr-open <branch>` again immediately. Never gh, git push or Claude CLI. Conventional Commits. Only .md-only notes directly on master. Require exact-tip Gemini APPROVE and CI check SUCCESS. Fix quick findings, record slower ones under Known debt in PROGRESS. Compare tools/check on master and proposed tree, inspect diff, record trend. Lead uses `/home/tali/Tali/AI/GreatWar/pr-merge <branch>` only: squash on GitHub, fast-forward master, branch archived as `squashed/<branch>-<sha>`. Never merge into master by hand. Start follow-ups on new branches from master.
2. PR #2 2cc8fac approved, CI checked and squashed as 331ec90. PR #3 fba608b was owner merged, confirmed by Claude; **#6 closed** (obsolete revert). PR #4 a88e8ac fixed both #1 findings.
3. Daily built via `python3 -B -m tools.daily --install` under heavy claim. Use the tagged ZIP only through the future operator, not the private prefix. Do not run the old clientless command.
4. With approved operator (docs/tests/lead.md final section), test Belleau then Bellicourt, later Bourlon when included. Capture play, AI, movement and changed objective counter. Keep launches short; no worker token issued. Update ledger with private evidence.
5. After consolidation review and integrate the lead/front-memory offline core (see docs/designs/campaign-v2.md strategic adapter constraints on persisted signal registrations, closure hazards and non-caching require), then release queued campaign slices. See docs/designs/campaign-fronts.md for the Verdun test and W30 prerequisites. EGM-lite 20–40 line contracts after W33; same branch updates, drift checks 22/29 Dec.

6. Only after campaign priorities and 22 Dec trial: optional stock-first fort scenery, see PROGRESS and ARCHITECTURE. One half-day maximum custom-art test, then cut on failure. No converter in work/game/ModTools at last check; never source it from Steam.

## Gotchas
- All builds/tests/scripts/stands/sims: /usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait LABEL (timeout 800ms), then same helper claim TICKET -- taskset -c 0 nice -n 15 env OPENBLAS_NUM_THREADS=1 COMMAND. Start within two minutes. Await background notifications.
- Editor only: /home/tali/Tali/AI/GreatWar/editor-lock once around full isolated job. No game launches until profile isolation and thermal guards resolved. Tctl <74°C start, abort ≥85°C or sensor loss. Ignore old /tmp cold wrappers. No blind input.
- tools/private-smoke v2 still uses mod/, not ZIP. Developer path deliberately refused. Staged copies work/private/belleau.86sVOhWe and bellicourt.RZZOvcNH via tools/smoke_field.py. Display.WnmPkqyp (lowercase display) verified private click, not game.
- Notes committed directly to master. Do not merge lead/handoff-dec16 (superseded mixed snapshot). Local venv work/checks; duplicate reports under work/check-report.*/. Lint gate uses git paths, not ignored private folders. Never commit game content, binaries, files >5 MB or private data. Automatic private git push. No outstanding heavy tickets.
