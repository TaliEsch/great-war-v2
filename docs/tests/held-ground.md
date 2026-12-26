# Held Ground TEST Kit (Verdun `19:2` — Bois des Caures)

Isolated `TEST ONLY` campaign probe built verbatim over the integrated player build (`player_front.assemble`) to verify **Held Ground** persistent flag carry-over, area rules, forward cap, 180 s forward spawn lockout, and selectable 4-unit tooltip in-game without altering any player adapter.

## What Is Modified (TEST Kit Only)

- Adds `Data/luaversions/current/lua/MapScripts/V2_TESTHeldGround.lua` and binds **only** `V2_VERDUN_D1_BOIS_DES_CAURES_1916` in `Data/XML/V2_CampaignFields.xml`.
- `V2_TESTHeldGround.lua` loads the unmodified player `MapScripts/V2_MarchOrders.lua` first and acts **only** on Battle 1 of Verdun `19:2` (`V2_VERDUN_D1_BOIS_DES_CAURES_1916`, fresh non-load Central Powers 1916 attack on `region == 19`) when **no** authenticated `df.hg.19.2` closing packet exists yet (never reads border `battle_count`):
  1. Shortens Battle 1 `MainObjective.main_timer_count` from `1800` to `45` s during `GAME_PHASE_TACTICAL_PRE_BATTLE`.
  2. At `GAME_PHASE_TACTICAL_BATTLE`, schedules a one-shot stock timer (`Create_Timer` + `Start_Timer`, `41` s delay — **4 s of live positive stock battle time remaining** before natural `00:00` closing, zero force after close). Once `V2_MarchOrders`'s `armed()` confirms `On_Before_Cache_Tactical` is armed, flips `CAPTURE_POINT_ALLIED_01_000` to `F2` (German human) and `CAPTURE_POINT_GERMAN_01_000` to `F1` (Allied AI), leaving both HQs intact so Battle 1 ends as a 3–3 stalemate at natural timer expiry (0 stars lost, keeping Verdun at `19:2` with both flags surviving). Any Battle-1 refusal logs `HG TEST stop reason=<name> need=<what> got=<what>`.
- On **Battle 2** (whenever `df.hg.19.2` exists — whether same border or a differing approach such as Metz→Verdun) or any reload, `V2_TESTHeldGround.lua` takes **zero actions** — unmodified player `V2_MarchOrders` + `V2_HeldGround` runs cleanly.

## Run Procedure (Guarded Runner + Step 4 DLL, `log_only=0`)

1. Start a fresh **Central Powers 1916** campaign (Trainee/Normal, no OTT), attack **Verdun** (`19`, 3/4 stars → `19:2` `V2_VERDUN_D1_BOIS_DES_CAURES_1916`) from **Thionville (`32`)**, enter Battle 1, **wait at least 12 seconds in Pre-Battle** so `V2_FirstField` completes its 10-tick opening survey and arms `On_Before_Cache_Tactical`, then press Begin and let the 45 s timer expire naturally into a 3–3 draw.
2. Back on the Strategic map, verify `step4` logged `HG store 19:2 count=2` (both `A1=F2` and `G1=F1` survived) and create/verify one new manual save (`P233-B-HG-VERDUN`) before Battle 2. Name it in the plan and GO but do not prelist it; the runner registers the save after sealing it. **If `count < 2` (missing `A1`), exit immediately via the normal guarded route without entering Battle 2 (no board wait).**
3. Attack **Verdun** again in the **same May 1916 turn from Metz (`20`)** (Battle 2 on `19:2`, differing border `battle_count=0`, no End Turn needed):
   - **Upfront incomplete-setup exit:** if Battle 2 Pre-Battle shows a `00:45` timer or misses `HG match` / `HG restore`, **exit immediately via the normal guarded route without clicking Begin (no board wait)** so the runner seals the manual save and restores cleanly.
   - **Pre-Battle tooltip & area checks:** click/hover the `Held Ground Forward Position` marker (`V2_HeldGround_SpawnNotice`) at the carried `A1` flank spawn point and screenshot the tooltip; attempt to build a new trench inside `A1`'s 2200u circle (blocked/removed); deploy 5 German infantry companies (or 4 infantry + 1 tank) in the carried `A1` sector to trigger zero-loss forward cap relocation; optionally deploy 1 German unit inside the enemy-held `G1` sector to verify `reason=enemy_area`.
   - **Live Battle checks:** start Battle 2 (`GAME_PHASE_TACTICAL_BATTLE`), confirm Pre-Battle markers clear before combat, and play until the 180 s (3:00) flank spawn lockout expires (`reason=timer elapsed=180`) or unlocks early if recaptured (`reason=recapture`, proving live `VictoryCPCheck` + `V2_HeldGround` `ObjectCaptureEvent` coexistence). Immediately after the unlock log + one confirmation frame (and at the latest at minute 38 of 45), leave Battle 2 via the in-game menu and exit cleanly the normal way so the runner seals `P233-B-HG-VERDUN` and restores cleanly.

