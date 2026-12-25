# Enemy Commander · Stage 1 Skirmish Test (`--TEST ai-stage1`)

One guarded plain `--mod` Skirmish run (no DLL, no fixture, no campaign, no mid-battle Save/Reload). Normal player build and `ModConfig.xml` are untouched.

## Seal

On clean reviewed master: `python3 -B -m tools.finish --TEST ai-stage1`. General **V2_TEST ai-stage1**, TACTICAL / AI STAGE 1.

- Repo-native additive files only: generated `V2_BestAI_Difficulty.xml` (205× strict `1.0` across all 5 tiers × 3 modes, zero stat or Supply cheats), `V2_BestAI_Difficulty.tsv`, `V2/{Core,Store,Util}.lua`, `V2/Mechanics/enemy_commander{,Data}.lua`, `AI/V2_BestAI_Tactical.lua`, `AI/V2_Strategies/V2_AI_{Fortify,Defense}.lua`, flat `Data/XML/AIDefaultPersonalities.xml` (`Balanced` → `V2_BestAI_Tactical.lua`, `BalancedStrategic` stays stock `TGWStrategicAI.lua`), TEST-only `AI/V2_TESTAiStage1.lua`, and paired receipt `_ack` modules.
- **Disclosed TEST-only controls (never in `mod/` or player builds):** forces persona **`ELASTIC_COUNTERPUNCHER`** (`elastic`) in defence mode and lowers decision thresholds (`withdraw_pressure = 0.20`, `stop_feed_pressure = 0.10`, `retake_delay_s = 4`, `retake_min_reserves = 1`) **without fabricating any perception readings**, so ordinary forward contact on `SpottedEnemyCompanies` + `PGServer.Can_See_Position` / `MyControlPoints` trips the real `V2/Core` yield-ground decision, comm-trench withdrawal, defensive artillery killbox, and anti-armor hold or counterattack without depending on winning the battle. All 4 personas, all reducer branches (including the no-prepared-rear guard), and `V2/Store` reload validation are verified offline in `tools/lua/test_enemy_commander.lua`.

## One Skirmish Run (Tester2 on Copy 2, hidden)

1. Enable **V2_TEST ai-stage1** alone in Mod Manager and restart once; verify sole Loaded.
2. Start a single-player Skirmish on **V2 TEST | French Woods** (`FAR_20X22_MAP_04`), **Soldier**, Summer/Clear, Early War, Vision OFF (`AISpottingFrequency = -1`, do not edit Customize Difficulty), human attacking with infantry + artillery + 1 tank if available so the AI defends.
3. In deployment: accept layout, place a forward attacking force (2–4 infantry companies + 1 tank/artillery if available) and press **Esc** then **Begin Battle**.
4. Advance forward companies (and tank) toward the AI's nearest forward trench/control point to establish ordinary live contact (battle outcome does not matter), observe **60–90 seconds** at 1× (no mid-battle Save/Reload), logging phase observations every 30–45 s.
5. End battle cleanly via **Cease Fire** or **Surrender** → Main Menu → **Exit** normally.

## Exact Proving Log Lines & Pass Criteria

- **`Mod_Log_Client0.txt`:** indexes `V2_BestAI_Difficulty.xml` and resolves flat `AIDefaultPersonalities.xml` (`Balanced` → `V2_BestAI_Tactical.lua`; `BalancedStrategic` stock).
- **`InstanceLog_16000.txt` + `InstanceErrorLog_16000.txt`:** binary open of `V2_BestAI_Tactical.lua` on `FAR_20X22_MAP_04`; **0** `InWire`, invalid state/type, Lua, or timer errors; AI pre-battle creations include firing trenches, spurs, wire, and **≥ 4 communication trenches**; live defensive artillery barrage fired; **0** AI bomber missions.
- **`Mod_Log_16000.txt` (ordered paired `require` receipts, each followed by its `_ack`, `0` `fallback`/`fault`):**
  1. `AI/V2_TEST_delegate_ok` + `_ack`
  2. `AI/V2_TEST_fortify_elastic` + `_ack`
  3. `AI/V2_TEST_defend_elastic` + `_ack`
  4. Quiet-start hold milestones BEFORE first move order: `hold_quiet` (~2 s), `hold_20s` (~20 s, after stock `ScoutCheck`), `hold_40s` (~40 s), `hold_56s` (~56 s), plus continuous 20 s heartbeats (`tick_20s`..`tick_140s`) and decision/reading bands (`act_*`, `read_p{00,20,40,60}`, `read_l{0,1}`, `read_r_{low,mid,high}`) proving ticks continue past tick 28
  5. AFTER real forward contact: `AI/V2_TEST_yield_fallback` + `_ack`, `AI/V2_TEST_def_arty` + `_ack` (real engine `Use_Ability_Item_With_Target_Position` on unwrapped artillery company, with `350`-unit friendly-fire clearance), and saved decision reading buckets (`read_p{20,40,60}`, `read_l{0,1}`, `read_r_{low,mid,high}`, `act_yield`, and `trigger_{tank,contest,losses}`)
  6. `AI/V2_TEST_hold_killbox` + `_ack` (while enemy armor threatens) and/or `AI/V2_TEST_counterattack` + `_ack` (when clear of armor + prep done)
- **`runner.log`:** `shutdown requested (status 0)`, `removed: V2_TEST`, `guard: restoration confirmed`, thermal within limits.
- **No promotion or balance claim** from this single Skirmish.
