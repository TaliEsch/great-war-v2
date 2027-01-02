# Stage 2 Enemy Commander Skirmish Check (`--TEST ai-stage2`)

**Legacy kit only.** Its automatic stock recovery describes the old commander, not an allowed recovery for the [replacement](enemy-commander.md#battle-ai-requirements).

## Purpose
Verify the Stage 2 active-attack loop and passiveness bug fixes in one forced **AI ATTACKING** Skirmish quick check using zero DLLs, zero forked stock files, zero fog cheats, and stock difficulty presets (`Normal` = `1.0x`). (Campaign battles remain the full proof and cover mid-battle save/reload.)

## Kit scope
- Additive files only: `V2/{Core,Store,Util}.lua`, `V2/Mechanics/enemy_commander{,Data,_attack,_attackData}.lua`, `AI/V2_BestAI_Tactical.lua`, `AI/V2_Strategies/V2_AI_{Fortify,Defense,Attack}.lua`, flat `Data/XML/AIDefaultPersonalities.xml` (`Balanced` -> `V2_BestAI_Tactical.lua`, `BalancedStrategic` stock), TEST-only `AI/V2_TESTAiStage2.lua`, and paired `V2_TEST2_*` / `*_ack` receipt modules.
- Paired stock switch-offs (gated on `IsNotHistorical ~= false` and `TutorialActive ~= true`, with automatic stock fallback on V2 error or missing snapshot): `OffenseManager:Director`, `OffenseManager:ScoutCheck`, `OffenseManager:CoordinateAttackers`, `AbilityManager:RequestArtillery`, `DefenseAmbushDelay = 0`, and Skirmish `CeaseFire`/`Surrender` freeze clear.

## How to run
1. Enable **V2_TEST** alone in Mod Manager and restart once if prompted.
2. Start a Skirmish battle (**Normal** difficulty, Fog of War ON, Late War or Standard, **Allies** vs German AI).
3. Deploy a normal defensive line along the front and hold in place (do not advance into the enemy line) while observing the AI offensive for ~4–5 minutes.
4. Exit cleanly.

## Pass criteria (`grade_ai_run.py` + Claude independent grade)
- Zero Lua or Save/Load errors across `InstanceErrorLog_16000.txt*` and `Mod_Log_16000.txt*`.
- Paired `_ack` receipts in `Mod_Log_16000.txt*`: `atk_delegate_ok`, `atk_mode_on`, `atk_axis_picked` (with mandatory `ax_x_*`/`ax_y_*` grid receipts), `atk_prep_fired`, `atk_wave_launched` (`>= min_wave_size` moving together), `atk_wave_moving` (lead wave distance to axis shrinking), and `atk_wave_arrived` (within close contact `<= 650u`, with mandatory `vg_x_*`/`vg_y_*` grid receipts within `4250u` = `axis_radius 3600u + contact_range 650u`), with `atk_prep_fired` landing `0–120 s` before `atk_wave_arrived`.
- Real post-arrival contact in `InstanceLog_Damage_16000.txt*`: AI infantry/tanks deal `>= 10` hits to player units at or after `atk_wave_arrived` inside the battle window (receipts alone or pre-arrival skirmishes cannot pass).
- `in_see_y` and `t0xx_e*`/`t0xx_c*` receipts confirm live sensing; zero `atk_fallback` or `*_fault` receipts; mid-battle save/reload is tested in a Campaign battle (Skirmish Esc menu has no Save Game button). Trench capture is recorded (not required to pass).