## Objective Pass Criteria

1. **All canonical `HG ...` receipts in `step4-*.log` (`V2Engine.Log`, matching `held_ground.lua`):**
   - `HG record 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F2 hq_fell=false` (and `cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 hq_fell=false` on Battle 1 close)
   - `HG store 19:2 count=2 ticket=...` (on Battle 1 → Strategic return)
   - `HG match 19:2 prev=... saved_prev=0 count=2` (on Battle 2 open, logging both native and saved counts)
   - `HG restore 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F2 score_zeroed=true` (and `cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 score_zeroed=true` on Battle 2 open)
   - `HG spawn lock cp=CAPTURE_POINT_ALLIED_01_000 magnets=1 dur=180` (and `cp=CAPTURE_POINT_GERMAN_01_000 magnets=1 dur=180`)
   - `HG cap relocate unit=... type=... reason=... count=...` (`reason=cap`, `reason=tank`, and/or `reason=enemy_area`)
   - `HG spawn unlock cp=... reason=timer elapsed=180` (or `reason=recapture elapsed=...`)
2. **Area rules & tooltip:** `HG marker spawn kind=V2_HeldGround_SpawnNotice cp=... x=... y=...` and `HG marker spawn kind=V2_HeldGround_NoBuild_Zone cp=... x=... y=...` logged; Battle-2 Pre-Battle screenshot shows the selectable 4-infantry tooltip (`Held Ground Forward Position`); no-build zone blocks/removes illegal new trenches (`HG nobuild remove id=... type=... cp=...` if placed past rollout) without deleting carried works.
3. **Hygiene & coexistence:** `0` Lua errors in `Mod_Log_16000.txt` and `runner.log`, zero `HG TEST stop ...` lines, live `VictoryCPCheck` + `ObjectCaptureEvent` coexistence without error, and `dllcheck.py --step 4 --expected-log-only 0` `VERDICT: PASS` (`ALL_ZERO`).

## P233a Evidence Record (26 Dec 2026 — `FAIL`, Mod Defect Found)

- **Kit:** `V2-TEST-held-ground-2541c34bbd73.zip` (`sha256 5140c30556aef859266b84cb5064f370e1a85e66a793e7b4eb14364d790b8a1c`, `0.22` `2541c34b`), Step 4 `log_only=0` (`30 ANY` rows), Copy 1 solo (`play-evidence/P233a/`).
- **Independent Verdict (Gemini):** `FAIL` (`UNCLEAN_EXIT` `rc=75` after operator silence while paused at Battle 2 Pre-Battle; `0` Lua/engine/loader errors, clean drain and restoration confirmed).
- **Root Causes Identified from `step4-708.log` + `b1_live_25s.png`:**
  1. **Mod defect (`held_ground.lua` `match_for_battle`):** Stock `battle_count` (`Get_Current_Front_Battle_Count`) is tracked per border-front `obj_id`, not per defending region (`Thionville 32 -> Verdun 19` used `obj_id=6302 battle_count=0`; May reattack `Metz 20 -> Verdun 19` used `obj_id=29286 battle_count=0`). Checking `field.previous == record.previous + 1` refused a valid closing record on `19:2`, violating `OWNER-DECISIONS.md` (24 Dec 13:35). Fixed by matching `(region, depth, instance)` + signed closing packet + custody/HQ while logging both counts (`HG match`) and permanently clearing other depths of a region whenever stars change.
  2. **TEST kit Battle-1 detector & flip timing (`V2_TESTHeldGround.lua`):** Checking `battle_count == 0` re-armed Battle 1 on the Metz approach (`df.hg.19.2` was already set in KV); flipping `A1 -> F2` at `00:45` let the adjacent French garrison recapture `A` within 7 s (`CONTROL POINT A Lost: -800` at `00:38`, leaving `HG store 19:2 count=1`). Fixed by detecting Battle 1 solely from absent `df.hg.19.2` (never reading `battle_count`) and scheduling a live one-shot timer at `41` s (`4` s positive stock time remaining before `00:00`).

## Known Limit (Until Next Engine Wave)

- `V2_HeldGround.standing_resume` already implements and offline-tests saved-book retirement via optional `link.region_state(region)` (for auto-resolve win/loss, quiet star changes, and holder changes), but `link.region_state` is currently unwired because stock Strategic MapScript has no region-stars/holder getter and `V2Engine.Get_Region_State` is queued for the next engine wave. Until wired, a held flag can wrongly return if **only** auto-resolved battles or quiet months move the front away and back (or flip and restore the holder) with zero played battle in between. Played battles at any other depth permanently retire stale depths in the saved book, and a changed holder fails closed at tactical open (`HG skip ... reason=holder_mismatch`).
