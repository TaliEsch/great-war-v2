# V2 · campaign observer, relief and forward defence
## Interface
- [Settlement.frame](Settlement.lua)`(env,link,saved,loading)` is dormant. Only an enabled History observer on one safe frame **after stock**, with sole use of the return latch and seven private keys. Take and nil the saved global before calling. Save only the returned plain value. Nil means leave stock alone. No handler, outcome, History record or activation here.
- Commit `df.in` last. Tactical consumes all inputs, checks the actual leaf, destination, sides, age and count, then returns `df.field` (decimal `region:depth:age:previous`), `df.begin` and `df.end` under that ticket. Require a consumed native return. A clean manual load can only reissue its own saved raw pair. `df.prior`, `df.oldBegin`, `df.oldEnd` nominate one ungraded comparison, never a placement. The same leaf can serve a different source. Require independent selector evidence for both visits; this never proves a hold or progress after quiet/auto.
- `Turn.strength(game,id)` reads a live company by verified ID. Reject missing or nonpositive health. No write.
- Offline `Turn.open(enabled,host,handover,carry,runtime)`: disabled unless true. Fresh deployment only: `select/unselect(playerID,id)`, `answer(event,button)`, `tick()`, `close()`. Supply confirmed captures by current ID as `handover.works`, human `player` ID, `side` and field `heading` north/south. `carry.opposite(work,heading,card)` accepts only measured Basic/Advanced base ↔ 03 poses (both MaxHealth 800 in build 17044257). Unselect stops a quote; ignore deselection of the sold ID during settlement, not phase close.
- Use an isolated Parapet runtime with `reverseData` and a new Core root for each order. Inject `V2TurnHost` (read-only `game`, `human`, direct readings and explicit `show/sell/preview/place/wound/debit` callbacks), immutable `census()` of Carry roster works keyed by ID including reciprocal peers (nil only for known short scan), `guard(locked)` proving deployment and, when locked, exclusive inputs through `changed(oldID,measuredWork,turned) → true` or terminal `stop(reason)`. No entry, saves or AI. No activation before live selection, repeated card, exclusion and restoration proof.
- An approved empty work sells once. Place free and persistent, or restore on definite refusal in that callback. Debit takes a positive cost. One ≤0.04 snap per axis on creation, then freeze. Preserve damage. Require settled reciprocal ends and both unchanged wallet reads at +10..30 before one debit; no retries on ambiguity. Sale is irreversible; stop can leave a gap.
- [Battle Craters](../MapScripts/V2_Craters.lua), offline only. A single-module round-zero runtime dispatches independent `trench_result` facts to [craters](Mechanics/craters.lua) before scenery is placed. Both human roles and either direction on the shared Verdun–Thionville ground. No registration, save or dependency on Carry.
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
- Only new HP loss on the same firing trench counts. The caller supplies matched readings from settled battles, excluding scripted damage. Each loss selects at most one nearby patch (<2500 units); the same holes are 22400 Y apart on the two fields.
- Match a single paid German regular to its still untouched deployment handle and both roster records. No focus, assignment or combat. Only fresh May 1916 campaign defence on the selected leaf; enforce German ownership of both points and guarded HQ. Sample visible spotted infantry and armour only. Exclude manual attack rows by handle; missing anchors or stale purchases decline just this allocation.
- Only the strategic VM uses `V2_State`. Never infer shared globals or use a profile as storage.
- Tactical: private config copy, single module, new round-0 Store. INIT → deployment (setup) → EVENTS → live. `phase` rejects unexpected transitions before stock; invoke its optional continuation after stock. Ignore nested samples; close on error or end.
- `Util.copy` admits bounded plain trees only. Keys and values: ≤128 bytes per string, no NUL, aliases, native references, closures or cycles. Check fresh and restored roots and each reducer result. Validators see copies.
- Store checks schema, round, slots (disabled absent or true), active records and module validators on load. On reload, re-read V2 libraries including config and allowlists, not the saved runtime.
- Disabled config clears restored state and blocks callbacks. Nested signals are ignored.
- `stock added/success/expired/failed` are diagnostic only, never receipts or reducer inputs. All nine subscriptions are required on a new game; registration failure disables the observer.
- Only new games register signals. Schema 3 rejects older roots.
- Invalid, unreadable or out-of-round ownership signals disable ownership subscribers for this campaign. Core rejects off-round ownership on dispatch. Cleanup survives.
- Dispatch is ordered; a reducer exception disables its slot. An invalid load disables V2.
- Core routes by intent kind. Only `region` is supported: observer edges on contiguous rounds or one paid site on a same-round strategic build.
- Cleanup precedes new requests. A write-enabled store requires a function adapter.
- Two observer destinations. Commission permits one lock per checked town until T+2 or capture. Never use an effect ID supplied by a save.

## Side effects
- Craters has no live entry. If invoked, skip occupied patches and request three stock neutral decorations per clear patch, at most four patches on either leaf. Require distinct IDs that still resolve after the last request. Stop on uncertain creation or readback; partial scenery can remain. Never retry or remove. No terrain edits or scripted cover.
- Install once per fresh VM. Only the two manager methods are wrapped. In active mode offer one new list with one safe firing trench, once. Shadow mode never changes a target. Forward both stock calls and results once; faults in the reader fall back, stock errors propagate. Report assignment and reservation separately; neither proves occupation.
- Battle forwards validated slot data to the adapter for display. Stop the owned timer on close; no subscriptions, receipt, persistence or effects.
- The strategic variant extends the freshly loaded stock entry's local campaign-ID table with one V2 key for event eligibility. Calls its original Main once; no stock file or API changes.
- `ignored` logs use a known signal kind or `unknown`, never raw malformed input. Changes only VM state and subscriptions, with bounded log fields; no filesystem access.
- Candidate traces include the ordered source and advance round, not a claim of a live effect.
- Receipt mode requests one dialog for the first valid candidate with `data.receipt==true`, in stable region order. Reserve `receipt_attempted` before calling `show_receipt(fromID,toID)`; do not retry on error or accept a receipt-mode save in silent mode (or vice versa).
- No gameplay write adapter in the observer. Commission instead sets `effects` for one named lock and three signals. False add rolls back. Uncertain add or failed removal retains a cleanup obligation.
- The engine's actual save, signal and cleanup behaviour is unverified. See `docs/OBSERVER.md`.
