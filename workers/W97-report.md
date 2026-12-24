# W97 · Return after a tie

Driver tip `9e1e2569` on `w/W97`. A fight replaces only that battlefield's marker; a tie elsewhere or an auto must not erase the line a player returns to.

- `local run = dofile('tools/lua/history_paths.lua')`; `run(step)` calls `step(saved, event) -> newSave, snapshot` (nil first save; never mutate a shared parent). After manual reload return both `snapshot[region] = {last=lastTacticalDepth, [depth]=marker, ...}`; absent values nil. Event: `region` 32/19, `depth` 1–3 (synthetic 19:1 needed), `side` attacking F1/F2, human `role` attacker/defender, `auto`, `marker` 1–6 for tactical only. No count gate or native recreation checks.
- 60 starts: both first attackers and human roles, fixed or alternating attackers on one region and alternating two regions with independent starting depths. All W/T/L and tactical/auto prefixes through six: `prefixes=3359160`, `steps=247560`, `auto=123780`. Outcomes selecting identical subsequent fields share calls; the final result only selects an unplayed next field. Includes 12321 and tie chains.
- `dofile('tools/lua/test_history_paths.lua')(run)` uses a reverse event log; faults drop last depth on auto, an earlier depth or the other region. Public harness: Lua 5.1 ~0.83s, LuaJIT ~0.40s. Driver only; real save adapter, gate and integrated review with lead. No standalone PR or game run.
