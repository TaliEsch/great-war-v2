# Engine entries · skirmish previews, campaign observer and HQ relief
## Interface
- [Painted](V2_Ground_Painted.lua) imports the stock campaign map once. The player assembly also attaches [Frost](V2_Ground_Frost.lua) to fixed fields after their stock import. Forward weather first, then check the human season once. Only the confirmed environment owner can receive winter. Verify by readback; never retry.
- [Return](../../../../../../tools/lua/return/V2_Return.lua), unbound: German 1916 observer. Run stock Main first, then arm one named frame only if enabled. Unregister before reading the bridge. Save only `V2_ReturnState` from Settlement. Log `fresh`, `return`, `load`, `unanswered`, `gap` or `unobserved`, ticket, any ungraded field and stamps, and bounded reasons for skips or refusals. Missing pairs, stale callbacks and wrong campaigns cannot authorize a comparison. No map choice, payment or settlement. [FirstField](../../../../../../tools/lua/return/V2_FirstField.lua), private [return](../../../../../../docs/tests/first-return.md) only. Load the stock map first. After objective setup and ten completed deployment ticks, consume the ticket and compare any prior line. Observe Begin and before-cache once, never order. Disabled, stale, early or unknown visits stay stock.
- [Craters](V2_Craters.lua), unbound: once on fresh deployment after works settle, `place = Craters(runtime, fresh)` then `place(facts)` → `true, 0` if none, `true, verify` if pending, or `false, fault`. Call `pcall(verify)` once ten completed deployment ticks later for the whole count or error: positions can be nil at creation. `fresh()` excludes loads and must still hold then. Supply only earlier confirmed manual settlements in this campaign on Bezonvaux or Ornes, not May Map 02. Dense `{instance,region,age,tag,x,y,before,after}` rows pair the same ID, tier, pose and max HP; exclude missing or changed works and use combat HP after scripted changes. Core selects patches. Skip occupied sites; verify neutral decorations by ID, mesh, position and facing. On doubt stop without cleanup or retry.
- Private `V2_FrontC` labels the July campaign leaf C. The Ornes TEST appends Ground and the same Line reader as B. No offer on C.
- [Upkeep](V2_Upkeep.lua) follows stock Allied Main. Issue a May estimate, June receipt and next estimate, and July receipt. Require each native report shown and closed once. Recheck 105 towns, 44 neutral spacers, sides, date and both wallets. Accept consistent environment shells, not as territory evidence. Reconcile the one Longwy or Metz ownership signal with stock conquest history before payment and on load. Restore only a player’s `armed` choice (including tactical returns) or final `settled` July state. Stop visibly on disagreement or uncertain debit. Only a fresh `Hooks.billing` transition permits a full native debit; verify both currencies on both sides immediately. No retry, refund, catch-up or repeat notice after termination.
- `V2_Commission.Main` follows stock Allied 1916, with exactly three subscriptions. Build the runtime locally at startup and per signal. Save only plain state, never loaded modules. The only write adapter adds or removes the named regional construction lock. No purchase, price, grant or automatic opening.
- [Joints](V2_Joints.lua) reads one current unnumbered Basic by tactical ID. Fresh sets for point 0, point 1 and all. Return ID → two-bit string, no references or writes. Reject invalid objects, duplicates, overflow or differing unions. Empty is not a clearance.
- [Bread](V2_Bread.lua) runs stock Allied Main first, registers opening, settlement and round listeners only on fresh starts and consumes the June order before requesting one receipt. Wait through matching stock mission popups after the grant. Ignore repeated round signals. Restore only settled orders, never an opening. Log `V2 bread stop reason=… need=… got=…` on refusal. No Lua payment or catch-up.
- [Handover](V2_Handover.lua) wraps stock setup, phase, expiry and resolution callbacks. [Hooks.battle](../V2/README.md) runs [relief](../V2/Mechanics/README.md).
- Daily 0.9 `V2_FrontA` / `V2_FrontB` pass literal entry tags to `V2_Front`. The shared adapter loads the stock campaign field once, then reads the raw ID and wraps `SetObjectiveText`. Keep stock returns. Show tag, defender, count, age and ID in the hidden list, reusing the ID row. Presentation only: no selection, state, events or effects. Missing getters show `?`. [Offline replay](../../../../../../tools/lua/front.lua) cannot prove variant selection.
- [V2_Fields.xml](../../../../XML/V2_Fields.xml) selects one tactical entry per preview instance.
  Example: `V2_BELLEAU.lua` calls the installer returned by `require('MapScripts.V2_Field')`
  with named keys `base`, `tag`, `intro`, `begin`. `V2_CAMBRAI.lua` adds `early` for premature endings.
- [V2_Field.lua](V2_Field.lua) loads the stock skirmish script. `begin(field)` receives Side A's
  `team` ID and `home` and `away` point lists. Install `field.update(event)` or call `field.finish(text)`.
  `owns(point,event)` prefers a matching capture report. `show(text)` updates the bonus row;
  `after(seconds,callback)` returns a game timer handle for `cancel(handle)`.
- [V2_Memory.xml](../../../../XML/V2_Memory.xml) selects [V2_Campaign.lua](V2_Campaign.lua) for `V2_MEMORY_1916`. Its `Main()` calls stock Main before V2 initialization. `V2_Signal(data,params)`
  forwards enabled, non-nested reports to [V2.Hooks](../V2/README.md), not the tactical adapter.
  A failed native round read passes nil to Hooks, never a guessed round or exception text.
## Invariants
- Handover: fresh Allied player attack on Thionville `_000_ALLIED_1916`, R32 N0 Age17. Pin player, teams and named home HQ; reread by ID each sample.
- Keep VMs separate. The skirmish adapter does not use Core.
  It snapshots distinct owned control points at battle start, excluding HQ. Unknown teams or
  insufficient points end the bonus as unavailable. Updates run initially, on captures and each second.
- [Belleau](V2_BELLEAU.lua): hold any one initially opposing point for 60 seconds. Loss cancels
  that point's timer. [Cambrai](V2_CAMBRAI.lua): at 180 seconds retain at least one home point
  and match or exceed the starting home count in total. Early termination is not an inspection.
- Campaign registration requires a free variant ID and the expected stock ID. Reload the runtime
  on load. Initialization failure clears `V2_State`; do not infer engine save or signal delivery.
## Side effects
- Handover reveals the designer group after stock setup, adds only row 4 and owns one recurring 1 s `V2_HandoverTick` timer. No stock clock, result or save writes.
- Skirmish installation wraps map-local callbacks and UI bindings, changes HUD visibility and logs setup and outcome. `finish` stops owned timers once. No new score, victory or reward.
- The private observer extends the VM's campaign registry, subscribes on a new enabled game
  and logs reports. Only the opt-in receipt variant supplies `V2_ShowReceipt(source,dest)`
  via `Misc.DialogBox_Display_Popup`; its OK handler does nothing. No effect adapter or external storage. The repository default is disabled.
- [Preview](../../../../../../tools/package.py) and [observer](../../../../../../tools/twwf/package.py) select separate files. Neither describes the [daily](../../../../../../tools/daily.py) kit contents.
- Offline checks: [skirmish bridge](../../../../../../tools/lua/bridge.lua) and [campaign replay](../../../../../../tools/lua/front_memory.lua). See [observer limits](../../../../../../docs/OBSERVER.md).
