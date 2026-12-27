# AI Cheat Settings In-Game Check (`--TEST ai-cheats`, P234a)

Proves the AI Cheat Settings UI (`ModSettings`), shared two-VM KV handoff (`ModSettings/AICheatsKV.lua` + `ModSettings/AICheatsBridge.lua`), and enemy commander tactical/strategic effects in one guarded Copy 1 campaign launch (**Tester1 only**, **no Copy 2**, **no in-session reload**).

## Build the TEST kit

```bash
python3 -m tools.finish --TEST ai-cheats
```

The isolated archive (`V2-TEST-ai-cheats-<rev>.zip`) bundles:
- Shipped Mod Settings UI + `V2_AICheatsSpec`, `ModSettings/AICheatsBridge.lua`, pinned single-key `ModSettings/AICheatsKV.lua`, `V2/Mechanics/ai_cheats{,Data}.lua`, expanded `Data/XML/V2_AICheats.xml` (10 delta generators), and `V2_BestAI_{Strategic,Tactical}.lua`.
- Strictly passive read-only `AI/V2_TESTAiCheats.lua` witness logging applied read-back `[V2_AICheats]` lines (never wires KV, never touches `V2Engine`).
- **Zero `GameConstants.xml`** overrides, zero March/Held Ground edits, and zero changes to `player_front.py` or the 4 March adapter pins.

## Run Steps (Copy 1 Guarded Runner, One Launch, ~18 min Active / 25 min Cap)

1. Launch on Copy 1 via Tester1 with Step 4 (`log_only=0`) and `--capture P234-SETTINGS` (if configured; **no in-session reload**, **no prelist**). Begin clean exit no later than **T+18 min** (or immediately on any Lua error, thermal warning, or memory warning).
2. Enable `V2_TEST ai-cheats` alone in Mod Manager (one clean restart if prompted).
3. Start a fresh **May 1916 Campaign**, **Allies**, **Veteran (Hard, `difficulty=3`)**. Open **Pause → Options → `MODS`** and capture `01-defaults.png` confirming all 8 rows render cleanly and default to `Difficulty Default` / `Off`.
4. Switch ON **`AI Extra Supply` → `+50% (Campaign & Battle)`** (`supply_bonus=50`) and **`AI Faster Reinforcements` → `ON`** (`fast_reinforce=true`); leave the other 6 untouched. Capture `02-enabled.png`.
5. Attack an adjacent German sector and **Fight Battle**:
   - Confirm production KV carried both settings (`from_kv=true`), PreBattle AI Supply increased by the rounded `1.50/1.10` delta over Hard's `1.10x` stock Supply (`A == floor(S0*(1.50/1.10 - 1.0) + 0.5)`, `applied_after == S0 + A`), and applied `DefenseTick` / `DefensePulse` dropped `5 -> 2.5`.
   - Skirmish ~60–90 s until reinforcements spawn (`burst_spawn extra=1`). Capture `03-battle-on.png`.
   - Open **Battle Pause → Options → `MODS`** (confirming campaign values synced in-battle), switch **`AI Faster Reinforcements` → `OFF`** (`fast_reinforce=false`), close Options, and confirm live Tactical restoration (`2.5 -> 5`, bursts stop) and KV writeback.
   - Conclude or retreat back to the Turn-1 Strategic map.
6. On the Strategic map, open **Pause → Options → `MODS`** and capture `04-return.png` confirming **`AI Faster Reinforcements` stayed `OFF`** (not clobbered by pre-battle campaign state) while **`AI Extra Supply` is still `+50%`**. Switch **`AI Extra Supply` → `Difficulty Default`** (`supply_bonus=preset`) and confirm read-back `ResourceToSupplyConversionRate` returns to exact baseline `R0`.
7. Exit cleanly to desktop (`rc=0`) by T+18 min latest (with guarded `P234-SETTINGS` capture if enabled; reload checked by the next campaign run that loads a save).

## Pass Criteria

- `LogFile_0.txt` / `InstanceLog_16000.txt`: `[ModSettings] hooked UI_GameOptionsConsolidated`, `[ModSettings] open count=1 order=v2_ai_cheats`, `[ModSettings] srv register mod=v2_ai_cheats`, `[V2_AICheats] strat_init ...` with zero `strat_attr`/`battle_supply`/`gen_act` at defaults.
- `supply_bonus=50`: strategic read-back `applied` within `1e-4` of `orig * (1.50/1.10)`; battle PreBattle read-back `A == floor(S0*(1.50/1.10 - 1.0) + 0.5)` and `applied_after == S0 + A`.
- `fast_reinforce=true -> false`: battle read-back `applied_tick=2.5 applied_pulse=2.5`, ≥1 `burst_spawn extra=1`, mid-battle OFF restores `applied_tick=5 applied_pulse=5` with zero further bursts, Strategic return logs `strat_return kv_applied=true fast=false supply=50`, and `supply_bonus=preset` restores exact `orig`.
- Stock Hard untouched: `GameConstants.xml` absent from ZIP, zero `StrategicResourcesPerTurn` writes, zero `V2_AI_Cheat_Health_*`/`Damage_*` activations, zero Lua errors in `InstanceErrorLog_16000.txt*`, clean `rc=0` exit.
