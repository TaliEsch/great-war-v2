# V2 feature ledger · 28 December 2026 · day 10

**Mechanics verified in-game: 9** ([ledger](features.json)). Latest: [better ai](docs/tests/enemy-commander.md) at 2026-12-26T07:41:00Z. 48 h after that result: **2026-12-28T07:41:00Z**.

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

27 Dec · **[Kemmelberg and Longwy](maps/crest-saves.md), offline.** Five fields saved in isolation. Both main meshes connect every command, flag and entrance. Three strips carry through with their buildings. [0.28](docs/FRONT.md) binds all five in the campaign. A full-strength attack on Longwy from Verdun goes to Beuveille, even if Verdun has already lost a star. Not yet played.

27 Dec · **[Client bridge](docs/tests/bridge.md), P237b.** Claude and Gemini passed the stock skirmish with no mods selected. Tester2 opened the British Infantry card on Crossroads Town. Three client interfaces closed with matching callbacks. The final menu had no recorded close. Held Ground and scars were off. Both copies returned to stock. No mechanic credit.

27 Dec · **[Enemy commander verified](docs/tests/enemy-commander.md) (E232).** Claude credited `better_ai` on existing campaign runs: it attacks, takes ground, builds and defends. Unit effects, balance and Over the Top units remain open.

27 Dec · **[First German attack](docs/tests/first-defence.md), P236a.** Both graders confirmed an ordinary Allied defence and the return of the two battle choices on 0.27. After surrender at Châtillon-sur-Marne, June still showed Faster Reinforcements off and Extra Supply explicitly Off (Fair). No repeat of the Veteran bonus measurement. The May stores order cost 200 Supply. In June Amiens paid 100 Gold after the ordinary 1,200. Stock ground, not a test of custom headings or held sectors.

27 Dec · **[Rethel → Château-Thierry](docs/tests/rethel.md), P235a/b.** Claude and Gemini confirmed the German four-star opening and settlement on 0.26. Army Intel revealed four French corps. The first battle ended early in a network outage. In a fresh campaign a paid trench stayed occupied through the cease-fire. A minor loss left the town at four stars. No second visit or new verification count. The new deployment heading still needs a picture in play.

27 Dec · **[Command sides](docs/FRONT.md), offline.** Each army starts at its own end, even after retaking a region. Deployment names the field on first arrival unless a held flag needs the space. Captured trenches show damage at handover and remaining health after an order. Check these notices as they come up in play.

27 Dec · **[Other stock openings](docs/FRONT.md), offline.** Château-Thierry, Metz, Soissons, Stenay and Péronne now keep the same approach and use all three stages of wear. A new appearance does not add a battlefield or a second history. No play result.

27 Dec · **[Thionville](docs/FRONT.md), offline.** At full strength the destination now selects Map 02 even when the border originally led to a different map. Its three appearances share one history. The other 40 selections stay fixed. No new play result.

27 Dec · **[AI settings](docs/tests/ai-cheats.md), P234b · return lost.** On `c4d3407d` the Veteran AI’s Supply conversion rose from 0.3000 to 0.4091 and its battle Supply from 1,337 to 1,823. The reinforcement interval fell from five seconds to 2.5. Switching it off in battle restored five seconds, but the campaign page showed it on again. Resetting Supply restored 0.3000. No extra company observed. Clean exit, new `P234-RELAY` checkpoint. No verification credit.

27 Dec · **[Room to defend HQ](maps/hq-approaches.md), offline.** Eleven flags moved on ten fields. All 35 saved fields now leave at least 5,000 units between every flag and both headquarters. The headquarters, paid trenches and terrain did not move. No new play result.

27 Dec · **[Held Ground](docs/tests/held-ground.md), P233f · both remaining points passed.** Claude and Gemini confirmed the Verdun return on `d28f34a4`. The four-infantry limit stayed above the stock objective until Begin. The player paid five Supply for a fifth company and still saw its icon in the third TEST trench. At Begin that trench was empty, the other two and German HQ were occupied and all five companies were alive. Occupancy does not identify a company. The icon and order log need care. Clean exit, original checkpoint and resting pin restored. No new mechanic or release.

