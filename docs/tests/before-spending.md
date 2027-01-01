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

## Out of the trench · P268a, 30 December

**The assault left cover. The other two companies stayed put.** At 18:24 the selected French company showed 225 men, full morale and 40% cover (62). The player ordered it towards German point Y. At 17:48 the company was moving north with all 225 men, now at 0% cover (64). By 16:47 the count had fallen from three companies to two. A was red. Y was still red. At 15:37 the forward trench and headquarters each held one company of 225 (66 and 68).

**This was a fresh attack, not a restored trench.** With only 0.31 loaded, the player selected the manual May entry at 07:43:04, without an override (06, 17 and 19). The map opened at 580/580 national will, 5,600 Gold, 2,000 Supply and two research points (22). The same 540 + 400 offer led to **Attacking Stenay: Chassogne** (29 and 33). The player paid two Supply for a new Basic trench north-east of headquarters and three each for three French infantry companies. Two occupied the new trench and one guarded headquarters. That left 694 + 235 for the battle (39, 52 and 59).

**Did the trench cover the advance?** Not this time. Gemini matched the assault company to the battle log. Before the ceasefire decision, German infantry scored 75 rifle hits and the assault company was lost. The log shows no French hits or artillery hits in that interval. A crater in 66 cannot identify the weapon. The German capture of A is a separate event. This does not measure the protection of other trenches or the balance of the battle.

**The casualty report includes later fighting.** The player requested a ceasefire. Held Ground stopped recording changes at 09:18:44 UTC with A in German hands. Fighting continued in the server log from 09:18:57 to 09:19:48. The support company and guard also fell. Do not charge the whole report to the initial advance.

**What did the loss cost?** The game accepted the ceasefire and scored the loss 540 to 1,900 (72 and 74). The result showed −3/+3 national will before honours and 62.7 to replenish the Allies. On return the report said −63 Gold. The balances tell a slightly different story (78 and 80):

- National will ended at 579/591. Stenay remained German with three of four stars.
- Gold fell by **62**, from 5,600 to 5,538. Supply rose by **100**, from 2,000 to 2,100. Research stayed at two.

**Independent review.** Gemini confirmed the advance, loss and ordinary campaign return on 30 December. The server distinguished the manual load from the tactical return. It kept Chassogne (`33:2`) as the last field and recorded A. The warning about an empty or incomplete line concerned the neighbouring depth (`33:3`), not the map played. No return visit, second order or turn change. Nothing here establishes persistence or star recovery.

The legacy loader check exited 1 (`MALFORMED_LOADER_LOG`). Keep that disagreement: the old check expects server records, but the client has its own log. Gemini read both originals separately. The server logged no engine Lua errors, the client had Held Ground on and scars off, all 13 open observations were present and the game closed normally. Both copies returned to stock.

## Waiting for the next star · P269a, 30 December

**Both May estimates survived the manual load.** With only 0.31 loaded, the player chose the manual 07:43:04 entry with no override (05, 15 and 19). The German panels both showed three stars out of four and −15 morale. Metz read **Vionville · Jun 1916?** beside nine corps (21). Stenay read **Chassogne · Jun 1916?** beside six (23). Neither caption was clipped. The player held both orders.

**The fighting was elsewhere.** Two German attacks hit Châtillon-sur-Marne. A major loss against Rethel cost 80 Gold and 100 Supply. The stalemate against Vouziers cost 66 and 100 more. Before June income the balances were 5,454 and 1,800, with national will at 556/568. The town has two stars, not the three in the operator note. It showed one left after the loss, but the server recorded two of two again for the second automatic battle. Keep that discrepancy separate from both forecasts.

**The June notice is not a settled panel.** A hollow fourth star at Metz looked filled at map scale (37–38). Do not count it as a recovery. See the correction below. Neither had been attacked. The tester lost contact before Continue. The progress guard closed the game after 225 seconds without a new observation (status 75). No fresh selection, date removal, established cause or June choice. Compare each town to its own May reading in a fresh run, not to this notice.

Gemini graded this run incomplete. The server recorded the manual load and both automatic battles at Jonquery. The same package and engine as P268a opened all 13 expected files. No engine Lua errors. The legacy check still rejected the loader log (`MALFORMED_LOADER_LOG`). Drain, restoration and both stock copies were confirmed.

## Metz after a quiet May · P269b, 30 December

**The opening estimate was a month early.** In May, the selected Metz panel showed **Vionville · Jun 1916?**, three stars out of four, −15 morale and nine corps (23). Stenay read **Chassogne · Jun 1916?** at three of four (25). The player held both attacks. Rethel and Vouziers attacked Châtillon-sur-Marne, not either candidate. After the notices cleared in June the player selected Metz again (43–46). Still three of four, now +0 morale, five corps and **Vionville · Jul 1916?**. The extra month matters: waiting did not cost the chance to fight at Vionville.

