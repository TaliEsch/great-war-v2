# The Great War V2 — Over the Top Compatibility Branch (`w/ott-compat`)

This long-lived branch builds a compatibility edition of The Great War V2 designed to run alongside **Over the Top** (Steam Workshop ID `2993435986`). It is never merged into `master`; keep it current by merging `origin/master` into `w/ott-compat` (normal merge commits, never rebase).

No files, code, or data from Over the Top are copied into this repository or archive.

## Required In-Game Load Order

1. Subscribe to **Over the Top** (`2993435986`) and **The Great War V2 (Over the Top Compat)**.
2. Open the in-game **Mod Manager**, tick both mods, and place **The Great War V2 (Over the Top Compat)** **ABOVE** **OvertheTop** (top-to-bottom priority).
3. Click **Confirm** and let the game restart so both mods show **Loaded**.

At tactical and strategic AI start-up, `V2_OTT_Compat.lua` checks the runtime data and emits `V2-OTT ok [...]` or `V2-OTT warning [...]` (note: retail `InstanceServer` does not route Lua `print()` into `InstanceLog_16000.txt`; `Mod_Log_16000.txt` confirms `V2_OTT_Compat.lua` and OTT's `ModCompanyData.lua` loaded).

## Overlap Resolution ("AI: ours; balance: theirs")

| Area | Winner | Notes |
|---|---|---|
| `Data/XML/ModConfig.xml` | **Both** | Additive in this engine; all `V2_*.xml` and `OTT_*.xml` names are disjoint. |
| AI entry (`AIDefaultPersonalities.xml`, `V2_BestAI_Tactical.lua`, `V2_BestAI_Strategic.lua`) | **Ours** | Our AI wraps stock `TGWAI`/`TGWStrategicAI`; the engine VFS resolves `AI.data.ModCompanyData` directly to OTT's installed `AI/ModCompanyData.lua` (with `V2_OTT_Compat` `pcall(require, 'AI.ModCompanyData')` fallback) so `COMPANY_Weapons_*` register natively. |
| `MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua` | **Theirs** | Never copied or replaced. `bread.lua`/`breadData.lua` accepts `OTT_CAMPAIGN_INTRO` so Bread for Amiens still triggers on May 1916 Allies. |
| `Data/Text/V2.csv`, `Data/Text/V2_OTT_TEXT.csv` vs OTT CSVs | **Both** | `V2.csv` and OTT's `MOD_OVERTHETOP_TEXT_00.CSV` both load cleanly. Upstream OTT's `OTT_CAMPAIGN_EVENTS.CSV` wraps its header row in extra quotes (`ENGLISH column header missing` in `Mod_Log_0.txt`), leaving `OTT_TITLE_CAMPAIGN_INTRO` and `OTT_OVERVIEW_CAMPAIGN_INTRO` undefined even when OvertheTop runs alone. On `w/ott-compat` only, `Data/Text/V2_OTT_TEXT.csv` (built from `mod/Data/Text/V2_OTT_Text.tsv`, UTF-16LE with `V2.csv` header format) supplies freshly written English wording for those two keys (never copying OTT's text). **Watch-out:** if Over the Top fixes its `OTT_CAMPAIGN_EVENTS.CSV` header in a future update, those two keys will exist in both files — check which one wins then. |
| `EVENT_OBJ_F1_200`, `EVENT_OBJ_F2_201` (`V2_Trials.xml` vs `OTT_Events_Objective.xml`) | **Ours** | V2 Field Trials (2 built companies, +1 TechPoint); OTT's other 34 tech-point events remain untouched. |
| `StartingAIPopulation` (`OTT_Factions.xml`: AI 42, Human 32, `MaxPopulationCap` 40) | **Theirs** | Owner ruling (26 Dec): keep Over the Top's 42/32/40 balance untouched. |
| OTT combat & balance XMLs (weapons companies, raiders, grenadiers, rifle ranges, damage, trench cover/prices, gas/barrage, fatigue, corps) | **Theirs** | Zero overlap; applies untouched. |

## Build (Offline)

- Full Deep Front + OTT-compat archive (requires baked Deep Front maps in `work/baked/`):
  ```bash
  python3 -B -m tools.daily --ott
  ```
- Standalone AI + native rules + Bread OTT-compat archive (no baked Deep Front maps required):
  ```bash
  python3 -B -m tools.daily --ott-lite
  ```

Both flags are archive-only (`--install` is refused).

## In-Game Verification (26 Dec)

- **`P231a` — Copy 2 Skirmish (`c7ffa238`, PASS):** Both `ModConfig.xml` sets loaded (`34` V2 + `89` OTT entries), `AIDefaultPersonalities.xml` + `V2_BestAI_Tactical.lua` + `V2_OTT_Compat.lua` loaded from `Mods/V2`, engine VFS resolved `AI/data/ModCompanyData.lua` directly to OTT `2993435986`, AI spawned and fielded 2 `COMPANY_WEAPONS_GERMAN` companies, `ServerPopulationTrackerClass` applied `32` human / `42` clamped to `40` AI before Skirmish's own preset reset to `30`, 0 Lua errors.
- **`P231b` — Copy 1 Allies May 1916 Campaign + Metz Battle (`fbb10083`, PASS):** `V2_BestAI_Strategic.lua`, `V2_BestAI_Tactical.lua` (including Stage 5 `V2_AI_TrenchSiting.lua`), `V2_OTT_Compat.lua`, and `V2_Bread.lua` loaded from `Mods/V2`; `FAR_STRATEGIC_EVENTS_FACTION_01.lua` and `ModCompanyData.lua` loaded from OTT `2993435986`; `OTT_CAMPAIGN_INTRO` was accepted by `V2_Bread` and `Bread for Amiens` (`EVENT_V2_AMIENS_BREAD`) popped and applied `Hire Local Carts` (`Gold 6,000 -> 5,600`); campaign battle `VERDUN >> METZ` kept `0/32` human HUD pop and `0/40` (`42` clamped) AI pop, AI fielded 3 `COMPANY_WEAPONS_GERMAN` companies, French Weapons Company appeared in the human build bar, 0 Lua errors; closing Mod Manager untick returned `OvertheTop` to `Not Loaded` with 0 OTT files loaded on restart. (`EVENT_OBJ_F1_200` Field Trials was not drawn by Turn 18 RNG; `V2_Trials.xml` loaded with 0 XML errors.)

## Upload-Time Workshop Dependency Steps (Owner Only — Do Not Run Automatically)

The game's `TheGreatWar_Mod.xml` and `ModConfig.xml` have no mod-dependency schema tag. When Tali is ready to publish this compatibility edition to Steam Workshop:

1. From a clean, `./tools/check`-passing `w/ott-compat` commit (with baked maps present in `work/baked/`), build the release archive:
   ```bash
   python3 -B -m tools.daily --ott
   ```
   (Or `python3 -B -m tools.daily --ott-lite` for the AI + native rules + Bread standalone edition without Deep Front maps.)
2. Verify the archive checksums (`SHA256SUMS` inside the ZIP) and unpack the `V2/` folder into a clean staging directory. Confirm zero `OTT_*` files and zero `ModCompanyData.lua` or `FAR_STRATEGIC_EVENTS_FACTION_01.lua` copies are present.
3. Open the game's built-in **Mod Manager / Workshop Uploader** and upload the unpacked `V2/` directory as a **new, separate Workshop item** titled `The Great War V2 (Over the Top Compat)` (never overwrite the standalone V2 Workshop item).
4. On the new Steam Workshop item's web page, open **Add/Remove Required Items**, search for or enter Workshop ID **`2993435986`** (**Over the Top**), and save.
5. Keep this notice at the top of the Workshop item description:
   > Requires **Over the Top** (`2993435986`). In the in-game Mod Manager, tick both mods and place **The Great War V2 (Over the Top Compat)** **ABOVE** **OvertheTop**.
