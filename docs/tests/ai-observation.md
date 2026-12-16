# Better AI · scoring a visible response

**Lead evidence check · 16 Dec 2026.** Before choosing an intervention, can we measure the existing opponent? This is a dry reading of earlier private skirmish evidence, **not** the [research study](../../workers/W39.md), a baseline run, a policy design or permission to play. No changes to the current probe. See [research questions](../research/ai-opponent.md#matched-stock-comparisons).

## What the previous games actually tell us

The trap in [Bellicourt P1](day2-results.md#p1--1024-utc--field-pass-y-interrupted) is to treat a frozen HUD clock as inactivity. At 1×, the station goes blue → contested → red while the command comes under pressure. The countdown still reads **19:26**. Stock `ModTools/src/lua/lua/MapScripts/FAR_20x22_MAP_03.lua:2244–2376` can pause that timer during a contest. **Do not score a zero-second capture, a reaction time of zero or a stalled opponent.**

| Existing game | Positive observation | What we cannot score |
|---|---|---|
| 0.6 Bellicourt, first game | B07 blue Station, B08/09 contest, B10 solid red; station changed by B10. | Exact instant, entering unit, support, reaction time and duration of control. Last sample is not a full defence window. |
| 0.6 Bellicourt, P1 | C04h blue → C04i contest → C07d red with threatened HQ → C08-05 lost HQ → C10-results 2,000 objective points. | Whether the AI reacted to the player's single company approaching Y or was already advancing. No player gain, no opportunity to measure a retake. |
| [0.6 Belleau](day2-results.md#belleau-waist--verified-as-a-setup-only-skirmish) | A08 → A10 → A12 → A14, two control changes and lost HQ. A17 confirms objective points plus casualties. | The 2× segment and pause make wall time incomparable. Little initial opposition. Different field, not a replicate of Bellicourt. |
| [0.9 Thionville](deep-front.md#p10--daily-09) | L05c deployment, L06e live, L07g Minor Loss after ceasefire. | A deliberately brief selector check, not evidence that the defending AI failed to respond. |

None of these establishes the fraction of the AI committed. A banner count within one camera view is a visible lower bound, not the available force. A coloured capture ring is not a trench occupancy reading. Repeated frames of the same advance are not independent decisions. Do not pool campaign and skirmish results.

## Minimum record for a later matched observation

Write a short private record **before** launching a pair. Name the question, opportunity trigger, relevant sector and comparison, observation end, fixed player inputs, allowed variation and exclusions. Pin the engine build, archive, exact field/leaf, role, mode, weather, layout, difficulty, speed, force and available resources. Explain how the player will see a difference at equal resources. If the two sides or starting conditions cannot be matched, keep separate observations, not a before/after claim.

- **Episode:** run and frame stems; last frame before trigger → first confirmed trigger; initial positions, who controls what, visibility and any action already in motion. Score a new response only if distinguishable from that prior motion. Keep attempts with no eligible trigger separately.
- **Observation:** last clear negative → first clear positive for each of action, arrival, ownership and retention. Record speed, pauses and HUD times at both ends. Preserve order if timing is ambiguous. Use a bounded latency only with a continuously advancing, comparable time base. If trigger lies in `[a,b]` and subsequent response in `[c,d]`, possible latency is `[max(0,c−b), d−a]`; if intervals overlap, do not infer causality. No claimed precision between screenshots.
- **Outcome:** record gain, loss elsewhere, cost, player decision, final score and adverse cases independently. Separate `no opportunity`, `observed no response through the window`, `response`, `unknown` and `interrupted`. Only a complete, visible opportunity permits a negative finding. Record the last observed cutoff even for early exits. Never replace missing data with zero.
- **Comparison:** give the raw number of eligible episodes, responses, starts and interruptions per condition. Include the one-sided player commitment, split control and mirror required by the [owner's measurement example](../research/ai-opponent.md#required-over-commitment-comparison). Report player pullback or continued pressure separately. Stock movement already underway and unobserved intent are not evidence for a new policy. Keep repeating starts distinct from repeat observations in one game. No claim of frequencies or balance from a single pair.

A future worker uses only the approved private game frames and UTC phase records. If essential opportunity, action or result cannot be seen, narrow the question before changing the AI. Do not turn on private logs or infer unseen orders. A new instrument, if needed, must be reviewed and shown not to alter the control before drawing comparisons.
