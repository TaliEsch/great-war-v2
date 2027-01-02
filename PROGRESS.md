# V2 feature ledger · 2 January 2027 · day 10

**Mechanics verified in-game: 9** ([ledger](features.json)). Latest: [better ai](docs/tests/enemy-commander.md) at 2026-12-26T07:41:00Z. 48 h after that result: **2026-12-28T07:41:00Z**.

**[Deep Front milestones](OWNER-DECISIONS.md#active-rules): 5/5 under [SANITY §4](docs/SANITY.md).** [P109n](docs/tests/landing.md#p109n--22-dec-result) passed the network move in battle (Gemini, independently confirmed by Claude, 22 Dec 19:18 UTC). [P109k](docs/tests/landing.md#p109k--22-dec-result) corroborates the move, not a second pass. [P130c](docs/tests/flank.md#p130c--23-dec-result) passed both reinforcements in one Ornes skirmish (E120c, confirmed separately by Claude, 23 Dec 02:54 UTC). [P132b/g](docs/tests/old-line.md#23-dec--p132) passed the full return through Ornes after a restart (Gemini, independently confirmed by Claude, 23 Dec 12:22 UTC). [P135a/d](docs/tests/verdun.md#23-dec--result) passed the German push after a restart (Gemini, independently confirmed by Claude, 23 Dec 15:36–37 UTC). [M5](docs/tests/about-face.md#23-dec--result) passed by owner decision at 17:32 UTC: paid turn in P202b, manned Begin in P201c skirmish only. The milestones alone did not change the count of seven.

**Verified milestones (separate, no growth credit):** [P109b](docs/tests/roster.md#22-dec--result) matched the painted sectors and showed the cut breaks Fort C (Gemini, Claude confirmed). [P108w](docs/tests/line.md) kept two internal joints, the centre wound and French Supply (Codex confirmed). P108v failed exit. [P108o/p](docs/tests/restart.md) kept one wound through a full restart and advance (Gemini, confirmed by Codex). [P108l](docs/tests/damage.md) kept one wound through deployment. [E107](docs/tests/E107.md) verified the two-step order rehearsal, not a turn. [P108i](docs/tests/advance.md#first-placement--20-dec) placed one intact Basic without cost on the second field (Gemini, confirmed by Claude). [P108h](docs/tests/revisit.md#first-return--20-dec) suppressed automatic copies, not new stock fort construction (Gemini, confirmed by Claude). [P108d/f](docs/tests/carry.md#first-battle-report--20-dec) preserved 96 real firing trenches as records after a full restart (Gemini, confirmed by Claude). [P107e/f](docs/tests/token.md#result--20-dec) recovered 16 KiB as short rows after a full restart (Gemini, confirmed by Claude). [P106b](docs/archive/owner-decisions-2026.md#20-dec--owner-rulings-afternoon) loaded stock 1918 instead of 1916 on Verdun → Metz with both sides, settled and returned to campaign (Gemini, confirmed by Claude). [E10](docs/tests/E10.md) ×40 A→B with [E11](docs/tests/E11.md) ×11 A→A matched control; [E17](docs/tests/E17.md) German surrender → attacking Great Victory → Thionville 4→3; [E24](docs/tests/E24.md) loaded VALE bounds and saw two German companies in the May Advanced trench (narrow scan only); [E23](docs/tests/E23.md) Four Layers loaded and one company moved (no per-file effect inferred); [E25](docs/tests/E25.md) a paid trench returned empty on VALE after a hold and accepted a fresh garrison; [E27](docs/tests/E27.md) matched June after a push to the hold, ruling out this selector; [E40](docs/tests/E40.md) and [E41](docs/tests/E41.md) accepted the HQ handover; [E46](docs/tests/E46.md) also accepted expiry timing, not the full run. [E57](docs/tests/E57.md) verified one infantry crossing on Slice 2, not the whole launch.

## Active slots

**New work first.** [P298a](docs/tests/laon.md) reached Nouvion after a single TEST surrender at Lierval. [River · P311a](docs/tests/enemy-commander.md#river-calibration--p311a--2-january-2027) gave two usable recordings. The simulator comparison is directional, not a replay. [Villers · P312a](docs/tests/enemy-commander.md#quiet-handback--p312a--2-january-2027) showed one quiet handback, not defence under pressure. At [Sedan · P313d](docs/tests/enemy-commander.md#sedan--p313d--2-january-2027), Y fell without help. The server saw orders but could not identify the commander. [P317a](docs/tests/enemy-commander.md#empty-defence--p317a--2-january-2027) identified the replacement commander but found no German companies in 781 seconds. This was before the new deployment. Hold the River attack. Next: [both Sedan openings](docs/tests/enemy-commander.md#sedan-openings--p322a-and-p323a) on the same revision. The minimum for play differs from a pass for deployment. Prep checks recordings, first in the simulator and then in play. P313b and P313c stopped before Begin. At [River · P314a](docs/tests/ground-return.md#p314a--the-whippet-on-river), Claude and Prep confirmed a Whippet hull still visible 380 seconds after the first settled view. No infantry result. No campaign completion, ledger promotion or release.

**[Whole front · P324a](docs/tests/whole-front.md).** Prep confirmed a fresh May 1916 campaign on Soldier with all 248 custom fields in the package. Selecting Rethel and then Stenay changed both the place name and the corps shown. Stenay’s July estimate was for a star, not the turn. No battle or save.

**[Colmar · P321a](docs/tests/ai-cheats.md#two-attacks-on-colmar--p321a--2-january-2027).** Prep matched two identical forecasts to different results. A separate transfer order showed no immediate change. Tank purchase remains untested.

**Paid research · [P320a](docs/tests/ai-cheats.md#paid-research--p320a--2-january-2027).** In three turns on Soldier the German AI spent five points, three on Taxation & Bonds I and II. Prep matched each purchase to the cost, ownership change and points spent.

**[Veteran Supply · P319a](docs/tests/ai-cheats.md#veteran-supply--p319a--2-january-2027).** Prep confirmed an enemy conversion rate of 0.40 on Off and 0.60 on +50%. The two turns showed no conversion transaction. The player restored Difficulty Default before leaving.

**[Verdun · P318b](docs/tests/ground-return.md#p318b--two-approaches-to-verdun).** Prep confirmed a Basic trench and an attached Artillery Ammo Cache through close. Neither was visible when attacking from another neighbour. Both approaches were new to the stock game. No depth change or transfer verdict.

**Maps · 2 January.** **248/248 saved.** Dunkirk closed the set at 01:41 UTC. All three editor jobs retired and all 30 entries in the last backup matched. All 22 repairs are backed up separately: ten fresh navigation saves and twelve changes that needed no rebake. The originals remain intact. All three village samples are baked. At **Formerie D1 · P315a**, Claude and Prep saw the paid company cross the street and churchyard and emerge at full strength (225). A zero cover reading on grass does not test walls. The new layouts are being baked separately. The [first complete campaign package](docs/tests/whole-front.md) binds all 248 custom fields and 13 distinct original approaches across 105 regions. All 500 binary object files matched their text sources on readback. Endure ran 20 offline campaigns through 2,580 turns. Neither check proves tactical loading.

**[Saclay · P310a](docs/tests/ground-return.md#p310a--saclay).** Claude confirmed the join, dry causeway, fallen and readable crosses. The gun still looked parked. No route or spawn verdict. The server recorded first Jäger damage at +119.6 seconds, not the 63 implied by the display. Both attackers existed before battle. Copy 2 returned to stock.

**[Returning ground, 1 January](docs/tests/ground-return.md).** P306a showed May shelling in June. The mark represents a cell, not an exact hit. P309a distinguished fallen soldiers from the less convincing gun and crosses.

**[Ground contact](docs/tests/graphics-dx12.md).** P271b measured horizontal motion. P281g still striped grass. P281h preserved contact and cleared the tent fronts, but a wall step remains measurable. Keep appearance, rendering cost and saved damage separate.

**[The Marne, 31 December](docs/tests/before-spending.md).** P286c showed the loss of cover and an eight-Supply barrage at Beuveille. P287a reached Bergnicourt without the planned guns. P288a ended before battle. P288b distinguished two fresh arrivals from the seven opening companies seen at A. No reserve-purchase claim.

**[Playback](tools/runner/game-replay).** Both seats have numbered repeat pictures, guarded zoom, the advisory mailbox and explicit zero-minute starts. A reference miss hands control back to the tester. The independent-start changes in #1145 are merged, not installed.

**[Confirming an attack on Noyon · P280a](docs/tests/before-spending.md#two-approaches-to-noyon--p280a-31-december).** Gemini confirmed both starting forces but neither approach showed a battle price or forecast. The player held at the preview. In P279a a second right-click on the same name while the arrow was green opened the battle window from Villers-Bretonneux.

**[Where to reinforce the Marne · P278a](docs/tests/before-spending.md#which-part-of-the-marne-gets-help-first--p278a-31-december).** Châtillon kept both stars but faced both attacks with only two ready corps. The player would reinforce it before Sainte-Menehould, which had three. Gemini corrected the star count. No transfer or new mechanic credited.

**[Five against twelve · P276a](docs/tests/heavy-return.md#five-against-twelve--p276a-31-december).** Gemini confirmed a nonempty scar record and the Hardécourt ownership record after a full restart and manual load. The five British corps could pay to attack again in June. Faced with twelve German corps and a forecast of Great Loss, the player held. No second deployment, cell comparison or visible return.

**[The road fork · P275a](docs/tests/heavy-return.md#the-road-fork--p275a-31-december).** Thirty-three impacts from one British Heavy barrage left three damaged areas in the campaign record. The British lost A but kept HQ. Gemini verified the settlement and one new manual save, not a reload or visible scars. The shared ground between fields has separate offline checks.

**[The July opening · P274a](docs/tests/before-spending.md#the-july-opening--p274a-30-december).** Gemini confirmed the fourth stars at Stenay and Metz. Both July estimates disappeared. Four defences elsewhere cost 400 Supply while the player waited. This tests the forecast, not a tenth mechanic.

**30 December · movement and shell positions, not persistent damage.** At [Hardécourt](docs/tests/before-spending.md#out-onto-the-road--p273b-30-december) one company reached the road while the other held the trench. Péronne stayed German. On [River and Fields](docs/tests/impact-sample.md#p265h--30-december--a-defended-battery), the player spent eight Supply on a Precision Barrage and brought all five guns through the fight. The server saw 32 distinct ground explosions.

**Completed development, not a campaign grade:**

1. **[Deep Front](docs/designs/deep-front.md#production-plan):** fixed maps by region and depth, then stock seasons. Preserve works and damage. Restored first on 18 Dec. Started 19 Dec 07:00:40 UTC, [P82](docs/tests/E72.md) exercised capture at 09:55. [P96/E86](docs/tests/E86.md): client crash. [S1](docs/tests/E93.md) lost the opponent after the [new trigger](docs/archive/architecture-2026.md#switch-timing). Never launch the early seal. [Guarded DLL setup](docs/archive/owner-decisions-2026.md#20-dec--field-switch-and-lua-bridge), same mechanic. Leave wire behind for a return. [P108i](docs/tests/advance.md) placed one trench. The wound and 29 links held on the advance. Show the damage to the player. The German advance passed in P135. The paid turn passed. The Allied chain reached a paid turn and recapture. A paid hold after restart is a different case, not a new drill. Keep all of Fort C on the earlier map.
2. **[Enemy Commander](PLAN.md#better-ai-and-fair-difficulty), Gemini.** Campaign AI, not a restart of the unmatched P124b reserve sample. Skirmish is a test bed. [Upkeep](docs/tests/longwy.md) and N1 depot commissioning remain closed. The [hospital orders and commander personalities](docs/tests/ai-stage6.md) and [French defence at Nancy](docs/tests/nancy.md#p232c--fort-overlook) have separate grades. The [attack from Rethel](docs/tests/first-defence.md) reached the French line, but the player surrendered before the damage records showed a German rifle hit on a French unit. In [P247b](docs/tests/signal.md), both points fell and the damage records match German rifles to French defenders. Claude verified `better_ai` in [E232](docs/tests/enemy-commander.md). Unit effects, balance, Over the Top units and `fair_difficulty` remain open.

**Held Ground belongs to Deep Front.** [P233d–f](docs/tests/held-ground.md) showed which flags survived, two refused trench orders, the deployment warning and the four-company limit. The [return](docs/tests/sector-preview.md) showed a whole protected sector and refused a Basic trench outside both circles. The [Rethel settlement](docs/tests/rethel.md) checks the four-star opening, not a second visit. Neither adds a separate mechanic.

**Ground effects.** Campaign fields request the game’s cover and shallow-water rules. Nancy showed slowing and a defending commander, not a measured cover bonus. No winter crossing was measured at Nancy. Later builds mirror winter to the terrain owner. Check the first winter crossing and the spring thaw during normal play. No new verification credit.

**Player archive on hold:** never play the two [0.22](docs/FRONT.md) builds with retired markers. The 0.32 candidate adds Lierval and Nouvion at Laon for 76 fixed battlefields in 29 regions and Options → Mods. Keep the played Ornes field for skirmish. The integrated commander, campaign choices, pilots, skirmishes and terrain are not a verified full campaign. No second-win drill or change to Day 10.

**Second fields · 1 January, 03:18 UTC.** Eight D1 registrations after independent visual approval by Claude (Coordinator, board 18438). The [shared recipe](maps/production.md#worked-ground-at-a-join) restores the small folds on new ground over rows 1–9, not 8–18. The copied rows and the original opening fields do not change. The quiet band at the join remains a warning on all eight. Compare the same twenty shaded rows across the join before and after the change: mean horizontal detail divided by the median for playable rows. Higher is less smooth. Hardécourt at 0.42 showed no band in play (P291a, `join_left` and `join_right`, 03:09–03:10 UTC). That does not settle visibility at these lower ratios. Nouvion still needs a game view. No editor save or play claim here. Require the actual saved parent before each child. Exact terrain, painted overview and relief comparisons in the linked reviews. Numerical misses retain the original limits.

- [montreuil-d1](maps/montreuilb/README.md): 0.200 to 0.2286. `visual_look.p8_hard_ring_score` 0.236 (<= 0.21).
- [homburg-d1](maps/homburgb/README.md): 0.252 to 0.2715. `landform_full.flat_lt003_pct` 15.33 (min 15.5), `landform_full.s_loc_cv` 0.532 (min 0.54), `landform_247.flat_lt003_pct` 15.05 (min 15.5), `landform_247.s_loc_cv` 0.535 (min 0.54).
- [bastogne-d1](maps/bastogneb/README.md): 0.305 to 0.3313. `visual_look.p8_hard_ring_score` 0.215 (<= 0.21).
- [diekrich-d1](maps/diekrichb/README.md): 0.292 to 0.3222. `landform_full.flat_lt003_pct` 13.93 (min 15.5), `landform_full.quiet_patch_pct` 15.71 (min 16.0), `landform_247.flat_lt003_pct` 13.67 (min 15.5), `landform_247.quiet_patch_pct` 15.74 (min 16.0).
- [birkenfeld-d1](maps/birkenfeldb/README.md): 0.308 to 0.3386. No numerical style misses.
- [speyer-d1](maps/speyerb/README.md): 0.320 to 0.3268. No numerical style misses.
- [sarrenbrucken-d1](maps/sarrenbruckenb/README.md): 0.303 to 0.3072. `landform_full.flat_lt003_pct` 13.25 (min 15.5), `landform_full.s_loc_cv` 0.527 (min 0.54), `landform_247.flat_lt003_pct` 13.62 (min 15.5).
- [ingelheim-d1](maps/ingelheimb/README.md): 0.262 to 0.3033. No numerical style misses.

**Editor preparation · 1 January.** Nine D0 registrations, no new saves. Eight have numerical failures. Five fall below the former 0.510 slope floor: Homburg (0.479), Bastogne (0.508), Birkenfeld (0.486), La Roche (0.482) and Saarbrücken (0.474). Ingelheim D0 has no style miss.

Claude (Coordinator, independent of these layouts and author of the [comparison rule](maps/ground-review.md#stock-comparison--1-january)) approved the eight D0 exceptions at 02:59 UTC on 1 January 2027 (board 18420, field notes 18503). Each link gives the exact TED and the stock comparisons, in relief and in plan. This is a decision on appearance only. The original failures, with limits, follow.

- [montreuil-d0](maps/montreuila/README.md): `landform_full.s_loc_cv` 0.531 (min 0.54).
- [homburg-d0](maps/homburga/README.md): `landform_full.flat_lt003_pct` 15.4 (min 15.5), `landform_full.s_loc_cv` 0.479 (min 0.54).
- [bastogne-d0](maps/bastognea/README.md): `landform_full.flat_lt003_pct` 14.88 (min 15.5), `landform_full.s_loc_cv` 0.508 (min 0.54).
- [diekrich-d0](maps/diekricha/README.md): `landform_full.s_loc_cv` 0.517 (min 0.54).
- [birkenfeld-d0](maps/birkenfelda/README.md): `landform_full.flat_lt003_pct` 12.39 (min 15.5), `landform_full.quiet_patch_pct` 13.4 (min 16.0), `landform_full.s_loc_cv` 0.486 (min 0.54).
- [speyer-d0](maps/speyera/README.md): `landform_full.big_std` 16.89 (min 18.0).
- [la-roche-en-ardenne-d0](maps/larocheenardennea/README.md): `landform_full.s_loc_cv` 0.482 (min 0.54).
- [sarrenbrucken-d0](maps/sarrenbruckena/README.md): `landform_full.flat_lt003_pct` 13.98 (min 15.5), `landform_full.quiet_patch_pct` 15.28 (min 16.0), `landform_full.s_loc_cv` 0.474 (min 0.54), `visual_look.r3_max_flat_blob_core` 3790 (<= 3200).

**New ground · 31 December.** The roads and starting trenches line up across both depths at Pontoise, Formerie and Langres. The approach to Feuquières is open ground, not a village fight. At Langres, both approaches skirt the Charmes reservoir. These are six layouts, not six saves. Homburg failed the terrain comparison at both depths. Montreuil failed on landform and appearance. At [Charleroi](maps/charleroi/README.md), the editor saved both the Laubac valley and the Sambre crossing. At [Mazerny](maps/mazerny/README.md), the road and brook continue from Saint-Loup into the field below the Loches estate. Both pairs kept eight starting positions per field. The editor checks covered 13 movement layers per field and six on the shared strips. That makes 72 of 248 custom fields saved. These four are not in a campaign build yet. The campaign still has 68 custom fields and six dated stock fields.

**[Villages at Metz](docs/designs/map-layout.md#checklist-before-the-map-editor).** Neither Vionville nor Flavigny had a house in the original depth 1 layout. Protecting just the two trench lines still left both empty in simulation. Compare a stock village and road with both saved views. The revised save is outstanding. Haguenau’s three fields are saved and independently restored from backup (75/248 overall). The first Laon save stopped during process verification. Save both fields as drawn. No play credit.

**31 December · not yet in play.** The shared-strip scar rule passed four Lua checks plus lint and formatting. It shares damage across a join in both directions and omits drawing in cells that touch the surveyed waterways at Pimprez and Ourscamps. The meadow at A remains eligible. The optional calendar dates old saves on first observation and softens damage over quiet months. Neither the calendar nor the shared strip has campaign proof. No visible return yet. The vendor-free graphics foundation merged in #1122. The motion comparison still needs a checked build. A failed isolated check did not start a game.

**Private comparisons:** Tali chose [the first view](docs/tests/scars-look-stock.md) for ground and woods. The optional area record now passes offline checks. The [private campaign](docs/tests/heavy-return.md) recorded one British Heavy at Hardécourt. The player version does not yet collect real impacts or draw them on return. The fallen, wrecks and crosses await separate pictures. After the [summer comparison](docs/tests/graphics-dx12.md), [Tali chose](OWNER-DECISIONS.md#active-rules) Neutral daylight as the new graphics default on 29 Dec. Keep Warm available and preserve saved choices. Both choices now work in the private trial. Neither look belongs in the next campaign test.

**[Before spending · P264b](docs/tests/before-spending.md).** The German panels opened without costing Supply. Longwy at 2/2 showed Beuveille. Switching to Metz at 3/4 cleared Beuveille, but a clipped forecast took the place of Vionville. Keep the forecast legible and show both when they fit. The checkpoint, order and Flavigny deployment passed separately. No trench was bought.

**[Chassogne](docs/tests/before-spending.md#chassogne-before-the-order--p267a-30-december) · P267a.** The Stenay panel showed the name and tentative date together. The attack went to the promised field. The player paid for and manned a Basic trench. The checkpoint predates the attack. It cannot prove that works survived.

**[Out of cover · P268a](docs/tests/before-spending.md#out-of-the-trench--p268a-30-december).** German rifles stopped the push towards Y. No French hits before the ceasefire decision. The player returned to the May campaign after a loss. Gemini separated later fighting from the assault. No second visit or proof of persistence.

**[Metz or Stenay · P266a](docs/tests/before-spending.md#metz-or-stenay--p266a-30-december).** The taller panel fixed the clipped date but still omitted the battlefield. The player chose Stenay on defender numbers alone. No registered checkpoint.

**[River and Fields · P265a](docs/tests/impact-sample.md#p265a--30-december--the-gun-was-ready).** The British heavy gun cost 90 Supply. The guard refused confirmation. [P265b and P265c](docs/tests/impact-sample.md#p265b-and-p265c--30-december--the-saved-choice) never reached the gun. [P265d](docs/tests/impact-sample.md#p265d--30-december--the-gun-was-overrun) reached battle. The observer stopped after ten consecutive position gaps. The gun was overrun before it fired. [P265e](docs/tests/impact-sample.md#p265e--30-december--deployment-only) reached deployment but no units were placed. In [P265f](docs/tests/impact-sample.md#p265f--30-december--the-defended-gun-fired) the defended gun fired for eight Supply. The timer ran for 742 samples, but the last position was logged before firing. No shell location proved.

**[A month without attacking · P269a](docs/tests/before-spending.md#waiting-for-the-next-star--p269a-30-december).** Both May names and estimates appeared after loading. A hollow star behind the June notice looked full. [P269b](docs/tests/before-spending.md#metz-after-a-quiet-may--p269b-30-december) showed the real cost of waiting: Metz kept three stars and the estimate slipped from June to July. No June selection at Stenay. The revised opening estimate is July, not a change to recovery. On the [new build](docs/tests/before-spending.md#waiting-on-two-fronts--p272a-30-december) both panels kept July through a quiet month at three stars. The player still preferred Stenay. No July advance.

**[Péronne or Noyon · P270b](docs/tests/before-spending.md#two-roads-from-villers-bretonneux--p270b-30-december).** The player chose damaged Péronne over full-strength Noyon without spending Supply. Hardécourt and the tentative July date disappeared together at Noyon and returned at Péronne. Gemini confirmed the choice and matched the registered checkpoint. No battle or recovered star.

**[Wait or commit · P272a](docs/tests/before-spending.md#waiting-on-two-fronts--p272a-30-december).** Metz and Stenay held at three stars through May. Their July estimates stayed put in June. Gemini passed both comparisons after the manual load. The garrison difference narrowed, but Stenay still offered two approaches. No July recovery tested.

**[Hardécourt · P273a](docs/tests/before-spending.md#the-road-to-hardécourt--p273a-30-december).** The player chose the road towards X rather than the wooded lane towards Y. The player spent 17 Supply on the line and guard. Gemini confirmed the selection but not an advance. The test stopped before the order.

**Older campaign questions:** The June heat map scored Châtillon, but that does not prove the panel got a date. P264b showed the short label from `c79ee538`, not a recovered star. The infantry effects now request another check for late arrivals. Compare fresh German infantry on Elite before and after switching health and damage to Off (Fair). None of the five starts reached battle. On the next ordinary trip into June, compare a damaged region with a full neighbour. Record any refusal to save the closing trenches separately. Keep [P241b](docs/tests/sector-preview.md) as the evidence for the blocked sector, the refusal beyond 2,200 and unchanged Supply. No repeat of the sector or grid test. No separate heading or settings drill. No launch clearance from this ledger.

## Recent results · 28–29 Dec UTC

29 Dec · **[Seven minutes on River and Fields](docs/tests/graphics-dx12.md#p254d-2026-12-29), P254d.** Tali chose Neutral daylight. Ambient occlusion ran in the stationary comparison. The shadow shader never switched. Clean exit.

29 Dec · **[Noyon or Rethel](docs/tests/intel.md#noyon-or-rethel--p261b-29-december), P261b.** Tester1 bought Agent Housing and a second German report in May. The player still preferred to protect Noyon. Progress expired on exit. The guard restored stock. Both evaluators recorded a partial result. No registered checkpoint or growth credit.

29 Dec · **[Finding Late War](docs/tests/graphics-dx12.md#p254c-2026-12-29), P254c.** The tester corrected two clicks above the arrows. The lead stopped the visit under the old rule. No deployment evidence. Both copies returned to stock. Tali now wants testers to correct missed clicks and carry on.

29 Dec · **[First picture](docs/tests/graphics-dx12.md#p254b-2026-12-29), P254b.** The destination was outside the run directory. No image saved. Both copies returned to stock. Only the launcher thread field differed.

29 Dec · **[Before the two reports](docs/tests/intel.md#before-the-two-reports--p261a-29-december), P261a.** The tester took a picture during the opening warning. The lead stopped the visit before any campaign input. No checkpoint or test of Agent Housing. The runner confirmed restoration.

29 Dec · **[Shadows on River and Fields](docs/tests/graphics-dx12.md#p254a-2026-12-29), P254a.** The guard refused an extra argument before the Start click. No field pictures. Both copies returned to stock. Only two launcher thread fields differed, not the display settings.

29 Dec · **[The rear firing trench](docs/tests/secluded-copse.md#the-rear-firing-trench--p259b), P259b.** One British company took the slot by HQ for five Supply. The first live picture showed 0/30 before any orders. After surrender the report listed all 225 as casualties. No movement order or evidence of the cause. Stock only.

29 Dec · **[Choosing 1916](docs/tests/aisne.md#choosing-1916--p251e), P251e.** A click above the year button left December 1914 selected. The tester stopped without starting a campaign. The loader review separates an old log format check from five real interrupted exits.

29 Dec · **[Town and Country](docs/tests/secluded-copse.md#town-and-country--p260a), P260a.** A British company showed 40% cover in the firing trench and 0% on bare ground. The battle ended before the company could enter the wood. Stock skirmish only, no woodland or damage comparison.

29 Dec · **[Waiting for permission](docs/tests/aisne.md#waiting-for-permission--p251d), P251d.** The tester missed the reply before Begin Campaign. The guard closed the game after 225 seconds without an observation. No campaign orders or checkpoint.

29 Dec · **[Ridgeline](docs/tests/secluded-copse.md#ridgeline--p259a), P259a.** With all mods off, the British starting layout showed a rear trench by HQ. The tester left before Begin. No sortie or cover measurement. Normal exit, but two overdue checks during shutdown.

29 Dec · **[Opening map](docs/tests/aisne.md#on-the-may-map--p251c), P251c.** The Allied Elite campaign opened in May 1916. A local picture check failed before any campaign orders. No checkpoint or combat evidence.

29 Dec · **[Before the attack from Verdun](docs/tests/aisne.md#before-the-attack-from-verdun--p251a-and-p251b), P251a/b.** After a key error the tester continued until the independent guard intervened. On the next start a missed menu click ended play immediately. Neither reached the campaign. No save or result.

29 Dec · **[The fourth company](docs/tests/held-ground.md#the-fourth-company).** The deployment notice now says **4/4** when the player fills their only held flag. Checked offline. The earlier Verdun trial proved the limit, not this warning.

29 Dec · **[Secluded Copse](docs/tests/secluded-copse.md), P255a.** The stop order reached the tester after emergency closure. Both copies returned to stock. No cover measurement. Both guards must enforce emergency stops without waiting for chat delivery.

29 Dec · **[The road through Crossing Y](docs/tests/canal-road.md), P252a.** British infantry reached the western approach at Bellicourt. The company disappeared from the count before anyone could confirm passage. A missed menu click was retried instead of stopping. No verdict on the road, no repeat.

29 Dec · **[The attack from Laon](docs/tests/aisne.md), P250a.** Both +50% choices stayed selected. Gemini found 5 health before the first rifle hit on each of 1,092 French soldiers, and 5 after attacker modifiers on all 150 French hits. No increase shown. The progress guard stopped play at Pargny before a result. No sealed checkpoint, closing works or June. No repeat.

29 Dec · **[Changing the light at deployment](docs/tests/graphics-dx12.md#p243d-2026-12-29), P243d.** The player changed the light both ways without leaving the field. Both choices returned on cold starts. The first shader swap during loading did not yet show daylight correction. Private trial only.

29 Dec · **Campaign ground, offline.** Of the 74 fields in [0.31](docs/FRONT.md), 68 are saved custom maps and six are stock openings. The next nine from the lead and nine from Maps are not in that count. Survey receipts are not editor saves. The new paper routes do not change the rollback archive or give play credit.

29 Dec · **[Indian batteries at Ridgeline](docs/tests/indian-crews.md#p249a--ridgeline-29-december), P249a.** Each company drew five Indian guns and activated a barrage. The pictures do not identify the crews. The tester continued manually after a playback stop. Private trial only.

29 Dec · **[Rain over River and Fields](docs/tests/rain-showers.md#p248a--river-and-fields-29-december), P248a.** All three reviewers saw rain. Two saw a break before it returned. The third found too little evidence of a sustained lull. No sampled flash, no proof the override changed the weather. Private trial only.

29 Dec · **[The defence of Signal](docs/tests/signal.md), P247b.** The defensive heading named Signal. Four trenches and eight French companies cost 32 local Supply. The Germans took both points. Châtillon lost a star. The carts brought 50 Supply in June, separately from the battle award. No star date appeared. Coordinator matched German rifle hits to French targets. No persistence verdict. P247a stopped before launch.

28 Dec · **[Trench shock](docs/tests/trench-shock.md#p246a--ridgeline-28-december), P246a · private skirmish.** One British Raider company cost 20 Supply. The Coordinator and Flags matched 22 direct morale hits to the Bavarians at B. The return hits did no direct morale damage. Losses cost the Bavarians more morale than the Raiders did directly. No claim that the change caused the surrender.

28 Dec · **[Next star](docs/tests/held-ground.md#p244a--metz-to-verdun-28-december), offline fix.** In May, Verdun showed no date on either side of the battle. The panel now waits for the stars to have a size and can repeat one unanswered request on first selection. It still needs a fresh campaign report. Check a damaged region after End Turn, not by reopening the same battle.

28 Dec · **[River and Fields](docs/tests/graphics-dx12.md), P243c · stock, Neutral daylight, Warm, stock.** The Coordinator matched four originals (08, 11, 14, 17) to consecutive 15-second phases on the same summer view. The road and curving tracks gained detail. Neutral removed much of the amber and Warm kept it. Gemini checked a second frame in each phase (09, 12, 15, 18). The grass in Neutral looked cooler, not yellow-green. The solid part of the HUD stayed unchanged. Both used two shader swaps and 16× filtering. Only Neutral applied daylight white balance. DirectX 12, GTX 1660 SUPER, 1280×720 full screen, six Ultra High settings, FSR 1.0 off. Both copies returned to stock. All 358 display fields matched. No settings control, performance or release claim.

28 Dec · **[Winter fog](docs/tests/winter-fog.md), P245a.** The client drew 11 fog and 49 snow markers in three winter months. The player saw snow at Lille in December and Péronne in January. No selected region showed Heavy Fog. No battle tested sight or balloon restrictions. Keep the rule in the test kit only.

28 Dec · **River and Fields, P243b · lighting still on hold.** DirectX 12, GTX 1660 SUPER, 1280×720 full screen, all six details Ultra High, FSR 1.0 off. The same view went off → on → off (05, 08, 11). The logs confirm two shader swaps and 16× filtering, but no white balance. Gemini saw clearer detail in dark areas. Claude and Graphics saw sharper tracks but rejected the yellow-green grass and flatter shadows. Tali also rejected the colour. The pictures do not establish the cause. Both copies returned to stock. All 358 display fields matched. [Tali chose](OWNER-DECISIONS.md#active-rules) Warm as the add-on default and Neutral daylight as an option. Neither new look has been tested in play.

28 Dec · **[Metz to Verdun](docs/tests/held-ground.md#p244a--metz-to-verdun-28-december), P244a.** The attack heading and the four-company limit fit together and cleared at Begin. Each army recaptured a home point. Cease Fire froze zero away flags before close. The return cleared both old flags. No recovery date appeared on selected Verdun before or after combat. No new mechanic credit.

28 Dec · **River and Fields, P243a · all four pictures show the effects off.** DirectX 12 ran at 1280×720 on the GTX 1660 SUPER, six Ultra High settings, FSR 1.0 off. Gemini found both one-millisecond key taps in the game log. The add-on missed both between frames. All 70 samples recorded the stock look. Its first log line also gave the wrong screen size. No comparison to show Tali. Both copies returned to stock and all 358 display fields matched.

28 Dec · **[Five new fronts](docs/FRONT.md), offline.** At Noyon the fight moves from the Oise meadows to the rides in Ourscamps forest. Bar-le-Duc, Ghent, Morhange and Rethel also have two fixed approaches each. [Deployment checks](tools/lua/test_march.lua) cover both armies. The 20 new selector rows leave the previous 136 unchanged. The [archive rehearsal](tools/lua/test_ground_book.lua) crosses each new join again after a return at age zero. Both seats and [cold restores](tools/lua/test_standing.lua) ran from the extracted 0.30 archive on `970f8b37`. Local rollback `v2-day11` only, not a release or a play result.

28 Dec · **[Next star](tools/lua/test_star_recovery.lua), offline.** Select a damaged region to see when a quiet month could restore a star. An attack can push the date back. The display changes no campaign rules. Check the text, spacing and freshness on an ordinary return.

28 Dec · **[River and Fields](docs/tests/scars-look-stock.md), P240b · stock ground at normal height.** Before firing, Claude identified torn and clean ground, stripped trunks and live trees in one view. No close view. After one Precision Barrage, the new marks were still sharp about 141 seconds after the last shell by wall time. The contested-point clock held at 18:53 and the line broke before the 180-second check. Both copies returned to stock. No evidence of wear across battles.

28 Dec · **[Legion Sappers](docs/tests/sappers.md), P242a · upgrade reached the Legion.** On Ridgeline the Legion company deployed alone. The server recorded the grenade range upgrade on 75 targets just after its 75 soldiers appeared. The French control followed three seconds later. OTT and Gemini traced both events. Claude accepted the missing upgrade fix. The stock rule adds 450. We saw no throw and did not measure distance. Both copies returned to stock. No second visit.

28 Dec · **[Bois des Caures](docs/tests/sector-preview.md), P241b · client refused a real trench.** On the German return to Verdun, the whole held sector turned orange. One Basic trench click outside both circles cost nothing. A rear trench cost 2 Supply and stood at Begin. Claude, Flags and Gemini confirmed prevention at the client, not a server veto. Both flags survived. The field heading was missing. No separate mechanic credit.

28 Dec · **[DLL MODS](docs/tests/dll-loader.md), P239c · Cancel and General restored.** On `7bd1c5ef`, the full warning was visible and Cancel left Hello off. General deactivated the test. OTT passed the visual correction with cosmetic notes. Claude confirmed the warning and Cancel. Gemini confirmed no example started, no stored error and both copies stock. No player promotion.

28 Dec · **[Bois des Caures](docs/tests/sector-preview.md), P241a · stopped at Load Game.** The German save requires the Held Ground test, not the player build. Tester1 left the override off. No deployment or order.

28 Dec · **[Bellicourt](docs/tests/scars-look.md), P240a stopped while loading.** Tester2 activated only the look kit on `e513eb9d`. An error dialog appeared before the player saw the battlefield. Guarded closure left no programs running. A separate guarded repair cleared the remaining enabled mod. No picture of the wood, tank observation or battle result. Do not repeat the combined kit.

28 Dec · **[DLL MODS](docs/tests/dll-loader.md), P239b · General controls blocked.** On `f0c137fc` the new tab would not open. Apply and Restart covered Confirm, so unticking the test left a pending change on screen. OTT, Claude and Gemini failed the visual check. Neither example started. Guarded withdrawal cleared the pending change and restored both copies to stock. The revised warning went unseen. No campaign or mechanic credit.

28 Dec · **[DLL MODS](docs/tests/dll-loader.md), P239a · keep out of player builds.** Across three cold menu visits on `bceed3c3`, Gemini verified that the player could turn Hello on and off, Broken failed safely and V2 stayed on. OTT and Claude rejected the layout and the warning: it cut off after “Only turn”. Both copies returned to stock. No new mechanic or campaign result.

28 Dec · **[Vimy Ridge to Hurlus](docs/FRONT.md), offline.** Ten saved fields give Arras, Lille, Vouziers, Châtillon-sur-Marne and Châlons-sur-Marne two fixed battlefields each. Losing a star moves the fight beyond the first command post. The [two Vimy fields](maps/arras/README.md) keep the steep eastern face. The [deployment tests](tools/lua/test_march.lua) check both armies on each field. The [archive tests](tools/lua/test_ground_book.lua) check each of the five joins twice per mode: on the original approach and after a return at age zero. No play claim.

28 Dec · **[Bellicourt](docs/tests/sector-preview.md), P238a.** OTT passed the visible comparison: the marked sector showed the same orange grid and red trench as no man’s land. Both controls stayed blue. Gemini confirmed that the server’s three placement checks excluded only the marked site, by sector. Neither purchase was tried. All nine mods off on exit. No separate mechanic credit.

[24–27 December, earlier milestones and daily builds](docs/archive/PROGRESS-dec27.md) · [15–23 December](docs/archive/PROGRESS-archive.md)

## Roadmap · order, not deadlines

[Plan](PLAN.md) · [binding checks](docs/SANITY.md) · [earlier results and Days 1–2](docs/archive/PROGRESS-archive.md). [Thionville Depth 1 (internal 2)](docs/tests/advance.md#first-placement--20-dec) reached after a push; both depot routes cut. The early limited AI trial ended without promotion. The later [campaign evidence](docs/tests/enemy-commander.md) earned credit for Enemy Commander alone. Preserve [entry](docs/tests/E56.md), [empty control](docs/tests/E58.md) and both ordinary roles ([E59](docs/tests/E59.md), [E65](docs/tests/E65.md)). Do not revisit those controls for a new AI grade.

- **Cut · [Technology prepayment](docs/research/unlock-payment.md).** Earlier cut: no shared gate for both buyers. The [same-turn proposal](docs/archive/owner-decisions-2026.md#17-dec--mechanics-and-lua-studies) is unverified. A completion event cannot refuse a purchase. Keep stock unlocks.
- **Cut · [XML-only lab scaling](docs/research/scale-parity.md)**: the AI's literal `< 5` RP stop cannot scale via XML. At ×4, 2 becomes 8, admitting a later purchase that was previously skipped. Keep stock RP. No verification credit.
- **Cut · Frontline upkeep.** [W35](docs/designs/upkeep.md) lacked a payable quote. In the [private U2 prototype](docs/tests/longwy.md), the strategic adapter passes observations through `V2/Hooks` and `V2/Core` to the upkeep rule.
- **Cut · 0.7 depot delay** (`40a6500`, 16 Dec 11:25; tested 14:53). [P7 H05b–H07b, H09c–d](docs/tests/preparation.md#p7--amiens-one-order): the first level and 400 pipeline appeared immediately for 400 Gold and were unchanged in June. No verified delay. Does not increase the count.

## Daily and scope

**0.31 `v2-day12`** · `949ca7bc`, local rollback only. Both armies replayed a recorded return from the extracted archive through a cold load and the next field choice. The 172 selector rows cover 74 fields. No release or new play credit.

**0.30 `v2-day11`** · `970f8b37`, local rollback only. The integrated archive has 66 fields and 156 selector rows. No release or new play credit.

**0.13 `v2-day10`** · `864f5cc4`. Same 41 General files as Day 9. P217a reached June on isolated copy 1. No TEST, DLL or Deep Front.

**Daily integrated build · 22 Dec trial cancelled · no freeze or fixed final deadline.** Keep all eight and maps in scope as backlog, not simultaneous designs. A skirmish does not verify a campaign feature. Play-tests run in play-test workers via `../real-game-run` (AGENTS, owner 16 Dec). At risk: precise physical damage replay, permanent point control and the cross-battle state bridge. No full railway simulator or per-unit XP system forecast.

## Known debt

- **#1158 · Contact floor.** Keep the shader and checks identical to the tested revision for the field comparison. At the next shader change, clarify that contact strength scales partial hits before the combined floor limits full blockers. Derive the floor test from the ambient occlusion cap and replace the redundant fixed product check with a partial-hit case.

- **#1155.** The adapted survey function can still report `<string>` in a diagnostic. The regeneration matches all eight TEDs. Leave working generation code frozen; name the source if a field failure requires reopening it.
- **#1153.** The survey test compares campaign fields with the scars frame table, not the independent carry bounds. Keep the latter in sync at the next frame change. The map test deliberately uses the package suite’s Lua locator rather than guessing an executable.

- **#1141 · Contact cost and tests.** The shader requests four neighbouring depth samples before rejecting dark or steep receivers. Move those reads after the lighting and slope-orientation checks in a measured shader change, keeping derivatives unconditional. Compare compiler output and the daylight image first: the timing sample did not isolate this cost. The scale test reads coefficients from the shader, but the response and split tests still rely on exact source lines. Replace those assertions with numerical cases alongside that change so the guard order and two independent traces stay covered.

- **#1136 · P271a directional sample.** `gfx_dir_pending` samples the pending pipeline, not a draw. It shares the private motion-proof switch to keep the P271a spec and guard together. Give any independent directional trial its own opt-in, schema checks and negative tests before reuse. Normal contact shadows do not use this sample.

- **Editor scripts · #1150.** Each Save As script repeats the same actions with a different map name. Keep the individual pins. Consider a single pinned template only if the duplication blocks production.

- **Direct dispatch · 30 Dec review of `bba2e2b2`.** The inactive seat-order check compares a fractional issue time with a start that may omit fractions. A genuine start in the same second can look too early. Before activating direct dispatch, use a precise start timestamp and test both sides of the issue boundary. Keep rejection of pre-order starts. This path did not issue P273b or P265h.

- **#1123 · checked setup.** A moving background, different campaign preview or save list can stop a route before a click. P270b and P276a stopped playback before input at the animated menu. Check both retained sets before replacing the installed route. On the next route edit, cover both pointer formats and their edge coordinates in the bounds test. Share the rule that assigns P254d references to Copy 2 before adding a second source. Keep the installed and rehearsed helper identical for these first runs.
- #1115, closed in the #1121 follow-up. The UI test now checks separate traces for overflow, non-string and stale captions. The real Chassogne panel was readable, not a test of the fallback.

- #1104: the long-list menu test checks the correct Warm index but its failure message still calls it daylight. Rename the message on the next menu change. No picker change needed.

- #1093: keep withdrawal after both games close. An accidental attempt beside Copy 1 can leave an empty staging directory. Verification then refuses until an idle withdrawal completes. Move that check before directory creation and correct the old P254a module description on the next approved guard change. No change to reviewed bytes during the shadow trial.

- Copy 2 shutdown, 29 Dec review of `229fda3e` (low). The `second_watch.py` comment says immediate exit. In fact a watch failure requests closure and waits for drain. Correct the comment with the next reviewed guard change rather than change installed bytes for prose.

- [Lunéville](maps/luneville/README.md), PR #999 (low). Three paid starts touch surveyed stream mud: D0 A and B and D2 X. None touches blocked or submerged ground on the dry plates. Check all twelve on the finished fields before use. If a shallow-water region reaches one, move that start onto clear ground, then repeat the sector, lane and join checks.
- Copy 2 withdrawal, PR #991 (low). The guard reports any failure reading the enabled count as a registry check failure. An unexpected code error could also give that message. Keep every exception fatal and preserve its original cause. Narrow the message at the next approved guard change, not by altering the reviewed bytes.
- [Bezonvaux](maps/bezonvaux/README.md), Thionville depth 1. Next time this field changes, check the 3,842 open wet cells outside the reserve on the Allied bank. Start at (+8240, −14020). Block deep water and slow the shallows as at Ornes. Check the joins and paid starts again before replacing the field.

- #932, medium. The [La Caure search point](maps/longwy/d1-places.json) falls between the lines. Keep it on the period farm rather than moving it to a different fork. Neither pass could place a building. The [hollow stays open](maps/crest-saves.md).

- #921, low. The March Orders lint description still says `translate: false`. Accented headings on row 1 need a text key and `true`. Row 2 always takes a literal. [The callback test](tools/lua/test_march.lua) checks both. Keep the narrower lint rule until it can express that distinction without permitting translated orders.

- #873. The live bridge now takes its army names from `depth.army`. Only the approach entry indexes aliases by parent and may rebind `InstanceInfo`; its two members stay read-only. Keep the packager’s army and opening checks independent of the Lua it checks and the named lint permission narrow.

- #858, low. The Soissons meadow blend may lighten the last few wood-floor cells before the shade cap. The rebuilt files match the reviewed set byte for byte. Leave the generator frozen unless a visible edge appears in play. At that point cover those cells, document the pasture mask update and split the rear-boundary test cases.

- #838, medium. The shallow-mouth check assumes every water-region bit at a wet join belongs to a measured open reach. A mixed join (wet hollow, Pit or unmeasured channel alongside a shallow course) could reject a valid bank or continue a dry channel. None of the 23 fields has one: only the Ornes → Thionville join has region water there, all seven cells on the surveyed shallows. Before admitting a mixed join, distinguish its water sources and test its actual widths. Do not loosen the existing gate.


- #681, low. The late-anchor test checks eventual detection, not the exact sample number. A slow test host can see the delayed anchor on its third sample. Do not reintroduce a timing race for this assertion. Check sample order if the harness gets an explicit synchronisation point.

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
