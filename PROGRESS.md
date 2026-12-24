# V2 feature ledger · 24 December 2026 · day 10

**Mechanics verified in-game: 7** ([ledger](features.json)). Latest: [home front choices](docs/tests/E104.md) at 2026-12-21T01:13:00Z. 48 h after that result: **2026-12-23T01:13:00Z**.

24 Dec · **[P218a](docs/tests/march.md), June.** Claude saw the Great Victory at Thionville (4 → 3) and the right June field but no captured line. Claude confirmed the native loader returned `History.lua` for `Mechanics/history.lua`. Push failed; card and return untested. The campaign recovered to 4/4. August loaded the 1918 stock surface at age 20, count 2. The run closed cleanly but retained no named save.

24 Dec · **[Allied chain](docs/tests/march.md), offline.** Sealed `e7fdd285af2a`. Both Lua hosts before sealing and the extracted kit used P109o rows. After 34 June placements, both a paid turn and free Keep reached 134 return placements and two native commands. Repeated across an unrelated visit and simulated cold load. Card, payment, return and engine actions were doubles, not play.

24 Dec · **Landing, offline.** The P109n reports give 33 movable works besides HQ. A hypothetical advance from P216a gives none: leave stock alone. Both seats exercised with stale object and changed-command controls. No new play evidence.

24 Dec · **P218a preparation.** The three-battle estimate is 31–42 minutes. Aim for 40. The guarded limit is now 120 minutes. No launch or switch from the PR.

24 Dec · **P217a, Day 10.** Gemini and Claude passed hidden copy 1, `v2-day10` at `864f5cc4`, no DLL. Allied Trainee reached controllable June after one End Turn. Clean exit, settings retained. Replay declined the menu without clicking (8.92 over 8). Manual guarded input, no replay credit. No mechanic promoted.

