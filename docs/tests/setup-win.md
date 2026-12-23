# A battle for setup must not decide the experiment

**TEST only · 23 Dec.** [P132d](old-line.md) had all six points split equally at the live census. Waiting for the clock and accepting an offer later let the Germans take a flag. The victory was too small and the campaign never reached Ornes. [Owner rule](../../OWNER-DECISIONS.md#active-rules): remove the fight as a condition of setup. Never script the fight we are measuring.

## Where the win comes from

- New `--TEST ornes` build only. Do **not** change the sealed P132 package in place. Use May and June **setup** attacks, not a defence, July, September, a loaded tactical battle or an ordinary player build. A future German kit must prove the seats separately. No launch authority here.
- At Begin require the right field, campaign and seats, tied 3/6 each, a fresh 30-minute objective and undecided stock result. Keep the normal paid orders, wound, receipts and complete opening packet. June and September allow 5–10 regulars with exact Supply change; aim at three at each flag and two in HQ. July remains two in HQ. Distinguish visible orders from inferred counts. No flag can be ceded during setup.
- Count 60 completed stock timer callbacks from Battle. Recheck the live works, including the May strip or June dig. Require an armed pre-cache reader. In **that callback**, recheck the seats, tied points, objective, result and handler; send the accepted surrender choice directly to the stock script handler **once**. There is no dialog, elapsed-clock wait, fallback offer, score edit, star edit or forced resume. A failed dispatch is spent. Do not keep fighting for a result.
- Build 17044257, `FAR_20x22_MAP_03.lua:2716,2783–2810`: the handler matches `ScriptString` and requests ownership of the other side’s objectives for SideA. Stock signals, not the caller, must settle them. Require dispatch, a real 6/0 result with the stock sweep value at pre-cache, both full packets, end statistics, Great Victory, unchanged holders and **one actual star lost** by the target. Stop on a missing receipt, lost flag, unsupported work, missing signal, Lua error or lesser victory. Do not count an accepted choice or a script message as proof.

## Evidence required before reuse

Compare the clicked and direct paths offline with both seats on a six-point map, including a silent signal path. Check the registered Hooks and Field observers too. Then use a short, separately agreed campaign opener with no save required. Show the live order, dispatch and ownership sequence and record the actual campaign result before making another visit depend on it. This is a setup proof, not a mechanic or an AI assessment.

**Offline result.** On build 17044257 the six-point replay reached the same stock result with both choices on each seat. With no ownership signals there was no sweep. The Hooks and Field replays also observed the direct choice. These are separate observer checks, not two extra scripts in the campaign. A mock clock, a simulated signal or a scored replay cannot establish the live award.

## P134 · two separate questions

- **Is July still playable?** a–c, 20 minutes. Exact P132 archive, verify the kept July fixture, select it explicitly with mismatch off. Check manual load, July turn 20, 146/41/8 matched at depth 2, Verdun 3 and Thionville 2. Close. No fallback, End Turn or new save.
- **Can we make May reliable?** d–f, 30 minutes. New process and new TEST archive. [May](recovery.md#one-campaign-two-processes) through first return only. Hold in deployment until Tester2 confirms the separate [stock skirmish](../SANITY.md#side-job) was skipped or fully drained. Cue by minute 9 only with ≥21 minutes left and ≥9 GB free. Allow 9 minutes, keep the last 12 for May. An abnormal clock or frame time invalidates the test. One regular, X empty. Require the live wound, direct choice from 3/3 at tick 60, stock 6/0 and 7, both packet receipts, Great Victory and Thionville 4 → 3. No choice by hand, June or save.

Grade separately. A missing listing can end the first check without costing the second. Record incidental misses. Stop the affected check at a wrong load, missing essential receipt, failed setup or wrong result. The next letter within a trio is for a confirmed pre-input frame-2 freeze only, after STOP and full cleanup. Three consecutive freezes, loss of custody, unsafe or unknown state stop both. Keep [startup, watch and shutdown rules](old-line.md) for every process.
