when: before you brief, seal, launch, watch or grade any real game run or play-test
paths: tools/runner/**, workers/P*, docs/tests/**, ../real-game-run

- Runs may take up to 120 minutes; short targets and all heat, memory, stall, silence and STOP guards stay.
- Both testers may play side by side once settled; keep loads separate and quiet. Never a third game or an editor beside a run. Abort on Tctl ≥95°C, ≥92°C continuously for 10 seconds, or a missing, ambiguous or invalid reading.
- Gemini prebuilds and checks the final engine bundle before sealing; rehearse the whole chain with recorded game data. Leave out and log an unsupported object; keep the rest of the field.
- Standing Tester1 and Tester2 play their own copies via `../real-game-run --mod <ZIP> [minutes]`.
- Agree criteria with an independent evaluator before launch: a short dispatch for ordinary runs, a formal contract for milestones and releases. Only evaluators grade and promote `features.json`; the lead does not grade.
- TEST state text first, screenshots as backup. The runner restores saves and retains `Player_settings_*.bin` and `remotecache.vdf`.
- Name the checkpoint in the plan and GO. For capture use `P<number>-LABEL` with the run number only, no run suffix: P234b takes `P234-RELAY`. Use 1–32 uppercase letters, digits or hyphens in the label, first alphanumeric, at most 48 characters overall. Never prelist a new name. The runner registers it after sealing. Only load a registered, verified save.
- After a mod change, allow one normal activation and automatic restart of the assigned mod alone in the same guarded run. Check warnings and the loaded list. For a question write `paused` in the phase log. For any stop, [stop immediately](../../workers/README.md#p-workers-only).
- After two setup failures of the same kind, no third run until the cause is fixed and rehearsed.
- Two failed runs on one feature: no third until the missing offline check exists.
- A retest covers only the part that failed. What has passed is not played or graded again. In a longer run keep a named save before each part that can fail, and start the retest from it.
- No warm-ups: skip any separate test the next real test proves anyway. No test may depend on winning a battle; one side in play proves a rule.
- Check the game's own logs before building markers.
- Never wait on a run (Tali, 25 Dec): while a tester plays, everyone else works offline.

Read: [SANITY new runs](../SANITY.md#new-runs), [runner README](../../tools/runner/README.md), [worker rules](../../workers/README.md), `../RUNNER-SAFETY.md`.
