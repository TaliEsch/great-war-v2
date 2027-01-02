# E232 · Enemy commander · 26 Dec 2026 UTC

**PASS. E232 evidence: 2026-12-26T07:41:00Z** (when P226b, the last of P222d, P225c and P226b, was graded). Can a player at the 1916 front meet an enemy that attacks, takes ground and spends its turn on something useful? Yes. E232 checked the existing grades and pictures; nothing was replayed.

- **It attacks · P222d.** May 1916, French Soldier campaign. German companies came in waves at Châtillon-sur-Marne, fired on the defenders and took the western trench at flag A. The French company there was wiped out (`11_live_dmg_plus135s.png`, 00:12 UTC). Gemini graded it at 00:18, Claude confirmed from the logs at 00:19. An earlier attempt, P222c, failed: the infantry walked in without firing.
- **It uses its turn · P225c.** The campaign commander finished field hospitals in regions 40 and 43. Both were still there after a reload. Gemini graded it at 05:07, Claude confirmed the record at 05:08.
- **Generals differ · P226b.** With P226a this passed the [personality checks](ai-stage6.md). Gemini graded it at 07:41, Claude agreed at 07:42.
- **It defends · [P232c](nancy.md#p232c--fort-overlook).** In the normal build a fort, a machine-gun nest and three companies met a German attack at Nancy, and the French took a flag.
- **Normal build attack · P236a, 27 Dec, 0.27.** Within about three minutes the Germans held flags A, B and C and closed on the headquarters (`78_surrender_confirm.png`). Seen by Claude and Gemini; both graded the run, for the settings, on the same evening. The player had only one company out, so this says little about strength.

**Limits.** P222d, P225c and P226b used TEST packages of the code now in the normal build. No claim on balance, late-war attacks, a whole campaign, the use of units' special effects or the Over the Top units. Those need their own proof. Fair difficulty stays a separate, unverified row.

## River calibration · P311a · 2 January 2027

**Recording passed, not a test of the replacement commander.** Claude accepted the two battles on 2 January at 00:54 UTC. The same TEST launch kept the current V2 opponent and changed sides between maps. The British player attacked in A and defended in B. The menu showed Late and Early respectively. All 25 sampled research flags were set in A. In B the observed sequence was `0000100010100000001010010`. Do not infer the live research or role from a preset: the human-attacker query returned false both times.

The HUD observations lasted 12:11 and 10:13. The server log covers a longer interval. Measure each battle from its own first tactical sample, not the start of the process. The independent check found:

- **A.** 35 opening companies (7 British and 28 enemy). All 41 creations tracked. 3,210 sequential records, 859 clock samples and 20 entrance readings. The first German infantry centre within 2,000 units of British HQ was at +812 seconds, **after** the observed HUD interval.
- **B.** 32 opening companies (6 British and 26 enemy). All 51 creations tracked. 2,791 sequential records, 691 clock samples and 20 entrance readings. The first such approach was at +302 seconds. No German infantry centre reached the 650-unit threshold in the recorded interval.

A British rifle company reached the far bank at the bend. The pictures and sampled positions do not resolve every step. The global order listener recorded no orders. Missing events are not evidence that companies stood idle. Use per-company listeners on the next field, including reinforcements. No save, reload or repeat for this gap.

**Why the simulator needs work.** Battle compared River with 690-second runs at Provins, not a replay on identical ground. Median open movement was 100.5 and 110.5 units per second in play against 165 in simulation. First infantry contact within 3,200 units came at +327 and +150 seconds against +55 to +59. The simulation kept far more companies in trenches, lost fewer defenders and showed no captures against two per real battle. Match ground, timing and forces before using these differences to tune the opponent or declare a rush.

## Quiet handback · P312a · 2 January 2027

**Past test, not permission to hand back to stock.** Claude accepted quiet takeover and handback at 01:46 UTC, not defence under attack. In the Villers TEST skirmish the opening bombardment destroyed British rifle company 296 and its trench 213 at +4 server seconds, before the player could move. It was not an order by the new commander. The other paid company, 219, held its position as planned.

Prep checked 490 seconds of server samples. Both German companies stayed put. All 24 checks through +240 found full health, unchanged morale and no incoming fire or combat suppression. The increasing counter in the adapter counted intercepted manager calls, not suppressed soldiers. No old AI order was observed during the takeover. Both visibility probes returned zero in all 25 pairs, but the probes were fixed points, not known visible and hidden companies.

At +240 the no-pressure fallback injected one error and handed back once. German reconnaissance 433 appeared at +250 and Supply fell by 15 by +251. That shows activity after handback, not which timer caused it. Neither the 90-second pressure window nor recovery under fire was tested. Use separate assault groups at Sedan and record losses between deployment and first control. No repeat at Villers.

## Sedan · P313d · 2 January 2027

**Y fell without a response. We cannot tell which commander was in control.** Prep matched the closed recording to the new server trace. Two British companies left the same trench, 364, on orders at +173 and +289 seconds. Y changed hands between +219 and +362. All ten German orders in that interval repeated destinations at the two HQ connectors. None sent relief. No counterattack was recorded through +481. X was under fog, not a confirmed garrison.

The north layout offered two firing trenches for purchase. Neither appeared in the German building records. This was not a test with two free trenches. None of the 1,861 German unit samples showed an occupied work. Two companies received 18 orders apiece to the same connectors. Another starter received none. Supply went from 12,000 to 11,620 by battle start, but the trace cannot tell what was rejected or why.

The picker showed Early. Both players actually had Middle research. At +3 the opening bombardment hit trench 447 and both Elite companies in it. These were not the two companies that reached Y. Keep deployment, first control and officer orders distinct.

The 2,171 server records include 71 order receipts, not their author. The AI observer saw initialization and data loads only. Loading a module again in the game can give the observer a different table from the one issuing orders. For P317a observe the tables the entry actually loads. Record purchase decisions and debits, cover at both flags, the response to pressure on the right and any handback. Compare outcomes, not a claimed improvement over a known controller. Test the River attack separately after defence holds.

## Empty defence · P317a · 2 January 2027

**The German commander ran but fielded no army.** This test used the defence from `f8cdf568`, before the new deployment. British companies did not need to draw out the guards. There were none. Fog over the flags is not evidence either way.

The observer followed the module tables used by the entry itself. The German AI (38) took the defensive role, handled preparation and deployment and was still suppressing stock calls at the last state sample (+780). The north offered two Basic firing trenches, one in front of each flag. The planner selected neither. The server found two HQ connectors, no firing trench and no German company at Begin. All 22 starting companies belonged to the British (30). Their 12 infantry companies occupied six firing trenches in pairs.

Through +781 the commander called for reinforcements 781 times. German Supply stayed at 12,000. No company appeared. Each call named connector 52. That does not mean 781 requests reached the game. The trace captured neither a returned object nor an engine refusal code. Do not infer a failed technology check, empty inventory or exhausted budget. The closed recording has 1,221 AI and 1,896 server records, consecutive within each stream. Keep these clocks separate: battle starts at server frame 22,648, timer 4,536.

Prep confirmed No for points 1, 2, 3 and 5 in this battle. Both sides had Middle research. No arrival could show which entrance the commander would choose. Nothing here grades the later deployment changes.

## Sedan openings · P322a and P323a

**Opening checks.** Will the commander put a paid army in its trenches before Begin? When help is needed, will it arrive from the nearest legal entrance? Use the same physical field. Record the commander revision separately for each opening. Keep the works on their original sides. Do not move the flags or change the map to reverse the human role.

- **P322a · Copy 2.** British player attacks from the south. Press the right approach to Y. Watch the German defence and any relief without assuming that fog means an empty trench.
- **P323a · Copy 1.** The lobby did not give the human the northern defence. No Begin, no battle evidence.
- **P323b · Copy 1.** Reverse the attack assignment and map AI roles, not the field. British player holds the south. Watch where the German AI forms up, crosses and sends support. This kit includes the skirmish role guard added after the P322a freeze; do not pool the two recordings.

Before play, Range and Prep compare the simulator with closed battles. Match technology, Supply, role and field. Compare opening companies, works, arrivals, crossing time and losses. Name each mismatch and any comparison the recordings cannot support. Write down predictions for both seats. Prep checks that the armies appear, occupy trenches and produce no Lua errors in the matched simulations. **Do not wait for a good attack.** This minimum permits a field test, not a Yes on any requirement.

Match the lobby to the actual player, faction, AI data and callbacks. Join each purchase to its price, debit, returned ID, work and first position. Separate direct placement from walking, stock rescue and losses before control. For relief, record the need before the choice, then the alternatives, delay, birth and first movement. Arriving at an edge does not establish why the commander chose it. Compare the result with the prediction. Repeat the same simulator controls after each change.

**Controller check.** For P322a and P323b record the first handover, reason and battle second, or show continuous control. Do not attribute later stock actions to the replacement. P323c waits for both the staging fix and our emergency mode.

**P323b result · 2 January · `03638063`.** The German commander kept control through 188 recorded rounds. Prep matched both streams in the closed loader (`3f20518c`, AI 1–2250, server 1–2063). The lobby, callbacks and active player identify British F1 defending and German F2 attacking. The old recorder’s seat labels were reversed. None of the five watched order paths reported a stock order for the active player through the last check at round 180. That does not rule out unwatched routes.

Germany paid for six rifle companies and two A7Vs. Only four rifles occupied firing trenches at the opening sample, two in each. The two at connectors did not count. The predicted handover at +27 did not happen: five staging orders reached their units at +25 and +26, before the idle interval could reach 20 seconds. All six assault orders at +31 reached their units that second. They targeted the works flanking British HQ. B fell on the route after the +126 sample, not necessarily by design. These are recorder seconds from the first tactical sample, not HUD time.

**P323c question.** Put about eight British companies in trenches, mostly at B, with one or two machine guns. Do more than four of the first six German rifles occupy firing trenches? Does the attack recognise a held line, spread or turn it, use guns or smoke before crossing and call off an assault taking heavy losses? Check controller continuity again. A repeat against the thin line would not answer these questions.

## Battle AI requirements

**A handover or a stock order on our side fails the grade in either role.** In simulation, force failure during installation, deployment and combat, including timeouts. Verify our side still responds, then resumes full command. Match the controller, unit and accepted order to an effect. A missing counter is not zero.

2 January, decisions 21918, 21932 and 21942. These are tests of the **replacement**, not a revision of E232. For each point Prep records Yes, No or Unmeasured on current master, separately in the simulator and in real play. A suite, an older recording or a builder’s report cannot supply a Yes. Compare opponents only after the first five are Yes in the simulator.

1. Count starting infantry actually in trenches at 0:00 against capacity, not orders to walk there.
2. Locate each reinforcement at first sight. Check the entrance near the need, cost and delay.
3. Show the angled reserves can fire over the front from both legs.
4. Cover the trench ends, forest exits and map edges.
5. Count seconds each held flag lacks a garrison.
6. Time the attempt to take a lost flag back or seal it off.
7. Count companies crossing together under smoke and barrage. Check suppression of known machine guns at the crossing.
8. Count losses after an attack can no longer succeed. Does the commander break off?
9. Probe the attacker’s own line for an unopposed walk-in. Do not require a fixed garrison.
10. Measure time under fire outside trenches.
11. Track purchase, placement and useful action for machine guns, mortars, guns, tanks and aircraft separately.
12. Check upgrades at Begin against available technology and Supply.
13. Repeat 1–12 at each technology level, on both sides and with unequal opponents.
14. Account for each original duty: matched, improved or deliberately omitted.
15. Use existing trenches first. Score four starts separately: intact friendly works, damaged friendly works, captured works facing the wrong way, and old works on both sides. Count useful positions manned at Begin, repairs, upgrades and links before comparable new digging, companies moved out of unsuitable positions, and Supply wasted duplicating works (target zero). A fresh field cannot answer this.

**Point 14 · test builds only.** Prep recorded No. Do not put the replacement in a non-test build. The audit found eleven gaps in the duties taken from the original AI. Check actual engine effects, including refusals. Do not count an order name in the planner as an order delivered to a company.

1. Give an Attack order rather than just moving. Use skirmish formation and retreat off the field.
2. Buy and use observation balloons, anti-aircraft spurs, ammunition dumps, bunkers, concrete weapons positions and fighters.
3. Match tank types to the right army and select eligible infantry, including national and supported add-on units.
4. Use gas, counter concentrations, harass trenches and move a barrage ahead of the assault.
5. Plan the opening bombardment and buy guns for the role and budget without peeking through fog.
6. Evacuate gas and evade shelling and tanks.
7. Use defending tanks, refuse a flank and respond to the clock, contested ground and bombardment.
8. Lead moving targets with artillery.
9. Use undermining during battle.
10. Consider surrender and ceasefire on either side. Respect the wait between offers.
11. Honour the configured bonuses and allied calls about surrender, rally points, attacks and targets. Do not use difficulty to weaken decisions or grant hidden help.

**Why test the wings?** At Provins depth 2 in the middle era, Claude counted 79 level firing works. All 28 sloping pieces were connections. A player can approach under cover and roll up the line from the end. Test both wings and both roles here and on a forest field. Use the same budget and sight rules. Record a rejected angle and the next legal choice separately from a case where none fits. Check the game accepts the angle, not just the simulator.

- **Edge and forest.** Probe each approach. Match occupants, arc, range, visibility and first shot to the crossing before entry. Include a target outside the arc at the same range. A shot through trees is not proof of cover.
- **Head-on then flank.** Pin the centre, take the wing and turn along it. One reserve leg must fire across the advance before the next work falls, the other must keep covering the front. Show the overlap on a target both can hit. Record a miss separately from no opportunity.
