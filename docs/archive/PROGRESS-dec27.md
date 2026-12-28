# Campaign and field results through 27 December 2026

Historical evidence, not instructions. See the [current ledger](../../PROGRESS.md) for slots, milestones and open questions. [Earlier results](PROGRESS-archive.md).

27 Dec · **[Kemmelberg and Longwy](../../maps/crest-saves.md), offline.** Five fields saved in isolation. Both main meshes connect every command, flag and entrance. Three strips carry through with their buildings. [0.28](../../docs/FRONT.md) binds all five in the campaign. A full-strength attack on Longwy from Verdun goes to Beuveille, even if Verdun has already lost a star. Not yet played.

27 Dec · **[Client bridge](../../docs/tests/bridge.md), P237b.** Claude and Gemini passed the stock skirmish with no mods selected. Tester2 opened the British Infantry card on Crossroads Town. Three client interfaces closed with matching callbacks. The final menu had no recorded close. Held Ground and scars were off. Both copies returned to stock. No mechanic credit.

27 Dec · **[Enemy commander verified](../../docs/tests/enemy-commander.md) (E232).** Claude credited `better_ai` on existing campaign runs: it attacks, takes ground, builds and defends. Unit effects, balance and Over the Top units remain open.

27 Dec · **[First German attack](../../docs/tests/first-defence.md), P236a.** Both graders confirmed an ordinary Allied defence and the return of the two battle choices on 0.27. After surrender at Châtillon-sur-Marne, June still showed Faster Reinforcements off and Extra Supply explicitly Off (Fair). No repeat of the Veteran bonus measurement. The May stores order cost 200 Supply. In June Amiens paid 100 Gold after the ordinary 1,200. Stock ground, not a test of custom headings or held sectors.

27 Dec · **[Rethel → Château-Thierry](../../docs/tests/rethel.md), P235a/b.** Claude and Gemini confirmed the German four-star opening and settlement on 0.26. Army Intel revealed four French corps. The first battle ended early in a network outage. In a fresh campaign a paid trench stayed occupied through the cease-fire. A minor loss left the town at four stars. No second visit or new verification count. The new deployment heading still needs a picture in play.

27 Dec · **[Command sides](../../docs/FRONT.md), offline.** Each army starts at its own end, even after retaking a region. Deployment names the field on first arrival unless a held flag needs the space. Captured trenches show damage at handover and remaining health after an order. Check these notices as they come up in play.

27 Dec · **[Other stock openings](../../docs/FRONT.md), offline.** Château-Thierry, Metz, Soissons, Stenay and Péronne now keep the same approach and use all three stages of wear. A new appearance does not add a battlefield or a second history. No play result.

27 Dec · **[Thionville](../../docs/FRONT.md), offline.** At full strength the destination now selects Map 02 even when the border originally led to a different map. Its three appearances share one history. The other 40 selections stay fixed. No new play result.

27 Dec · **[AI settings](../../docs/tests/ai-cheats.md), P234b · return lost.** On `c4d3407d` the Veteran AI’s Supply conversion rose from 0.3000 to 0.4091 and its battle Supply from 1,337 to 1,823. The reinforcement interval fell from five seconds to 2.5. Switching it off in battle restored five seconds, but the campaign page showed it on again. Resetting Supply restored 0.3000. No extra company observed. Clean exit, new `P234-RELAY` checkpoint. No verification credit.

27 Dec · **[Room to defend HQ](../../maps/hq-approaches.md), offline.** Eleven flags moved on ten fields. All 35 saved fields now leave at least 5,000 units between every flag and both headquarters. The headquarters, paid trenches and terrain did not move. No new play result.

27 Dec · **[Held Ground](../../docs/tests/held-ground.md), P233f · both remaining points passed.** Claude and Gemini confirmed the Verdun return on `d28f34a4`. The four-infantry limit stayed above the stock objective until Begin. The player paid five Supply for a fifth company and still saw its icon in the third TEST trench. At Begin that trench was empty, the other two and German HQ were occupied and all five companies were alive. Occupancy does not identify a company. The icon and order log need care. Clean exit, original checkpoint and resting pin restored. No new mechanic or release.

