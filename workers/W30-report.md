# W30 · 16 Dec · w/W30 · offline only
- In-game proof: none. No game, editor, observer, active runtime, CI, skirmish or daily changes. Do not activate.
- Frozen [design and source locators](../docs/designs/orders.md) efc006e; [Stage 5 prompts](../docs/egm/goldfish/orders/) 6a20fd6 (zoom_out + inventive_catalyst) routed by lead. No verdict assumed.
- a2043a7: `mod/Data/luaversions/current/lua/V2/Mechanics/{orders.lua,ordersData.lua,README.md}` and `tools/lua/orders.lua`. Disabled, one root per battle; synthetic start/watch/end/gap only.
- [Commands, histories and blockers](../docs/tests/orders.md), private `work/w30.log`: Lua 5.1.5, 196 roots / 1,424 dispatches / 16 seed branches, 0.061 s; separate `tools/check` 6.140 s.
- Seeds 301/302 trade a final home for continuity. 303: ignore the challenge and still hold both. 304: ordinary play dominates. No measured preference, AI balance or reliable way to distinguish these in play.
- Missing ordered origin, two feasible visible options, complete live ownership history, distinct natural expiry and a safe HUD. No credited reload. Cut if those or a real replay reversal cannot be shown.
- Lead: keep draft fixed through independent EGM; only after exact-tip APPROVE and green check, `/home/tali/Tali/AI/GreatWar/pr-merge w/W30` for the offline package only.
