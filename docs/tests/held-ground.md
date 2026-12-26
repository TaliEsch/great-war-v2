# Held Ground TEST Kit (Verdun `19:2` — Bois des Caures)

Isolated `TEST ONLY` campaign probe built verbatim over the integrated player build (`player_front.assemble`) to verify **Held Ground** persistent flag carry-over, area rules, forward cap, 180 s forward spawn lockout, and selectable 4-unit tooltip in-game without altering any player adapter.

## What Is Modified (TEST Kit Only)

- Adds `Data/luaversions/current/lua/MapScripts/V2_TESTHeldGround.lua` and binds **only** `V2_VERDUN_D1_BOIS_DES_CAURES_1916` in `Data/XML/V2_CampaignFields.xml`.
- `V2_TESTHeldGround.lua` loads the unmodified player `MapScripts/V2_MarchOrders.lua` first and acts **only** on Battle 1 (`previous == 0`, fresh non-load Central Powers 1916 attack on Verdun `region == 19`, `V2_VERDUN_D1_BOIS_DES_CAURES_1916`):
  1. Shortens Battle 1 `MainObjective.main_timer_count` from `1800` to `45` s during `GAME_PHASE_TACTICAL_PRE_BATTLE`.
  2. At `GAME_PHASE_TACTICAL_BATTLE`, flips `CAPTURE_POINT_ALLIED_01_000` to `F2` (German human) and `CAPTURE_POINT_GERMAN_01_000` to `F1` (Allied AI), leaving both HQs intact so Battle 1 ends as a 3–3 stalemate at timer expiry (0 stars lost, keeping Verdun at `19:2`).
- On **Battle 2 (`previous == 1`)** or any reload, `V2_TESTHeldGround.lua` takes **zero actions** — unmodified player `V2_MarchOrders` + `V2_HeldGround` runs cleanly.

## Run Procedure (Guarded Runner + Step 4 DLL, `log_only=0`)

1. Start a fresh **Central Powers 1916** campaign (Trainee/Normal, no OTT), attack **Verdun** (`19`, 3/4 stars → `19:2` `V2_VERDUN_D1_BOIS_DES_CAURES_1916`), enter Battle 1, press Begin, and let the 45 s timer expire naturally into a 3–3 draw.
2. Back on the Strategic map, create a named manual save (e.g. `P233-HG-VERDUN`) before Battle 2.
3. Attack **Verdun** again (Battle 2, `previous == 1` on `19:2`):
   - **Pre-Battle tooltip & area checks:** click/hover the `Held Ground Forward Position` marker (`V2_HeldGround_SpawnNotice`) at the carried `A1` flank spawn point and screenshot the tooltip; attempt to build a new trench inside `A1`'s 2200u circle (blocked/removed); deploy 5 German infantry companies (or 4 infantry + 1 tank) in the carried `A1` sector to trigger zero-loss forward cap relocation; optionally deploy 1 German unit inside the enemy-held `G1` sector to verify `reason=enemy_area`.
   - **Live Battle checks:** start Battle 2 (`GAME_PHASE_TACTICAL_BATTLE`), confirm Pre-Battle markers clear before combat, and play at least 180 s (3:00) so the flank spawn lockout expires (`reason=timer elapsed=180`) or unlocks early if recaptured (`reason=recapture`, proving live `VictoryCPCheck` + `V2_HeldGround` `ObjectCaptureEvent` coexistence).

## Objective Pass Criteria

1. **All 6 canonical `HG ...` receipts in `step4-*.log` (`V2Engine.Log`):**
   - `HG store 19:2 count=2 ticket=...` (on Battle 1 → Strategic return)
   - `HG load 19:2 count=2 ...` (on Battle 2 open)
   - `HG apply 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F2 ...` and `cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 ...`
   - `HG spawn lock cp=CAPTURE_POINT_ALLIED_01_000 ... duration=180` (and `G1`)
   - `HG cap relocate ...` (5th infantry `reason=cap`, tank `reason=tank`, and/or `reason=enemy_area`)
   - `HG spawn unlock ... reason=timer elapsed=180` (or `reason=recapture`)
2. **Area rules & tooltip:** `HG marker spawn type=V2_HeldGround_SpawnNotice ...` + `type=V2_HeldGround_NoBuild_Zone ...` logged; Battle-2 Pre-Battle screenshot shows the selectable 4-infantry tooltip (`Held Ground Forward Position`); no-build zone blocks/removes illegal new trenches without deleting carried works.
3. **Hygiene & coexistence:** `0` Lua errors in `Mod_Log_16000.txt` and `runner.log`, live `VictoryCPCheck` + `ObjectCaptureEvent` coexistence without error, and `dllcheck.py --step 4 --expected-log-only 0` `VERDICT: PASS` (`ALL_ZERO`).
