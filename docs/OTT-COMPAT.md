# The Great War V2 — Over the Top Compatibility Branch (`w/ott-compat`)

This long-lived branch builds a compatibility edition of The Great War V2 designed to run alongside **Over the Top** (Steam Workshop ID `2993435986`). It is never merged into `master`; keep it current by merging `origin/master` into `w/ott-compat`.

No files, code, or data from Over the Top are copied into this repository or archive.

## Required In-Game Load Order

1. Subscribe to **Over the Top** (`2993435986`) and **The Great War V2 (Over the Top Compat)**.
2. Open the in-game **Mod Manager**, tick both mods, and place **The Great War V2 (Over the Top Compat)** **ABOVE** **OvertheTop** (top-to-bottom priority).
3. Restart the game when prompted so both mods load cleanly.

At tactical and strategic AI start-up, `V2_OTT_Compat.lua` logs either `V2-OTT ok [...]` or a `V2-OTT warning [...]` if Over the Top is missing or loaded in the wrong order.

## Overlap Resolution ("AI: ours; balance: theirs")

| Area | Winner | Notes |
|---|---|---|
| `Data/XML/ModConfig.xml` | **Both** | Additive in this engine; all `V2_*.xml` and `OTT_*.xml` names are disjoint. |
| AI entry (`AIDefaultPersonalities.xml`, `V2_BestAI_Tactical.lua`, `V2_BestAI_Strategic.lua`) | **Ours** | Our AI wraps stock `TGWAI`/`TGWStrategicAI` and reads OTT's installed `AI.ModCompanyData` at runtime via normal `pcall(require)` so `COMPANY_Weapons_*` register natively. |
| `MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua` | **Theirs** | Never copied or replaced. `bread.lua`/`breadData.lua` accepts `OTT_CAMPAIGN_INTRO` so Bread for Amiens still triggers. |
| `EVENT_OBJ_F1_200`, `EVENT_OBJ_F2_201` (`V2_Trials.xml` vs `OTT_Events_Objective.xml`) | **Ours** | V2 Field Trials (2 built companies, +1 TechPoint); OTT's other 34 tech-point events remain untouched. |
| `StartingAIPopulation` (`V2_OTT_FairPop.xml` vs `OTT_Factions.xml`) | **Configurable** | Isolated in `mod/Data/XML/V2_OTT_FairPop.xml` (`INCLUDE_FAIR_POP` in `tools/twwf/ott_compat.py` + `EXPECTED_AI_POP` in `V2_OTT_Compat.lua`). Default equalizes AI to 32 while keeping OTT's `MaxPopulationCap=40` and `StartingHumanPopulation=32`. |
| OTT combat & balance XMLs (weapons companies, raiders, grenadiers, rifle ranges, damage, trench cover/prices, gas/barrage, fatigue, corps) | **Theirs** | Zero overlap; applies untouched. |

## Build (Offline)

```bash
python3 -B -m tools.daily --ott
```

## Upload-Time Workshop Dependency Steps (Owner Only)

The game's `TheGreatWar_Mod.xml` and `ModConfig.xml` have no mod-dependency schema tag. When Tali publishes this branch to Steam Workshop:

1. Build the archive from a clean `w/ott-compat` commit using `python3 -B -m tools.daily --ott`.
2. Upload the unpacked `V2/` directory through the game's Workshop uploader as a separate Workshop item (not overwriting the standalone V2 item).
3. On the Steam Workshop item page, open **Add/Remove Required Items** and add **`2993435986`** (**Over the Top**).
4. Include this notice at the top of the Workshop description:
   > Requires **Over the Top** (`2993435986`). In the in-game Mod Manager, tick both mods and place **The Great War V2 (Over the Top Compat)** **ABOVE** **OvertheTop**.
