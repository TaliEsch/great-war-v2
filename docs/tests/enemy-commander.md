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

**Claude accepted quiet takeover and handback at 01:46 UTC, not defence under attack.** In the Villers TEST skirmish the opening bombardment destroyed British rifle company 296 and its trench 213 at +4 server seconds, before the player could move. It was not an order by the new commander. The other paid company, 219, held its position as planned.

Prep checked 490 seconds of server samples. Both German companies stayed put. All 24 checks through +240 found full health, unchanged morale and no incoming fire or combat suppression. The increasing counter in the adapter counted intercepted manager calls, not suppressed soldiers. No old AI order was observed during the takeover. Both visibility probes returned zero in all 25 pairs, but the probes were fixed points, not known visible and hidden companies.

At +240 the no-pressure fallback injected one error and handed back once. German reconnaissance 433 appeared at +250 and Supply fell by 15 by +251. That shows activity after handback, not which timer caused it. Neither the 90-second pressure window nor recovery under fire was tested. Use separate assault groups at Sedan and record losses between deployment and first control. No repeat at Villers.

## Sedan · P313d · 2 January 2027

The Germans lost Y without a fight. During the attack (+219 to +362 seconds), all ten German orders were repeats near headquarters. The only recorded German works were connectors 51 and 52. Prep found no occupied German work in 1,861 company samples. Companies 57 and 59 each got the same entrench order 18 times. An order did not mean a company got inside.

The British pair that reached the flag started in the same trench (364). The two earlier Elite companies and trench 447 took opening bombardment losses. Keep the actual Middle research for the comparison despite the Early menu. The server saw orders, but the AI witness wrapped a separate module load. Neither stock nor the replacement can claim this defence. Observe the exact modules loaded by the running controller next time. Check opening purchases, help, recapture attempts and whether failed orders stop.
