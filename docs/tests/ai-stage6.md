# Stage 6a + 6b + Stage 4 Strategic Enemy Commander Campaign Check (`--TEST ai-stage6`)

## Purpose
Verify the Stage 6a + 6b Strategic Campaign AI (Arm C dynamic limits & `cap = 3` support-stack rail + Arm N need-based structure builder) and Stage 4 General Personas (seeded persona selection, unique signature building preference, fog-legal decaying habits, Save/Load persistence) in one live **May 1916 Campaign** Turn 1–3 test (with one manual Save & Reload) using zero DLLs, zero forked stock files, stock difficulty presets (`Soldier` = `1.0x`), and stock weather.

## Kit scope
- Additive files only: `V2/{Core,Store,Util}.lua`, `V2/Mechanics/enemy_commander{,Data,_attack,_attackData,_strategic,_strategicData}.lua`, `V2/Mechanics/general_personas{,Data}.lua`, `AI/V2_BestAI_{Tactical,Strategic}.lua`, `AI/V2_Strategies/V2_AI_{Fortify,Defense,Attack,Strategic}.lua`, flat `Data/XML/AIDefaultPersonalities.xml` (`Balanced` -> `V2_BestAI_Tactical.lua` witness-free, `BalancedStrategic` -> `V2_BestAI_Strategic.lua`), TEST-only `AI/V2_TESTAiStage6.lua`, and paired `V2_TEST6_*` / `*_ack` receipt modules.
- Strategic AI wraps unmodified stock `AI.TGWStrategicAI` via single top-level `require` (safe under non-caching build-17044257 `Sandbox:restricted_require`), persists validated plain `V2/Core` + `V2/Store` state in `V2_BestAI_StratState`, never reads `Misc.GetDifficulty`, and leaves `UpdateAI` and weather untouched.

## How to run
1. Enable **V2_TEST** alone in Mod Manager and restart once if prompted.
2. Start a fresh **May 1916 Campaign** (**Allies**, **Soldier** difficulty) on Copy 1 (never Copy 2).
3. On Turn 1 (before ending turn), perform two quick stock-engine UI checks:
   - Try dragging a 2nd support corps of the same type (Aircraft/Tank/Siege) onto an already-occupied friendly region to observe whether C++ enforces a `1/type/region` limit.
   - Select an empty frontline friendly region to inspect whether `Supply Depot I` must be built before `Depot II`, and check a Canteen AutoResolve preview if available.
4. End Turn through Turns 1–3 (Auto-Resolve if the AI launches an attack so the strategic loop completes multiple AI turns cleanly; fight only if needed).
5. Perform one manual Save & Reload on Turn 2 or Turn 3, end one more turn, and exit cleanly.

## Pass criteria (`grade_ai_run.py --stage 6` + Claude independent grade)
- Zero Lua or Save/Load errors across `InstanceErrorLog_16000.txt*`, `InstanceLog_16000.txt*`, and `Mod_Log_16000.txt*`.
- Paired `_ack` receipts in `Mod_Log_16000.txt*`: `strat_init`, `strat_turn_1`, `strat_floor_ok`, `strat_atk_cap_ok`, `strat_built_cap2`, and at least one of `strat_built_{depot,hospital,other}` (proving Stage 6b actually builds structures in-game).
- Zero unpaired receipts and zero fault receipts (`strat_cap_fault`, `strat_reload_fault`, `strat_built_overcap`).
- Empirical receipts recorded (not hard pass gates unless faulted): `strat_turn_2..6`, `strat_end_turn`, `strat_reload_ok` (after manual Save & Reload), `strat_persona_{iron_bastion,elastic,opportunist,siege}`, `strat_persona_signature_pick`, `strat_habit_observed`, and `strat_sup_stack_cap3`.
