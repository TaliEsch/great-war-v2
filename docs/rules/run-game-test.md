when: before you brief, seal, launch, watch or grade any real game run or play-test
paths: tools/runner/**, workers/P*, docs/tests/**, ../real-game-run

- Agree criteria with an independent evaluator before launch (brief dispatch for ordinary tests; formal contracts for milestones and releases). Only evaluators grade and promote `features.json`.
- Pair useful jobs. Apply [kit, checkpoint and input guards](../archive/test-kit-guards.md). Use Gemini’s matching verified results directly. **One Prep chat** independently clears both copies’ remaining gaps (no countersignature); lead issues each fresh single-use GO.
- Only Tester1 (Copy 1) and Tester2 (Copy 2, skirmish/stock side jobs only) launch. Verify isolation and report actual starts. Either copy may go first; simultaneous loads need no permission, staggering or settle wait. Coordinate exits via drain. Everyone else stays offline; stop interfering side jobs, not play.
- Pass **0** explicitly for no play deadline (Claude monitors). Keep startup, operator, memory, disk, [STOP](../../workers/README.md#p-workers-only), exit and drain guards. Abort on missing/ambiguous/invalid Tctl, ≥95°C immediately or ≥92°C continuously for 10 s (Copy 2: ≥88°C alongside Copy 1, ≥92°C alone). Remind at 45 s, investigate at 120 s; never stop for inactivity.
- Use checked macros for known setup. Inspect missed clicks/harmless errors, correct normally and continue; hand unfamiliar steps and measurements to the tester. Wait without input on warnings/loading screens; skip the opening movie freely with clicks or Escape. Only Tali via Claude may tighten tester rules or approve discretionary pauses.
- Exit normally when answered or clearly blocked. Interrupted? Preserve evidence, clean up, fix the blocker and relaunch promptly with fresh ID and GO; retest only missing parts from the newest compatible kept save.

Read: [SANITY new runs](../SANITY.md#new-runs), [runner README](../../tools/runner/README.md), [worker rules](../../workers/README.md), `../RUNNER-SAFETY.md`.