27 Dec · **[AI settings](docs/tests/ai-cheats.md), P234a · choices lost.** On `3dfabbd2` the player could open all eight settings on Veteran, choose +50% Supply and faster reinforcements and make a new manual save. Both options showed defaults in battle and on return. Claude and Gemini confirmed the clicks reached map scripts but not the AI handler. No store write at either click, no applied bonus proved. Clean exit and restoration. Do not assume the checkpoint contains these choices.

27 Dec · **[Held Ground](docs/tests/held-ground.md), P233e · partial.** Claude and Gemini graded the Verdun reload on `46c259aa`: **3 pass, 1 fail, 1 open**. A valid-looking player trench click inside A1 was refused, nothing appeared and Supply stayed at 1,013. G1 unlocked at 180 seconds. The invalid tank-state errors disappeared. **Fail:** the German attacker saw “Defending” and the stock capture objective instead of the limit. **Open:** the TEST trenches were requested before A1 changed hands; creation returned nil, so there was no fifth-company test. Clean exit, original checkpoint intact. No player release.

27 Dec · **[P233d](docs/tests/held-ground.md), marker-free return.** Both graders confirmed German A1 and French G1 on the return from Metz, despite a zero count on that border. An enemy company moved out, an AI build was refused inside, a player trench cost two Supply outside, and recapture unlocked A1. The notice was hidden and a tank query flooded the error log. The expiry setup was TEST-only, not an ordinary campaign win.

27 Dec · **[Four approaches](maps/grove-saves.md), offline.** Ten new fields and five replacements saved in isolation. Both main meshes connect all sites and entrances. Four fields retain rear-reserve Brush overlaps. The 52 recorded works still fit on the revised Bezonvaux and Ornes. Campaign bindings followed in 0.23, not a play result.

27 Dec · **[Held Ground](docs/tests/held-ground.md), Verdun.** Gemini graded P233c **FAIL (crash)**. A1 changed hands while the clock was paused, before the decision, as in P233b. Only G1 persisted. Unlike P233a, the return from Metz restored G1 despite a zero border count. The server crashed just after the notice and no-build zone appeared in the log. No deployment, cap or unlock proof. Keep these objects out of play. The operator dismissed the dialog instead of stopping. The guard restored the machine, but its normal exit code was not a clean battle exit. Keep the earlier checkpoint sealed.

27 Dec · **Campaign reconciliation, offline.** A change of depth or owner observed on the campaign map clears the held flags, not the trenches. The live return does not prove detection of a change and reversal between observations.

26 Dec · **[Five openings](docs/FRONT.md), offline.** The four-star approaches to Metz, Château-Thierry, Soissons, Stenay and Péronne use the same roads and works from either side. The original trench draws matched in both seats. The native Thionville pilot still needs the Verdun approach. No four-star play result yet.

26 Dec · **[Nancy](docs/tests/nancy.md), player 0.22.** P232c: Gemini confirmed a muddy crossing slowed regular German infantry. Claude confirmed the French defence. The fort and a machine-gun nest opened fire and the French took Y. The game returned to campaign. No claim on the exact speed, painted cover, weather or the attack planner. P232a and b stopped in setup.

26 Dec · **[River fronts](docs/FRONT.md), offline.** The player table now continues Thionville beyond Ornes and adds three levels each at Château-Thierry, Soissons, Stenay and Péronne. The compact Clignon rehearsal carries a third trench that stays behind on a longer advance. This is not play evidence.

26 Dec · **[P229a](docs/tests/vionville.md), player 0.19.** Gemini and Claude confirmed a May Allied attack on Metz 20:2. After paying for carts the player dug a trench at Vionville, manned it with two regular French companies and collected Field Trials on return. The German commander sited two manned works. Metz held. No End Turn.

26 Dec · **[Clignon](maps/chateau-thierry/README.md) and [Péronne](maps/peronne/README.md), offline.** Moved three flags and adjusted the left approach and sector boundaries at the Clignon. All 23 pre-editor fields now have room for paid starts in every sector on both sides, including scenery and entrance clearance. Use the saved layers, not these layouts, for the final paid-start check. Péronne’s long rear came from the TED; its open Brush is inherited, including stock reserve cells now in play. Preserve the original readback.

