# W8 · St Quentin reserve decision · 15 December 2026

**Defer D3 as evidence of a second tactical choice.** Keep the unbound rule for replay. It can change which policy looks best versus end control, but never establishes two competing kinds of best commitment for either seat. With a clear pair, the only supported D3 move is to send the reserve to the missing claim. No adjusting units, clocks or rewards. This is [a frozen scripted screen](../designs/relief-screen.md), not game outcomes, access, balance, AI or player evidence. Zero live observations; calibration error unknown.

## Reproduce

Linux, CPython 3.14.4 stdlib, branch `w/W8` at `b4d2ccf`, dependencies at `341a044`. From root, use a real ignored `tools/relief/.private` mode 0700, never `work`. Run `/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait 'W8 paired'`, then same helper `claim TICKET -- bash -ec '…'` wrapping this sequential foreground payload:

```bash
d=tools/relief/.private
python3 -B -m unittest discover -s tools/relief
python3 -B -m tools.relief traces > "$d/traces.json"
for v in base slow deck event; do python3 -B -m tools.relief screen --variant "$v" > "$d/$v.json"; done
python3 -B -m tools.relief screen > "$d/repeat.json"
python3 -B -m tools.relief screen --seed 314159 > "$d/second.json"
```

13 controls in 0.424 s including CLI subprocesses (`test_oracle.py`, `test_model.py`): **67/512 per human ID** on lead's three-mask schedule; blink, neutral, duplicates, exact ties including an intermediate callback, early and same-time ends, gifts, malformed/incomplete histories; legal permutations, future-draw isolation, prefix, stock, charge, occupancy, physical invariance to timer order, ambiguity veto, deterministic repeats and denominators. [11 generated replay cases](../designs/relief-screen.md#replay-contract-schema-1), SHA256 prefix `c806fc5c0063389e`. No game files required. CLI exit 0 JSON, 1 abstain for invalid seed/trials, 2 usage; `--trials` 1–500 default 500, `--seed` 0…2⁶³−1 default 271828. `screen` returns schema 1, source, uncalibrated status, `seconds` excluding serialization, SHA256 of `json.dumps(result,sort_keys=True)` and `result`. Each row = **500 tapes** × 2 human seats × 2 starts × 2 fixed rivals × 3 commitments = **12,000 histories** scored three ways. Not 12,000 independent draws. Across rows only 1,000 distinct seeds, no pooling. Repeat not new evidence.

| Run | s | SHA prefix | End winners 1/2/3/? | End→D3 switches | Clean exact-pair D3 wins for 3 / 24 |
|---|---:|---|---|---:|---:|
| base | 1.373 | `f1f66f8c2a856d74` | 0/4/4/0 | 4 | 18 |
| repeat | 1.354 | `f1f66f8c2a856d74` | 0/4/4/0 | 4 | 18 |
| second (314159) | 1.428 | `dcdd9423bd4dfe9a` | 0/4/4/0 | 4 | 16 |
| slow (+60 s both) | 1.343 | `43b4691d2160558f` | 0/4/4/0 | 4 | 16 |
| deck (B/B queues) | 1.389 | `7cce16b3fefbf37d` | 0/2/4/2 | 2 | 18 |
| event (captures first) | 1.365 | `ca53237103d80838` | 0/4/4/0 | 4 | 18 |

## Read the comparisons

S Station, V Village, B Bridge. Both sides send one pair at 120; rival always S or B. Plans 1,2,3 choose rank among held then unheld, each group in SVB order **after** the 120 batch. With exactly two, 1/2 reinforce different links and 3 goes to the missing claim. On all tapes 3 is **not** always a switch. Base samples inspection **before** same-time captures. `result.cases[i]`: `all` includes failed openings; `visible` exact post-batch state (`-` none); `clean` exactly two with no 120 tie; `clean_visible` that subset by exact pair. Compare paired binary differences (percentage points ± one paired SE), not marginal intervals. W4 requires ≥20 discordances, 95% Wilson interval on exclusive successes excluding half, ≥20 fixed discordances for inspection jobs and preference surviving adverse ordering. Winner beats both alternatives; `?` unresolved. No multiplicity correction. Estimates describe tape noise only.

Baseline: fractions below are **counts out of 500** in plan order. Last three columns are plan **2 minus 3**. `both` = majority at 120 AND 240, `end` = majority at 270, not debrief. Start column is **Allied holdings**, Central has the complement.

| i | Human | Start | Rival | End counts | Both counts | D3 counts | Δ end | Δ both | Δ D3 |
|---|---|---|---|---|---|---|---:|---:|---:|
| 0 | Allied | S | S | 238/202/304 | 166/121/171 | 87/89/154 | −20.4±2.9 | −10.0±2.0 | −13.0±2.0 |
| 1 | Allied | S | B | 202/282/247 | 125/158/169 | 75/71/147 | +7.0±2.4 | −2.2±1.6 | −15.2±1.9 |
| 2 | Allied | SB | S | 229/184/302 | 157/112/180 | 83/75/155 | −23.6±2.7 | −13.6±2.1 | −16.0±2.0 |
| 3 | Allied | SB | B | 196/286/243 | 114/157/163 | 73/79/143 | +8.6±2.4 | −1.2±1.6 | −12.8±1.9 |
| 4 | Central | S | S | 251/204/305 | 180/129/174 | 77/69/137 | −20.2±2.8 | −9.0±2.2 | −13.6±2.2 |
| 5 | Central | S | B | 196/307/268 | 123/182/189 | 88/100/165 | +7.8±2.4 | −1.4±1.5 | −13.0±1.9 |
| 6 | Central | SB | S | 241/233/311 | 162/129/168 | 73/73/125 | −15.6±2.7 | −7.8±1.9 | −10.4±1.8 |
| 7 | Central | SB | B | 209/306/264 | 116/162/159 | 62/64/139 | +8.4±2.5 | +0.6±1.6 | −15.0±1.9 |

