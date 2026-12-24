# P219 · What comes back to Amiens in June?

**One launch, copy 1.** Only `V2_TEST amiens` (`python3 -B -m tools.finish --TEST amiens`). No engine add-on. Two fresh Allied Soldier starts in May 1916. No spending beyond the two choices, no orders or tactical battles. If attacked, auto-resolve. Stop on any save mismatch, safety limit or required battle. Do not replay a miss.

1. **Hire carts.** Capture the May terms above CHOOSE. Take the carts and Continue. Save as `P219Carts` after the order settles. A pre-choice load cannot substitute for the second start: [the opening](../../mod/Data/luaversions/current/lua/MapScripts/V2_Bread.lua) requires a fresh campaign. [E104](E104.md) already checked the two debits.
2. **Once, in May.** Research → World Stage. Capture the Intelligence Warfare I hint (“Research Agent Housing to send a second mission”), the node named **Agent Housing**, and its tooltip (Safe House I and two new missions per turn). Do not research, build or spy. If obscured, note it and continue. [Earlier finding](intel.md#before-any-integration).
3. **End Turn once.** Capture the June opening, receipts, top bar before and after Continue and the settled budget. Carts should bring **50 national Supply** and no Gold. Capture any other report that affects the same balance. No July.
4. **Open stores.** Return to the main menu, start the other fresh campaign and send army stores. Save as `P219Stores` after the order settles. End Turn once and record the June evidence as before: **100 Gold** and no Supply. Save after the receipt as `P219June`. From the menu manually select that exact save (never Continue Campaign directly); let reports settle. Capture unchanged balances and no second settlement. Exit normally.

## Evidence for the graders

Keep the time, branch and save name with each screenshot. Match `V2 bread May choice` 0/1 and the server debit to CARTS/STORES respectively. Check for `V2 bread stop`, `V2 bread requested`, the native event and amount, separating the budget change from income, losses and other grants. A request alone does not prove payment. Require legible terms and one matching receipt per order, never both or another after reload. Record the [research wording](intel.md) separately. No claim about a complete crisis, espionage balance or other starts.

## 24 Dec · P219

Claude and Gemini passed **Carts**. In `05c–05e`, 6,000 Gold fell to 5,600 and Supply held at 2,000. After the forced battle and June income, `10c` and `11` isolate **+50 Supply**, 1,900 → 1,950, with 6,726 Gold unchanged. `MBL_Log_0.txt:163,349` names Bread and Carts. The second campaign replaced the first server log. No claim about a printed choice index. The research shots did not show the hints.

**Stores failed before the choice.** `MBL_Log_0.txt:540–549` shows the grant, then The Road to Sedan. `InstanceLog_16000.txt:50289,50299` puts the new popup 1.798 seconds after close. The two-second timer had not fired. The old rule treated this fifth notification as an invalid opening. `15c–15d` show 6,000 Gold, 2,000 Supply and no offer. No second June or reload. Clean exit and restoration. Both graders called this a mod bug.

## P219b · Only the missing branch

One copy-1 launch, same plain TEST recipe. **Stores only** from one fresh Allied 1916 Soldier campaign. When the grant closes, open the first unread objective promptly if available. Do not dismiss Bread instead. Record the timing and the order of notices. Let an open objective finish, then require exactly one offer. Do not restart for a particular random draw or popup order. Capture the terms, choose Stores and Continue. Record the 200 Supply debit and make a fresh May save.

Capture the missing research text in May using `game-click --hover X Y` on each node and wait for each tooltip. No clicks to purchase. Then do only step 4's June receipt, settled save and single manual reload. Use a new row at each save, noting the actual on-screen name, time and balances. No overwrite. No Carts, July or second start. Keep the same evidence, abort and safety rules as above.

## 24 Dec · P219b

Both graders passed the repaired May opening and research text. Belgian Liberation came first. Bread then arrived once. `04c`, `05b` and `MBL_Log_0.txt:272–275` distinguish the promise from the payment: 6,000 Gold held and Supply fell from 2,000 to 1,800. `06c–06d` show the Intelligence Warfare I hint and **Agent Housing** title and tooltip, still two research points. No purchase.

After the forced Châtillon defence, `InstanceLog_16000.txt:68035–37` recorded Continue. The server assessed further attacks through region 62 at 19:37:17, then only ticks and pings were visible. The log also reports dropped messages. No June, no cause established. The lead stopped the session after a gap in operator observations. Exit 75, client drained, guard restored, no May export.

## P219c · Stores after a May reload

Final attempt, same plain ZIP. The guard restored the original saves, so start one fresh Allied Soldier campaign for setup. No research. Choose Stores, then create just **one** new manual slot in settled May. Record its label, time and balances. Use `--capture-fixture P219-C-STORES` for that one slot on clean exit. From the menu load that exact May save once, not Continue. Require unchanged balances and no second debit. End Turn once. Isolate the June receipt **+100 Gold, no Supply** using the title, text and balances on either side of Continue. No June save, July or repeat. Observe every 30–45 seconds. Stop at a repeat stall. An unobserved return stays open for the full campaign.

## 24 Dec · P219c

Gemini passed the reload and June receipt. `04` → `05b`: one May debit, 2,000 → 1,800 Supply. `07c` selects the manual May slot at 19:56:25. `08b` still shows 6,000 Gold, 1,800 Supply and two research points, with no second debit. The defence cost 70 Gold and 100 Supply. June income added 1,200 Gold. After Spies Everywhere, `11`, `11b` and `12` isolate **Amiens repays the army**: 7,130 → 7,230 Gold, 1,700 Supply unchanged. `MBL_Log_0.txt` shows Bread at 19:55:27 and Stores at 19:59:17, each removed after completion. No June save or July. Exit 0, restoration confirmed and the guard verified the single May fixture `P219-C-STORES` against the same P219b kit. This was not a reload after payment.
