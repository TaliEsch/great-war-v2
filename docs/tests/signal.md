# The defence of Signal · P247b, 29 December

Could a French line hold the German advance from Rethel? [The earlier defence](first-defence.md) ended before a German rifle hit could be matched to a French unit. This time Tester1 used the ordinary Allied campaign on Soldier and kept the default settings. No prepared works, bonus supplies or scripted orders.

## The turn

Tester1 played. Coordinator, Gemini and Flags checked the originals and matched the orders, unit creation and damage records to this attack. The numbers refer to original pictures in the private P247b record.

- **May, 17–23.** At Amiens the player hired carts. Gold fell from 6,000 to 5,600. National Supply stayed at 2,000. The May checkpoint `P247-LINE` was registered before End Turn. No reload.
- **Order, 29–32.** Germany sent eight corps from Rethel (62) to Châtillon-sur-Marne (15). The estimate was Minor Loss. At two stars out of two the route starts on Signal. The deployment heading read **Defending Châtillon-sur-Marne: Signal**. The internal name ends in `D0_JONQUERY_1916`. A deployment heading is not a strategic preview.
- **Deployment, 32–39.** Of the 760 local Supply, 570 was available at deployment and 190 held back. Two connected firing trenches at B cost four. Four French companies cost twelve. The same orders at A brought the available balance to 538. That is 32 spent, with eight companies on the field and 32 still in stock.
- **Fighting, 45–60.** The Germans took B, then A. The player surrendered with 20:40 on the clock. The result was Great Loss. B fell at 136 seconds and A at 274. The surrender came at 299, before the German advance took the headquarters. No Cease Fire.
- **Return, 63–67.** Châtillon fell to one star. National Supply had already reached 2,100 before the carts arrived. June income added 1,200 Gold and two research points. The separate Amiens delivery added 50 Supply, taking it to 2,150. The battle award was not part of the delivery. Replenishment took 169 Gold (169.5 on the tally) before June income brought the balance to 6,631.
- **Region panels, 69–71.** No recovery date appeared on Châtillon at one star out of two. Neither full neighbour showed one. A missing date alone cannot tell us whether there was a current, complete report for the damaged region.

## Who fired?

The first defence left this unanswered. Here the creation records identify German infantry 25368 and French infantry 8788. At 00:29:11.839 UTC the German rifle hit for four before protection and three after it. The French target’s health fell from five to two. The thirteen matched German rifle hits caused 49 damage, excluding shells, grenades and melee. This answers the rifle question, not whether the sides are balanced.

## What carried over?

The protected sector list was empty when the player surrendered. The closing census was invalid at 00:33:50 and the return at 00:34:44 found no record in `DF_7_2`. A star lost is not proof that the trenches or scars survived. The map record at 00:36:12 shows Châtillon was not surrounded. The German heat map scored the damaged region in round 19 at 00:36:12. That does not show the attacked flag or prove a complete forecast reached the panel. The client found the Lua files, but the archived logs contain no selection trace.

## Evidence boundary

The integrated 0.30 archive was built from `a03498da` (ZIP SHA-256 `0e80cba27c8185e9610736d493f940e2f571448ae67cca4d499666462adb722d`). One normal activation restart. Tester1 made all six Soldier start inputs by hand and did not attempt replay. A later audit found 47 of 56 reference pictures missing, including the manager and Soldier start references. Those routes would have refused before input. This visit neither tests replay nor warrants another battle. No second May, protected-sector drill, update test, promotion or release. The runner recorded all twelve engine files and the activation marker. [P247a](../rules/run-game-test.md) stopped before launch and supplies no gameplay evidence.

The loader checks disagree. Gemini matched `client-step4-704.log` and `step4-712.log` by hand to build 17044257 and `a03498da` and passed the paired read. The later `dll-regrade` check at 02:41 UTC failed with `MALFORMED_LOADER_LOG`. Keep both verdicts. The manual read does not make the automatic check pass, and that check does not grade the orders or rifle hits.

## The gap beside the stars · offline

In picture 69 the stars end near x=567 and morale starts near x=688 at 1280×720. A label stretching to the right edge would cross morale. The tabs below and the panel edge above leave no full line. [The panel test](../../tools/lua/test_star_recovery.lua) approximates those edges and supplies an eligible June row. It checks a tentative July date, August if attacked, no date in a tighter gap and the full sentence if space returns. These are not measured widget bounds. Neither the row nor its delivery is proved for this visit. Check the date during the next normal campaign, not by replaying Signal.
