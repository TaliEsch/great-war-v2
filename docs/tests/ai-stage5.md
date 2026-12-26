# Stage 5 Design-C Tactical Trench Siting Check (`--TEST ai-stage5`)

## Purpose
Verify the Stage 5 Design-C pre-battle trench siting engine (`trench_siting{,Data}.lua` + `V2_AI_TrenchSiting.lua`) in one guarded Skirmish pre-battle check (Copy 2 / Tester2, no saves, zero DLLs, zero forked stock files, stock difficulty presets) before hooking Design C into production `PreBattleManager`.

## Pass criteria
- Zero Lua errors across `InstanceErrorLog_16000.txt*`, `InstanceLog_16000.txt*`, and `Mod_Log_16000.txt*`.
- Paired `_ack` receipts in `Mod_Log_16000.txt*`:
  - `siting_init`, `siting_no_sup_ok` (all 4 free-Supply `Supplement` fields strictly `0`), `siting_done`.
  - **E1 (`siting_e1_zero_cost`):** refused `Request_Create_Structure` deducts **0 Supply** (zero `siting_e1_cost_fault`).
  - **E2 (`siting_e2_no_snap_ok` & `siting_accept_90_ok`):** `>= 90%` legal-spot acceptance with `0` unintended snaps (`<= 1u` XY delta, zero `siting_snap_fault`).
  - `siting_comm_ok`: at least 4 communication trenches placed (never 0 on any difficulty).
