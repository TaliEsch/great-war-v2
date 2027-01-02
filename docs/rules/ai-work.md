when: before you touch AI, upkeep, supply, research costs or enemy behaviour
paths: docs/research/ai-*.md, docs/tests/ai-*.md, docs/designs/upkeep.md, docs/designs/research.md, docs/designs/simulator.md, tools/sim/**

- The enemy commander is Gemini's lane, beside DLL work (Tali 24 Dec ~17:35); it starts after Deep Front, side by side with the maps the lead makes. Gemini plans now and builds after its 26 Dec allowance resets. When resumed, prove passive entry in play before further AI work. Report failure before redesign.
- Revisit upkeep, labs and unlock costs with matching AI thresholds during Better AI.
- Enemy trench siting, including reserve lines on carried ground and whether the AI may choose its own spots, is parked until the AI work resumes.
- Extra AI Supply and free AI vision become player toggles, default off ([21 Dec](../../OWNER-DECISIONS.md#battle-ai-difficulty-and-over-the-top)).
- The Better AI and simulator loops are stopped. No AI-dependent changes at the entry gate.
- Stock Lua questions: the private read-only `../gemini-lua-kb-study/work/kb/INDEX.md` and `work/tools/kb.py search TERM`. Confirm against build 17044257; code references are not play evidence.
- Method and stop rules: private `../AI-LIFECYCLE.md` (spec with checks first, real-game replays before any run, script grading).

Read: [PLAN archive: Better AI](../archive/PLAN-archive.md), [21 Dec rulings](../../OWNER-DECISIONS.md#battle-ai-difficulty-and-over-the-top).