24 Dec · The [offline campaign observer](ARCHITECTURE.md#deep-front) retained five fields through a simulated reload. A missing report retired its offer without erasing other fields. No game save test of the archive yet.

24 Dec · **Push receipt, offline.** Both approaches checked against two successive field readings, including a cold copy and a skipped battle. No live suppression or player advance.

24 Dec · **[First player return, P216a/b](docs/tests/first-return.md#24-dec--p216) passed.** Gemini and Claude confirmed both player digs at Ornes after a hold, manual save, full restart and June return. The joined pair, two HQs and one enemy work matched. The other enemy work was upgraded in deployment. The pilot stopped recording there. The fix matches all six offline. No damage, third month, paid turn or player push shown. No promotion.

24 Dec · [P215a](docs/tests/first-return.md#24-dec--first-player-attempt) held and saved without recording a line. No June attempt. P216 began again after the command type fix.

24 Dec · G6: Claude accepted the Meaux stream, edges and roads. The German AI crossed the map and took HQ. That is not a player movement test. G7: both Metz fields loaded. Claude accepted HQs, middles and the copied southern strip by eye. Neither join line was shown. The second rear corner was not reached before the timer.

24 Dec · [Return to Ornes](docs/tests/first-return.md): joined both private entries offline. In the extracted replay the new campaign VM recovered the May pair and the next deployment matched eight synthetic works. Not an engine save or a played hold.

24 Dec · **[Player return](docs/tests/first-return.md), offline.** Replayed both six-work snapshots from P211b and compared a synthetic native return. This early rehearsal preceded P216. G5: Verdun and Meaux seen, not walked. G6 later closed the Meaux visual check.

24 Dec · **G4 stopped on Bezonvaux.** The first scenery position was still missing after ten ticks. The client crashed around batch creation. Neither Verdun D0 nor Meaux D1 had loaded. Leave crater creation off in **all** builds pending investigation. No further timer trial.

> **[20 Dec afternoon](OWNER-DECISIONS.md#20-dec--owner-rulings-afternoon).** No 22 Dec trial. P106b verified a stock terrain substitution, not a persistent front. Gemini owns the guarded DLL runs. Lead owns the Lua/XML rules, map data and ordinary play-tests. No native switch retries, changes to Steam or manual installation.

No new full mechanic in those 48 hours. [Informational only](OWNER-DECISIONS.md#active-rules). AI (started 18 Dec 08:57:53 UTC, last action P124b) and upkeep (22 Dec 04:38:21 UTC, P127c) closed without promotion. Keep testing new ideas in the game early.

**[Deep Front milestones](OWNER-DECISIONS.md#active-rules): 5/5 under [SANITY §4](docs/SANITY.md).** [P109n](docs/tests/landing.md#p109n--22-dec-result) passed the network move in battle (Gemini, independently confirmed by Claude, 22 Dec 19:18 UTC). [P109k](docs/tests/landing.md#p109k--22-dec-result) corroborates the move, not a second pass. [P130c](docs/tests/flank.md#p130c--23-dec-result) passed both reinforcements in one Ornes skirmish (E120c, confirmed separately by Claude, 23 Dec 02:54 UTC). [P132b/g](docs/tests/old-line.md#23-dec--p132) passed the full return through Ornes after a restart (Gemini, independently confirmed by Claude, 23 Dec 12:22 UTC). [P135a/d](docs/tests/verdun.md#23-dec--result) passed the German push after a restart (Gemini, independently confirmed by Claude, 23 Dec 15:36–37 UTC). [M5](docs/tests/about-face.md#23-dec--result) passed by owner decision at 17:32 UTC: paid turn in P202b, manned Begin in P201c skirmish only. No change to the seven mechanics.

**24 Dec · [Player choice](docs/tests/holdline.md#24-dec--p211b).** P210a stopped before payment, P212a after the work healed. In P211b the heal occurred at Begin, not at manning. Gemini verified the correction through live tick 60 and close. The French took HQ. No save or July check. No new mechanic credit.

**23 Dec · Turn evidence: [M5](docs/tests/breach.md).** P201a stopped on new socket IDs. P201b restored the south-facing X at 401.5/800 without charging. An early scan missed its neighbours. The later trace showed both links intact (free restoration graded by Claude, 16:06 UTC). Gemini and Claude confirmed the paid turn in [P201c](docs/tests/breach.md#23-dec--p201c) at 17:10 UTC. One Supply, same damage, both links. X was manned in skirmish. No attributed fire. In campaign a different trench was manned. No closing census of X. P202c cancelled.

**Verified milestones (separate, no growth credit):** [P109b](docs/tests/roster.md#22-dec--result) matched the painted sectors and showed the cut breaks Fort C (Gemini, Claude confirmed). [P108w](docs/tests/line.md) kept two internal joints, the centre wound and French Supply (Codex confirmed). P108v failed exit. [P108o/p](docs/tests/restart.md) kept one wound through a full restart and advance (Gemini). [P108l](docs/tests/damage.md) kept one wound through deployment. [E107](docs/tests/E107.md) verified the two-step order rehearsal, not a turn. [P108i](docs/tests/advance.md#first-placement--20-dec) placed one intact Basic without cost on the second field (Gemini, confirmed by Claude). [P108h](docs/tests/revisit.md#first-return--20-dec) suppressed automatic copies, not new stock fort construction (Gemini, confirmed by Claude). [P108d/f](docs/tests/carry.md#first-battle-report--20-dec) preserved 96 real firing trenches as records after a full restart (Gemini, confirmed by Claude). [P107e/f](docs/tests/token.md#result--20-dec) recovered 16 KiB as short rows after a full restart (Gemini, confirmed by Claude). [P106b](OWNER-DECISIONS.md#20-dec--owner-rulings-afternoon) loaded stock 1918 instead of 1916 on Verdun → Metz with both sides, settled and returned to campaign (Gemini, confirmed by Claude). [E10](docs/tests/E10.md) ×40 A→B with [E11](docs/tests/E11.md) ×11 A→A matched control; [E17](docs/tests/E17.md) German surrender → attacking Great Victory → Thionville 4→3; [E24](docs/tests/E24.md) loaded VALE bounds and saw two German companies in the May Advanced trench (narrow scan only); [E23](docs/tests/E23.md) Four Layers loaded and one company moved (no per-file effect inferred); [E25](docs/tests/E25.md) a paid trench returned empty on VALE after a hold and accepted a fresh garrison; [E27](docs/tests/E27.md) matched June after a push to the hold, ruling out this selector; [E40](docs/tests/E40.md) and [E41](docs/tests/E41.md) accepted the HQ handover; [E46](docs/tests/E46.md) also accepted expiry timing, not the full run. [E57](docs/tests/E57.md) verified one infantry crossing on Slice 2, not the whole launch.

[Better AI](OWNER-DECISIONS.md#21-dec--better-ai-in-slot-2): original clock historical. Claude resumed audit and scheduling on 21 Dec. [P121](workers/P121-report.md) played the skirmish. No campaign or reload. [P123d](workers/P123-contract.md) stopped before menus after one checked Space left the notice unchanged at +180 s. P123c reached deployment, not Begin. [Offline corrections](docs/tests/ai-measure.md#offline-corrections) cover wire, points, profile delivery and fallback. No promotion from this test.

- [Captured line](docs/tests/line.md): after [E110](docs/tests/E110.md) found neither neighbour by point query, P108q read both May joints but stopped in June after two builds. P108w kept both joints through deployment, not the eastern branch. [P108t/u](docs/tests/held-dig.md) used stock recreation, one wound restoration and a fresh company after a hold and restart (Codex confirmed). P108x checked a pre-battle save with that wound pending.
- [Receiving field](docs/tests/landing.md): the P109b sample round-trips offline with 44 sites, 45 joints and no break. The extracted scripts exercised individual checks against doubles only. No placement, access or continuity result. Test the method only on the old field. The [replacement layout](docs/designs/map-layout.md) needs its own checks.
- [Network control](docs/tests/roster.md#shared-ground): P108z failed at 768. P109a retained all 147 works. Offline, even after counting the HQ and spurs, one joint would break. No full rebuild on this cut. [P109b replay](docs/tests/roster.md#rear-candidate): keeping German 02 behind leaves 44 sites and 45 joints together. Receiving clearance and access unproved.
- [E10](docs/tests/E10.md): selected B after **losing**; a global test multiplier isn't movement earned in battle.
- [E11](docs/tests/E11.md): held A after the matched loss; the control isolates selection, not possession or persistence.
- [E17](docs/tests/E17.md): stock settlement after a private surrender shortcut; no second engagement or new player rule.

## Active slots

1. **[Deep Front](docs/designs/deep-front.md#production-plan):** fixed maps by region and depth, then stock seasons. Preserve works and damage. Restored first on 18 Dec. Started 19 Dec 07:00:40 UTC, [P82](docs/tests/E72.md) exercised capture at 09:55. [P96/E86](docs/tests/E86.md): client crash. [S1](docs/tests/E93.md) lost the opponent after the [new trigger](ARCHITECTURE.md#switch-timing). Never launch the early seal. [Guarded DLL setup](OWNER-DECISIONS.md#20-dec--field-switch-and-lua-bridge), same mechanic. Leave wire behind for a return. [P108i](docs/tests/advance.md) placed one trench. The wound and 29 links held on the advance. Show the damage to the player. The German advance passed in P135. The paid turn passed. Manned use of the turned trench and whole-field save isolation still need campaign proof. Keep all of Fort C on the earlier map.
2. **Closed.** [Frontline upkeep](docs/tests/longwy.md) failed after two packages. [Campaign defence](workers/P124-contract.md) ended without a reserve order matched to an arrival. N1 depot commissioning closed 22 Dec. The old AI clock is historical. No promotion.

**Next: Deep Front for players.** P217a checked the isolated daily build, not a new mechanic. The next gameplay target is a [player-chosen paid turn on an earned advance](PLAN.md#what-to-do-next--persistent-ground-and-a-measurable-campaign-choice) in the ordinary chain. P218a reserved. Require final checks and separate launch clearance. No growth deadline.

## Latest results · 24 Dec UTC

- [Allied campaign entries](tools/lua/return/README.md), offline. Both Lua hosts exercised the scope request, refused-log reset, field handoff and order lifetime with a deployment double. No live suppression, choice or payment proved.

- [Quiet return](docs/tests/old-line.md#23-dec--p132), offline only. With a simulated save and settlements, the two recorded P132g battles (41 and 8 works) predict all 43 immediate placements and 72 directed contacts, before the German upgrade. Both directions also tested with synthetic turns and broken lines. No new live result.

## Latest results · 23 Dec UTC

- 12:22 · [M3b · P132b/g](docs/tests/old-line.md#23-dec--p132) · July Ornes → quiet August → September Bezonvaux. All 43 works before orders, including both July French digs now German and wounds at 317.5 and 401.5. One German upgrade after arrival reconciled. Clock recovered naturally after 38 seconds. Claude passed it separately despite the shorter watch. P132a unlisted, P132d no star, neither counts.

- 08:08 · [M3a · P109o/u](docs/tests/recovery.md#23-dec--return-result) · Gemini, independently confirmed by Claude. German Thionville 2/4 → 3/4 after a quiet July. Full restart, all 41 June works returned in August without charge. Both command owners, paid Basic, linked wound and later German upgrade accounted for. **Clock not proved** on either visit. No Ornes battle or milestone. P109r/s froze before input. P109t stopped at preview on expired operator progress. Separate ruling before P109u, no pooling. Both complete processes exited normally. Game, ZIP pin and guards restored.
- 04:01 · [P131c](workers/P131-contract.md) passed the campaign checks and reached June. Verdun and Metz 3/4 at both openings. STOP at the second June defence. E121c: no July evidence. Exit 75, 69.875°C, 68/68 and restoration. P131b stopped earlier on startup frame 2, 66.5°C, 68/68 and restoration. No more Day 9 tests.
- 02:54 · [P130c/E120c](docs/tests/flank.md#p130c--23-dec-result), `ac3764960244`. British #2789 reached its trench at full strength and fought. Bavarian #2874 crossed from the east. Natural German win. M2, not a new mechanic. Normal exit, 68.75°C, 68/68 files and restoration.
- [P131b preparation](workers/P131-contract.md) · The corrected check accepted all five P131 frames, P19 and P127c. It refused Central, an already selected 1916 and both difficulty swaps. Rehearsed the handoff after two confirmed clicks and a refusal on the third. Offline only.
- 01:31 · [P131](workers/P131-contract.md) opened Allied campaign selection. The next replay view did not match. STOP before choosing the year. No star readings. Exit 75, peak 66.75°C, 67/67 files, removal and restoration. One repeat authorized after fixing the screen check.
- 00:44 · General 0.13 staged. **[Day 9](workers/P131-contract.md).** `v2-day9` at `1b3865028597`. Watch June and July in an ordinary Allied 1916 campaign. Record attacks, encirclement and stars in Verdun and Metz. Neither town can establish a return to Thionville.

- 00:44 · [P130b/E120b](workers/P130-contract.md), `ac3764960244`. A fresh German company crossed. The British reserve was lost before arrival at B. The first view missed its departure strip too. Natural rout, 140:3,040. No M2. Normal exit, peak 69.75°C, 67/67 files, removal and restoration.

## 22 Dec UTC

- 23:38 · [P130](workers/P130-contract.md) stopped in setup. The helper rejected a repeated frame name before input. No battle. Number all frames and rehearse with the real names before another start.
- 19:18 · [P109n](docs/tests/landing.md#p109n--22-dec-result): M1 passed with the documented camera timing deviation. The reserve paid out, 34 works kept 29 joints and the wound. Clock stopped at 29:01. Clean exit, 76.5°C peak, crash uploads disabled, stock and temporary scripts restored.
- 18:39 · [P109k](docs/tests/landing.md#p109k--22-dec-result): Claude kept A. The battle report matched 35 works and 34 joints, but the watchdog closed the game before three views and normal exit. No M1.
- 17:05 · [P109h](docs/tests/landing.md#p109k--withdrawal) failed before placement (Gemini and Claude). One edge mortar stopped the move. Normal exit, 79.625°C peak, crash uploads disabled, stock restored. Tali: retreat destroys every defender emplacement. P109k checks only the command, firing and communication trenches, with all their surviving joints. No M1 yet.

- 15:39 · [P109h](docs/tests/landing.md#p109h--the-move) sealed at `ff7b4a5f`, 47 mod files. French reserve +375 accepted in rehearsal, +374 and zero rejected. [Checked views](docs/tests/fast-return.md#deep-front-checkpoints) use P109g and P108t. No new play result.
- 15:07 · [Editor readback](maps/bezonvaux/salient.md#editor-readback): one isolated Save As, heights and passability identical, eight entries, 13 movement meshes. [Whole-line test](docs/tests/landing.md#p109h--the-move) checks the wound, French cost and contacts through 60 battle seconds. Offline only: compare the French balance before and after the 375 reserve is released.
- 14:33 · [Bezonvaux](maps/bezonvaux/salient.md) draft 1: 13 inherited planes exact, 4 v 4 arrivals, marked ground 11.15%, two clear approaches per site offline. No editor or game result.
- 13:54 · [P109g](docs/tests/landing.md): Gemini and Claude verified 44 separate positive answers on the old field, 146 works returned after one deferred frame and no mutations. Method only. P109f automatic Frame 2 STOP before any input, then g clean exit, 79°C peak, disabled crash uploads confirmed and hosts restored. The offline 560-row check matches 45 works and 50 joints using a simulated receiving field, not a live move.
- 13:15 · [First network](docs/tests/landing.md#whole-line-acceptance-fixed-before-play): the first two May samples compared offline against synthetic landings, 44/45 and 46/52 sites/joints. No engine reads or placement. The #565 seal is a separate, read-only site test on the older field.
- 12:41 · [P109e](docs/tests/landing.md#return-to-campaign): Gemini recorded 147 returned works, 46 selected including command, 52 joints. Server crash on May return after staging. Automatic launcher report, STOP 75, 76.5°C, 67/67, stock restored. No June or site query. Safety hold lifted 12:59. Post-load frame change offline only.
- 11:57 · [P109d](docs/tests/landing.md): Gemini and Claude confirmed the fixed setup armed. The client froze at Frame 2 before any measurement. STOP, 75, peak 63.25°C, restored, 67/67. Hold P109e for guarded startup and input rehearsal.
- 11:19 · [P127c](workers/P127-contract.md#p127c--settle-the-target-before-the-first-click): E117c confirmed one correct May forecast and dismissal. No broad Metz arrow, no right-click, transfer, payment or reload. Normal exit, peak 69.375°C, restored, 67/67. Close U2.
- 11:04 · [P109c](docs/tests/landing.md): Gemini reports the private Step 4 configuration failed its startup check. No reading. Normal exit, peak 74.625°C, restored. Correct and check independently before another booking.
- 09:43 · [P127b](workers/P127-contract.md#p127b--settle-focus-before-waiting): E117b confirmed the single quote. Longwy click previewed Metz. No Engage. STOP, 70.5°C, restored, 67/67.
- 09:13 · [P127](workers/P127-contract.md): E117 failed startup before the first view. STOP on a focus transition. No input. Wait for settled focus on the next start.

- 08:30 · [U2](docs/tests/longwy.md) offline: stock report dispatch and wallet wrappers against doubles, Longwy 128/136 vs Metz 120/120, both visits with TEST offer. No engine payment or single-display proof.
- 07:55 · [P126b](workers/P126-contract.md#p126b--second-layer-only) reached June. German bank 1,880 before attack, Allied HUD 1,780 after defence. E116b failed: double notices, unlabelled exit balance 1,680, missing attribution and diagnostics. Normal closure, peak 69.25°C, 67/67. No U1 repeat.
- 07:08 · [P126](workers/P126-contract.md) showed the May quote. E116: failed dismissal. One server send, two client displays, one OK response, quote remained. STOP acknowledged, drained, removed and restored, 69.125°C peak, 67/67. Neither bill tested. P126b authorized on identical bytes only.
- 05:59 · [U1](docs/tests/quartermaster.md): identified native starting wallets, attack banks, June census and exit balance. Offline replay covers the environment-owned map objects seen in P122h. 06:20 · Fresh opening approved for U1 only. Cancel unpaid charges on every reload. No seal or payment evidence.
- 05:29 · [P125](workers/P125-contract.md) launched Day 8. One German Infantry deployed at Bellicourt and reached live play. E115 confirmed placement and cancellation. Far road unclear, no move ordered, crossing unknown. Glare and a held HUD clock remain. Normal exit, peak 69.25°C, removed and restored, 67/67.
- 04:47 · [P109b](docs/tests/roster.md#p109b--which-sector-contains-each-trench): Gemini reports 146 works and 152 contacts through settlement. One real cut, both ends German 02. No placement. Normal exit, peak 76.25°C, stock and pin restored.
- 04:04 · P124b: three new German infantry companies, no order-to-arrival evidence. Late French pushes, no Heavy barrage. Minor Loss. Spy report closed, forced defence auto completed, round advanced and June controllable. Normal exit, 76°C peak, removed and restored, 67/67. E114 confirms the month change only: one bad structure category assertion and 119,679 lost log events.
- 03:18 · [P124](workers/P124-contract.md#p124b-start) stopped on Campaign Select. Five label mismatches on the AI kit. No year click or campaign evidence. STOP acknowledged, 68.5°C peak, drained, removed and restored, 67/67. Retain the kit and check the star count separately.

- 02:41 · [P122h](docs/tests/commission.md#p122h--22-december) dismissed the report and resolved a forced defence. No round advance in 246.255 seconds. STOP acknowledged, 72.75°C peak, drained, removed and restored, 67 files matched. No June. End N1.
- 01:56 · [P122g](workers/P122-contract.md) reached Loaded after activation. Only 42:54 remained, not 43:00. No campaign or orders. Normal exit, peak 69°C, removed, restored, 67 files matched. P122h kept this kit.
- 01:28 · [P109a](docs/tests/roster.md): Gemini reports a May push, 147 works and 157 reciprocal joints retained. One link crosses the cut. No placement. Peak 77.875°C, normal exit, stock and prior pin restored. Claude confirmed the network control.
- 00:58 · [P122f](workers/P122-contract.md) paid 400 once. No forced defence. STOP at +244.573 s with Noyon’s spy report still open. Acknowledged, 72°C, drain, withdrawal, restoration and 67 files confirmed. Not evidence of a hang or a month change.
- 00:09 · `v2-day8` on `3ca4df8e` privately staged. All 43 hashes verified. Same 41 mod files as Day 7.
- 00:06 · [P122e](workers/P122-contract.md) measured the second N1 package. Both sites 400. One purchase at Amiens, 6,000→5,600, named lock and zero pipeline. Uncertain enemy turn after defensive auto. Operator stop acknowledged, peak 74.875°C, drain and restoration, 67 files matched. No June or July. No further N1 kit. Original test clock 21 Dec 14:42:12 UTC, price tested by 23:07.

[21 Dec](docs/archive/PROGRESS-archive.md#21-dec-utc) · Home Front verified. The line retained damage on deployment. The free drill proved a choice but no paid reversal.

[20 Dec](docs/archive/PROGRESS-archive.md#20-dec-utc) · Field Trials and Volunteer railheads verified. Stock map substitution and short-row save confirmed. Cut tactical switching.

[19 Dec](docs/archive/PROGRESS-archive.md#19-dec-utc) · German Air Field I and Allied Second Section verified. No second rail move. Captured X did not prove retention. Cut both settlement offsets and About Face. Better AI parked until last.

[18 Dec](docs/archive/PROGRESS-archive.md#18-dec-utc) · HQ Relief and both skirmishes passed on the trial build. Fixed extension cut. Returned works retained position even on a different dated map. No confirmed translation or transfer.

[17 Dec and earlier](docs/archive/PROGRESS-archive.md#17-dec-utc) · Both depot delays cut. A paid trench survived a hold. A push did not select a different dated map in June.

## Roadmap · order, not deadlines

[Plan](PLAN.md) · [binding checks](docs/SANITY.md) · [earlier results and Days 1–2](docs/archive/PROGRESS-archive.md). [Thionville Depth 1 (internal 2)](docs/tests/advance.md#first-placement--20-dec) reached after a push; both depot routes cut. The limited Better AI trial ended without promotion. Preserve [entry](docs/tests/E56.md), [empty control](docs/tests/E58.md) and both ordinary roles ([E59](docs/tests/E59.md), [E65](docs/tests/E65.md)). No further AI studies in the campaign sample.

- **Cut · [Technology prepayment](docs/research/unlock-payment.md).** Earlier cut: no shared gate for both buyers. The [same-turn proposal](OWNER-DECISIONS.md#17-dec--mechanics-and-lua-studies) is unverified. A completion event cannot refuse a purchase. Keep stock unlocks.
- **Cut · [XML-only lab scaling](docs/research/scale-parity.md)**: the AI's literal `< 5` RP stop cannot scale via XML. At ×4, 2 becomes 8, admitting a later purchase that was previously skipped. Keep stock RP. No verification credit.
- **Cut · Frontline upkeep.** [W35](docs/designs/upkeep.md) lacked a payable quote. In the [private U2 prototype](docs/tests/longwy.md), the strategic adapter passes observations through `V2/Hooks` and `V2/Core` to the upkeep rule.
- **Cut · 0.7 depot delay** (`40a6500`, 16 Dec 11:25; tested 14:53). [P7 H05b–H07b, H09c–d](docs/tests/preparation.md#p7--amiens-one-order): the first level and 400 pipeline appeared immediately for 400 Gold and were unchanged in June. No verified delay. Does not increase the count.

## Daily and scope

**0.13 `v2-day9`** · `1b3865028597` tagged locally and staged. All 43 hashes checked. Same 41 mod files as Day 8. [P131c](workers/P131-contract.md) reached June, not July. No recovery result.

**0.13 `v2-day8`** · `3ca4df8e6484` tagged, staged and launched. 43/43 hashes, General 0.13 unchanged. No TEST or new campaign mechanic.

**0.13 `v2-day7`** · `841309b5388a` tagged, staged and launched. 43/43 hashes, all 41 mod files match Day 6. [Deployment only](docs/tests/E105.md), no movement result.

**0.13 `v2-day6`** · `8591ad762981` staged from clean master with `python3 -B -m tools.daily --integrated --install`. Same 41 mod files as the former trial candidate. Launched. All 43 checksums verified. As with [Day 5](docs/tests/E68.md) (`1202e87e472f`), the [Bellicourt daily check](workers/P97-contract.md) does not replace the candidate.

**0.13 `v2-day4.2`** · `5df3420caf6b` [combined candidate](docs/TRIAL.md), staged with `python3 -B -m tools.daily --integrated --install`. Last Relief package. Former trial candidate, no TEST. Trial cancelled.
**0.12 `v2-day4.1`** · `d5b5b3fb42e2` [Relief in place](docs/RELIEF.md). Staged from clean master using `python3 -B -m tools.daily --install --relief`. Separate campaign archive: nine Lua files, sole 1916 script binding, no age override, new map, economy edits or TEST commands. Not the 22 Dec trial.

**0.6 `v2-day4`** · `8c306755d04e`, [two private skirmishes](docs/DAILY.md). Staged from clean master with `python3 -B -m tools.daily --install`. Of 31 mod files, only the two entry scripts differ from Day 2; both match exactly after StyLua. No campaign changes. [Archive pin](HANDOFF.md#operational-pins).

**0.11 `v2-day3.2`** · `0f25430a01ff`, staged from master with `python3 -B -m tools.daily --install`. [Sealed site build](HANDOFF.md#operational-pins) loaded alone after one restart. Only site XML, registration, labels and art changed from 0.10. Retired.

**0.10 `v2-day3.1`** · `6cd774048a44`: private daily sealed and staged 22:06 UTC with `python3 -B -m tools.daily --install`. The Depot I name and timing request changed from P7; both skirmish scripts match Day 3. Loaded alone after one restart in P38. Retired. No TEST. [Archive pin](HANDOFF.md#operational-pins). Not for the trial.

**Earlier 0.9 `v2-day3`** · `21097e9d14b0`: [staged offline](docs/archive/PROGRESS-archive.md#17-dec-0455-utc--day-3-offline-rehearsal-only), played once in [P16](docs/tests/E6.md), Belleau only. Initially disabled; enabled alone, restarted and Loaded. Normal exit, removal and restoration confirmed. The sealed ZIP's instructions predate this clarification; they do not authorize play.

**2 standalone skirmish fields with limited proof** ([Day 2](docs/tests/day2-results.md)): Belleau Waist setup and Bellicourt field, not Y transit. Day 4 adds Central deployment and live movement on [Bellicourt](docs/tests/E30.md) and [Belleau](docs/tests/E31.md), not a second proof of the Allied seat. See the table for campaign pilots. **0/8 full systems; 0 matched calibration comparisons.** No balance claim. The depot experiment is excluded from 0.13.

| Feature | Idea / priority | Built | In-game verified | In daily 0.13 |
|---|---|---|---|---|
| Deep Front: sliding battlefield, trenches and ground | MUST | **5/5 milestones.** Trenches and damage carried across a restart in both directions ([P132](docs/tests/old-line.md#23-dec--p132), [P135](docs/tests/verdun.md#23-dec--result)). [P202b](docs/tests/about-face.md#23-dec--result) paid for a turn. [P211b](docs/tests/holdline.md#24-dec--p211b) kept damage on the manned work. [P216](docs/tests/first-return.md#24-dec--p216) proved the player’s own joined digs returned, not a paid facing after a restart. | No, not as a whole | No |
| Campaign battle variety: raids, holds, breakthroughs, sieges | MUST | [Offline hold](docs/tests/orders.md) on master; [Stage 8: parked](docs/egm/goldfish/orders/draft8_zoom_out.report.md); [HQ relief](docs/RELIEF.md) | **Yes**, [one optional opening objective](docs/tests/E47.md), not the system | 0.13 |
| Home-front choices and delayed consequences | MUST | [Bread for Amiens](docs/tests/bread.md) in TEST, [1916 ballot](docs/designs/crises.md) deferred | **Yes**, [both immediate payments](docs/tests/E104.md), not delayed consequences | No |
| Multi-turn offensive preparation | MUST | Partial: [scouting](docs/tests/intel.md) in TEST; [commitment](docs/designs/preparation.md) offline; depot methods cut | **Yes**, [one Allied scouting choice](docs/tests/E83.md) | No |
| Seasons and mud | SHOULD | [Rain blocks starting Airfield I](docs/tests/rain.md) | **Yes**, [Mazerny vs Fumay](docs/tests/E74.md), German siting only | No |
| [Better AI and fair difficulty](docs/research/ai-opponent.md) | One conditional test | [Forward block](ARCHITECTURE.md#forward-block) offline, passive kit tested | No | No |
| Rail logistics | SHOULD | [Volunteer railheads](docs/tests/railheads.md) in TEST. [Ration Sidings](docs/tests/E91.md) and [Siege Trains](docs/tests/E90.md) cut. [Departure](docs/tests/E76.md) and [way station](docs/tests/E79.md) cut, no extra move | **Yes**, [one reinforcement choice](docs/tests/E92.md) | No |
| Supply order size | Logistics pilot | [1,000 Gold per order](docs/designs/preparation.md#supply-orders--08-pilot), not rail or a delivery delay | **Yes**, [P5 F04b–F07b](docs/tests/preparation.md#p5--one-order-settled), [E1 audit](docs/tests/E1.md): −1,000 Gold, +400 Supply, (5) → (4) | No, 0.8 only |
| [Research labs and unlock economy](docs/designs/research.md) | XML-only labs and unlock payment cut | No implementation | No | No |
| Frontline upkeep | [U1 failed, U2 cut before transfer](docs/tests/longwy.md); see [shared economy](docs/designs/campaign-v2.md#one-campaign-economy) | No | No | No |
| Lessons and doctrine | COULD | [Field Trials](docs/tests/E89.md) | Yes, French opening | No |
| Belleau Waist | First play check | Skirmish; paint only, no forest effects | **Yes**, setup, movement and AI capture [A02–17](docs/tests/day2-results.md); [Central deployment and movement](docs/tests/E31.md) on Day 4 | 0.13 |
| Bellicourt | Second play check | Ordinary skirmish; M7 untested | **Yes**, [C05c–C10](docs/tests/day2-results.md#p1--1024-utc--field-pass-y-interrupted) movement and AI capture; [Central deployment and movement](docs/tests/E30.md) on Day 4. Y transit unknown | 0.13 |
| Bourlon | Third play check | Partial: sparse editor field, no working woods | No | No |
| New maps in campaign | MUST | [One new field](maps/meuse/README.md) after 4→3 | [One arrival](docs/tests/advance.md#first-placement--20-dec), not the chain | No |
| Foothold, line inspection and HUD | Skirmish controls | Two stock-map prototypes, Lua only | No | No |
| Douaumont | Deferred | No map | No | No |
| Fort scenery | COULD, after campaign priorities | Not started; prefer stock references | No | No |
| Champagne AI | Deferred | No active change | No | No |

**Daily integrated build · 22 Dec trial cancelled · no freeze or fixed final deadline.** Keep all eight and maps in scope as backlog, not simultaneous designs. A skirmish does not verify a campaign feature. Play-tests run in play-test workers via `../real-game-run` (AGENTS, owner 16 Dec). At risk: precise physical damage replay, permanent point control and the cross-battle state bridge. No full railway simulator or per-unit XP system forecast.

## Known debt

- #677, low. Keep the approved launcher bytes. At the next runner change, replace the run IDs in the comment with the omitted argument name: `DISABLE_CLOUD_SAVES` sent P218a outside the guarded directory. Network isolation and offline admission remain mandatory.

- #633, medium. The single-sector pilot drops the saved comparison on any tactical return without a verified pair, even on an unmapped field. An untouched request can also mean a broken battle reader. Do not reuse earlier works until an independent receipt distinguishes an unmapped return; the game continues on stock rules.

- #624, low. June verifies shell marks nine ticks after creation, July ten. Keep the independently approved P211 seal for the hold, for which marks are optional. Count completed ticks only on the next change and assert the boundary in both deployments. Cover missing, stale and mismatched companies and invalid HP directly in `test_player_turn.lua` too; the manning scenario already stops on lost or hurt rifles.

- [#612](https://github.com/TaliEsch/great-war-v2/pull/612), disposable skirmish only. An incomplete building census can omit the early-company diagnostic. An out-of-tolerance creation can omit its first position and spoil the later fire trace. No loosening for campaign. Keep the independent wallet and occupancy stops and judge from the timed views; neither missing evidence nor an incomplete line is a pass. Do not add a fourth disposable build for these two unlikely diagnostics. Retire this probe after the paid result.

- Master review `afec25c1`: before any installer use, refuse symlink components, restore missing-file rollback on partial upgrades and bound PE section arithmetic (installer owner notified). Leave billing slots and amounts in Hooks until the closed upkeep test is reopened. Unregister the TEST Return frame even on missing engine if that fixture is reused. Neither fixture ships in ordinary play.

- #456 medium/low: every parallel check installs the same pinned tools. The list comparison runs in CI only, and a quoted pair of neighbouring names can select two parts. CI passes one fixed name per job and the local gate runs all parts. Keep this first rollout intact until CI timings justify splitting provisioning; check matrix membership, the ledger job and exact arguments together then.

- #429 low: the private switch rehearsal supplies a fake `ClientGUIUtils` table even when loading the stock field. Checked `FAR_20x22_MAP_03.lua:10` directly for this build. S1 ran on the reviewed kit and is closed. Use the imported table in any future authorized replay.

- 20 Dec save study SL-002/004 (offline). Relief row 4 risks a stale reading after reload: `V2_Handover.lua:9,194` retires timers and suppresses writes. Fresh starts only on the archived candidate. The private strategic adapter also replaces a global runtime on load (`V2_Campaign.lua:65–66,103`); recheck function indexing and second settlement before activating it. See [campaign boundary](ARCHITECTURE.md#feature-boundaries).
- 20 Dec correction: AUDIT-001 / SL-001 timer risk is in the **archived 0.3** [Field](mod/Data/luaversions/current/lua/MapScripts/V2_Field.lua), not General 0.13. Rechecked the sealed archive: only WAIST, BELLICOURT and Handover in MapScripts. No skirmish reload claim. AUDIT-002: a missing original at `V2_Handover.lua:170` can say unavailable rather than failed. The archived [play card](docs/OWNER-TRIAL.md) notes the workaround. Defer the HUD fixes and Belleau wording; don't invalidate the four checks.
- Audit 007 / [P77b](docs/tests/E67.md): retain fail-closed whole-word shutdown, including timestamped requests (`test_operator_stop_drains_before_cleanup`). A line-only matcher would ignore those. Write the abort command alone; **reserve the word everywhere** in phase logs.

- #400 medium/low: before using the C gate for an engine source, check the specific compiler/tidy diagnostics, standalone headers, plain C, letter case and vendor provenance. Keep Python checks in reserved directories and fix the outdated tidy fixture comment then. Resolve the vendor clone policy before adding a dependency. Merge master before submitting older branches: the formatter now needs `.clang-format` even though preflight doesn't name it. Step 0 now has first-party C++ sources, no vendor dependency. No lint waivers.

- Master review `8d86c82`, 19 Dec: no AI or retired prototype work now. Before resuming, narrow the Picket adapter to typed read-only calls and check them against the engine API. Keep offset and salvage excluded from players. New ground rules must validate site and strip data from `*Data.lua`, not embed pilot coordinates. Spent P87 window removed. [Worker limits](workers/README.md) govern panning.

- Master review `83a4e82`, 18 Dec: keep the depot packaging/XML for historical reproduction, including its tests. On gameplay-driven reuse, factor the crossing card, faction and post into recipe data and move shared deployment helpers out of the legacy field module; use `_test_identity` for the retired wallet. Keep the strict snapshot identity check: no observed failure from a reader changing access time. No reopening frozen tools for cleanup.

- 18 Dec nightly, `1cd89dd`: two selector survivors. On the next gameplay-driven change to [the forecast](tools/maps/variant.py), distinguish adjacent age buckets with **equal** effective dates from strictly increasing ones (`:261`). Do not invent a valid inheritance graph for `:114`: if every node were a parent, every node would have a parent and a finite nonempty graph would cycle. No new tooling work for a retired method.

- #202 low: shared edge selection still imports the two legacy layout/readback adapters. [W83](workers/W83.md) prepared a conversion. W83 remains frozen; no qualifying defect. W72 smoothing #224 closed by owner without merging.

- #168 low: the editor dirty-title check currently has exactly one positive brush control, `tint`. Before adding a second texture edit, move its snapshot expectations into the validated recipe data. Keep the present check strict, not a general allowance for an unsaved title.

- #142: keep the 128-object reader limit, strict type checks and unknown zero-capacity counts until a real sample justifies changing them. A failed read must not become evidence of erasure.

- #97 low: the staged `tools/runner/real-game-mod` deliberately rejects unrecognized TEST layouts including wallet. Keep it closed; support surviving private kits with strict manifest tests before migrating, not by loosening the guard for temporary experiments. No change to deployed helpers.

- Master review `2f9bfdc`: move field-specific survey geometry into map data after lint cleanup; requires private editor comparisons, not a formatting-only change. #53 installer refusal covered by `test_quality.py`.
