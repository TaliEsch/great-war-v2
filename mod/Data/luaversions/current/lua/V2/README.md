# V2 · campaign observer, relief and forward defence
## Interface
- [Battle Craters](Craters.lua), offline pilot only. Once per fresh deployment after works settle, bind `place = Craters({game=PGGame,server=PGServer,fresh=stillDeploying},carry,util)`. `stillDeploying()` must exclude tactical loads. Call `place({cfg=cfg,state=state}, ...)` with the current campaign’s earlier confirmed Bezonvaux/Ornes Carry settlements only, never May Map 02. Returns `true, holes` or `false, fault`.
- `Hooks.billing(rt,root,event)` dispatches through Core. Return a payment only on a new armed → central or paid → allies transition. Never pay from restored requests. The isolated [Upkeep adapter](../MapScripts/V2_Upkeep.lua) confirms both wallets before dispatching `confirmed`.
- `Hooks.briefing(rt,root,event)` dispatches only shown, closed and ready through Core. Return the phase and at most one request name to the isolated Bread entry. Do not infer payment.
- Offline only: `Reserve.install(rt,manager,Picket.reader(host,report),active)` on one fresh tactical commander before purchases. Single enabled `block` rule; give the host the same `blockData` as `cfg`. No live entry in this module.
- [Handover](../MapScripts/V2_Handover.lua) calls `Hooks.battle(runtime,adapter)` for `phase`, `setup`, `tick`, `choice` and `close` callbacks.
- `MapScripts/V2_Campaign.lua` loads stock once and loads V2 libraries before startup.
- `Hooks.start(runtime,round,saved,loading,register,unregister,handler)` returns a Store root. `Hooks.signal(runtime,root,clock,data,params)` supplies the observed round or nil to `Hooks.receive(runtime,root,round,data,params)`, which normalizes a report for Core or logs a stock trace. Ownership carries `faction` only for native 0/1. Rules needing a new owner must reject nil; an unpriced loss still invalidates observations.
- Example normalized input: `Core.dispatch(rt,root,{kind='round',round=5})`.
- Modules are ordered `{rule=...,data=...}` pairs; see `Mechanics/README.md`.
- `Config.lua` sets default-off enablement, schema and budgets. Log uses `log_prefix` (default `V2 memory `).
- `tools/check` exercises `tools/lua/front_memory.lua`; `tools.observer` adds private stock sources.
## Invariants
- Recompute a union from complete Begin/closing pairs. Only new HP loss on the same firing trench counts, excluding the July test wound. Each loss selects at most one nearby patch (<2500 units); shared positions differ by exactly 22400 Y. No guessing from a missing row, no additional save data.
- Match a single paid German regular to its still untouched deployment handle and both roster records. No focus, assignment or combat. Only fresh May 1916 campaign defence on the selected leaf; enforce German ownership of both points and guarded HQ. Sample visible spotted infantry and armour only. Exclude manual attack rows by handle; missing anchors or stale purchases decline just this allocation.
- Only the strategic VM uses `V2_State`. Never infer shared globals or use a profile as storage.
- Tactical: private config copy, single module, new round-0 Store. INIT → deployment (setup) → EVENTS → live. `phase` rejects unexpected transitions before stock; invoke its optional continuation after stock. Ignore nested samples; close on error or end.
- `Util.copy` admits bounded plain trees only. Keys and values: ≤128 bytes per string, no NUL, aliases, native references, closures or cycles. Check fresh and restored roots and each reducer result. Validators see copies.
- Store checks schema, round, slots (disabled absent or true), active records and module validators on load. On reload, re-read V2 libraries including config and allowlists, not the saved runtime.
- Disabled config clears restored state and blocks callbacks. Nested signals are ignored.
- `stock added/success/expired/failed` are diagnostic only, never receipts or reducer inputs.
  All nine subscriptions are required on a new game; registration failure disables the observer.
- Only new games register signals. Schema 3 rejects older roots.
- Invalid, unreadable or out-of-round ownership signals disable ownership subscribers for
  this campaign. Core rejects off-round ownership on dispatch. Cleanup survives.
- Dispatch is ordered; a reducer exception disables its slot. An invalid load disables V2.
- Core routes by intent kind. Only `region` is supported: observer edges on contiguous rounds or one paid site on a same-round strategic build.
- Cleanup precedes new requests. A write-enabled store requires a function adapter.
- Two observer destinations. Commission permits one lock per checked town until T+2 or capture. Never use an effect ID supplied by a save.

## Side effects
- Craters has no live entry. If invoked, skip occupied patches and request three stock neutral decorations per clear patch, at most four patches on either leaf. Require distinct IDs that still resolve after the last request. Stop on uncertain creation or readback; partial scenery can remain. Never retry or remove. No terrain edits or scripted cover.
- Install once per fresh VM. Only the two manager methods are wrapped. In active mode offer one new list with one safe firing trench, once. Shadow mode never changes a target. Forward both stock calls and results once; faults in the reader fall back, stock errors propagate. Report assignment and reservation separately; neither proves occupation.
- Battle forwards validated slot data to the adapter for display. Stop the owned timer on close; no subscriptions, receipt, persistence or effects.
- The strategic variant extends the freshly loaded stock entry's local campaign-ID table with one V2 key for event eligibility. Calls its original Main once; no stock file or API changes.
- `ignored` logs use a known signal kind or `unknown`, never raw malformed input.
- Changes only VM state and subscriptions, with bounded log fields; no filesystem access.
- Candidate traces include the ordered source and advance round, not a claim of a live effect.
- Receipt mode requests one dialog for the first valid candidate with `data.receipt==true`,
  in stable region order. Reserve `receipt_attempted` before calling `show_receipt(fromID,toID)`; do not retry on error or accept a receipt-mode save in silent mode (or vice versa).
- No gameplay write adapter in the observer. Commission instead sets `effects` for one named lock and three signals. False add rolls back. Uncertain add or failed removal retains a cleanup obligation.
- The engine's actual save, signal and cleanup behaviour is unverified. See `docs/OBSERVER.md`.