Gemini confirmed the error from these two selections and corrected the earlier map reading. A hollow fourth star looked gold. The progress guard closed this run before a June Stenay selection. The later note about hovering over Stenay was outside the live window. No proof of a fourth star, date removal or July recovery. The May load reported zero errors. The separate legacy loader check rejected the log (`MALFORMED_LOADER_LOG`). The panel comparison stands, not a loader pass.

**Next check.** The 1916 scenario marks six damaged districts as attacked at the start. Treat that first month as spent for the estimate only. Neither the reason for the heat map’s quiet reading nor the exact native recovery timer is known. Compare Metz and Stenay before and after a quiet May, selecting Stenay first in June. Judge each town on its own panels. At three stars the July estimate should hold. At four, look for the place alone.

## Two roads from Villers-Bretonneux · P270b, 30 December

**The player preferred Péronne.** In the Allied Elite May 1916 start, Villers-Bretonneux had one ready British corps, 400 local Supply out of 900 and two German neighbours (33). Péronne showed three corps, −15 morale, three filled stars and an empty fourth. The line **Hardécourt · Jul 1916?** fit beside the stars, including the accent, separator and question mark (35). Noyon had four corps, +0 morale and two stars out of two. Selecting it replaced the whole line with **Pimprez**, with no date (38). Selecting Péronne again restored the original line (40).

The player favoured the weaker morale and smaller garrison while Péronne was still damaged. The makeup of both garrisons was unknown. National Supply stayed at 2,000 through the comparison. No order, price, tactical destination or July recovery was tested. The date is an estimate, not a deadline.

**Gemini passed the comparison independently.** The player saved once before advancing May (44, 48). The new manual row matched the runner’s registered `P270-HARDECOURT` checkpoint, not either older row. The next comparison can therefore use the same army and balances. A successful capture is not evidence of a load.

The first checked menu step handed back without clicking. The player continued manually, then all seven checked Elite setup steps ran. The game closed normally, the runner restored the profile and removed V2, and all thirteen opening observations were present. No Lua error appeared. The old checker still rejected the two loader record formats (C1 and C2). Gemini checked the raw records separately: all 31 campaign modules opened, the client armed the bridge and Held Ground, and scars were off.

## Waiting on two fronts · P272a, 30 December

The player loaded P270b’s May checkpoint on `8b2d0d7c` (15, override off). With six German corps at Stenay and nine at Metz, the player preferred Stenay. Two French positions could reach it: Verdun with three ready corps and Sainte-Menehould with one (21, 23). The player held both, then checked the same approaches in June (57, 58). Neither had changed readiness or local Supply.

| Selected German district | May | June | Line on both selections |
| --- | --- | --- | --- |
| Metz | 25 · 9 corps, −15 morale | 55 · 5 corps, +0 | Vionville · Jul 1916? |
| Stenay | 27 · 6 corps, −15 morale | 51 · 4 corps, +0 | Chassogne · Jul 1916? |

All four panels showed **three filled stars and one hollow**. The June selections reversed the order. Neither date slipped a month. Stenay remained the choice, although the difference fell from three corps to one. Neither composition was known. The player did not advance to July, so the fourth star remains untested.

The front was not quiet everywhere. Rethel and Vouziers attacked Châtillon-sur-Marne. The first defeat cost a star (34). The second report showed no further loss (40). The operator counted three slots, but the town has only two. The two results cost 154 Gold and 200 Supply. After income and the return of the Amiens carts, 5,600 Gold and 2,000 Supply had become 6,346 and 1,850. No voluntary order or purchase explains that loss of Supply.

**Gemini passed both comparisons independently.** The runner matched the old archive and engine. The server identified a manual load, cleared transient state and loaded all 31 modules. The legacy checker still rejected the two loader formats (C1 and C2). The raw records matched the server and client hooks. There were no Lua errors. The runner saw all thirteen opening observations, restored the profile and verified stock files on exit. The registered May checkpoint was unchanged.

## The road to Hardécourt · P273a, 30 December

**Gemini confirmed the deployment, not the advance.** From the same May checkpoint (16, 20), one Allied corps at Villers-Bretonneux could attack Péronne for 100 Supply. The preview showed three opposing corps, strength unknown, and 900 + 400 Supply available (31). The destination still had three of four stars. The server sent the attack to Hardécourt, depth 2, the field named on the campaign map.

The player chose the open road from A to X over the wooded approach from B to Y (40, 42). A north-facing firing trench just northwest of A cost two Supply (49). Two companies occupied it. A third guarded headquarters (59). The player spent 17 in all and began with 1,283 Supply and three full companies (65).

