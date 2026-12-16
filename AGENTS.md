# The Great War V2 · agent instructions (read first, every session)

You are working on a private mod for The Great War: Western Front. Before doing anything else in a new session, read in this order:
1. OWNER-DECISIONS.md: what the owner has decided. Binding; never reinterpret it.
2. docs/SANITY.md: binding working rules (DONE = verified in the real game with proof; never self-certify; daily build; ledger; max 2 packages per feature; short reports; honesty).
3. ARCHITECTURE.md: module boundaries. Extend the shared tools package and the shared Lua V2 core; never copy a file into a new folder.
4. PROGRESS.md (ledger at the top) and HANDOFF.md (lead only: the latest handoff notes).
5. `git log --oneline -20`.

Hard limits: never touch the owner's real Steam install, saves, compatdata or userdata; run the game/editor only from the private copy via /home/tali/Tali/AI/GreatWar/editor-lock (--game for real runs); Steam stays offline; never publish; never commit game files, binaries or files over 5 MB; never call the claude CLI.
Branches and review: no code is committed directly to `master` (commits that change only .md notes, such as PROGRESS.md, HANDOFF.md, workers/*.md and reports, may go straight to master). Workers work on `w/<id>`; the lead works on `lead/<topic>` branches. Every branch needs an independent Gemini review (REVIEW.md; reports in ../reviews/<branch>-<sha>.md) with `VERDICT: APPROVE` for its exact tip commit before it's merged with `git merge --no-ff`. The lead requests a review by replying `[REVIEW REQUEST] <branch>`; Claude runs it. On CHANGES-REQUESTED, fix the high findings and request again. A git hook enforces this.