27 Dec · **[AI settings](../../docs/tests/ai-cheats.md), P234a · choices lost.** On `3dfabbd2` the player could open all eight settings on Veteran, choose +50% Supply and faster reinforcements and make a new manual save. Both options showed defaults in battle and on return. Claude and Gemini confirmed the clicks reached map scripts but not the AI handler. No store write at either click, no applied bonus proved. Clean exit and restoration. Do not assume the checkpoint contains these choices.

27 Dec · **[Held Ground](../../docs/tests/held-ground.md), P233e · partial.** Claude and Gemini graded the Verdun reload on `46c259aa`: **3 pass, 1 fail, 1 open**. A valid-looking player trench click inside A1 was refused, nothing appeared and Supply stayed at 1,013. G1 unlocked at 180 seconds. The invalid tank-state errors disappeared. **Fail:** the German attacker saw “Defending” and the stock capture objective instead of the limit. **Open:** the TEST trenches were requested before A1 changed hands; creation returned nil, so there was no fifth-company test. Clean exit, original checkpoint intact. No player release.

27 Dec · **[P233d](../../docs/tests/held-ground.md), marker-free return.** Both graders confirmed German A1 and French G1 on the return from Metz, despite a zero count on that border. An enemy company moved out, an AI build was refused inside, a player trench cost two Supply outside, and recapture unlocked A1. The notice was hidden and a tank query flooded the error log. The expiry setup was TEST-only, not an ordinary campaign win.

27 Dec · **[Four approaches](../../maps/grove-saves.md), offline.** Ten new fields and five replacements saved in isolation. Both main meshes connect all sites and entrances. Four fields retain rear-reserve Brush overlaps. The 52 recorded works still fit on the revised Bezonvaux and Ornes. Campaign bindings followed in 0.23, not a play result.

27 Dec · **[Held Ground](../../docs/tests/held-ground.md), Verdun.** Gemini graded P233c **FAIL (crash)**. A1 changed hands while the clock was paused, before the decision, as in P233b. Only G1 persisted. Unlike P233a, the return from Metz restored G1 despite a zero border count. The server crashed just after the notice and no-build zone appeared in the log. No deployment, cap or unlock proof. Keep these objects out of play. The operator dismissed the dialog instead of stopping. The guard restored the machine, but its normal exit code was not a clean battle exit. Keep the earlier checkpoint sealed.

27 Dec · **Campaign reconciliation, offline.** A change of depth or owner observed on the campaign map clears the held flags, not the trenches. The live return does not prove detection of a change and reversal between observations.

26 Dec · **[Five openings](../../docs/FRONT.md), offline.** The four-star approaches to Metz, Château-Thierry, Soissons, Stenay and Péronne use the same roads and works from either side. The original trench draws matched in both seats. The native Thionville pilot still needs the Verdun approach. No four-star play result yet.

26 Dec · **[Nancy](../../docs/tests/nancy.md), player 0.22.** P232c: Gemini confirmed a muddy crossing slowed regular German infantry. Claude confirmed the French defence. The fort and a machine-gun nest opened fire and the French took Y. The game returned to campaign. No claim on the exact speed, painted cover, weather or the attack planner. P232a and b stopped in setup.

26 Dec · **[River fronts](../../docs/FRONT.md), offline.** The player table now continues Thionville beyond Ornes and adds three levels each at Château-Thierry, Soissons, Stenay and Péronne. The compact Clignon rehearsal carries a third trench that stays behind on a longer advance. This is not play evidence.

26 Dec · **[P229a](../../docs/tests/vionville.md), player 0.19.** Gemini and Claude confirmed a May Allied attack on Metz 20:2. After paying for carts the player dug a trench at Vionville, manned it with two regular French companies and collected Field Trials on return. The German commander sited two manned works. Metz held. No End Turn.

26 Dec · **[Clignon](../../maps/chateau-thierry/README.md) and [Péronne](../../maps/peronne/README.md), offline.** Moved three flags and adjusted the left approach and sector boundaries at the Clignon. All 23 pre-editor fields now have room for paid starts in every sector on both sides, including scenery and entrance clearance. Use the saved layers, not these layouts, for the final paid-start check. Péronne’s long rear came from the TED; its open Brush is inherited, including stock reserve cells now in play. Preserve the original readback.