Picture 69 shows the right company selected, 225 strong, morale 100%, cover 40%, with its firing arc along the road. **Selection is not movement.** A percent sign in the observation broke the tester’s log entry. The guard shut down before an advance order. The server logged a German capture of B at the time of the stop. That does not explain the capture or establish the outcome. No settlement or persistence claim.

The opening checks matched all thirteen observations. There were no Lua errors. The legacy checker rejected both loader formats and correctly reported an unclean exit. The guarded drain restored the profile and stock files. The May checkpoint was unchanged.

## Out onto the road · P273b, 30 December

After the manual load, the player committed one corps from Villers-Bretonneux against three at Péronne. The preview predicted a loss (23). The player fought at Hardécourt instead (27). A north-facing Basic trench northwest of A cost two Supply. Two British companies manned it. A third went to headquarters. The three companies cost five each, leaving 958 + 325 Supply at deployment and 1,283 in battle (32–46).

**The company reached the road. It did not reach X.** At 18:03 on the battle clock both companies were still in the trench (48). The player ordered the right company north as B fell and headquarters came under attack (49–50). Picture 51 shows the company crossing the spur. By 15:45 it was on the road. The other company stayed in the trench (52). The moving company still had 225 men and 100% morale. Its displayed cover fell from 40% to 25% and then to zero. This measures the cost in cover of leaving the trench, not enemy fire or a terrain bonus.

By then B and headquarters were both red. The rout ended the battle before the player could request a ceasefire (53). The report listed A, B and headquarters for the Central Powers. The score was 580 to 3,940, a Great Loss (55). The report showed −10 and +10 National Will. The May campaign map instead went from 580 each to 570 and 598 (19, 59, 61). Do not attribute the extra eight to this battle without a separate cause. Gold fell from 5,600 to 5,542 and Supply from 2,000 to 1,900. Péronne remained German with three of four stars. This is a return from battle, not a second visit to the trench.

The player reached a usable campaign map but did not finish the exit. The runner stopped the game at the time limit after the three-minute exit allowance (status 4). It confirmed client drain and restoration. All 13 extension checks were present and the engine log contained no Lua error lines. This was not a normal exit.

**Gemini confirmed the advance, settlement and return.** No contact was visible through picture 52. The German captures registered in order: B at battle second 166, headquarters at 275 and A at 536. The field closed without a fallback. The May checkpoint remained byte for byte unchanged. The older checker rejected the two loader formats and the unclean exit. Neither the pictures nor the logs establish who fired on the advancing company later.

## The July opening · P274a, 30 December

**Waiting cost the chance to attack two damaged districts.** From the same Allied May checkpoint, the player let the enemy act twice. In May, six German corps at Stenay looked a better prospect than nine at Metz. By June the difference had narrowed. The player preferred to send three ready corps from Verdun with 600 of 900 local Supply against five at Metz, rather than one from Sainte-Menehould with 400 of 540 against four at Stenay (60, 62). These are two approaches, not an exhaustive list of possible orders. The enemy formations were unknown.

| German district | May selection | June selection | July selection |
| --- | --- | --- | --- |
| Stenay | 24 · 3/4, 6 corps | 58 · 3/4, 4 corps | 82 · 4/4, 4 corps |
| Metz | 22 · 3/4, 9 corps | 56 · 3/4, 5 corps | 84 · 4/4, 5 corps |

The May and June labels were **Chassogne · Jul 1916?** and **Vionville · Jul 1916?**. In July the player selected Stenay first, then Metz, after dismissing the new turn notice. Both fourth stars looked solid. Neither the old name nor the estimate remained. Morale had already returned from −15 to +0 in June. It did not predict which month the fourth star would fill.

**Holding fire did not preserve Supply.** In May, Rethel and Vouziers attacked Châtillon-sur-Marne. In June they attacked it again in the opposite order (43, 46, 73, 76). Those four automatic defences cost 304 Gold and 400 Supply. The Amiens carts returned 50 Supply. Two monthly incomes added 1,800 Gold and four research points.

| After reports | Gold | National Supply | Research | National Will, Allied / Central |
| --- | ---: | ---: | ---: | ---: |
| May load (20) | 5,600 | 2,000 | 2 | 580 / 580 |
| June (70) | 6,350 | 1,850 | 4 | 553 / 570 |
| July (88) | 7,096 | 1,650 | 6 | 511 / 552 |

Spies cost five Allied will and the Arab Revolt restored five in June. The July map showed 521 / 562 before the Somme bulletin and 511 / 552 afterwards. No voluntary attack, new save or August advance. The selections do not establish a tactical destination after recovery.

