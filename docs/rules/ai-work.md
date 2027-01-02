when: before you touch AI, upkeep, supply, research costs or enemy behaviour
paths: docs/research/ai-*.md, docs/tests/ai-*.md, docs/designs/upkeep.md, docs/designs/research.md, docs/designs/simulator.md, tools/sim/**, mod/Data/luaversions/current/lua/AI/**

- Battle AI is Gemini’s first priority, alongside DLL work. Replace the stock AI wholesale in normal battles (`AI/Commander/` + `engine/ai_hooks.cpp`); Historical Battles and tutorials keep stock AI. Leave campaign AI alone.
- Never hand a normal battle back to stock, even on install failure or timeout. Isolate faulty parts, keep our emergency commander fighting and retry. Keep `V2_BestAI_Tactical.lua` for breakage fixes only until the replacement passes play and is approved, then remove it.
- Every grade requires **zero stock orders on our side and zero handovers** in each role. Force failures including prebattle and verify our side still fights. In simulation, stock AI is an opponent only.
- Before replacing any stock AI step, describe its duties/engine calls and verify none are dropped. Measure stray orders before blocking; give each new part an off switch; repeat the same battles after each merge.
- Both sides share one Supply budget for pre-Begin trenches and companies placed straight into legal trenches; reinforcements enter from real entrances with real delay/cost. Use one digging planner for both sides covering line ends and angled reserves.
- Prep alone grades the [15 battle AI requirements](../tests/enemy-commander.md#battle-ai-requirements) (1–5 first, then 7–8, then rest). Judge by battle result first; single numbers are clues.
- Before submitting a change to battle AI play, check its own full Line result in both roles (`../line/TABLE.md`). If either role is `WORSE`, fix and regrade or switch the part off for that role. A combined grade does not clear a part.
- Simulator runs are free, including repeats and new seeds. No grant, run number or start/return posts. Up to three minutes: `nice -n 19 taskset -c 10-15 CMD` with 11 GiB free, one at a time per chat. Longer: `~/setup/openchamber-heavy auto LABEL -- CMD` without asking. Post only the result and commit. Never delay a real game test for a simulation.
- Stock difficulty bonuses are presets overridable in `Options → Mods`; extra AI Supply and free vision default off. Revisit upkeep, labs and unlock costs with campaign AI.
- Stock Lua questions: private read-only `../gemini-lua-kb-study/work/kb/INDEX.md` (`work/tools/kb.py search TERM`). Confirm against build 17044257; simulation/code references are not play evidence.

Read: [Battle AI rules](../../OWNER-DECISIONS.md#battle-ai-difficulty-and-over-the-top), `../AI-LIFECYCLE.md`.
