# Strategic VM · V2

## Interface
- `MapScripts/V2_Campaign.lua` requires each library once, before startup.
- `Hooks.start(runtime,round,saved,loading,register,unregister,handler)` returns a Store root.
- `Hooks.receive(runtime,root,round,data,params)` normalizes one signal, then calls Core.
- Example normalized input: `Core.dispatch(rt,root,{kind='round',round=5})`.
- Modules are ordered `{rule=...,data=...}` pairs; see `Mechanics/README.md`.
- `Config.lua` sets default-off enablement, schema and budgets. Log emits `V2 memory` markers.
- `tools/check` exercises `tools/lua/front_memory.lua`; `tools.observer` adds private stock sources.

## Invariants
- One VM, one `V2_State`. Never infer shared tactical globals or use a profile as storage.
- `Util.copy` admits bounded plain trees; no aliases, native references, closures or cycles.
- Store checks schema, round, module versions, active records and module validators on load.
- Only new games register signals. A load relies on the engine restoring registrations.
- Dispatch is ordered; a reducer exception disables its slot. An invalid load disables V2.
- Contiguous advances alone can issue new requests. Cleanup precedes new requests.
- At most two destinations; no immediate renewal. Never use an effect ID supplied by a save.

## Side effects
- This variant extends the freshly loaded stock entry's local campaign-ID table with one
  V2 key for event eligibility. Calls its original Main once; no stock file or API changes.
- Changes only VM state and subscriptions, with bounded log fields; no filesystem access.
- No write adapter in the observer. Only the offline fixture supplies simulated add/remove.
- False add rolls back. Uncertain add or failed removal retains a cleanup obligation.
- The engine's actual save, signal and cleanup behaviour is unverified. See `docs/OBSERVER.md`.
