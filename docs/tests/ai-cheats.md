# AI Cheat Settings In-Game Check (`--TEST ai-cheats`, P234a / P234b)

Proves the AI Cheat Settings UI (`ModSettings`), `"Server"` MapScript → `"ServerAI"` AI VM RPC relay (`ModSettings/MapRelay.lua` + `V2_ModSettingsStratRelay.lua` + `V2_ModSettingsTacRelay.lua`), shared two-VM KV handoff (`ModSettings/AICheatsKV.lua` + `ModSettings/AICheatsBridge.lua`), and enemy commander tactical/strategic effects in one guarded Copy 1 campaign launch (**Tester1 only**, **no Copy 2**, **no in-session reload**, **no `30 ANY` map overrides**).

## Build the TEST kit

```bash
python3 -m tools.finish --TEST ai-cheats
```

The isolated archive (`V2-TEST-ai-cheats-<rev>.zip`) bundles:
- Shipped Mod Settings UI + `V2_AICheatsSpec`, `ModSettings/AICheatsBridge.lua`, `ModSettings/MapRelay.lua`, additive MapScript relays `MapScripts/V2_ModSettingsStratRelay.lua` (wrapping stock `TGW_Strategic_Victory_Conditions.lua`) and `MapScripts/V2_ModSettingsTacRelay.lua` (wrapping stock `FAR_20x22_MAP_03.lua` or composing after `V2_FirstField`/`V2_MarchOrders`/`V2_ApproachOrders`/`V2_Ground_Painted`), pinned single-key `ModSettings/AICheatsKV.lua`, `V2/Mechanics/ai_cheats{,Data}.lua`, expanded `Data/XML/V2_AICheats.xml` (10 delta generators), additive `Data/XML/V2_AICheatsRelay.xml`, and `V2_BestAI_{Strategic,Tactical}.lua`.
- Strictly passive read-only `AI/V2_TESTAiCheats.lua` witness logging post-change read-back `[V2_AICheats]` lines via `V2Engine.Log('INFO', ...)` into `loader/step4-*.log` (`event=bridge_log`, never wires KV, never reads/writes KV or game state).
- **Zero `GameConstants.xml`** overrides, zero V2 map fields (requires Gemini's **neutral stock-safe Step 4 table** with `log_only=0` for KV, never `30 ANY`), zero March/Held Ground edits, and zero changes to `player_front.py` or the 4 March adapter pins.

## P234a Live Evidence (2026-12-27 06:27–06:59 UTC, `3dfabbd2`, Partial PASS / Settings Effect FAIL)

- **Kit:** `V2-TEST-ai-cheats-3dfabbd2a970.zip` (`SHA-256 774828f45108227830dfbf62887eefb237cd60b7740a6be4def2166f0204be6c`), neutral Step 4 `carryover_schema=6` `log_only=0`, `--carryover-capture P234-SETTINGS 45`.
- **Execution:** `rc=0`, 29m52s, peak `Tctl` `73.25°C`, 0 Lua errors in `InstanceErrorLog_16000.txt*`, `loader/step4-708.log errors=ALL_ZERO` (`C0`–`C5` PASS), `P234-SETTINGS` fixture verified, full host restoration confirmed.
- **UI & Save (`01-defaults.png`, `02-enabled.png`, `03-save.png`): PASS (1 cosmetic bug).** MODS page opened cleanly on Campaign and Battle with all 8 rows at defaults; clicks changed UI controls; manual save `6:41:25 AM` succeeded cleanly. Cosmetic font issue: `'&'` rendered as underscore (`+50% (Campaign _Battle)`) — fixed in P234b by replacing `'&'` with `'and'`.
- **Settings Persistence, Effect & Witness Logging (`26_battle_mods.png`, `05-return.png`, `step4-708.log`): FAIL.** Both Battle and Strategic-return MODS views showed defaults; `v2.ai_cheats` KV was written only at boot (`06:35:06`) and tactical return (`06:52:32`, `06:54:13`), never on the `06:40:10–11` clicks; `0` witness lines appeared in `log/*.txt` or `step4-708.log`.
- **Verified Root Causes (unanimously confirmed by Claude `06:59`/`07:02`, Neon `07:01`, Gemini `07:03`, Lead `06:59`/`07:02`):**
  1. **RPC target split:** Stock `pglua/Utils/PGRPC.lua:36` splits RPC targets into `"Client"`, `"Server"`, and `"ServerAI"`; `pglua/Libs/PGGame.lua:193` registers `Server_Send_Network_Message` as `"Server"` ONLY. `InstanceLog_16000.txt` confirmed Strategic messages (`06:39:00`, `06:40:10`, `06:40:11`, `06:54:18`) delivered solely to `FAR_STRATEGIC_EVENTS_FACTION_01.LUA` and `TGW_STRATEGIC_VICTORY_CONDITIONS.LUA`, and Battle open (`06:50:27`) delivered solely to `FAR_20X22_MAP_03.LUA` — never to `V2_BestAI_{Strategic,Tactical}` (`"ServerAI"`). Fixed in P234b via `ModSettings/MapRelay.lua` + top-level `V2_ModSettingsStratRelay.lua` / `V2_ModSettingsTacRelay.lua` (leaving stock `Main_Common` 100% unmodified for `PG_Save`/`PG_Load` and binding before `PG_Load` so post-battle returns keep active network handlers) forwarding to `V2_ModSetting_Strat` / `V2_ModSetting_Tac` (sorting alphabetically after all existing `V2_BestAI_Strat_*` globals to avoid `SaveLoad/Functions.lua` `FunctionIndex` shifts) through stock `"ServerAI"` `PGServer.Send_AI_Function_Call` (`pglua/Libs/AI/AIRPC.lua:35`).
  2. **Silent `print` in release logs:** Plain Lua `print` does not write to `InstanceLog_16000.txt` or `LogFile_0.txt`. Fixed in P234b by routing TEST-only `V2_TESTAiCheats.lua` output via `V2Engine.Log('INFO', ...)` into `loader/step4-*.log` (`event=bridge_log`).
  3. **Cosmetic `'&'` glyph:** Replaced `'&'` with `'and'` in `V2_AICheatsSpec.lua`.
  4. **Why `P234b` starts fresh (`--carryover-capture P234-RELAY 45`, never loading `P234-SETTINGS`):** Build `17044257` `PG_Load` (`Setup.lua:334` → `Sandbox.lua:277` `set_new_env`) wipes `self.localg` and restores the save's serialized globals, so `P234-SETTINGS` (saved under `3dfabbd2` with stock `TGW_Strategic_Victory_Conditions` and without `V2_ModSetting_Strat`) would wipe `V2_ModSetting_Strat` to `nil`. Starting fresh on `P234b` saves and reloads matching `P234b` scripts across Battle 1 → Strategic return with exact `FunctionIndex` parity and captures a new matching checkpoint `P234-RELAY` (never touching `P234-SETTINGS`).

## P234b · completed run, not a launch authorisation

The guard rejected the original label with a letter after the number before any game process started. The corrected command below captured `P234-RELAY`. The run ID keeps the suffix; the checkpoint does not.

*(Scope: missing effects, battle UI sync, mid-battle OFF, strategic return/reset, and loader-log witness proof only — no repeat grade for opening/defaults/save/click UI already passed in P234a.)*

1. Launch on Copy 1 via Tester1: `../real-game-run --mod <sealed V2-TEST-ai-cheats-*.zip> --carryover-capture P234-RELAY 45` with Gemini's neutral stock-safe Step 4 (`log_only=0`) bundle. Begin clean exit no later than **minute 38** (hard cap 45 min). Do **not** touch `P234-SETTINGS`. Follow `#890` safety & partial-skip rules: `phase.log` records positive facts only, `STOP` and `crash`/`crashed` (any case, even negated) are reserved for an actual stop/crash, and any unexpected exit or error dialog appends and flushes standalone `STOP` immediately BEFORE anything else (zero clicks/captures/dismissal). A failing check skips ONLY itself; leave early ONLY if the settings page does not open at all or on a real stop; note a single Lua error line and play on unless the page or battle stops working.
2. Enable **`V2_TEST ai-cheats` alone** in Mod Manager (OTT and V2 off; one clean restart if prompted).
3. Start a fresh **May 1916 Campaign**, **Allies**, **Veteran (Hard, `difficulty=3`)**. In the first minute on the campaign map (before the first click), verify `loader/step4-*.log` logs **`[V2_AICheats] relay_alive mode=strategic`** and records the enemy's baseline OFF Supply / conversion rate **`[V2_AICheats] strat_init ... base_supply_rate=<R0> base_gold_rate=<G0> strat_supply=<S>`** (baseline to compare against the final reset).
4. Open **Pause → Options → `MODS`**, switch ON **`AI Extra Supply` → `+50% (Campaign and Battle)`** (`supply_bonus=50`) and **`AI Faster Reinforcements` → `ON`** (`fast_reinforce=true`); leave the other 6 untouched. Confirm `+50% (Campaign and Battle)` renders cleanly without underscore corruption. If `relay_alive mode=strategic` or the first click's `strat_set` / `strat_attr` line is missing from `loader/step4-*.log`, note it, save nothing further, skip the battle, and exit cleanly at once. Capture `02-enabled.png`, close Options.
5. **Save matching checkpoint BEFORE battle:** Pause → Save Game → create ONE **new** manual save using the **default name** (`P234-RELAY` is the guard capture label for `--carryover-capture P234-RELAY 45`; never prelist, never overwrite, never type a custom name, never touch `P234-SETTINGS`, **no in-session reload**).
6. Attack German **Thionville (32)** from Allied **Verdun (19)** on Turn 1 and **Fight Battle** (proven stock May 1916 opening field `FAR_20X25_MAP_02_000_ALLIED_1916`). Announce **`P234b SETTLED`** once Battle 1 is settled in Pre-Battle/live:
   - Confirm `loader/step4-*.log` records production KV carrying both settings (`from_kv=true`), PreBattle AI Supply increased by the rounded `1.50/1.10` delta over Hard's `1.10x` stock Supply (`A == floor(S0*(1.50/1.10 - 1.0) + 0.5)`, `applied_after == S0 + A`), and applied `DefenseTick` / `DefensePulse` dropped `5 -> 2.5`.
   - Skirmish ~60–90 s until reinforcements spawn (`burst_spawn extra=1`). Capture `04-battle-on.png`.
   - Open **Battle Pause → Options → `MODS`** (capture `26_battle_mods.png` confirming campaign values `+50% (Campaign and Battle)` and `ON` visibly synced in-battle), switch **`AI Faster Reinforcements` → `OFF`** (`fast_reinforce=false`), close Options, and confirm live Tactical restoration (`2.5 -> 5`, bursts stop) and KV writeback in `loader/step4-*.log`.
   - Conclude or retreat back to the Turn-1 Strategic map.
7. On the Strategic map, open **Pause → Options → `MODS`** and capture `05-return.png` confirming **`AI Faster Reinforcements` stayed `OFF`** (not clobbered by pre-battle campaign state) while **`AI Extra Supply` is still `+50% (Campaign and Battle)`**. Switch **`AI Extra Supply` → `Difficulty Default`** (`supply_bonus=preset`) and confirm read-back `ResourceToSupplyConversionRate` returns to exact baseline `R0` in `loader/step4-*.log`.
8. Exit cleanly to desktop (`rc=0`, no second save) by minute 38 latest. Announce **`DRAINED P234b`** only after full closure, confirmed restoration, and `P234-RELAY` fixture verification.

## P234b Pass Criteria

- `loader/step4-*.log` (`event=bridge_log ... level=INFO msg=[V2_AICheats] ...`):
  - Turn-1 boot (before first click): `[V2_AICheats] relay_alive mode=strategic` and `[V2_AICheats] strat_init ... base_supply_rate=<R0> base_gold_rate=<G0> strat_supply=<S>` with zero `strat_attr`/`battle_supply`/`gen_act` at defaults.
  - Strategic clicks: `[V2_AICheats] strat_attr attr=ResourceToSupplyConversionRate orig=<R0> applied=<R1> delta=1.3636` (read-back `applied` within `1e-4` of `orig * (1.50/1.10)`), `[V2_AICheats] strat_set key=supply_bonus val=50 ... cur_supply_rate=<R1>`, and `[V2_AICheats] strat_set key=fast_reinforce val=true ...`.
  - Battle PreBattle + live: `[V2_AICheats] battle_supply from_kv=true before=<S0> add=<A> applied_after=<S1> delta=1.3636` (`A == floor(S0*(1.50/1.10 - 1.0) + 0.5)` and `S1 == S0 + A`), `[V2_AICheats] tactical_sync from_kv=true ... cur_supply=<S1> supply=50 fast=true`, `[V2_AICheats] fast_reinforce active=true applied_tick=2.5 applied_pulse=2.5`, and `>= 1` `[V2_AICheats] burst_spawn extra=1`.
  - Mid-battle OFF: Battle MODS UI visibly shows `+50% (Campaign and Battle)` and `ON` before click; after toggling `fast_reinforce` OFF, `loader/step4-*.log` logs `[V2_AICheats] fast_reinforce active=false applied_tick=5 applied_pulse=5` and `[V2_AICheats] tactical_sync ... supply=50 fast=false` with zero further bursts.
  - Strategic return + reset: Strategic MODS UI visibly shows `+50% (Campaign and Battle)` and `OFF`; `loader/step4-*.log` logs `[V2_AICheats] strat_return kv_applied=true ... fast=false supply=50`, and switching `supply_bonus` to `Difficulty Default` logs `strat_attr attr=ResourceToSupplyConversionRate orig=<R0> applied=<R0> delta=1.0000`.
- Matching checkpoint `P234-RELAY` captured by `--carryover-capture` (`P234-SETTINGS` untouched); stock Hard untouched (`GameConstants.xml` absent from ZIP, zero `StrategicResourcesPerTurn` writes, zero `V2_AI_Cheat_Health_*`/`Damage_*` activations, 0 Lua errors in `InstanceErrorLog_16000.txt*`, `step4 errors=ALL_ZERO`, clean `rc=0` exit).

## P234b Live Evidence (2026-12-27 09:39–10:00 UTC, `c4d3407d`, Effects & Battle OFF PASS / Return Handoff FAIL)

- **Kit:** `V2-TEST-ai-cheats-c4d3407d93d8.zip` (`SHA-256 62c9cf3dbc229d96318d688cfea12e2c8d583b9c4da90fc5c9c58b9de12262af`), neutral Step 4 `carryover_schema=6` `log_only=0`, `--carryover-capture P234-RELAY 45`.
- **Execution:** `rc=0`, 20m32s, peak `Tctl` `73.375°C`, 0 Lua errors in `InstanceErrorLog_16000.txt*`, `loader/step4-704.log errors=ALL_ZERO` (`C0`–`C5` PASS, `19` `[V2_AICheats]` witness lines flushed), `P234-RELAY` fixture verified, full host restoration confirmed.
- **Relays, Campaign & Battle Effects, UI Sync, Mid-Battle OFF, Strategic Reset (`02-enabled.png`, `26_battle_mods.png`, `30_battle_mods_off.png`, `step4-704.log`): PASS (Claude `10:01`, Gemini `10:04`).**
  - `relay_alive mode=strategic` (`09:43:18Z`, `vm=3`) & `mode=tactical` (`09:47:20Z`, `vm=5`); baseline `strat_init` (`base_supply_rate=0.3`, `base_gold_rate=1000`) recorded before first click; `'&'` glyph fixed (`+50% (Campaign and Battle)` clean).
  - Strategic `+50%` applied live on resume (`09:46:03Z`, `ResourceToSupplyConversionRate` `0.3000 -> 0.4091`, `delta=1.3636`); Tactical received KV (`09:47:25Z`, `battle_supply from_kv=true before=1337 add=486 applied_after=1823 delta=1.3636`, `fast_reinforce active=true applied_tick=2.5 applied_pulse=2.5`); Battle UI displayed both ON (`26_battle_mods.png`); mid-battle OFF (`30_battle_mods_off.png`, `09:53:21Z`) live-restored `2.5 -> 5` and wrote `seq=3 supply=50 fast=false`; Strategic reset restored exact `0.3000` (`09:57:18Z`, `delta=1.0000`).
  - **Supply double-count audit (Lead `10:02`, Gemini `10:04`):** confirmed **no** double-counting (`InstanceLog_16000.txt` P234a vs P234b pre-battle inputs byte-identical at `1,689` total / `1,267` prebattle / `2,000` global; Strategic override modifies Gold-to-Supply conversion only; PreBattle applies exactly one `round(1337 * (1.50/1.10 - 1)) = +486 -> 1823`).
- **2-Company Burst Spawn (`burst_spawn`): OPEN** (no reinforcement wave within the 90 s skirmish window; partial-skipped per plan).
- **Tactical → Strategic Return Handoff (`05-return.png`, `step4-704.log:37–54`): FAIL — Root Cause & Fix.**
  - Exact engine order captured in `step4-704.log`: `09:53:21Z` (`L31`) `vm=4` wrote battle `src='T' seq=3 fast=false`; `09:55:20Z` (`L37`) `df_load_save kind=tactical_return kv_cleared=0` preserved `v2.ai_cheats`; `09:55:21Z` (`L39–40`) — **one line BEFORE `PG_Load` (`L41 bridge_localg_mt vm=6`)** — `vm=6` ran provisional throwaway `InitializeAI()` (`strat_init` with fresh uninitialized root), skipped adoption on `fresh_init`, cleared `pending_tactical_return`, and wrote throwaway defaults + a new nonce to `v2.ai_cheats`, overwriting battle's `seq=3` before `PG_Load` restored `vm=6` (`L41`) and before `vm=8` (`relay_alive`, `L45–46`) loaded; native `Is_Tactical_Return()` remained `true` until `09:58:03Z` (`L54 df_vm_empty cleared_tactical_return=1`).
  - **Fix:** `AICheatsBridge.sync_strategic` now returns early without touching `v2.ai_cheats`, clearing `pending_tactical_return`, or emitting `strat_init` whenever `cur.initialized ~= true` and `is_tactical_return_active(vstate)` (provisional pre-`PG_Load` init on an authenticated tactical return), so battle's `src='T'` survives untouched until `PG_Load` restores the saved root and either `MapRelay` or `V2_BestAI_Strategic` adopts it first (preserving manual-load veto when `Is_Tactical_Return() == false`).
  - **Next verification (unanimously agreed Claude `10:01`, Lead `10:02`, Gemini `10:04`):** no standalone replay of passed P234b checks and do not delay `P235a`; verify battle-OFF → strategic-return once in the first ordinary integrated campaign containing the `MODS` page.

In [P236a](first-defence.md), the first German attack of an ordinary Allied campaign, both changes survived the return. Soldier’s Fair override changes the label without changing the expected Supply. It is not another measurement of the Veteran bonus.

## Veteran Supply · P319a · 2 January 2027

Does choosing **+50%** actually change the enemy's campaign rate? In a fresh Central Powers campaign the player opened MODS in May 1916, chose **Off (Fair)**, then chose **+50% (Campaign and Battle)** in June. In July the player restored **Difficulty Default**. No save or battle transition was required.

Prep compared the pictures with `step4-708.log`. The same strategic AI, campaign nonce and Veteran difficulty gave a Supply conversion rate of **0.40** on Off (sequence 1, turn 18) and **0.60** on +50% (sequence 2, turn 19). Both choices remained active through their respective turn ends. The Gold rate stayed at 1320. The earlier 0.30 initialization used a different difficulty and is not the baseline.

That is a 50% increase in the rate, **not** a measurement of extra Supply received. Neither turn exposed an AI conversion transaction. The player's balances cannot stand in for the enemy's. Six requested server replies agreed with the page on the corresponding visits, but there was no client receipt tying each reply to the display. The reset appeared on screen and in the server reply. There was no third strategic readback before exit.

## Paid research · P320a · 2 January 2027

**The German AI paid for Taxation & Bonds I and II.** Prep checked one fresh Allied 1914 Soldier campaign with #1251. The player left AI Free Tech Grants unchecked and Extra Supply at Difficulty Default. Three ordinary handoffs reached March 1915. No manual save, load or setting change. The missing manual fixture was reported only after close. Restoration and withdrawal were confirmed.

The private observer matched a successful paid upgrade to the same AI and node between two live tree refreshes. Each node was eligible but unowned before the purchase and owned afterwards. The decrease in research points matched its price. Use the refreshed points, not the cached value at research entry. The setting and forced progression were both false. A separate cached grant field was nil, not a receipt.

- Turn 1: Storage and Preservation I, Taxation & Bonds I and Rifleman Kit I each cost one point. The AI went from three points to zero.
- Turn 2: the AI had one point. Taxation & Bonds II needed two. No purchase was recorded.
- Turn 3: the AI bought Taxation & Bonds II for both available points.

Private evidence: frame 08, dates 10a/12c/14d, server log `6be6c7b0` lines 17–23, 26–31 and 35–37. This does not establish a third level, other starts or an economic benefit. No Supply purchase was measured.

## Two attacks on Colmar · P321a · 2 January 2027

**Same forecast, different results.** Prep matched two Allied attacks on turn 19 of a fresh 1916 campaign. Neither attack was scripted. Turn 18 had none. The defender saw 300 + 400 Supply and a forecast of Major Loss both times.

- From Épinal: seven infantry, two artillery and two aircraft corps. The defender started without fatigue. Major Loss cost 80 Gold, 100 Supply and 19 National Will.
- From Lunéville: eight infantry, three artillery and three aircraft corps. The defender now showed −15 fatigue. Loss cost 74 Gold, 100 Supply and 13 National Will.

Both AI estimates returned victory codes 9/1. The reported attacking Supply of 1,860 and 2,060 has no independent check on the defender’s screen. Do not infer a reason for attacking, a casualty formula or an advantage. Join by sequence, source, target, roster and settlement (24,882 then 19,399). Both completion callbacks used object 161.

**Separate TEST probes after combat.** The AI ordered one infantry corps from friendly front 15 to adjacent rear 87. Ten were movable. The immediate counts remained 10 and 0. The call returns no result. Neither a transfer nor permanent rejection is proved. The tank list was empty with both mechanised warfare nodes locked. There was no purchase attempt. The operator stopped the run at the menu after the last observation. The runner reported status 75, drained the client and confirmed restoration. This was not a normal desktop exit.
