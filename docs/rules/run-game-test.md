when: before you brief, seal, launch, watch or grade any real game run or play-test
paths: tools/runner/**, workers/P*, docs/tests/**, ../real-game-run

- Every game run may take up to 120 minutes. Short targets stay; no change to heat, memory, stall, silence or STOP guards.
- Both testers may play side by side once settled; keep loads separate and quiet. Never a third game or an editor beside a run. Abort on Tctl ≥95°C, ≥92°C continuously for 10 seconds, or a missing, ambiguous or invalid reading.
- Gemini prebuilds and checks the final engine bundle before sealing. Rehearse the whole chain with recorded game data before play. Leave out and log an unsupported object; keep the rest of the field.
- Standing Tester1 and Tester2 play their own copies via `../real-game-run --mod <ZIP> [minutes]`.
- Agree criteria with an independent evaluator before launch. A short dispatch suffices for ordinary runs; formal contracts for milestones and releases. Only evaluators grade and promote `features.json`; the lead does not grade.
- TEST state text first, screenshots as backup. The runner restores saves and retains `Player_settings_*.bin` and `remotecache.vdf`.
- After two setup failures of the same kind, no third run until the cause is fixed and rehearsed.
- Two failed runs on one feature: no third until the missing offline check exists.
- A retest covers only the part that failed. What has passed is not played or graded again. In a longer run keep a named save before each part that can fail, and start the retest from it.
- No warm-ups: skip any separate test the next real test proves anyway. No test may depend on winning a battle; one side in play proves a rule.
- Check the game's own logs before building markers.
- Never wait on a run (Tali, 25 Dec): while a tester plays, everyone else keeps working offline on their next task.

Read: [SANITY new runs](../SANITY.md#new-runs), [runner README](../../tools/runner/README.md), [worker rules](../../workers/README.md), `../RUNNER-SAFETY.md`.
