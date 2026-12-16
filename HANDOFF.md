# Lead handoff · 16 Dec 2026, 07:54 UTC · day 2
## Current state (five lines)
1. Master: zero game-verified features, zero calibration battles. No daily integrated install, launch or tag yet. See PROGRESS.md first.
2. Private standalone Belleau Waist and Bellicourt skirmishes built; Bourlon sparse terrain has W18+20 evidence, no working forest. None bound to campaign.
3. PR #2 2cc8fac (branch install at 66e8d77) offline 0.6 combines Belleau Waist and Bellicourt. ZIP file install in fresh uninitialized prefix only. NOT master or game proof. Old 0.5 included two stock proxies, not Waist.
4. Architecture committed be429fc. Shared thermal policy 3531296. `tools/check` 59d6c1d merged 8e3289f; GitHub CI PR #1 merged 651f678; consolidation and Lua core not implemented.
5. Campaign packages queued only. No live game processes launched this shift; isolated display/input proof only (docs/tests/lead.md 06:50).

## Decisions
- Read AGENTS.md in order. SANITY, owner decisions and architecture supersede stale brief dates/process. Dec 22 evening verified trial, Dec 29 freeze, Dec 30–31 integrate/test/fix/guide, Jan 1 2027 final. No unverified content in either handoff.
- All eight + maps; persistence first. MUST memory/orders/choices/prep; SHOULD seasons/AI/rail; COULD doctrine. See docs/designs/campaign-v2.md and docs/research/front-memory.md.
- W26 authorized on own map output only: 60 min patch differencing, then improved screenshot-driven automation. Not another context-readout retry or owner hand painting.
- One tagged daily installable master ZIP from a single command, installed and launched privately. Done requires visible, independently checked game proof. Two to three real short battles before trusting simulation.
- No new mechanics until W33 consolidation and one shared Lua core. Update old briefs to name shared modules. No tool forks. Max two packages per feature; worker reports ≤15 lines; commits every 60–90 min.

## Worker queue (lead manages; Claude creates/removes worktrees and forwards messages)
- W21 w/W21 f9f2857 returned **unchanged, unverified**. Three surveys never confirmed the territory overlay. No paint, no map candidate. Retain ordinary field, check native placement and M7 in play. No further editor attempt.
- W21/22/23 closed without merging. Preserve notes; no further slot needed.
- W22 w/W22 1333941 and W23 w/W23 fc56754 idle, acceptance notes only; no token or game. W22 removed standalone fork on request. Neither merged. Sessions ses_d826947afffePhGxFg3Az05cD2 and ses_d8268efdfffeQeOW3az9GLlZeF.
- W33 w/W33 next, 24 h max, [WORKERS READY] sent; worktree requested, not present at last check. Ensure starts from master incl 3531296. Worker owns editor consolidation; lead owns build/game CLI, checks and Lua core. W34 folder contracts ready immediately after consolidation. Hold W24–32 implementation for W33 and the Lua core. Max three workers.
- Use OpenChamber session.send with worker's absolute directory ../twwf-wt-Wnn, sessionId, returnResult:true. No Claude CLI. Do not poll. Ask Claude only for worktree operations, owner decisions or safety.

## Open risks
- Real short skirmishes approved on private copy/prefix only. Steam offline and cloud off. Owner backup, profiles, saves, userdata, desktop and actual Steam install off limits. 16 Dec GO from Claude supersedes old campaign prohibition: short targeted private campaigns allowed; asked for consistent OWNER-DECISIONS text. Steam/auth error = BLOCKED, report, no workaround.
- Save guard in editor-lock --game resolved storage per Claude; it handles snapshot/restore. Never access owner data yourself. Only read new test evidence in ../userdata-quarantine/<timestamp>. Prior clientless stock and v2 paths BLOCKED on Steam/auth (docs/tests/lead.md); never retry or bypass. Retired developer route required real Steam files and reached Read_Current_Profile_From_Steam_Cloud before exit (22:06); do not reinstate. Asked Claude for a supported offline private launch route. No live runs this shift.
- Cross-battle signals give counts, not coordinates/final owner. No campaign verification possible on skirmishes alone. Workshop refresh HTTP 429; previous public-page audit in docs/01-modding-map.md. Never subscribe or publish.

## Next actions in order
1. Start W33. Review code via `/home/tali/Tali/AI/GreatWar/pr-open <branch> "type(scope): summary"` only. After any fixes commit and run `pr-open <branch>` again immediately. Never gh, git push or Claude CLI. Conventional Commits. Only .md-only notes directly on master. Require exact-tip Gemini APPROVE and CI check SUCCESS. Fix quick findings, record slower ones under Known debt in PROGRESS. Compare tools/check on master and proposed tree, inspect diff, record trend. Lead uses `/home/tali/Tali/AI/GreatWar/pr-merge <branch>` only: squash on GitHub, fast-forward master, branch archived as `squashed/<branch>-<sha>`. Never merge into master by hand. Start follow-ups on new branches from master.
2. PR #2 `lead/daily-fields` 2cc8fac synced master into branch because check was missing at e072360 (APPROVE alone insufficient). Await bot + CI on new tip. PR #3 fba608b was owner merged, confirmed by Claude; **do not merge #6** (obsolete revert, close requested). PR #4 a88e8ac fixed both #1 findings.
3. Once daily merged build `python3 -B -m tools.daily --install` under heavy claim. Tag master revision `v2-day2`. This installs files in fresh compatibility root only. Require private Documents readback after Proton initialization; no activation assumption. Do not run the old clientless command.
4. With approved operator, test Belleau then Bellicourt, later Bourlon when included. Capture play, AI, movement and changed objective counter. Keep launches short; no worker token issued. Update ledger with private evidence.
5. After consolidation implement shared V2 core (see docs/designs/campaign-v2.md final section on persisted signal registrations, closure hazards and non-caching require), then release queued campaign slices. EGM-lite 20–40 line contracts after W33; same branch updates, drift checks 22/29 Dec.

6. Only after campaign priorities and 22 Dec trial: optional stock-first fort scenery, see PROGRESS and ARCHITECTURE. One half-day maximum custom-art test, then cut on failure. No converter in work/game/ModTools at last check; never source it from Steam.

## Gotchas
- All builds/tests/scripts/stands/sims: /usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait LABEL (timeout 800ms), then same helper claim TICKET -- taskset -c 0 nice -n 15 env OPENBLAS_NUM_THREADS=1 COMMAND. Start within two minutes. Await background notifications.
- Use /home/tali/Tali/AI/GreatWar/editor-lock once around full isolated job, --game for real runs; tools/private-smoke already wraps. Tctl <74°C start, abort ≥85°C or sensor loss, 90 s game cap. Ignore old /tmp cold wrappers. No desktop input.
- tools/private-smoke v2 still uses mod/, not ZIP. Developer path deliberately refused. Staged copies work/private/belleau.86sVOhWe and bellicourt.RZZOvcNH via tools/smoke_field.py. Display.WnmPkqyp (lowercase display) verified private click, not game.
- Notes committed directly to master. Do not merge lead/handoff-dec16 (superseded mixed snapshot). Local venv work/checks; duplicate reports under work/check-report.*/. Lint gate uses git paths, not ignored private folders. Never commit game content, binaries, files >5 MB or private data. Automatic private git push. No outstanding heavy tickets.
