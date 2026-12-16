# Strategic rules · front_memory, crises and preparation

## Interface
- Return `{id,version,events,valid,step}` and a separate `<id>Data.lua` table.
- `valid(state,cfg,round,util)` checks plain state at load and after each step.
- `step(state,event,cfg)` receives private copies; returns next state and ordered intents.
- Example: consume a `destroyed` report at round 4, then `{kind='round',round=5}`.
- Inputs: `source`, `dest`, `object_type`, `count` for reports; `region` for ownership.
- `front_memoryData` provides exact pilot edges, thresholds, region order, effect name and `region_cause` accepted by Core.
- `crisesData` sets the single Allied calendar window, two object types and stock limits.
- Proposed `crises` inputs: `round` with human `side`, payload `{year,month,supply,resources,national_will}`;
  `event_result` and `completion` with `round,side,id,object_type,result` (completion adds `payload.start`).
- Output: zero or one `event` intent with exclusive expiry. No live adapter or registration.
- `preparationData` fixes Verdun ↔ Thionville terms. Synthetic `prep_offer`, `prep_payment`,
  `round`, `prep_attack`, `prep_settlement` need `round,id,side,source,dest` and fresh role/owners;
  `prep_cancel` or endpoint `ownership` interrupts. [Payloads](../../../../../../../docs/designs/preparation.md).
- `prep_choice` and `prep_discount` intents are fixture-only. No delivery in Core.

## Invariants
- `built`, `destroyed` and `captured` are distinct. Only destruction qualifies; `front_memoryData.receipt` permits diagnostic UI.
- Maximum count per direction, kind and type within a round, not the sum of callbacks.
- Ownership churn excludes all incident reports for the round. Never infer a new owner.
- No effect on a skipped round. A qualifying destination emits at most one regional intent.
- No inference about shell impacts or positions. No replacement for native trench persistence.
- IDs are candidates until matched to real signals. See `docs/designs/front_memory.md`.
- Crises: reject invalid dates from the first observation (positive integer year, integer month 1–12).
- `national_will` is optional except for relief: require a fresh integer 1–994 for the +5 branch.
- Crises: require September observation, October eligibility and exact start receipt then success
  before November consideration. Recheck all required balances; never infer the answer from them.
- Missing receipt, rejection, timeout or lost eligibility gives no retry. Never pay a native price in Lua.
- Preparation: one plan, confirmed debit, two contiguous advances, one matching fee request.
  Uncorrelated payment or ambiguous attack closes it. Ignore only the exact mirror and 19→20 control.
  Empty late starts grant nothing. Only settlement confirms use; no retry or renewal.

## Side effects
- None outside private input state. No engine calls, sibling imports, RNG, timers or logging.
- Only Core arbitrates proposals; observer candidates never change the battlefield.
- `tools/lua/front_memory.lua` covers two fronts, duplicate reports, reload and rejection.
- `tools/check` runs `tools/lua/crises.lua` to exercise the proposed fact boundary only; see `docs/designs/crises.md`.
- `tools/check` runs `tools/lua/preparation.lua` with synthetic facts only; see `docs/tests/preparation.md`.
