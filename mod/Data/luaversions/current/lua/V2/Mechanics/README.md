# Strategic rules · front_memory

## Interface
- Return `{id,version,events,valid,step}` and a separate `<id>Data.lua` table.
- `valid(state,cfg,round,util)` checks plain state at load and after each step.
- `step(state,event,cfg)` receives private copies; returns next state and ordered intents.
- Example: consume a `destroyed` report at round 4, then `{kind='round',round=5}`.
- Inputs: `source`, `dest`, `object_type`, `count` for reports; `region` for ownership.
- `front_memoryData` provides exact pilot edges, thresholds, region order, effect name and `region_cause` accepted by Core.

## Invariants
- `built`, `destroyed` and `captured` are distinct. Only destruction qualifies.
- Maximum count per direction, kind and type within a round, not the sum of callbacks.
- Ownership churn excludes all incident reports for the round. Never infer a new owner.
- No effect on a skipped round. A qualifying destination emits at most one regional intent.
- No inference about shell impacts or positions. No replacement for native trench persistence.
- IDs are candidates until matched to real signals. See `docs/designs/front_memory.md`.

## Side effects
- None outside private input state. No engine calls, sibling imports, RNG, timers or logging.
- Only Core arbitrates proposals; observer candidates never change the battlefield.
- `tools/lua/front_memory.lua` covers two fronts, duplicate reports, reload and rejection.