Across **every** run D3 prefers 3 in 8/8 full cases and 8/8 clean-pair groups; `both` has no full-case winner. Against S, end also prefers 3. Against B, end prefers 2 in both blocks; deck removes both Central end preferences. No full-case `both` vs D3 reversal even pairwise. Timing is material: 53/500 tapes per baseline case have a 120 tie, 4–16/500 D3 verdicts per plan/case sensitive to timer insertion at either check. In case 5 event-first makes 3's D3 count 175 not 165, without changing orders or losses. Slow gives 161 and deck 172. Do not deduce a travel threshold.

**Opening and opportunity.** Baseline `first_count` for cases 0/1, 2/3, 4/5, 6/7 respectively: fewer than two / two / three = 257/189/54, 242/186/72, 243/180/77, 258/194/48. Thus about half already failed before dispatch. `all.scope.d3` counts tapes with 0,1,2,3 successful plans; in case 5 that is 311/89/36/64. Across cases 311–352/500 have no successful plan and 40–69/500 every plan succeeds. Descriptive only, **never** a conditioning variable. All-three visible is not automatic (case 5: 6/79 none, 38/79 all); no supported D3 winner in that state in either block.

**What was visible before spending?** Clean groups below use no future information. Counts for plans 1/2/3, baseline. Last column = precise pairs where 3 beats **both** in both blocks; elsewhere unresolved in at least one. No supported 1 or 2 on any of the 24 clean exact pairs in any run.

| i | Clean n | D3 clean | Exact pairs replicated |
|---|---:|---|---|
| 0 | 168 | 39/40/108 | SB, SV |
| 1 | 168 | 32/33/102 | SB |
| 2 | 161 | 22/24/93 | SB, SV |
| 3 | 161 | 22/21/83 | SB, VB |
| 4 | 162 | 9/11/83 | SB, SV, VB |
| 5 | 162 | 35/32/97 | SB, VB |
| 6 | 174 | 27/27/85 | SB, SV |
| 7 | 174 | 23/24/94 | SV, VB |

* Case 5 (Central starts VB, rival B) full 2-only vs 3-only counts end 90:51, both 26:33, D3 17:82. Restrict to clean pairs: end 17:25, both 17:24, D3 8:73. On clean **VB** specifically (76), 2→B vs 3→S: end 9:16, both 9:15, D3 8:39. The full end reversal isn't a demonstrated trade in that state. Within this same world clean **SB** favours sending to V instead (7/7/34 out of 40); different destination, identical missing-point rule. Allied case 0 likewise **SB** → V (19/20/52 of 67), **SV** → B (20/20/45 of 66).
* Strongest exception worth checking: case 7 Central starts V, sees **SV**, rival B. Clean n=72: 2→V vs 3→B, both 16:4 (+16.7±5.9), D3 0:25 (−34.7±5.7); end 15:4 below discordance floor. Second block n=62, same comparison both 6:2, D3 0:21. Now **1**→S rather than 2 clears the floor against 3 for both (15:6). Neither majority policy wins outright. Including first ties, the lone baseline exact-state end/D3 reversal (2 vs 3) also fails to repeat for that same pair of plans. This is not replicated evidence for a specific commitment against both controls.

**Other ledgers.** Baseline ratio of mean own/opponent fractional model losses ranges 0.974–1.028 across 24 plans. Case 5 plans 1/2/3: ratios 1.004/0.983/1.018; mean companies still present 5.71/6.04/5.08; mean ownership changes 3.04/3.36/3.51; both sides always spend 65. Full 2−3 own losses −41.16±3.66, but **clean VB** +59.64±6.22, with +0.697±0.053 starting claims and −0.632±0.056 other claims held at end. These are opportunity costs, not prices on a bonus. `plans.*.first_tape` retains targets, arrivals, end presence, changes and witnesses. Pairwise counts, SE, vetoes, loss differences and holdings in `contrasts` order 1−2, 1−3, 2−3.

## Decision and smallest useful check

Defer registration/advertising on this evidence. A rule demanding the missing point and a model leaving three isolated contests running already favour that destination. Reinforcing a link **can** work when the opening group elsewhere flips a claim unaided; this screen doesn't establish when to prefer it. No conclusions about opening play, richer visible strength cues, real AI, map dominance, settlement frequency or whether players value an unpaid job. Keep end and unpaid snapshots as controls. Do not retune inputs to force a reversal.

Lead: first replay the ordered cases against restricted Lua, especially `blink`, `between` and `end-first`. Only after validating real S/V/B refs and field access, use a short private Central smoke through 240 game seconds if possible: note exact exits, ordered vs arrived time, visible first holdings/pressure, bridge sharing, changes including brief loss/readback, timer order, HUD, errors, settlement and unchanged ordinary scoring if reached. Prioritise the SV vs B question above if it occurs, never discard a failed opening. Mirror Allied in a second short run. Stop early for invalid bindings, unreachable routes or missing callbacks. Re-survey with analyser; [range/abstention gate](../designs/relief-screen.md#future-measurements-abstain-by-default) before another paired screen. A short smoke cannot validate a counterfactual or yield a balance verdict.
