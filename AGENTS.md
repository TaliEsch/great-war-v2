# Great War V2 · public source, private play-tests

Owner decisions bind: before you decide on a topic, search it in [OWNER-DECISIONS](OWNER-DECISIONS.md#active-rules) and read what matches, not all of it. Before building or testing: would it happen in the war, and would a player notice?

## Start here
- **Lead, at a start:** `HANDOFF.md`, the top ledger line and Active slots of `PROGRESS.md`, `git log --oneline -20`, then the task in hand.
- **Worker or tester:** the Hard limits below, then your brief; it names the files and cards you need.
- **Before a new kind of task:** `grep -H '^when:\|^paths:' docs/rules/*.md` and read what fits.
- **Only when the task needs them:** [docs map](ATLAS.md), [plan](PLAN.md), [architecture](ARCHITECTURE.md#in-ten-lines), [SANITY](docs/SANITY.md), [engine traps](docs/rules/engine-traps.md), [names](docs/NAMING.md). Each folder's README is its contract.

## Hard limits
- Lead owns all runners, test tools and any future authorized install guard. Read `../RUNNER-SAFETY.md` before changes. Claude audits; contact only for owner decisions or real blockers. No Claude CLI, secrets, publishing, spending, Steam changes, multiplayer, manual profile/save/install access or Workshop. No game content, binaries or >5 MB in git.
- Lead dispatches `workers/ID.md` via `/home/tali/setup/twwf-start-worker.sh ID`; ≤10 busy, unlimited total, ≥6 GB free. Two game copies at most, only via the testers. Loads may overlap. Coordinate exits. After merge `/home/tali/setup/twwf-remove-worker.sh ID`. Never write through `work` symlinks. Use the heavy scheduler for builds, checks and game runs. [Simulator runs](docs/rules/ai-work.md) need no permission; only runs over three minutes use the scheduler.
- Stuck: after **20** consecutive game actions without progress or **8** failed coding attempts on one issue, stop and write “what failed / one change”, then try the change if safe. Another 8 coding failures → fresh worker with notes. Safety stops always win.
- **No direct master changes, even docs.** Never accept a fork. Branches `lead/<topic>` or `w/<id>` from master. Only `../pr-open <branch> "type(scope): summary" --why "…"` and guarded `../pr-merge <branch>` (normally automatic) may touch GitHub. No direct push, `gh` or manual master merge. No bypass, force-push or deletion of master.
- Agree criteria with an independent evaluator **before launch**. Only evaluators grade and promote `features.json`; calibrate on P9/P10. Lead does not grade.
- Two active mechanics; tooling separate. Only start a tooling worker to unblock a named `mod/` change or specific failed play-test (speed and reliability count). At most one general tooling worker. Every `tools/` PR’s `--why` must name the `mod/` mechanic or failed P-run it unblocks. Idle slots beat speculative tooling; lead continues gameplay and testing. Freeze tools once their asset loads and plays; reopen only for a player-visible defect found in play.
- No suppressions, deleted tests or baselines. Config PRs require `lint-config` in title and may only tighten. Group related tools under `tools/<subject>/`, not flat or in a catch-all package. New fields are data and recipes, never new field Python. Conventional Commits. For stock Lua questions, consult the private read-only `../gemini-lua-kb-study/work/kb/INDEX.md` and `work/tools/kb.py search TERM` in that study. Confirm against build 17044257; code references are not play evidence.
- Never two game files with the same name, ignoring capitals and folder ([names](docs/NAMING.md)).
