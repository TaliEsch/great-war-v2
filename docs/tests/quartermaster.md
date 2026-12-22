# U1 · What will it cost to hold this front?

Private **V2_TEST upkeep · FRONTLINE UPKEEP** on build 17044257. One fresh Allied 1916 Soldier campaign. The strategic entry is the only replacement. No depot kit, AI replacement, extension, prepared save, free resources or automatic orders. Not in the daily.

## Before committing

Count each owned town touching enemy territory **once**, regardless of how many roads cross the line. Ignore quiet rear towns and spacers. Eight Supply per town. In May each side has 15 exposed towns, so the opening bill is **120 each**. Capturing Thionville would add one exposed town. Taking Metz would not. These are forecasts with all other holdings fixed, not promises to transfer a town after one battle. Neither changes the usual attack cost of 100.

After the introduction and research grant, require the readable cost comparison before any attack or End Turn, with 6,000 Gold and 2,000 Allied Supply. Dismissing the quote acknowledges it; no immediate payment. Recheck the bank. Make no purchases, missions, attacks or moves. End Turn once. Acknowledge a visible Region Report once, verify it closes, and auto-resolve one mandatory defence if offered. Do not dismiss an unknown prompt. Require an actual round advance, not just an auto result. Check June’s statement and close it, return to the map, check the balance and show the player can still act.

## What counts

- One German **2,000 → 1,880** Supply subtraction at AI turn start. One Allied **2,000 → 1,880** or **1,900 → 1,780** subtraction on round 19. The latter requires a separate confirmed 100 defence cost. Each account is checked immediately on both sides of the debit, including unchanged Gold and the other Supply balance. The statement can only follow both readbacks. A receipt alone does not prove persistence or action.
- Require both named debits, native corroboration of both balances and separate reconciliation of all spending and income. Time the German deduction before strategic purchases. Compare round and month, ownership, reports, purchases, forced defence, phase changes and available orders. A lost observation is unknown, not zero. Any missing charge, duplicate, inconsistent amount, unreadable notice, ownership change, failed turn, lost critical records or unavailable side prevents a pass.
- The private rule stops on a changed front or insufficient spare Supply. Protect attack and opportunity balances and the stock conversion target of 1,500 (3,000 with more than 10,000 Gold). Never collect a partial fee or carry debt. The first test has no second cycle. Do not infer operation on Central starts or a real save from this sample.

## Offline gate

The graph comes from checked `Regions_1916.xml` and `Strategic_Regions.xml`; only live owners may supply the charge. [Isolated replay](../../tools/lua/test_upkeep.lua) runs the stock `ServerPlayers.lua` currency wrapper and `TGWStrategicAI.lua` conversion against doubles. It exercises acknowledgements, interrupted debits, copied saved state in fresh environments, repeated signals and unchanged attack and purchasing thresholds. The native engine and its save writer are not running in those checks. Require independent approval before `python3 -B -m tools.finish --TEST upkeep`. A transaction alone cannot establish balance or earn verification. [Owner’s terms](../../OWNER-DECISIONS.md#16-dec-2026--owner-decisions-as-recorded-by-claude-owners-safety-net-only-claude-edits-this-section) still require both buyers, depot and supply interactions, research and capture incentives without stalls or runaway growth.