26 Dec · **[P227a](docs/tests/verdun.md#26-dec--p227a-on-the-player-field), player 0.18.** Gemini confirmed a paid German attack at Verdun 19:2. Bois des Caures loaded. The player dug and manned a trench, fought briefly and returned to a Minor Loss. A hold, not a crossing or another verified mechanic.

26 Dec · **[Metz and Meaux](docs/FRONT.md), offline.** Six more fields, 30 paid starts and 24 templates. Metz keeps its native opening. Meaux puts the Allied army in the north. The same 12 selector rows serve both armies, including the two Thionville pilot overrides. No new game result.

26 Dec · **[Verdun](docs/FRONT.md), offline.** The player archive binds four fields to the same depths for both armies. Checked 20 starts against the saved terrain, generated 16 templates and replayed the extracted campaign on both seats.

26 Dec · **[Water joins](docs/designs/map-layout.md#checklist-before-the-map-editor), offline.** First survey of 14 saved fields and nine western layouts flagged seven: Château-Thierry d1–2, Thionville d3, Soissons d1–3 and Stenay d3. The second Soissons survey omitted a captured brook. Both Meaux joins match. All four regional recipe corrections are in source. The offline recheck covered all 23 fields, not new saved exports. Pargny and Givry now have dry HQs and exact shifted copies. Claude cleared the editor after these moves. The [thirteen new saves](maps/ridge-saves.md) include a replacement at Péronne d1. Its short rear held and the movement grid survived unchanged. Inspect Stenay in the final appearance pass: the editor viewport was black on all three high fields.

26 Dec · **[Enemy Commander](docs/tests/ai-stage6.md).** P223d: both graders confirmed tactical control through the captures in skirmish. P225c: both confirmed completed hospitals at regions 40 and 43 after reload. Integrated switches #810 and #816. P226a partial; P226b passed. Stage 4 personas and support-stack correction integrated. P228a: independent confirmation of all 38 ordered AI structures in the trench siting test. No ledger promotion.

26 Dec · **Over the Top, compatibility branch only.** Claude confirmed P231b. No change to master’s dependencies, player evidence or promotion count.

26 Dec · **[Settings](docs/tests/mod-settings.md).** P224b showed the main-menu tab. P224c exhausted memory in pause Options. In P224h, switching from General to Mods in pause and ticking the box sent one RPC, with normal memory use. Claude confirmed the click and log. This does not prove persistence, DLL loading or release readiness.

24 Dec · **[First fourteen fields](maps/first-saves.md), offline.** Saved navigation on four Verdun fields, three each for Meaux, Château-Thierry and Metz, and one for Thionville. Replaced three after the road review. No player build change, arrival or crossing.

24 Dec · **[P219c](docs/tests/amiens.md#24-dec--p219c).** Gemini passed Stores. May reloaded without charging twice. June returned 100 Gold, no Supply. Guard restored. Both routes covered. No promotion.

24 Dec · **[P219b](docs/tests/amiens.md#24-dec--p219b).** Both graders passed the repaired opening, Stores debit and Agent Housing wording. May stalled after auto-resolve. No June. Guard restored.

24 Dec · **[P219](docs/tests/amiens.md#24-dec--p219).** Both graders passed the carts’ June return (+50 Supply) and failed Stores: a mission interrupted the offer. No second June, reload or research hint. No promotion.

24 Dec · **Deep Front verified (E218).** [P216](docs/tests/first-return.md#24-dec--p216) kept the player’s linked trenches after a restart. In [P218e](docs/tests/march.md#24-dec--p218e) the dated rule selected the 1918 field, not the battle count. All 133 works returned, paid facing and upgrade intact. [#708](https://github.com/TaliEsch/great-war-v2/pull/708) enabled Deep Front for both 1916 campaigns in the normal build. The improved ground was checked offline only.

24 Dec · **[P218d](docs/tests/march.md#24-dec--p218d).** Claude and Gemini passed the return and HUD. All 133 placed, enemy upgrade recognised. The saved campaign functions still selected by count. No evidence for standing rules. Stock restored.

24 Dec · **[Standing returns](ARCHITECTURE.md#deep-front), offline.** [3,359,160 prefixes](workers/W97-report.md) through six battles, including auto-resolve, alternating regions and swapped roles. Saved the latest closing marker and last active depth across each simulated reload. Replayed the June records: 133 works and two commands. Exercised partial records, stock fill, empty-line relief and the enemy upgrade notice separately. No real load of the new format yet.

24 Dec · **[P218c](docs/tests/march.md#24-dec--p218c).** Gemini and Claude passed the return after the June reload. Paid facing preserved. The HUD counted a German upgrade as a gap. No rerun, promotion or change to the daily build.

24 Dec · **[P218b](docs/tests/march.md#24-dec--p218b).** Gemini and Claude passed the advance (34/34) and paid turn (one Supply, two joins). Guard kept June. The return failed: stock fort trenches got there first. Offline in the revised order: 133 sites plus seven guns. Each single refusal left 132 sites; the pair left 131. No player switch or ledger promotion.

24 Dec · **[P218a](docs/tests/march.md#24-dec--p218a).** Gemini and Claude accepted the campaign route and June field change. No captured trenches: two scripts shared a name. Card and rebuilt return untested. Exit 6, no checkpoint.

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

No new full mechanic in the 48 hours after the 21 Dec result. [Informational only](OWNER-DECISIONS.md#active-rules). AI (started 18 Dec 08:57:53 UTC, last action P124b) and upkeep (22 Dec 04:38:21 UTC, P127c) closed without promotion. Keep testing new ideas in the game early.

**[Deep Front milestones](OWNER-DECISIONS.md#active-rules): 5/5 under [SANITY §4](docs/SANITY.md).** [P109n](docs/tests/landing.md#p109n--22-dec-result) passed the network move in battle (Gemini, independently confirmed by Claude, 22 Dec 19:18 UTC). [P109k](docs/tests/landing.md#p109k--22-dec-result) corroborates the move, not a second pass. [P130c](docs/tests/flank.md#p130c--23-dec-result) passed both reinforcements in one Ornes skirmish (E120c, confirmed separately by Claude, 23 Dec 02:54 UTC). [P132b/g](docs/tests/old-line.md#23-dec--p132) passed the full return through Ornes after a restart (Gemini, independently confirmed by Claude, 23 Dec 12:22 UTC). [P135a/d](docs/tests/verdun.md#23-dec--result) passed the German push after a restart (Gemini, independently confirmed by Claude, 23 Dec 15:36–37 UTC). [M5](docs/tests/about-face.md#23-dec--result) passed by owner decision at 17:32 UTC: paid turn in P202b, manned Begin in P201c skirmish only. The milestones alone did not change the count of seven.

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

1. **[Deep Front](docs/designs/deep-front.md#production-plan):** fixed maps by region and depth, then stock seasons. Preserve works and damage. Restored first on 18 Dec. Started 19 Dec 07:00:40 UTC, [P82](docs/tests/E72.md) exercised capture at 09:55. [P96/E86](docs/tests/E86.md): client crash. [S1](docs/tests/E93.md) lost the opponent after the [new trigger](ARCHITECTURE.md#switch-timing). Never launch the early seal. [Guarded DLL setup](OWNER-DECISIONS.md#20-dec--field-switch-and-lua-bridge), same mechanic. Leave wire behind for a return. [P108i](docs/tests/advance.md) placed one trench. The wound and 29 links held on the advance. Show the damage to the player. The German advance passed in P135. The paid turn passed. The Allied chain reached a paid turn and recapture. A paid hold after restart is a different case, not a new drill. Keep all of Fort C on the earlier map.
2. **[Enemy Commander](PLAN.md#better-ai-and-fair-difficulty), Gemini.** Campaign AI, not a restart of the unmatched P124b reserve sample. Skirmish is a test bed. [Upkeep](docs/tests/longwy.md) and N1 depot commissioning remain closed. The [hospital orders and commander personalities](docs/tests/ai-stage6.md) and [French defence at Nancy](docs/tests/nancy.md#p232c--fort-overlook) have separate grades. The [attack from Rethel](docs/tests/first-defence.md) reached the French line, but the player surrendered before the damage records showed a German rifle hit on a French unit. Claude verified `better_ai` in [E232](docs/tests/enemy-commander.md). Unit effects, balance, Over the Top units and `fair_difficulty` remain open.

**Held Ground belongs to Deep Front.** [P233d–f](docs/tests/held-ground.md) showed which flags survived, two refused trench orders, the deployment warning and the four-company limit. The [return](docs/tests/sector-preview.md) showed a whole protected sector and refused a Basic trench outside both circles. The [Rethel settlement](docs/tests/rethel.md) checks the four-star opening, not a second visit. Neither adds a separate mechanic.

**Ground effects.** Campaign fields request the game’s cover and shallow-water rules. Nancy showed slowing and a defending commander, not a measured cover bonus. No winter crossing was measured at Nancy. Later builds mirror winter to the terrain owner. Check the first winter crossing and the spring thaw during normal play. No new verification credit.

**Player archive on hold:** never play the two [0.22](docs/FRONT.md) builds with retired markers. The 0.30 candidate has 66 fixed battlefields in 24 regions and Options → Mods. Keep the played Ornes field for skirmish. The integrated commander, campaign choices, pilots, skirmishes and terrain are not a verified full campaign. No second-win drill or change to Day 10.

**Private comparisons:** Tali chose [the first view](docs/tests/scars-look-stock.md) for ground and woods. Saving and drawing the damage can start. The fallen, wrecks and crosses await separate pictures. Check the graphics add-on separately, at normal camera height with the same view off, on and off again. Neither picture set proves a campaign.

**Next campaign evidence:** Check the defensive heading as it occurs. Keep P241b’s full-sector view, refused order beyond 2,200 and Supply before and after. Match new works to paid orders. Check the date on a damaged region after a real End Turn and a fresh campaign update. No repeat of the sector or grid test. No separate heading or settings drill. No launch clearance from this ledger.

## Latest results · 24 Dec UTC

- [Allied campaign entries](tools/lua/return/README.md), offline. Both Lua hosts exercised the scope request, refused-log reset, field handoff and order lifetime with a deployment double. The later P218 entries above supersede this rehearsal.

- [Quiet return](docs/tests/old-line.md#23-dec--p132), offline only. With a simulated save and settlements, the two recorded P132g battles (41 and 8 works) predict all 43 immediate placements and 72 directed contacts, before the German upgrade. Both directions also tested with synthetic turns and broken lines. No new live result.

[23 Dec](docs/archive/PROGRESS-archive.md#23-dec-utc) · Both Ornes reinforcement routes worked. Two Bezonvaux returns preserved the line. Day 9 reached June.

[22 Dec](docs/archive/PROGRESS-archive.md#22-dec-utc) · First whole landing at Bezonvaux. Campaign defence and upkeep closed without promotion.

[21 Dec](docs/archive/PROGRESS-archive.md#21-dec-utc) · Home Front verified. The line retained damage on deployment. The free drill proved a choice but no paid reversal.

[20 Dec](docs/archive/PROGRESS-archive.md#20-dec-utc) · Field Trials and Volunteer railheads verified. Stock map substitution and short-row save confirmed. Cut tactical switching.

[19 Dec](docs/archive/PROGRESS-archive.md#19-dec-utc) · German Air Field I and Allied Second Section verified. No second rail move. Captured X did not prove retention. Cut both settlement offsets and About Face. Better AI parked until last.

[18 Dec](docs/archive/PROGRESS-archive.md#18-dec-utc) · HQ Relief and both skirmishes passed on the trial build. Fixed extension cut. Returned works retained position even on a different dated map. No confirmed translation or transfer.

[17 Dec and earlier](docs/archive/PROGRESS-archive.md#17-dec-utc) · Both depot delays cut. A paid trench survived a hold. A push did not select a different dated map in June.

## Roadmap · order, not deadlines

[Plan](PLAN.md) · [binding checks](docs/SANITY.md) · [earlier results and Days 1–2](docs/archive/PROGRESS-archive.md). [Thionville Depth 1 (internal 2)](docs/tests/advance.md#first-placement--20-dec) reached after a push; both depot routes cut. The early limited AI trial ended without promotion. The later [campaign evidence](docs/tests/enemy-commander.md) earned credit for Enemy Commander alone. Preserve [entry](docs/tests/E56.md), [empty control](docs/tests/E58.md) and both ordinary roles ([E59](docs/tests/E59.md), [E65](docs/tests/E65.md)). Do not revisit those controls for a new AI grade.

- **Cut · [Technology prepayment](docs/research/unlock-payment.md).** Earlier cut: no shared gate for both buyers. The [same-turn proposal](OWNER-DECISIONS.md#17-dec--mechanics-and-lua-studies) is unverified. A completion event cannot refuse a purchase. Keep stock unlocks.
- **Cut · [XML-only lab scaling](docs/research/scale-parity.md)**: the AI's literal `< 5` RP stop cannot scale via XML. At ×4, 2 becomes 8, admitting a later purchase that was previously skipped. Keep stock RP. No verification credit.
- **Cut · Frontline upkeep.** [W35](docs/designs/upkeep.md) lacked a payable quote. In the [private U2 prototype](docs/tests/longwy.md), the strategic adapter passes observations through `V2/Hooks` and `V2/Core` to the upkeep rule.
- **Cut · 0.7 depot delay** (`40a6500`, 16 Dec 11:25; tested 14:53). [P7 H05b–H07b, H09c–d](docs/tests/preparation.md#p7--amiens-one-order): the first level and 400 pipeline appeared immediately for 400 Gold and were unchanged in June. No verified delay. Does not increase the count.

## Daily and scope

**0.13 `v2-day10`** · `864f5cc4`. Same 41 General files as Day 9. P217a reached June on isolated copy 1. No TEST, DLL or Deep Front.

**0.13 `v2-day9`** · `1b3865028597` tagged locally and staged. All 43 hashes checked. Same 41 mod files as Day 8. [P131c](workers/P131-contract.md) reached June, not July. No recovery result.

**0.13 `v2-day8`** · `3ca4df8e6484` tagged, staged and launched. 43/43 hashes, General 0.13 unchanged. No TEST or new campaign mechanic.

**0.13 `v2-day7`** · `841309b5388a` tagged, staged and launched. 43/43 hashes, all 41 mod files match Day 6. [Deployment only](docs/tests/E105.md), no movement result.

**0.13 `v2-day6`** · `8591ad762981` staged from clean master with `python3 -B -m tools.daily --integrated --install`. Same 41 mod files as the former trial candidate. Launched. All 43 checksums verified. As with [Day 5](docs/tests/E68.md) (`1202e87e472f`), the [Bellicourt daily check](workers/P97-contract.md) does not replace the candidate.

**0.13 `v2-day4.2`** · `5df3420caf6b` [combined candidate](docs/TRIAL.md), staged with `python3 -B -m tools.daily --integrated --install`. Last Relief package. Former trial candidate, no TEST. Trial cancelled.
**0.12 `v2-day4.1`** · `d5b5b3fb42e2` [Relief in place](docs/RELIEF.md). Staged from clean master using `python3 -B -m tools.daily --install --relief`. Separate campaign archive: nine Lua files, sole 1916 script binding, no age override, new map, economy edits or TEST commands. Not the 22 Dec trial.

**0.6 `v2-day4`** · `8c306755d04e`, [two private skirmishes](docs/DAILY.md). Staged from clean master with `python3 -B -m tools.daily --install`. Of 31 mod files, only the two entry scripts differ from Day 2; both match exactly after StyLua. No campaign changes.

**0.11 `v2-day3.2`** · `0f25430a01ff`, staged from master with `python3 -B -m tools.daily --install`. Sealed site build loaded alone after one restart. Only site XML, registration, labels and art changed from 0.10. Retired.

**0.10 `v2-day3.1`** · `6cd774048a44`: private daily sealed and staged 22:06 UTC with `python3 -B -m tools.daily --install`. The Depot I name and timing request changed from P7; both skirmish scripts match Day 3. Loaded alone after one restart in P38. Retired. No TEST. Not for the trial.

**Earlier 0.9 `v2-day3`** · `21097e9d14b0`: [staged offline](docs/archive/PROGRESS-archive.md#17-dec-0455-utc--day-3-offline-rehearsal-only), played once in [P16](docs/tests/E6.md), Belleau only. Initially disabled; enabled alone, restarted and Loaded. Normal exit, removal and restoration confirmed. The sealed ZIP's instructions predate this clarification; they do not authorize play.

**2 standalone skirmish fields with limited proof** ([Day 2](docs/tests/day2-results.md)): Belleau Waist setup and Bellicourt field, not Y transit. Day 4 adds Central deployment and live movement on [Bellicourt](docs/tests/E30.md) and [Belleau](docs/tests/E31.md), not a second proof of the Allied seat. See the table for campaign pilots. **0/8 full systems; 0 matched calibration comparisons.** No balance claim. The depot experiment is excluded from 0.13.

| Feature | Idea / priority | Built | In-game verified | In daily 0.13 |
|---|---|---|---|---|
| Deep Front: sliding battlefield, trenches and ground | MUST | **5/5 milestones.** Trenches and damage carried across a restart in both directions ([P132](docs/tests/old-line.md#23-dec--p132), [P135](docs/tests/verdun.md#23-dec--result)). [P202b](docs/tests/about-face.md#23-dec--result) paid for a turn. [P211b](docs/tests/holdline.md#24-dec--p211b) kept damage on the manned work. [P216](docs/tests/first-return.md#24-dec--p216) proved joined digs returned. [P218](docs/tests/march.md) kept the paid facing on recapture after a restart. | Yes, [E218](docs/tests/march.md#24-dec--p218e) | No |
| Campaign battle variety: raids, holds, breakthroughs, sieges | MUST | [Offline hold](docs/tests/orders.md) on master; [Stage 8: parked](docs/egm/goldfish/orders/draft8_zoom_out.report.md); [HQ relief](docs/RELIEF.md) | **Yes**, [one optional opening objective](docs/tests/E47.md), not the system | 0.13 |
| Home-front choices and delayed consequences | MUST | [Bread for Amiens](docs/tests/bread.md) in [0.15](docs/FRONT.md), [1916 ballot](docs/designs/crises.md) deferred | **Yes**, [both immediate payments](docs/tests/E104.md), [both June returns](docs/tests/amiens.md) | No |
| Multi-turn offensive preparation | MUST | Partial: [scouting](docs/tests/intel.md) in 0.16; [commitment](docs/designs/preparation.md) offline; depot methods cut | **Yes**, [one Allied scouting choice](docs/tests/E83.md) | No |
| Seasons and mud | SHOULD | [Rain blocks starting Airfield I](docs/tests/rain.md) in 0.17 | **Yes**, [Mazerny vs Fumay](docs/tests/E74.md), German siting only | No |
| [Better AI and fair difficulty](docs/research/ai-opponent.md) | Campaign | The commander attacks, takes ground, builds and defends | **Yes**, [Enemy Commander](docs/tests/enemy-commander.md) (E232). **No** for fair difficulty | No |
| Rail logistics | SHOULD | [Volunteer railheads](docs/tests/railheads.md) in 0.16. [Ration Sidings](docs/tests/E91.md) and [Siege Trains](docs/tests/E90.md) cut. [Departure](docs/tests/E76.md) and [way station](docs/tests/E79.md) cut, no extra move | **Yes**, [one reinforcement choice](docs/tests/E92.md) | No |
| Supply order size | Logistics pilot | [1,000 Gold per order](docs/designs/preparation.md#supply-orders--08-pilot), not rail or a delivery delay | **Yes**, [P5 F04b–F07b](docs/tests/preparation.md#p5--one-order-settled), [E1 audit](docs/tests/E1.md): −1,000 Gold, +400 Supply, (5) → (4) | No, 0.8 only |
| [Research labs and unlock economy](docs/designs/research.md) | XML-only labs and unlock payment cut | No implementation | No | No |
| Frontline upkeep | [U1 failed, U2 cut before transfer](docs/tests/longwy.md); see [shared economy](docs/designs/campaign-v2.md#one-campaign-economy) | No | No | No |
| Lessons and doctrine | COULD | [Field Trials](docs/tests/E89.md) in 0.16 | Yes, French opening | No |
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
