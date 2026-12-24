# P219 · What comes back to Amiens in June?

**One launch, copy 1.** Only `V2_TEST amiens` (`python3 -B -m tools.finish --TEST amiens`). No engine add-on. Two fresh Allied Soldier starts in May 1916. No spending beyond the two choices, no orders or tactical battles. If attacked, auto-resolve. Stop on any save mismatch, safety limit or required battle. Do not replay a miss.

1. **Hire carts.** Capture the May terms above CHOOSE. Take the carts and Continue. Save as `P219Carts` after the order settles. A pre-choice load cannot substitute for the second start: [the opening](../../mod/Data/luaversions/current/lua/MapScripts/V2_Bread.lua) requires a fresh campaign. [E104](E104.md) already checked the two debits.
2. **Once, in May.** Research → World Stage. Capture the Intelligence Warfare I hint (“Research Agent Housing to send a second mission”), the node named **Agent Housing**, and its tooltip (Safe House I and two new missions per turn). Do not research, build or spy. If obscured, note it and continue. [Earlier finding](intel.md#before-any-integration).
3. **End Turn once.** Capture the June opening, receipts, top bar before and after Continue and the settled budget. Carts should bring **50 national Supply** and no Gold. Capture any other report that affects the same balance. No July.
4. **Open stores.** Return to the main menu, start the other fresh campaign and send army stores. Save as `P219Stores` after the order settles. End Turn once and record the June evidence as before: **100 Gold** and no Supply. Save after the receipt as `P219June`. From the menu manually select that exact save (never Continue Campaign directly); let reports settle. Capture unchanged balances and no second settlement. Exit normally.

## Evidence for the graders

Keep the time, branch and save name with each screenshot. Match `V2 bread May choice` 0/1 and the server debit to CARTS/STORES respectively. Check for `V2 bread stop`, `V2 bread requested`, the native event and amount, separating the budget change from income, losses and other grants. A request alone does not prove payment. Require legible terms and one matching receipt per order, never both or another after reload. Record the [research wording](intel.md) separately. No claim about a complete crisis, espionage balance or other starts.
