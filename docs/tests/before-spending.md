# Which battlefield lies ahead of Verdun? · P264, 29–30 December

Can the player tell which ground an army would fight on **before** ordering an attack? The [defence of Signal](signal.md) showed a name at deployment. By then it was too late to choose another destination.

## Two starts, one campaign

The lead put the tester’s name one word late in the P264a start order. The launcher rejected it before the game opened. Tester1 stopped, the seat drained and Gemini restored the original files. Replaying that order offline reproduced the refusal. Moving the tester’s name into fourth place fixed it. The same check still rejected a duplicate order and honoured a later stop.

P264b used a fresh order, the same Tester1 and the same `f2332cf4` package. Only V2 was loaded (original 07). The player chose the Allies, May 1916 and Elite, without customising the difficulty (19–22). Numbers refer to the private P264b originals.

## Before the first order

**May, 30–39.** New Research Grants raised the research balance from one to two. Hiring carts for Amiens cost 400 Gold, leaving 5,600. Neither event touched the 2,000 national Supply. That is the balance to compare before and after the two selections, not a deployment allowance.

**The alternatives.** At full strength [Longwy](../FRONT.md) puts the French below the brook at Beuveille. A loss there moves the fighting to La Caure. At three stars [Metz](vionville.md) leads into the valley at Vionville. The relevant stars belong to the destination, not to Verdun.

**Longwy, 40–42.** Tester1 selected the German region with the primary button. The two-star panel read **Beuveille** between the stars and morale. Supply stayed at 2,000. Moving the pointer over Metz did not change the selection. Picture 42 still showed Longwy, as it should.

**Metz, 43–45.** Selecting Metz replaced Longwy and cleared Beuveille, but **Vionville never appeared**. There was a clipped date beside the three filled stars, just before the morale penalty. Both Metz and friendly Verdun were at **3/4**. The bottoms of the letters in `Jun 1916?` were missing on both panels, beside negative morale at Metz and positive morale at Verdun. The server’s region 19 record confirms the stars in 45, correcting the initial 2/3 reading. The balance was still 2,000. The player preferred Longwy on the information available: it was the only destination that named the ground.

These are separate defects. In `f2332cf4` a fresh recovery forecast wins the entire label, even when the field reply arrives. A taller label alone cannot reveal Vionville. Conversely, seeing part of a month on the screen does not prove which month a star would actually return.

## A separate attack decision

**Checkpoint, 46–53.** The manual save appeared above the earlier autosave. Separately, the runner confirmed registration of `P264-PREVIEW` against this package after the session (line 2282).

**Verdun to Metz, 57–64.** The resumed map still showed 2,000 national Supply. The player ordered an attack from Verdun. The panel quoted 100 for the attack, 900 from the corps and up to 600 more for the battle. At deployment the two counters showed 1,125 and 375, together 1,500. That is a tactical allowance, not evidence that the campaign deducted exactly 100.

The heading now read **Attacking Metz: Vionville**. The player finally saw the name, but only after committing. The battle loaded the Flavigny approach at three stars, depth two. No firing trench was bought and the player did not begin the battle. Pictures 65–73 show the return and exit.

## What counted

**Gemini’s independent decision:** the comparison failed. A correct name at Longwy and a correct heading after committing to Metz cannot stand in for two names before the choice. The separate checkpoint, order and arrival at Flavigny passed. Neither a paid trench nor recovery in June was tested.

**Run record.** One client started. The original loader records for server 420 and client 372 each show one attachment to `f2332cf4`, build 17044257. Both matched the package and armed. The server reported 172 entries and nine hooks, the client four hooks. The older checker still returned 1: it rejected the 16-line client record as malformed and expected six server hooks. Gemini kept both failures and read the originals separately. The session ended with status zero, no Lua errors and no programs left. Both copies returned to stock.

## Metz or Stenay? · P266a, 30 December

**The date is legible. The battlefield is still missing.** Gemini checked all three 1280×720 originals independently. Each selection replaced the previous panel. On all three the line read **Jun 1916?**, including the question mark. The letters were complete, clear of the stars, morale and tabs. None showed even a fragment of the battlefield name. That is absence, not evidence that the longer line would fit.