26 Dec · **[P227a](../../docs/tests/verdun.md#26-dec--p227a-on-the-player-field), player 0.18.** Gemini confirmed a paid German attack at Verdun 19:2. Bois des Caures loaded. The player dug and manned a trench, fought briefly and returned to a Minor Loss. A hold, not a crossing or another verified mechanic.

26 Dec · **[Metz and Meaux](../../docs/FRONT.md), offline.** Six more fields, 30 paid starts and 24 templates. Metz keeps its native opening. Meaux puts the Allied army in the north. The same 12 selector rows serve both armies, including the two Thionville pilot overrides. No new game result.

26 Dec · **[Verdun](../../docs/FRONT.md), offline.** The player archive binds four fields to the same depths for both armies. Checked 20 starts against the saved terrain, generated 16 templates and replayed the extracted campaign on both seats.

26 Dec · **[Water joins](../../docs/designs/map-layout.md#checklist-before-the-map-editor), offline.** First survey of 14 saved fields and nine western layouts flagged seven: Château-Thierry d1–2, Thionville d3, Soissons d1–3 and Stenay d3. The second Soissons survey omitted a captured brook. Both Meaux joins match. All four regional recipe corrections are in source. The offline recheck covered all 23 fields, not new saved exports. Pargny and Givry now have dry HQs and exact shifted copies. Claude cleared the editor after these moves. The [thirteen new saves](../../maps/ridge-saves.md) include a replacement at Péronne d1. Its short rear held and the movement grid survived unchanged. Inspect Stenay in the final appearance pass: the editor viewport was black on all three high fields.

26 Dec · **[Enemy Commander](../../docs/tests/ai-stage6.md).** P223d: both graders confirmed tactical control through the captures in skirmish. P225c: both confirmed completed hospitals at regions 40 and 43 after reload. Integrated switches #810 and #816. P226a partial; P226b passed. Stage 4 personas and support-stack correction integrated. P228a: independent confirmation of all 38 ordered AI structures in the trench siting test. No ledger promotion.

26 Dec · **Over the Top, compatibility branch only.** Claude confirmed P231b. No change to master’s dependencies, player evidence or promotion count.

26 Dec · **[Settings](../../docs/tests/mod-settings.md).** P224b showed the main-menu tab. P224c exhausted memory in pause Options. In P224h, switching from General to Mods in pause and ticking the box sent one RPC, with normal memory use. Claude confirmed the click and log. This does not prove persistence, DLL loading or release readiness.

24 Dec · **[First fourteen fields](../../maps/first-saves.md), offline.** Saved navigation on four Verdun fields, three each for Meaux, Château-Thierry and Metz, and one for Thionville. Replaced three after the road review. No player build change, arrival or crossing.

24 Dec · **[P219c](../../docs/tests/amiens.md#24-dec--p219c).** Gemini passed Stores. May reloaded without charging twice. June returned 100 Gold, no Supply. Guard restored. Both routes covered. No promotion.

24 Dec · **[P219b](../../docs/tests/amiens.md#24-dec--p219b).** Both graders passed the repaired opening, Stores debit and Agent Housing wording. May stalled after auto-resolve. No June. Guard restored.

24 Dec · **[P219](../../docs/tests/amiens.md#24-dec--p219).** Both graders passed the carts’ June return (+50 Supply) and failed Stores: a mission interrupted the offer. No second June, reload or research hint. No promotion.

24 Dec · **Deep Front verified (E218).** [P216](../../docs/tests/first-return.md#24-dec--p216) kept the player’s linked trenches after a restart. In [P218e](../../docs/tests/march.md#24-dec--p218e) the dated rule selected the 1918 field, not the battle count. All 133 works returned, paid facing and upgrade intact. [#708](https://github.com/TaliEsch/great-war-v2/pull/708) enabled Deep Front for both 1916 campaigns in the normal build. The improved ground was checked offline only.

24 Dec · **[P218d](../../docs/tests/march.md#24-dec--p218d).** Claude and Gemini passed the return and HUD. All 133 placed, enemy upgrade recognised. The saved campaign functions still selected by count. No evidence for standing rules. Stock restored.

24 Dec · **[Standing returns](../../ARCHITECTURE.md#deep-front), offline.** [3,359,160 prefixes](../../workers/W97-report.md) through six battles, including auto-resolve, alternating regions and swapped roles. Saved the latest closing marker and last active depth across each simulated reload. Replayed the June records: 133 works and two commands. Exercised partial records, stock fill, empty-line relief and the enemy upgrade notice separately. No real load of the new format yet.

24 Dec · **[P218c](../../docs/tests/march.md#24-dec--p218c).** Gemini and Claude passed the return after the June reload. Paid facing preserved. The HUD counted a German upgrade as a gap. No rerun, promotion or change to the daily build.

24 Dec · **[P218b](../../docs/tests/march.md#24-dec--p218b).** Gemini and Claude passed the advance (34/34) and paid turn (one Supply, two joins). Guard kept June. The return failed: stock fort trenches got there first. Offline in the revised order: 133 sites plus seven guns. Each single refusal left 132 sites; the pair left 131. No player switch or ledger promotion.

24 Dec · **[P218a](../../docs/tests/march.md#24-dec--p218a).** Gemini and Claude accepted the campaign route and June field change. No captured trenches: two scripts shared a name. Card and rebuilt return untested. Exit 6, no checkpoint.

24 Dec · **[Allied chain](../../docs/tests/march.md), offline.** Sealed `e7fdd285af2a`. Both Lua hosts before sealing and the extracted kit used P109o rows. After 34 June placements, both a paid turn and free Keep reached 134 return placements and two native commands. Repeated across an unrelated visit and simulated cold load. Card, payment, return and engine actions were doubles, not play.

24 Dec · **Landing, offline.** The P109n reports give 33 movable works besides HQ. A hypothetical advance from P216a gives none: leave stock alone. Both seats exercised with stale object and changed-command controls. No new play evidence.

24 Dec · **P218a preparation.** The three-battle estimate is 31–42 minutes. Aim for 40. The guarded limit is now 120 minutes. No launch or switch from the PR.

24 Dec · **P217a, Day 10.** Gemini and Claude passed hidden copy 1, `v2-day10` at `864f5cc4`, no DLL. Allied Trainee reached controllable June after one End Turn. Clean exit, settings retained. Replay declined the menu without clicking (8.92 over 8). Manual guarded input, no replay credit. No mechanic promoted.

24 Dec · The [offline campaign observer](../../ARCHITECTURE.md#deep-front) retained five fields through a simulated reload. A missing report retired its offer without erasing other fields. No game save test of the archive yet.

24 Dec · **Push receipt, offline.** Both approaches checked against two successive field readings, including a cold copy and a skipped battle. No live suppression or player advance.

24 Dec · **[First player return, P216a/b](../../docs/tests/first-return.md#24-dec--p216) passed.** Gemini and Claude confirmed both player digs at Ornes after a hold, manual save, full restart and June return. The joined pair, two HQs and one enemy work matched. The other enemy work was upgraded in deployment. The pilot stopped recording there. The fix matches all six offline. No damage, third month, paid turn or player push shown. No promotion.

24 Dec · [P215a](../../docs/tests/first-return.md#24-dec--first-player-attempt) held and saved without recording a line. No June attempt. P216 began again after the command type fix.

24 Dec · G6: Claude accepted the Meaux stream, edges and roads. The German AI crossed the map and took HQ. That is not a player movement test. G7: both Metz fields loaded. Claude accepted HQs, middles and the copied southern strip by eye. Neither join line was shown. The second rear corner was not reached before the timer.

24 Dec · [Return to Ornes](../../docs/tests/first-return.md): joined both private entries offline. In the extracted replay the new campaign VM recovered the May pair and the next deployment matched eight synthetic works. Not an engine save or a played hold.

24 Dec · **[Player return](../../docs/tests/first-return.md), offline.** Replayed both six-work snapshots from P211b and compared a synthetic native return. This early rehearsal preceded P216. G5: Verdun and Meaux seen, not walked. G6 later closed the Meaux visual check.

24 Dec · **G4 stopped on Bezonvaux.** The first scenery position was still missing after ten ticks. The client crashed around batch creation. Neither Verdun D0 nor Meaux D1 had loaded. Leave crater creation off in **all** builds pending investigation. No further timer trial.

> **[20 Dec afternoon](../../OWNER-DECISIONS.md#20-dec--owner-rulings-afternoon).** No 22 Dec trial. P106b verified a stock terrain substitution, not a persistent front. Gemini owns the guarded DLL runs. Lead owns the Lua/XML rules, map data and ordinary play-tests. No native switch retries, changes to Steam or manual installation.

No new full mechanic in the 48 hours after the 21 Dec result. [Informational only](../../OWNER-DECISIONS.md#active-rules). AI (started 18 Dec 08:57:53 UTC, last action P124b) and upkeep (22 Dec 04:38:21 UTC, P127c) closed without promotion. Keep testing new ideas in the game early.

## Earlier milestones and controls

**24 Dec · [Player choice](../../docs/tests/holdline.md#24-dec--p211b).** P210a stopped before payment, P212a after the work healed. In P211b the heal occurred at Begin, not at manning. Gemini verified the correction through live tick 60 and close. The French took HQ. No save or July check. No new mechanic credit.

**23 Dec · Turn evidence: [M5](../../docs/tests/breach.md).** P201a stopped on new socket IDs. P201b restored the south-facing X at 401.5/800 without charging. An early scan missed its neighbours. The later trace showed both links intact (free restoration graded by Claude, 16:06 UTC). Gemini and Claude confirmed the paid turn in [P201c](../../docs/tests/breach.md#23-dec--p201c) at 17:10 UTC. One Supply, same damage, both links. X was manned in skirmish. No attributed fire. In campaign a different trench was manned. No closing census of X. P202c cancelled.

[Better AI](../../OWNER-DECISIONS.md#21-dec--better-ai-in-slot-2): original clock historical. Claude resumed audit and scheduling on 21 Dec. [P121](../../workers/P121-report.md) played the skirmish. No campaign or reload. [P123d](../../workers/P123-contract.md) stopped before menus after one checked Space left the notice unchanged at +180 s. P123c reached deployment, not Begin. [Offline corrections](../../docs/tests/ai-measure.md#offline-corrections) cover wire, points, profile delivery and fallback. No promotion from this test.

- [Captured line](../../docs/tests/line.md): after [E110](../../docs/tests/E110.md) found neither neighbour by point query, P108q read both May joints but stopped in June after two builds. P108w kept both joints through deployment, not the eastern branch. [P108t/u](../../docs/tests/held-dig.md) used stock recreation, one wound restoration and a fresh company after a hold and restart (Codex confirmed). P108x checked a pre-battle save with that wound pending.
- [Receiving field](../../docs/tests/landing.md): the P109b sample round-trips offline with 44 sites, 45 joints and no break. The extracted scripts exercised individual checks against doubles only. No placement, access or continuity result. Test the method only on the old field. The [replacement layout](../../docs/designs/map-layout.md) needs its own checks.
- [Network control](../../docs/tests/roster.md#shared-ground): P108z failed at 768. P109a retained all 147 works. Offline, even after counting the HQ and spurs, one joint would break. No full rebuild on this cut. [P109b replay](../../docs/tests/roster.md#rear-candidate): keeping German 02 behind leaves 44 sites and 45 joints together. Receiving clearance and access unproved.
- [E10](../../docs/tests/E10.md): selected B after **losing**; a global test multiplier isn't movement earned in battle.
- [E11](../../docs/tests/E11.md): held A after the matched loss; the control isolates selection, not possession or persistence.
- [E17](../../docs/tests/E17.md): stock settlement after a private surrender shortcut; no second engagement or new player rule.

## Latest results · 24 Dec UTC

- [Allied campaign entries](../../tools/lua/return/README.md), offline. Both Lua hosts exercised the scope request, refused-log reset, field handoff and order lifetime with a deployment double. The later P218 entries above supersede this rehearsal.

- [Quiet return](../../docs/tests/old-line.md#23-dec--p132), offline only. With a simulated save and settlements, the two recorded P132g battles (41 and 8 works) predict all 43 immediate placements and 72 directed contacts, before the German upgrade. Both directions also tested with synthetic turns and broken lines. No new live result.

[23 Dec](../../docs/archive/PROGRESS-archive.md#23-dec-utc) · Both Ornes reinforcement routes worked. Two Bezonvaux returns preserved the line. Day 9 reached June.

[22 Dec](../../docs/archive/PROGRESS-archive.md#22-dec-utc) · First whole landing at Bezonvaux. Campaign defence and upkeep closed without promotion.

[21 Dec](../../docs/archive/PROGRESS-archive.md#21-dec-utc) · Home Front verified. The line retained damage on deployment. The free drill proved a choice but no paid reversal.

[20 Dec](../../docs/archive/PROGRESS-archive.md#20-dec-utc) · Field Trials and Volunteer railheads verified. Stock map substitution and short-row save confirmed. Cut tactical switching.

[19 Dec](../../docs/archive/PROGRESS-archive.md#19-dec-utc) · German Air Field I and Allied Second Section verified. No second rail move. Captured X did not prove retention. Cut both settlement offsets and About Face. Better AI parked until last.

[18 Dec](../../docs/archive/PROGRESS-archive.md#18-dec-utc) · HQ Relief and both skirmishes passed on the trial build. Fixed extension cut. Returned works retained position even on a different dated map. No confirmed translation or transfer.

[17 Dec and earlier](../../docs/archive/PROGRESS-archive.md#17-dec-utc) · Both depot delays cut. A paid trench survived a hold. A push did not select a different dated map in June.

## Earlier builds and scope through Day 10

**0.13 `v2-day9`** · `1b3865028597` tagged locally and staged. All 43 hashes checked. Same 41 mod files as Day 8. [P131c](../../workers/P131-contract.md) reached June, not July. No recovery result.

**0.13 `v2-day8`** · `3ca4df8e6484` tagged, staged and launched. 43/43 hashes, General 0.13 unchanged. No TEST or new campaign mechanic.

**0.13 `v2-day7`** · `841309b5388a` tagged, staged and launched. 43/43 hashes, all 41 mod files match Day 6. [Deployment only](../../docs/tests/E105.md), no movement result.

**0.13 `v2-day6`** · `8591ad762981` staged from clean master with `python3 -B -m tools.daily --integrated --install`. Same 41 mod files as the former trial candidate. Launched. All 43 checksums verified. As with [Day 5](../../docs/tests/E68.md) (`1202e87e472f`), the [Bellicourt daily check](../../workers/P97-contract.md) does not replace the candidate.

**0.13 `v2-day4.2`** · `5df3420caf6b` [combined candidate](../../docs/TRIAL.md), staged with `python3 -B -m tools.daily --integrated --install`. Last Relief package. Former trial candidate, no TEST. Trial cancelled.
**0.12 `v2-day4.1`** · `d5b5b3fb42e2` [Relief in place](../../docs/RELIEF.md). Staged from clean master using `python3 -B -m tools.daily --install --relief`. Separate campaign archive: nine Lua files, sole 1916 script binding, no age override, new map, economy edits or TEST commands. Not the 22 Dec trial.

**0.6 `v2-day4`** · `8c306755d04e`, [two private skirmishes](../../docs/DAILY.md). Staged from clean master with `python3 -B -m tools.daily --install`. Of 31 mod files, only the two entry scripts differ from Day 2; both match exactly after StyLua. No campaign changes.

**0.11 `v2-day3.2`** · `0f25430a01ff`, staged from master with `python3 -B -m tools.daily --install`. Sealed site build loaded alone after one restart. Only site XML, registration, labels and art changed from 0.10. Retired.

**0.10 `v2-day3.1`** · `6cd774048a44`: private daily sealed and staged 22:06 UTC with `python3 -B -m tools.daily --install`. The Depot I name and timing request changed from P7; both skirmish scripts match Day 3. Loaded alone after one restart in P38. Retired. No TEST. Not for the trial.

**Earlier 0.9 `v2-day3`** · `21097e9d14b0`: [staged offline](../../docs/archive/PROGRESS-archive.md#17-dec-0455-utc--day-3-offline-rehearsal-only), played once in [P16](../../docs/tests/E6.md), Belleau only. Initially disabled; enabled alone, restarted and Loaded. Normal exit, removal and restoration confirmed. The sealed ZIP's instructions predate this clarification; they do not authorize play.

**2 standalone skirmish fields with limited proof** ([Day 2](../../docs/tests/day2-results.md)): Belleau Waist setup and Bellicourt field, not Y transit. Day 4 adds Central deployment and live movement on [Bellicourt](../../docs/tests/E30.md) and [Belleau](../../docs/tests/E31.md), not a second proof of the Allied seat. See the table for campaign pilots. **0/8 full systems; 0 matched calibration comparisons.** No balance claim. The depot experiment is excluded from 0.13.

| Feature | Idea / priority | Built | In-game verified | In daily 0.13 |
|---|---|---|---|---|
| Deep Front: sliding battlefield, trenches and ground | MUST | **5/5 milestones.** Trenches and damage carried across a restart in both directions ([P132](../../docs/tests/old-line.md#23-dec--p132), [P135](../../docs/tests/verdun.md#23-dec--result)). [P202b](../../docs/tests/about-face.md#23-dec--result) paid for a turn. [P211b](../../docs/tests/holdline.md#24-dec--p211b) kept damage on the manned work. [P216](../../docs/tests/first-return.md#24-dec--p216) proved joined digs returned. [P218](../../docs/tests/march.md) kept the paid facing on recapture after a restart. | Yes, [E218](../../docs/tests/march.md#24-dec--p218e) | No |
| Campaign battle variety: raids, holds, breakthroughs, sieges | MUST | [Offline hold](../../docs/tests/orders.md) on master; [Stage 8: parked](../../docs/egm/goldfish/orders/draft8_zoom_out.report.md); [HQ relief](../../docs/RELIEF.md) | **Yes**, [one optional opening objective](../../docs/tests/E47.md), not the system | 0.13 |
| Home-front choices and delayed consequences | MUST | [Bread for Amiens](../../docs/tests/bread.md) in [0.15](../../docs/FRONT.md), [1916 ballot](../../docs/designs/crises.md) deferred | **Yes**, [both immediate payments](../../docs/tests/E104.md), [both June returns](../../docs/tests/amiens.md) | No |
| Multi-turn offensive preparation | MUST | Partial: [scouting](../../docs/tests/intel.md) in 0.16; [commitment](../../docs/designs/preparation.md) offline; depot methods cut | **Yes**, [one Allied scouting choice](../../docs/tests/E83.md) | No |
| Seasons and mud | SHOULD | [Rain blocks starting Airfield I](../../docs/tests/rain.md) in 0.17 | **Yes**, [Mazerny vs Fumay](../../docs/tests/E74.md), German siting only | No |
| [Better AI and fair difficulty](../../docs/research/ai-opponent.md) | Campaign | The commander attacks, takes ground, builds and defends | **Yes**, [Enemy Commander](../../docs/tests/enemy-commander.md) (E232). **No** for fair difficulty | No |
| Rail logistics | SHOULD | [Volunteer railheads](../../docs/tests/railheads.md) in 0.16. [Ration Sidings](../../docs/tests/E91.md) and [Siege Trains](../../docs/tests/E90.md) cut. [Departure](../../docs/tests/E76.md) and [way station](../../docs/tests/E79.md) cut, no extra move | **Yes**, [one reinforcement choice](../../docs/tests/E92.md) | No |
| Supply order size | Logistics pilot | [1,000 Gold per order](../../docs/designs/preparation.md#supply-orders--08-pilot), not rail or a delivery delay | **Yes**, [P5 F04b–F07b](../../docs/tests/preparation.md#p5--one-order-settled), [E1 audit](../../docs/tests/E1.md): −1,000 Gold, +400 Supply, (5) → (4) | No, 0.8 only |
| [Research labs and unlock economy](../../docs/designs/research.md) | XML-only labs and unlock payment cut | No implementation | No | No |
| Frontline upkeep | [U1 failed, U2 cut before transfer](../../docs/tests/longwy.md); see [shared economy](../../docs/designs/campaign-v2.md#one-campaign-economy) | No | No | No |
| Lessons and doctrine | COULD | [Field Trials](../../docs/tests/E89.md) in 0.16 | Yes, French opening | No |
| Belleau Waist | First play check | Skirmish; paint only, no forest effects | **Yes**, setup, movement and AI capture [A02–17](../../docs/tests/day2-results.md); [Central deployment and movement](../../docs/tests/E31.md) on Day 4 | 0.13 |
| Bellicourt | Second play check | Ordinary skirmish; M7 untested | **Yes**, [C05c–C10](../../docs/tests/day2-results.md#p1--1024-utc--field-pass-y-interrupted) movement and AI capture; [Central deployment and movement](../../docs/tests/E30.md) on Day 4. Y transit unknown | 0.13 |
| Bourlon | Third play check | Partial: sparse editor field, no working woods | No | No |
| New maps in campaign | MUST | [One new field](../../maps/meuse/README.md) after 4→3 | [One arrival](../../docs/tests/advance.md#first-placement--20-dec), not the chain | No |
| Foothold, line inspection and HUD | Skirmish controls | Two stock-map prototypes, Lua only | No | No |
| Douaumont | Deferred | No map | No | No |
| Fort scenery | COULD, after campaign priorities | Not started; prefer stock references | No | No |
| Champagne AI | Deferred | No active change | No | No |
