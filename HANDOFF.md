# Lead handoff · 16 Dec 2026, 09:38 UTC · day 2
## Current state (five lines)
1. Master: zero game-verified features, zero calibration battles. Daily 0.6 `v2-day2` at 331ec90, file-installed privately; no launch. See PROGRESS.md first.
2. Private standalone Belleau Waist and Bellicourt skirmishes built; Bourlon sparse terrain has W18+20 evidence, no working forest. None bound to campaign.
3. `work/daily-c1rnxrc7/V2-daily-331ec90f99d5.zip` combines Belleau Waist and Bellicourt. `work/private/daily-gyab2vgm` uninitialized prefix; 31 files checked, not game proof. Old 0.5 included two stock proxies, not Waist.
4. Architecture committed be429fc. Single 92°C limit #10 ee00733. `tools/check` 59d6c1d merged 8e3289f; GitHub CI PR #1 merged 651f678; W33 #9 merged 93beec2. CI dependencies PR #7 merged a00cb3d.
5. W24 absorbed by lead per 16 Dec CONTINUE; default-off Lua core and observer merged #8 9cc46a8, not in day-two ZIP. No live game processes launched this shift; isolated display/input proof only (docs/tests/lead.md 06:50).

## Decisions
- Read AGENTS.md in order. SANITY, owner decisions and architecture supersede stale brief dates/process. Dec 22 evening verified trial, Dec 29 freeze, Dec 30–31 integrate/test/fix/guide, Jan 1 2027 final. No unverified content in either handoff.
- All eight + maps; persistence first. MUST memory/orders/choices/prep; SHOULD seasons/AI/rail; COULD doctrine. See docs/designs/campaign-v2.md and docs/research/front-memory.md.
- W26 authorized on own map output only: 60 min patch differencing, then improved screenshot-driven automation. Not another context-readout retry or owner hand painting.
- One tagged daily installable master ZIP from a single command, staged and launched by authorized operator. Done requires visible, independently checked game proof. Two to three real short battles before trusting simulation.
- No new mechanics until W33 consolidation and one shared Lua core. Update old briefs to name shared modules. No tool forks. Max two packages per feature; worker reports ≤15 lines; commits every 60–90 min.

## Worker queue · lead self-service, 16 Dec
- Use `/home/tali/setup/twwf-start-worker.sh <id>` after checking the brief, then `/home/tali/setup/twwf-remove-worker.sh <id>` after merge. Max three busy workers; no Claude dispatch. Check ignored outputs and preserve private evidence before cleanup; never chmod shared hardlinks. Do not write through `work` symlinks. No worker game access.
- W25 retired after #12 `f51cf63`. First Allied dilemma is an offline rule only. Hold the other chains until stock queue admission, completion order and fresh human balances (including Will) are proven. W34 contracts merged #11 `0ae3502`, worktree retired. Use workers/W34-report.md for 22 and 29 Dec drift checks. W26 awaits independent private editor provisioning. No active workers.
- For follow-ups use OpenChamber session.send with worker's absolute directory ../twwf-wt-Wnn, sessionId, returnResult:true. Do not poll. Owner decisions and safety via wa.
- W21, W22, W23, W33 worktrees removed. Preserved branches w/W21 f9f2857 (boundary unchanged; check placement/M7 in play), w/W22 1333941 and w/W23 fc56754 (acceptance notes), squashed/w/W33-4000674. See PROGRESS for private scratch. No more editor surveys for W21.

## Open risks
- **16 Dec REAL GAME RULES**: AGENTS and OWNER-DECISIONS at 0a0e875 replace private-only. See docs/DAILY.md, not the older guide in the tagged ZIP. Only `../real-game-run --mod <tagged ZIP> [minutes]` may stage, start and remove. No personal profile or save access even through a guard in this session. Current guard copies and restores actual userdata; Claude is the operator. Lead judges redacted gameplay evidence only; no personal files. HEAT 92 ONLY supersedes separate thermal thresholds. No private retries, desktop input or game start pending those safeguards. Steam offline, Cloud off, stop on auth failure, no workaround.
- Cross-battle signals give counts, not coordinates/final owner. No campaign verification possible on skirmishes alone. Workshop refresh HTTP 429; previous public-page audit in docs/01-modding-map.md. Never subscribe or publish.

## Next actions in order
1. Consolidation and shared core merged. Review code via `/home/tali/Tali/AI/GreatWar/pr-open <branch> "type(scope): summary"` only. After any fixes commit and run `pr-open <branch>` again immediately. Never gh, git push or Claude CLI. Conventional Commits. Only .md-only notes directly on master. Require exact-tip Gemini APPROVE and CI check SUCCESS. Fix quick findings, record slower ones under Known debt in PROGRESS. Compare tools/check on master and proposed tree, inspect diff, record trend. Lead uses `/home/tali/Tali/AI/GreatWar/pr-merge <branch>` only: squash on GitHub, fast-forward master, branch archived as `squashed/<branch>-<sha>`. Never merge into master by hand. Start follow-ups on new branches from master.
2. PR #2 2cc8fac approved, CI checked and squashed as 331ec90. PR #3 fba608b was owner merged, confirmed by Claude; **#6 closed** (obsolete revert). PR #4 a88e8ac fixed both #1 findings.
3. Daily built via `python3 -B -m tools.daily --install` under heavy claim. Use the tagged ZIP only through Claude, not the private prefix. Do not run the old clientless command.
4. Claude has the [ordered operator card](docs/tests/day2-play.md) for Belleau then Bellicourt. Judge selection, deployment, live action, movement and capture separately. Bourlon later when included. Capture play, AI, movement and changed stock objective counter. No foothold bonus in the tagged ZIP; that belongs to a separate preview. Keep launches short; no worker token issued. Update ledger with private evidence.
5. Keep the observer separate. Integrate confirmed event adapters only (see docs/designs/campaign-v2.md strategic adapter constraints on persisted signal registrations, closure hazards and non-caching require), then release queued campaign slices. See docs/designs/campaign-fronts.md for the Verdun test and W30 prerequisites. EGM-lite 20–40 line contracts after W33; same branch updates, drift checks 22/29 Dec.

6. Only after campaign priorities and 22 Dec trial: optional stock-first fort scenery, see PROGRESS and ARCHITECTURE. One half-day maximum custom-art test, then cut on failure. No converter in work/game/ModTools at last check; never source it from Steam.

## Gotchas
- All builds/tests/scripts/stands/sims: /usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait LABEL (timeout 800ms), then same helper claim TICKET -- taskset -c 0 nice -n 15 env OPENBLAS_NUM_THREADS=1 COMMAND. Start within two minutes. Await background notifications.
- Editor only: /home/tali/Tali/AI/GreatWar/editor-lock once around full isolated job. No game launches without profile isolation. Game and editor: refuse start or stop at CPU Tctl ≥92°C. Stop on sensor loss. Ignore old /tmp cold wrappers. No blind input.
- tools/private-smoke v2 still uses mod/, not ZIP. Developer path deliberately refused. Staged copies work/private/belleau.86sVOhWe and bellicourt.RZZOvcNH via tools/smoke_field.py. Display.WnmPkqyp (lowercase display) verified private click, not game.
- Notes committed directly to master. Do not merge lead/handoff-dec16 (superseded mixed snapshot). Local venv work/checks; duplicate reports under work/check-report.*/. Lint gate uses git paths, not ignored private folders. Never commit game content, binaries, files >5 MB or private data. Automatic private git push. No outstanding heavy tickets.