Tester1 started a new Allied campaign on Elite in May 1916, with only V2 loaded (04 and 16). After the compulsory 400 Gold for carts, the player had 5,600 Gold, 2,000 Supply and two research points (31). The panel choices cost nothing:

- **Metz (33).** Three of four stars, nine German corps of unknown composition and −15 morale. The player could not see **Vionville**.
- **Verdun (35).** Three of four stars, French and British defenders, +30 morale and 600 of 900 local Supply. The player could not see the ground they would defend, **Bois des Caures**.
- **Stenay (37).** Three of four stars, six German corps of unknown composition and −15 morale. The player could not see **Chassogne**.

The player preferred **Stenay** on numbers alone, six corps against nine. National Supply still read 2,000. There was no attack, turn advance or test of when a star actually returned. The pictures do not say whether the field reply arrived, the panel reserved too much width or the text formatter refused the longer line.

**Exit failed.** The lead called for an early exit without the optional save. The tester checked status but did not read the new directions during the run. The exit request never reached the player, who continued to the save screen. Status does not replace reading the board. Original 45 shows a new manual entry above the autosave. The hour ran out at the quit confirmation (49). The runner ended with status 4, not a normal exit. It did not register `P266-DISTRICT`. Do not plan a continuation from the visible entry. The tester stopped without further input. The runner confirmed drain and restoration (lines 3217–3225). Three notices concerned a process that had already disappeared. Gemini withdrew the test files and confirmed both copies were back to stock.

**Receipts.** Revision `8612827f`, package `507f6fb9`, build 17044257. The older checker returned 1. It rejected the seven-line client record as malformed, expected six server hooks and correctly reported the unclean exit. The original server 424 and client 376 records each showed one matching attachment. The server armed nine hooks over 172 entries and the client armed four. There were no Lua errors. These records cannot turn the exit into a pass or supply a missing name.

## Chassogne before the order · P267a, 30 December

**The player could see both the ground and the tentative date.** Gemini checked the Stenay panel in picture 26 at 1280×720, before the attack. At three of four stars it read **Chassogne · Jun 1916?**. The letters and question mark were complete, clear of the stars, morale and tabs. Selecting Stenay left Supply at 2,000, Gold at 5,600, research at two and national will at 580/580 (24 and 26). This establishes one readable destination, not the date a star actually returned or the fit of every name.

The player started an Allied campaign on Elite in May 1916 (06 and 14) and made a manual checkpoint **before** ordering the attack. The entry at 07:43:04 in picture 32 is not the earlier autosave. The runner verified and registered `P267-CHASSOGNE`. It contains no trench built during this attack.

- **Order.** Picture 37 showed Sainte-Menehould → Stenay, 540 from corps plus a draw of 400, total 940. The attack cost was 100. The Allied deployment opened on **Attacking Stenay: Chassogne** with 705 + 235 and 0/30 (39 and 43). The server bound region 33, depth 2 to `V2_STENAY_D1_CHASSOGNE_1916`.
- **Ground.** North-east of headquarters the player paid two Supply for a north-facing Basic firing trench. Pictures 44 and 48 show the quote and the change to 703 + 235 before any troops deployed. A French infantry company then occupied one of the two places (52). Supply fell to 700 + 235, the card count from 60 to 59 and deployment rose to 1/30. There was no Begin, combat or settlement. Whether that lane can cover a push remains open.

**Receipts.** Build 17044257, source `bad9c88f`, package `5cd78db2`, maps `df9abbc4`, engine `91d1bb8a`. The old checker returned 1 (`MALFORMED_LOADER_LOG`), rejecting the client format and the server hook count. Gemini read the originals separately: server 428 armed nine hooks, loaded all 31 modules and started a fresh campaign. Client 380 armed four hooks with Held Ground on and scars off. There were no Lua errors. All 13 opening observations matched. Exit returned zero, the game drained and both copies returned to stock.
