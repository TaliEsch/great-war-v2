# Lead handoff · 16 Dec 2026, 07:07 UTC · day 2
## Current state (five lines)
1. Master: zero game-verified features, zero calibration battles. No daily integrated install, launch or tag yet. See PROGRESS.md first.
2. Private standalone Belleau Waist and Bellicourt skirmishes built; Bourlon sparse terrain has W18+20 evidence, no working forest. None bound to campaign.
3. Old offline 0.5 rehearsal combines Bellicourt and two stock-map assignment prototypes, NOT Belleau Waist. Not a release.
4. Architecture committed be429fc. Shared thermal policy 3531296. New tools/check baseline recorded; consolidation and Lua core not implemented.
5. Campaign packages queued only. No live game processes launched this shift; isolated display/input proof only (docs/tests/lead.md 06:50).

## Decisions
- Read AGENTS.md in order. SANITY, owner decisions and architecture supersede stale brief dates/process. Dec 22 evening verified trial, Dec 29 freeze, Dec 30–31 integrate/test/fix/guide, Jan 1 2027 final. No unverified content in either handoff.
- All eight + maps; persistence first. MUST memory/orders/choices/prep; SHOULD seasons/AI/rail; COULD doctrine. See docs/designs/campaign-v2.md and docs/research/front-memory.md.
- W26 authorized on own map output only: 60 min patch differencing, then improved screenshot-driven automation. Not another context-readout retry or owner hand painting.
- One tagged daily installable master ZIP from a single command, installed and launched privately. Done requires visible, independently checked game proof. Two to three real short battles before trusting simulation.
- No new mechanics until W33 consolidation and one shared Lua core. Update old briefs to name shared modules. No tool forks. Max two packages per feature; worker reports ≤15 lines; commits every 60–90 min.

## Worker queue (lead manages; Claude creates/removes worktrees and forwards messages)
- W21 w/W21 reopened by Claude, retained by lead ~07:02 for 60 min: Bellicourt east Home boundary. Await actual saved change or unverified stop. Session ses_d82714fa8ffe3Iq5JS0uMxxmgs. No unchanged heat retries.
- Review update: `0701451` lenient report is superseded. Sent W21 revision request: remove east_home fork, copied driver, dead mount and runtime ROLES patch; test any retained input/frame logic. Await revised tip; review diff before requesting `[REVIEW REQUEST] w/W21`. No further launches for this revision.
- W22 w/W22 1333941 and W23 w/W23 fc56754 idle, acceptance notes only; no token or game. W22 removed standalone fork on request. Neither merged. Sessions ses_d826947afffePhGxFg3Az05cD2 and ses_d8268efdfffeQeOW3az9GLlZeF.
- W33 w/W33 next, 24 h max, [WORKERS READY] sent; worktree requested, not present at last check. Ensure starts from master incl 3531296. Worker owns editor consolidation; lead owns build/game CLI, checks and Lua core. W24–32 held. Max three workers.
- Use OpenChamber session.send with worker's absolute directory ../twwf-wt-Wnn, sessionId, returnResult:true. No Claude CLI. Do not poll. Ask Claude only for worktree operations, owner decisions or safety.

## Open risks
- Real short skirmishes approved on private copy/prefix only. Steam offline and cloud off. Owner backup, profiles, saves, userdata, desktop and actual Steam install off limits. No campaign play. Steam/auth error = BLOCKED, report, no workaround.
- Prior stock client called Read_Current_Profile_From_Steam_Cloud before menu (docs/tests/lead.md 22:06). Offline mode and disabling sync do not prove local cache separation. Asked via ~/bin/wa about isolated local storage and separately for authorized disposable campaign testing. No confirmation yet. Do not touch owner data.
- Cross-battle signals give counts, not coordinates/final owner. No campaign verification possible on skirmishes alone. Workshop refresh HTTP 429; previous public-page audit in docs/01-modding-map.md. Never subscribe or publish.

## Next actions in order
1. Secure W33 slot, forward shared thermal policy, manage W21 cutoff. Direct master commits only for .md-only notes. Work on lead/<topic> branches. Reply [REVIEW REQUEST] <branch> for Gemini APPROVE on each exact tip before git merge --no-ff per AGENTS.md and REVIEW.md; no approval for W21 yet. Require review of actual head; resolve highs. Daily Gemini review of lead commits too.
2. Get the verdict for lead/check-tool (59d6c1d, requested), resolve highs and merge only after exact-tip APPROVE. Run tools/check on master and candidate, compare duplicates and record trend in PROGRESS.md. Review reuse/dead code. W22/23 notes optional; no new helper folders.
3. Prioritize one daily builder with actual Belleau + Bellicourt; reuse tools/fields/stage.py, tools/field_card.py, tools/editor/cross_stage.py, tools/package.py. Tag exact build v2-day2. Don't count separate archives or editor proof.
4. Verify isolated storage/launch route, run one short authorized check of Belleau → Bellicourt → Bourlon, capture play, AI, movement and changed objective counter. Update ledger with private evidence. Keep launches few; no worker token issued.
5. After consolidation implement shared V2 core, then release queued campaign slices in priority order. Report actual limits early, not more proxy evidence.

## Gotchas
- All builds/tests/scripts/stands/sims: /usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait LABEL (timeout 800ms), then same helper claim TICKET -- taskset -c 0 nice -n 15 env OPENBLAS_NUM_THREADS=1 COMMAND. Start within two minutes. Await background notifications.
- Use /home/tali/Tali/AI/GreatWar/editor-lock once around full isolated job, --game for real runs; tools/private-smoke already wraps. Tctl <74°C start, abort ≥85°C or sensor loss, 90 s game cap. Ignore old /tmp cold wrappers. No desktop input.
- tools/private-smoke v2 still uses mod/, not ZIP. Developer path deliberately refused. Staged copies work/private/belleau.86sVOhWe and bellicourt.RZZOvcNH via tools/smoke_field.py. Display.WnmPkqyp (lowercase display) verified private click, not game.
- Notes committed directly to master. Do not merge lead/handoff-dec16 (superseded mixed snapshot). Local venv work/checks; duplicate report there. Lint gate uses git paths, not ignored private folders. Never commit game content, binaries, files >5 MB or private data. Automatic private git push. No outstanding heavy tickets.
