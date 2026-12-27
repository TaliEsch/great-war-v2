# AI Cheat Settings In-Game Check (`--TEST ai-cheats`, P234a)

Proves the AI Cheat Settings UI (`ModSettings`), shared two-VM KV handoff (`ModSettings/AICheatsKV.lua` + `ModSettings/AICheatsBridge.lua`), and enemy commander tactical/strategic effects in one guarded Copy 1 campaign launch (**Tester1 only**, **no Copy 2**, **no in-session reload**, **no `30 ANY` map overrides**).

## Build the TEST kit

```bash
python3 -m tools.finish --TEST ai-cheats
```

The isolated archive (`V2-TEST-ai-cheats-<rev>.zip`) bundles:
- Shipped Mod Settings UI + `V2_AICheatsSpec`, `ModSettings/AICheatsBridge.lua`, pinned single-key `ModSettings/AICheatsKV.lua`, `V2/Mechanics/ai_cheats{,Data}.lua`, expanded `Data/XML/V2_AICheats.xml` (10 delta generators), and `V2_BestAI_{Strategic,Tactical}.lua`.
- Strictly passive read-only `AI/V2_TESTAiCheats.lua` witness logging applied read-back `[V2_AICheats]` lines (never wires KV, never touches `V2Engine`).
- **Zero `GameConstants.xml`** overrides, zero V2 map fields (requires Gemini's **neutral stock-safe Step 4 table** with `log_only=0` for KV, never `30 ANY`), zero March/Held Ground edits, and zero changes to `player_front.py` or the 4 March adapter pins.

## Run Steps (Copy 1 Guarded Runner, One Launch, Leave by Minute 38 / 45 min Cap)

1. Launch on Copy 1 via Tester1: `../real-game-run --mod <sealed V2-TEST-ai-cheats-*.zip> --carryover-capture P234-SETTINGS 45` with Gemini's neutral stock-safe Step 4 (`log_only=0`) bundle. Begin clean exit no later than **minute 38** (hard cap 45 min). Follow `#890` safety & partial-skip rules: `phase.log` records positive facts only, `STOP` and `crash`/`crashed` (any case, even negated) are reserved for an actual stop/crash, and any unexpected exit or error dialog appends and flushes standalone `STOP` immediately BEFORE anything else (zero clicks/captures/dismissal). A failing check skips ONLY itself; leave early ONLY if the settings page does not open at all or on a real stop; note a single Lua error line and play on unless the page or battle stops working.
2. Enable **`V2_TEST ai-cheats` alone** in Mod Manager (OTT and V2 off; one clean restart if prompted).
3. Start a fresh **May 1916 Campaign**, **Allies**, **Veteran (Hard, `difficulty=3`)**. Note the enemy's baseline OFF Supply / conversion rate logged at Turn-1 boot (`strat_init ... base_supply_rate=<R0> base_gold_rate=<G0> strat_supply=<S>`) before touching any setting. Open **Pause → Options → `MODS`** and capture `01-defaults.png` confirming all 8 rows render cleanly and default to `Difficulty Default` / `Off`.
4. Switch ON **`AI Extra Supply` → `+50% (Campaign & Battle)`** (`supply_bonus=50`) and **`AI Faster Reinforcements` → `ON`** (`fast_reinforce=true`); leave the other 6 untouched. Capture `02-enabled.png`, close Options.
5. **Mandatory manual save BEFORE battle:** Pause → Save Game → create ONE **new** manual save using the **default name** (as in `P233d` — `P234-SETTINGS` is the guard capture label for `--carryover-capture P234-SETTINGS 45`; never prelist, never overwrite, never type a custom name, **no in-session reload**). Capture `03-save.png`.
6. Attack German **Thionville (32)** from Allied **Verdun (19)** on Turn 1 and **Fight Battle** (proven stock May 1916 opening field `FAR_20X25_MAP_02_000_ALLIED_1916`). Announce **`P234a SETTLED`** once Battle 1 is settled in Pre-Battle/live:
   - Confirm production KV carried both settings (`from_kv=true`), PreBattle AI Supply increased by the rounded `1.50/1.10` delta over Hard's `1.10x` stock Supply (`A == floor(S0*(1.50/1.10 - 1.0) + 0.5)`, `applied_after == S0 + A`), and applied `DefenseTick` / `DefensePulse` dropped `5 -> 2.5`.
   - Skirmish ~60–90 s until reinforcements spawn (`burst_spawn extra=1`). Capture `04-battle-on.png`.
   - Open **Battle Pause → Options → `MODS`** (confirming campaign values synced in-battle), switch **`AI Faster Reinforcements` → `OFF`** (`fast_reinforce=false`), close Options, and confirm live Tactical restoration (`2.5 -> 5`, bursts stop) and KV writeback.
   - Conclude or retreat back to the Turn-1 Strategic map.
7. On the Strategic map, open **Pause → Options → `MODS`** and capture `05-return.png` confirming **`AI Faster Reinforcements` stayed `OFF`** (not clobbered by pre-battle campaign state) while **`AI Extra Supply` is still `+50%`**. Switch **`AI Extra Supply` → `Difficulty Default`** (`supply_bonus=preset`) and confirm read-back `ResourceToSupplyConversionRate` returns to exact baseline `R0`.
8. Exit cleanly to desktop (`rc=0`, no second save) by minute 38 latest. Announce **`DRAINED P234a`** only after full closure, confirmed restoration, and `P234-SETTINGS` fixture verification.

## Pass Criteria

- `LogFile_0.txt` / `InstanceLog_16000.txt`: `[ModSettings] hooked UI_GameOptionsConsolidated`, `[ModSettings] open count=1 order=v2_ai_cheats`, `[ModSettings] srv register mod=v2_ai_cheats`, `[V2_AICheats] strat_init ... base_supply_rate=<R0> base_gold_rate=<G0> strat_supply=<S>` (recording baseline OFF Supply/rates before save/toggles) with zero `strat_attr`/`battle_supply`/`gen_act` at defaults.
- `supply_bonus=50`: strategic read-back `applied` within `1e-4` of `orig * (1.50/1.10)`; battle PreBattle read-back `A == floor(S0*(1.50/1.10 - 1.0) + 0.5)` and `applied_after == S0 + A`.
- `fast_reinforce=true -> false`: battle read-back `applied_tick=2.5 applied_pulse=2.5`, ≥1 `burst_spawn extra=1`, mid-battle OFF restores `applied_tick=5 applied_pulse=5` with zero further bursts, Strategic return logs `strat_return kv_applied=true ... fast=false supply=50`, and `supply_bonus=preset` restores exact `orig`.
- Manual save `P234-SETTINGS` captured by `--carryover-capture`; stock Hard untouched (`GameConstants.xml` absent from ZIP, zero `StrategicResourcesPerTurn` writes, zero `V2_AI_Cheat_Health_*`/`Damage_*` activations, 0 Lua errors in `InstanceErrorLog_16000.txt*`, `step4 errors=ALL_ZERO`, clean `rc=0` exit).
