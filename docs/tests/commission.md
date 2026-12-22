# Can I open the depot before the tracks are laid?

Private [N1 test](../../workers/P122-contract.md), not the daily. `python3 -B -m tools.finish --TEST commission` on clean master only. General **V2_TEST commission · DEPOT WORKS**. One stock Allied 1916 entry with the unmodified stock list, one structure file, English text and the Commission rule. No extension or automatic order. No existing campaigns. Runner alone installs and withdraws it.

## Player prediction

- In May, choose between paying for a site at Amiens now and keeping the Gold. The panel should say **Depot site (2 turns)** and explain the wait. Both empty towns should quote 400, down from a base of 600. The working depot should cost 200 less 200 from Sourced Materials in this start. An already working depot at Villers-Bretonneux must keep its pipeline of 400. A second empty town, Montdidier, has the same offer.
- Pay **400 Gold** at Amiens. Leave the town and come back. The region should show **Depot under construction**, its next depot locked and **0** Supply Pipeline, not 400. In June it must still be locked. Now buy Montdidier's site at the same price. The two crews should work independently.
- In July only Amiens should be ready. The first 400 capacity should still be missing until you open the depot. Select its free upgrade. After returning to Amiens, check that the pipeline is **400**, no more Gold was spent, and Montdidier is still under construction with **0**. The right-hand local stock need not fill immediately. No purchase at Villers-Bretonneux.

## What could falsify it?

The [old timer](E28.md) paid out at once. The [old level zero site](E29.md) was not offered. Neither is used. [Rain](E74.md) locked new construction, not upgrades. This test makes a site the only level 1. Working I–V move up one level and keep their benefits. An empty town offering a working depot, a site not quoted and billed at 400 or a charge to open a paid site all fail. `BlocksStructureTypes` targets **only** that upgrade. Neither an icon nor a successful API reply proves a wait.

## P122d · 21 December · wrong quote

Montdidier offered **Depot site (2 turns)** for 200 Gold, not 400. E112 confirmed the first contradiction on the crate button before the tooltip. No purchase. The site is not named in the discount list, but that did not preserve its 400 base price. No debit measured.

**Trace the quote.** In the actual `3571f4bf190e` ZIP, `V2_Commission.xml` gives the site a 400 `StrategicPrice`, not 200. It is a **variant of Depot I** and upgrades to that same ID. The separate 200 base belongs to the working upgrade. Both factions get the site in the build list and Storage unlock, not a new price effect. The [stock server effect](preparation.md#why-the-1916-price-can-be-400) names the parent and subtracts 200. Both 1916 factions start with that tech. The observed 900 → 700 offer at Villers also fits. A variant inheriting its parent's discount therefore explains 400 → 200, but the logs do not show native matching. A UI reading the working base instead could give the same number.

**Discriminate with one change.** Raise only the site base by 200. If its own base matters the quote should rise exactly 200. An unchanged 200 would contradict that explanation. Do not change the tech, the parent, its price, or a wallet to force the outcome. Test the [stock 600 base](preparation.md#why-the-1916-price-can-be-400) in the last package. Keep the working depot at 200 base. Do not change the price target or the order sequence.

## P122e · prove the player rule in the retained records

Do not grade `print` as an engine receipt. P122c had the Commission `rb`, its eight dependencies and stock popups but no `V2 depot new` or error text. The two successful [Bread controls](E104.md) also lack **both** alternatives printed after starting the event. The event, selection and debit are in native records instead. P122c stays failed under its original agreement. No order, no callback inference, no pooling.

For P122e require the newly sealed entry, exclusive server binary open, all eight dependencies and stock popup callbacks in order. In `MBL_Log_16000` require exactly one `On_Strategic_Objects_Purchased` for one `STRATEGIC_STRUCTURE_V2_DEPOT_SITE` in `STRATEGIC_REGION_34` in May, then one in `STRATEGIC_REGION_8` in June. Require a server purchase of `STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01` in 34 alone in July. [P84](E74.md) and [P101b](E91.md) have native type, count and town records for structure purchases. An upgrade may use a different record: require an explicit native upgrade matching type and town, not a mere click. Correlate each with inputs, dated frames, exact debits including zero, client state imports and two consecutive round and month boundaries. Missing or duplicate evidence fails.

Require the **named** mod-only regional effect after each site purchase, absent before, with the upgrade actually locked. Inspect its tooltip. No generic padlock or capacity alone. In July verify loss of that effect **only** at Amiens before opening. Check each town again after reselection. A capture, other block, contradictory signal, unexplained wallet change or unsolicited purchase invalidates the comparison. Record any available `new`, `strategic_built`, `add`, `round`, `remove` or fault messages separately. Without them, exact Lua calls, return values and registration remain unknown even if the player rule passes.

Source: build 17044257, `Strategic_Structure_Objects.xml` (Supply Depot chain), strategic faction build lists, Storage and Preservation 1, Sourced Materials, `Regions_1916.xml`, `GameSignals.lua:1074`. After P122 stalled at a failed file lookup, P122b checks the stock start at seal time, including 21 prebuilt I entries, but never packages a region list. Require 149 region initializations and 74 local corps spawns as in P113 and P114b. Both factions have identical unlocks. `TGWStrategicAI.lua:1839,1910` checks Gold when considering upgrades, even if the offer is free. Do not infer AI uptake, parity, higher tiers, persistence, Central starts, balance or release readiness.

## P122f · 22 December

P122e acknowledged Lille’s spy report, then stopped about 70 seconds after a defensive auto-resolve. P122f on the same archive paid 400 again. No forced defence appeared. The game still showed May after four minutes. The operator stopped with the Noyon **Region Report** and its orange tick still visible. There was no matching close event. E112 confirmed neither reached June. Both failures stand.

Claude found that eleven completed turns with this report advanced within a second of the close event. The long waits cited before P122f also had reports open. That does not explain the wait after the battle in P122e. P122g spent the setup allowance on activation and left the menu without starting the campaign. For P122h acknowledge the report once, check for further notices after any forced result and allow up to four minutes from the last input with no prompt open. [Same two purchases and free opening](../../workers/P122-contract.md), no pooled evidence or third kit.

## P122h · 22 December

The Noyon report closed at 02:35:40 UTC, confirmed on screen and by the server. After a compulsory defence the result closed at 02:36:30.930. No further notice was visible through +226.569 seconds. No recorded advance before the operator stop at +246.255. The logger dropped 19,520 events after the report and 3,627 after the defence. The retained records after the final attack comparison show only ticks, pings and timeout checks. No June. Close N1 without attributing the delay to a specific script or engine fault.

## P124b · 22 December · no depot changes

On the [AI kit](../../workers/P124-contract.md), after an earlier manual attack, the May enemy turn reached the same forced Rethel → Châtillon defence. The server recorded the spy report closing at 04:00:46.511 UTC, `AUTO_COMPLETE` after the forced defence at 04:01:34.910 and `ADVANCE GAME ROUND` at 04:01:35.909. June was controllable. A forced auto can finish. This is not a matched test of the depot files: the previous attack and tactical AI differed. No cause inferred, no further N1.
