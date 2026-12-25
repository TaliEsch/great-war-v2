# Bomber Anti-Structure Spread Test (`--TEST bombers`)

Isolated Skirmish check for the recommended bomber accuracy nerf
(`VolleySpreadRandomOffset 900`, `VolleySpreadRandomDice 3` on both
`Bomber_Anti_Structure_Attack_Ability` and `German_Bomber_Anti_Structure_Attack_Ability`).

## Build
On clean reviewed master: `python3 -B -m tools.finish --TEST bombers`.

## Play (Skirmish only — NO campaign, NO saves)
1. Enable **V2_TEST bombers** alone in Mod Manager and restart once; verify sole Loaded.
2. Start a Skirmish battle with bombing runs available (`Arty/Air` or `Late War`) and target an
   isolated enemy MG spur or artillery emplacement with **1 Bombing Run** (no AA/fighters nearby).
3. Observe craters through the sortie (~6–8 bombs), then exit cleanly.

## Pass Criteria (`Mod_Log_Client0.txt`, `InstanceErrorLog_16000.txt`, `InstanceLog_Damage_16000.txt*`)
- `V2_Bombers.xml` loaded cleanly with `0` XML/schema errors.
- On-screen craters visibly scatter around the target AND `Amount: 200.000000 ... Damage_Explosive`
  hits logged on the target (by owner across all `InstanceLog_Damage_16000.txt*`) are strictly fewer
  than bombs dropped (>= 2 clean misses).
