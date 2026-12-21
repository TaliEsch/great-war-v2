# Can the player give a trench order during deployment?

**Private rehearsal, not the paid turn.** Before touching the captured Basic at X, check that a deployment card can quote two prices, accept one order and return its matching confirmation. The first May attack has no returning Allied trench. Test only the interface on the [field measured by E100](E100.md). No charge, placement, carry-over, settlement or feature credit. The [damage gate](damage.md) remains closed.

On clean master under a heavy claim, `python3 -B -m tools.finish --TEST drill`. General **V2_TEST drill**, ENGINEERS / DRILL, 21 mod files and 23 hashes. Only [P117](../../workers/P117-contract.md), ordinary campaign, no extension. Stock map, age, controllers and clock. No game option, fixture or result shortcut.

[P116/E106](E106.md) stopped at the offer. Both buttons said CHOOSE despite the registered text. The description of the turn quoted 1 Supply, but “Save the Supply” did not explicitly say free. Neither signal was tested. P117 moves both prices into the headings. No third rehearsal kit.

## What to look for

On deployment in the first Allied attack from Verdun to Thionville, the fifth completed command-trench timer tick requests **Engineers' drill at X** once. The clock must stay at 30:00. The card may cover the field before the first clear deployment view. Read the field after closing it, not through an overlay.

- Read both priced headings above the generic CHOOSE buttons and the rehearsal notice. `Turn north: 1 Supply` would reverse the parapet without repairing it. `Leave it: free` keeps it facing south.
- Choosing the turn must not complete the order. Require the matching page with the price, Continue and the explicit promise of no payment. Only then choose Continue.
- Check `Drill TURN + OK / 1253 / paid 0` on row two, the original entry and deployment readings, and the unchanged game balance. `quoted`, `turn` and `ordered` are intermediate states, not acceptance. Report missing text, `offer refused` or `order refused` as seen. A refusal suffix such as `A 1253/375` means side A’s Supply and currency getters differed. Record both numbers; `?` is unknown. Silence cannot distinguish a lost callback from a hidden UI.

The [rule](../../mod/Data/luaversions/current/lua/V2/Mechanics/parapet.lua) requires the exact event and button strings, stable Supply and the same open phase. The [drill](../../tools/lua/V2_TESTDrill.lua) also compares both players’ Supply and currency getters at each step. It cannot spend or change terrain. No paid choice until a damaged survivor remains damaged and both connections can be protected.

Build 17044257 references: `xml/Objects/Strategic/Events_Region.xml:598–655` (stock choice), `lua/pglua/Design/Misc.lua:1870–1891`, `lua/pglua/Utils/GameSignals.lua:1119–1142` (event and button fields), `lua/lua/MapScripts/FAR_20x22_MAP_03.lua:1897–1920,2674,2716–2746` (timer and handler). The stock offer is for skirmish, not proof of campaign support.
