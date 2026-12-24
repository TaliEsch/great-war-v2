# Waterlogged airfields · private TEST only

**Decision:** Lead, inside Seasons and mud. Will the same native restriction that works on hills follow temporary rain? Compare [P80](../../workers/P80-contract.md) wet vs dry today; check weather reversal separately, stop on a contrary purchase or after two packages. No trial inclusion.

`python3 -B -m tools.finish --TEST rain` on a clean master under a heavy claim. Do not install manually. Only the five General TEST files: manager and tile, one object registration, the Rainy Season change and English table. No battle, time, tech, starting cash, campaign or commander replacement. Existing airfields and upgrades are outside the new restriction.

- Build 17044257, private `xml/Objects/Strategic/Strategic_Region_Effects.xml:81–122,257–301`: rain affects both sides; Rolling Hills bars all three tiers. Avoid hills and pre-existing airfields. `Strategic_Tech_Tree_Objects.xml:901–938` unlocks the same I on both sides. The base is 500 Gold; use the actual difficulty-adjusted quote. Expect instant completion.
- `TGWStrategicAI.lua:656–817` removes and samples weather, including May rain. Distribution and eligible sites are **not guaranteed**. An observed dry site succeeding plus a wet site failing for another reason proves nothing. Record rain clearing at the same site separately from finding two different sites.
- Check the runner’s original file-open/type records first, then panel evidence. No safe strategic Lua entry has been demonstrated. Do not replace the commander to print values: log named balances, offers and timings alongside the frames. A fresh game is required; the old battle fixture is for a different kit and importing it was never proven. Battle speed cannot shorten a campaign-only comparison.

## 24 Dec · Offline checks before integration

`python3 -B -m tools.finish --TEST rain` also checks the two strategic buyers against build 17044257. Both factions list the three airfield tiers. Both unlock the same first tier for one research point. Its base price remains 500. Rain targets both armies and both strategic factions. The extracted rule adds only a block on tier I, unlike Rolling Hills. Changing either buyer, weather target, price or blocked tier fails the offline check.

The stock buyer (`TGWStrategicAI.lua:1903–1966`) asks for a native list of buildable structures and can buy only from that list. [The replay](../../tools/lua/rain.lua) runs the pinned function with the actual building priorities. With no tier I offered it sends no order. With tier I available it sends one, unless it cannot afford the price or the field is already there. With a completed tier I and an upgrade offered it still buys the upgrade. Native lists and purchase calls are doubles. This checks consumption of the offer, not the C++ list producer or an observed AI order. [P84](E74.md) remains the one human decision. No second game, waiting-for-June or integrated-build claim.

**Player build 0.17.** Include this one restriction. The archive checks the tier and replays the same buyer with controlled offers. It does not prove how the native list is filled. Watch the other seat during the full campaign.