**Would the player still choose Verdun?** The June advantage in ready troops and local Supply decided the choice then. The player still favoured Verdun after seeing that neither enemy garrison had grown. That judgement used the June approach panels. Neither friendly approach was selected again in July, so the June counts cannot be carried forward. The player quit without saving and closed the game normally (89–97). The runner confirmed restoration.

Gemini confirmed both July recoveries against the May and June panels. The four automatic battles all resolved at Châtillon-sur-Marne, a two-star district. None tested the next battlefield at Stenay or Metz. The May checkpoint was unchanged. The old log checker still rejected the client log format and hook count.

## Which part of the Marne gets help first? · P278a, 31 December

The player would reinforce **Châtillon-sur-Marne** first. It took both attacks in May and had the smallest garrison of the three districts. Helping the centre first would leave Sainte-Menehould in the east to face another possible attack without help. The player moved no corps and bought nothing.

**Châtillon kept both stars.** The first reading mistook a filled star for a hollow one. In the enlarged June view (55), compare the two filled stars above Châtillon with the hollow one at Soissons. Both automatic battles also recorded two stars out of two at field selection. Neither battle tested the next depth.

From the same manual May save on Allied Elite, the player inspected three French districts before and after the turn (32, 34, 36 and 55, 57, 59). Châtillon still had two ready corps and local Supply of 400/360. Château-Thierry to the west kept four stars and four ready corps (600/720). Sainte-Menehould kept two stars and three ready corps (400/540).

Eight corps from Rethel attacked first. Five from Vouziers followed against the tired defenders. The two automatic defeats cost 154 Gold, 200 national Supply and 32 Allied will. June’s income and events left 6,346 Gold, 1,850 national Supply and 543 Allied will. Gemini corrected the comparison after the picture audit. The case for helping the centre rests on the attacks and garrison sizes, not a lost star or a forecast.

## Two approaches to Noyon · P280a, 31 December

**The player held both armies.** No battle window appeared on either approach, so there was no price or forecast to compare. Gemini confirmed the starting positions and clean exit, but the choice of attack remains unanswered.

In the same May save, German Noyon had both stars and four corps. French Compiègne had all three stars, six French corps and one British corps, with Supply at 400/760. Soissons had three of four stars and four French infantry corps, with Supply at 600/720. Committing the latter would expose a damaged district facing Laon.

A curved green arrow from Compiègne faded (originals 23–24). From Soissons the player saw a small green marker near Noyon (28). Neither sign proves that the game accepted an order. No troops, money or Supply moved. The player neither fought nor advanced the turn.

**The first right-click previews the order.** Right-click the same destination name again while the arrow is green to open Battlefield Deployment. In a fresh May campaign (P279a, pictures 75–76), the British did this from Villers-Bretonneux and saw an attack cost of 100 Supply and a forecast of Major Loss against Noyon’s four corps. That quote belongs to the British approach alone. Neither French approach here reached confirmation. There is no evidence of a fault in the mod or the Noyon map.

## Rethel and the Marne · 31 December

**Earlier attacks.** P282b reached Marvaux from Sainte-Menehould. Vouziers retained both stars. P284a used the approved Lille fallback when Ghent was off screen. It showed fighting and a barrage for a shorter sample than planned (4:36 of 5:00). No Ghent result. P285a reached Bergnicourt with only two infantry companies and made no enemy contact.

**P286c, Longwy.** From Verdun the player attacked two-star Longwy despite a forecast of Minor Loss. At Beuveille four French infantry companies deployed with a Heavy and a Field Gun. The first company’s displayed cover dropped from 40% in the trench to 25% moving towards X. It was lost in the craters. B fell while the reserve stayed sheltered. A Precision Barrage on the contested ground cost eight Supply, from 1,326 to 1,318. Gemini confirmed 7:57 on the battle clock. No inference about which weapon killed the company.

**P287a, Rethel.** The player attacked from Châtillon. Rethel had both stars. The campaign and the field agreed on Bergnicourt. Four French infantry companies and two Basic firing trenches went in without the planned guns. The Germans took A. Two French companies pushed past B towards Y and were lost. Gemini confirmed contact and a clean return without saving. The incomplete setup cannot tell us how a supported attack would have fared.

**P288a and P288b, Jonquery.** In the first run the German attack reached deployment at two-star Châtillon, but the old timer ended the test before Begin. In the second run, were the full companies seen at A after the retreat new arrivals?

Gemini matched company identities against the opening roster and combat records. All seven German companies fighting at A at 06:52–06:28 were present at setup. Two other German infantry companies really did enter after losses at B, **before** the retreat banner at 13:17. Both fought the same French company later. Neither was in that group at A. No German ground company first appeared after the banner. This distinguishes fresh units from survivors. It does not establish why the AI called them in or how it paid for them.
