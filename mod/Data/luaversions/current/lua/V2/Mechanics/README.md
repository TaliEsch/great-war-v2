# V2 rules · campaign and tactical reducers
## Interface
- [Commission](commission.lua) emits one local `region` intent on a single matching strategic build. The site and 105 valid towns come from the private checked entry. State stays empty; Core holds expiry.
- [Parapet](parapet.lua): round 0 `offer` then two `answer` signals on an unchanged quote. One turn or keep, no effect. Missing, mismatched or expired confirmation cannot authorize an order. [Entrench](entrench.lua) accepts one round-zero `new_ground` for opposed factions after displacement onto bare ground. Fixed 24 Supply, zero on refusal or repeat. Only the private adapter can pay.
- [Bread](bread.lua): round 18 only. Check intro then grant, each shown and closed. Only `ready` with unchanged opening can request the Amiens card. Phase 5 is terminal. No resource intents.
- [Carry](carry.lua): offline `carry_return` at round 0. One confirmed first Thionville report, 1–128 firing trenches. The advance and hold controls store Begin rows. Both variants of the [restart control](../../../../../../../docs/tests/restart.md) enable `stamps` to recreate two short headers for comparing both packets on load. They detect accidental changes, not save identity or a new process. `original` requires one intact, empty German Basic near X. `witness` matches its identity, checks closing HP (800, or exactly 401.5 for C4, C6 and Line) and translates the centre by −20,800 Y. `row` formats one work; `encode` and `decode` check the whole packet. `strip(opening, report, cfg, util)` returns paired works with translated Y and a destruction flag, in Begin order. Include F2 centres in `[5280,15520)` only. Require an exact one-to-one match across the whole field by ID, tier, pose and maximum HP. Missing is not destroyed. Validate identical fields on load. `line` requires three empty Basics, with only X wounded at settlement. `partial` requires no branches on a new centre or pair. `joints` checks dense numbered points and returns both reciprocal pairs and a separate outside list. `dug` checks one added French Basic. `held` derives the sole wounded site. `revisit` compares its exact pose and condition without matching IDs across battles. Only the [network control](../../../../../../../docs/tests/roster.md) adds `ends` to each row, up to 192 firing, communication and command works combined. Require both endpoints and a reciprocal edge for each contact. Keep local labels, never project command posts. No saved handles, placement or intents. See [C2](../../../../../../../docs/tests/carry.md).
- [Depth](depth.lua): fresh round-zero root per `depth_order`. One `opening` reading or a `return` with `before`, `settled`, `order` and continuous native history; same 19→32 owners and direction. Only two manual controls: Minor Loss or Great Victory still at 4/4 keeps the first ground; Great Victory with settled 4→3 still at 3 chooses the second. `false` closes an inconclusive order. No live binding or intents.
- [Offset](offset.lua): `offset_hold` (3:3 expiry) or `offset_sweep` (6:0 accepted surrender) decides once at round zero. Only a clear, isolated, empty F1 Basic 03 at the paid site, intact and facing north, qualifies. Store 0 or −1,600 only. No handles, engine calls or intents. Private settlement adapter only.
- [Salvage](salvage.lua): `salvage_sweep` at round 0 decides once. Six points after accepted surrender, none left to the defender. Only one empty, live, garrisonable south-facing German Basic near (3380,13220); no movement, turning or repair. No intent or handle in state; only the private adapter can request the transfer.
- [Block](block.lua): `block_allocate` at round 0, one paid German reserve, two owned `lanes`, guarded HQ, current `contacts` with optional earlier sightings by ID, lane `covered` flags and safe `vacancies`.
- [Relief](relief.lua): `relief_start` then `relief_tick` at round 0 with exact HQ `roster`, `breach` and optional verified survivor ID `outside`.
- Return `{id,version,events,valid,step}` and `<id>Data.lua`; `valid(state,cfg,round,util)` checks each load and step.
- `step(state,event,cfg)` receives private copies; returns next state and ordered intents. Example: `destroyed` with `source,dest,object_type,count`, then `round`; `ownership` uses `region`.
- `front_memoryData` provides exact pilot edges, thresholds, region order, effect name and `region_cause` accepted by Core.
- `crisesData` sets the single Allied calendar window, two object types and stock limits. Proposed `crises` inputs: `round` with human `side`, payload `{year,month,supply,resources,national_will}`; `event_result` and `completion` with `round,side,id,object_type,result` (completion adds `payload.start`).
  Output: zero or one `event` intent with exclusive expiry. No live adapter or registration.
- `preparationData` fixes Verdun ↔ Thionville terms. Synthetic `prep_offer`, `prep_payment`, `round`, `prep_attack`, `prep_settlement` need `round,id,side,source,dest` and fresh role/owners; `prep_cancel` or endpoint `ownership` interrupts. [Payloads](../../../../../../../docs/designs/preparation.md).
- `prep_choice` and `prep_discount` intents are fixture-only. No delivery in Core.
- Disabled `ordersData`: synthetic `orders_start`, `orders_watch`, `orders_end` at one fixed round. See [facts](../../../../../../../docs/designs/orders.md). Only the fixture records `orders_row` intents.
## Invariants
- Block: fresh battle. Two closing contacts on one approach, no nearer breach. Rank the point-to-HQ corridor by projected seconds in hand, lower trench ID breaks ties. Lock one selection.
- Relief: start with one company, lock its partner on overlap, then require the partner alone and first alive outside on five successive samples by second 90. No retry or claim between samples.
- `built`, `destroyed` and `captured` are distinct. Only destruction qualifies; `front_memoryData.receipt` permits diagnostic UI.
- Maximum count per direction, kind and type within a round, not the sum of callbacks.
- Ownership churn excludes all incident reports for the round. Never infer a new owner.
- No skipped-round effect or second regional intent per destination. No inferred impacts/positions or persistence changes. IDs are candidates until matched to real signals. See `docs/designs/front_memory.md`.
- Crises: reject invalid dates from the first observation (positive integer year, integer month 1–12).
- Crises: `national_will` is optional except for the relief payment: require a fresh integer 1–994 for the +5 branch.
- Crises: require September observation, October eligibility and exact start receipt then success before November consideration. Recheck all required balances; never infer the answer from them.
- Missing receipt, rejection, timeout or lost eligibility gives no retry. Never pay a native price in Lua.
- Preparation: one plan, confirmed debit, two contiguous advances, one matching fee request.
  Uncorrelated payment or ambiguous attack closes it. Ignore only the exact mirror and 19→20 control.
  Empty late starts grant nothing. Only settlement confirms use; no retry or renewal.
- Orders: first visible feasible challenge locks one home. No retry; only natural expiry can confirm a hold.
  Fresh root per battle. Forced live timeout voids; discontinuity is silent. Send `orders_gap` on load or uncertainty.
## Side effects
- Block emits no operation. Its one decision is a target for the original allocation, not an order or an arrival. `tools/lua/block.lua` tests the rule; no live binding here.
- Relief emits no intents. `text(state,cfg)` formats progress or a terminal row for [Handover](../../MapScripts/V2_Handover.lua).
- Private state only. No engine calls, sibling imports, RNG, timers or logging. Core alone arbitrates; observer never writes.
- `tools/lua/front_memory.lua` covers two fronts, duplicate reports, reload and rejection. `tools/check` replays synthetic `tools/lua/{crises,preparation}.lua`; see `docs/designs/crises.md`, `docs/tests/preparation.md`.
- `tools/check` also runs `tools/lua/orders.lua` in a separate Lua 5.1 process; no observer, registration or daily change. See `docs/tests/orders.md`.
