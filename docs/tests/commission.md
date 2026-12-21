# Can I open the depot before the tracks are laid?

Private [N1 test](../../workers/P122-contract.md), not the daily. `python3 -B -m tools.finish --TEST commission` on clean master only. General **V2_TEST commission · DEPOT WORKS**. One stock Allied 1916 entry with the unmodified stock list, one structure file, English text and the Commission rule. No extension or automatic order. No existing campaigns. Runner alone installs and withdraws it.

## Player prediction

- In May, choose between paying for a site at Amiens now and keeping the Gold. The panel should say **Depot site (2 turns)** and explain the wait. The site costs 400. The working depot should cost 200 less 200 from Sourced Materials in this start. An already working depot at Villers-Bretonneux must keep its pipeline of 400. A second empty town, Montdidier, has the same offer.
- Pay **400 Gold** at Amiens. Leave the town and come back. The region should show **Depot under construction**, its next depot locked and **0** Supply Pipeline, not 400. In June it must still be locked. Now buy Montdidier's site at the same price. The two crews should work independently.
- In July only Amiens should be ready. The first 400 capacity should still be missing until you open the depot. Select its free upgrade. After returning to Amiens, check that the pipeline is **400**, no more Gold was spent, and Montdidier is still under construction with **0**. The right-hand local stock need not fill immediately. No purchase at Villers-Bretonneux.

## What could falsify it?

The [old timer](E28.md) paid out at once. The [old level zero site](E29.md) was not offered. Neither is used. [Rain](E74.md) locked new construction, not upgrades. This test makes a site the only level 1. Working I–V move up one level and keep their benefits. Only the site is outside the discount list. A free working depot offered in an empty town, an inherited discount on the site or a charge to open it all fail. `BlocksStructureTypes` targets **only** that upgrade. Neither an icon nor a successful API reply proves a wait.

`V2 depot new` must precede the receipts. Match `strategic_built` for `STRATEGIC_STRUCTURE_V2_DEPOT_SITE` with count 1 in region 34 then 8, `add ... confirmed=true` once each. Match two consecutive `round` changes and `remove STRATEGIC_REGION_34 confirmed=true` on the second. Cross-check the actual upgrade with the panel and transaction log. `ignored`, `address`, disabled, missing rows or a false reply cannot establish the effect. Capture clears an existing obligation in that town and invalidates the comparison.

Source: build 17044257, `Strategic_Structure_Objects.xml` (Supply Depot chain), strategic faction build lists, Storage and Preservation 1, Sourced Materials, `Regions_1916.xml`, `GameSignals.lua:1074`. After P122 stalled at a failed file lookup, P122b checks the stock start at seal time, including 21 prebuilt I entries, but never packages a region list. Require 149 region initializations and 74 local corps spawns as in P113 and P114b. Both factions have identical unlocks. `TGWStrategicAI.lua:1839,1910` checks Gold when considering upgrades, even if the offer is free. Do not infer AI uptake, parity, higher tiers, persistence, Central starts, balance or release readiness.
