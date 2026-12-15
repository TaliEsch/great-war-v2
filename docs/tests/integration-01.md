# Lead integration 01 · 15 Dec 2026 · Steam build 17044257

Branches W1–3 reviewed and merged as `3cfff34`, `1fa3ea8`, `4f1197e`. W1's paired assignment uses the same draws across alternatives; defenders score the complement of **one** attacker's assignment, not their own mirrored assignment. W2 paths measure the submitted graph, not the passability files; its projection omits completeness and provenance. W3 has a private editor round trip, not a playable field. Use the three results together only with those limits.

## W1 → W4: what the 60-second version changes

Python 3.14, checkout root, one claimed heavy integration job. Repeated simulator (17), map (18) and editor (6) controls; repeated `verify.py clean freshpass opened` with W3's original evidence in its tree. Ran `python3 -B -m tools.sim compare --src work/game/ModTools/src --build 17044257 --hold 60` and the two independent variations below. W1's documented early screen used 40s; **60s** is D1's actual threshold. Seed 271828, 500 shared tapes per set, British vs German proxies, 120s, light/heavy, both roles and orientations. Each triple is early / reserve / unclear **paired preferences** across situations, not win percentages. Job flips count direct opposite preferences, excluding uncertain pairs.

| Private `work/review` output | Situation | Model runs | Control triple | Hold triple | Job flips | Seconds reported |
|---|---|---:|---:|---:|---:|---:|
| `h60.json` | W1 default | 16,000 | 24 / 0 / 8 | 29 / 0 / 3 | 0 | 0.593 |
| `h60c.json` | `--crowded` sensitivity only | 16,000 | 12 / 8 / 12 | 29 / 0 / 3 | 7 | 0.565 |
| `combo.json` | `--projection work/review/fork.json --objective B --speed 1` | 8,000 | 12 / 0 / 4 | 16 / 0 / 0 | 0 | 0.334 |

`python3 tools/maps/mapgate.py graph tools/maps/fixtures/fork.json --w1 work/review/fork.json` supplied the synthetic third input. Not an observed speed or field. In the crowded case pressure alone and layout alone each switched **two control** rankings, none for retention. A longer hold still favours an early commitment in this one-point model; seeing job flips only when exposure changes is a reason to test a competing demand, **not** to give the player a bonus or lower the threshold. The current model cannot assess D2. No calibration error estimate: [client and standalone attempts](lead.md#authorised-developer-launch-2045-gmt) yielded **zero** eligible AR pairs or live ownership windows. Preserve W1's [predeclared split and exclusions](simulator.md#lead-minimal-live-checks-and-exact-input-contract) for later. Never substitute a harness transcript as a live observation.

## W2 → W5: separate available data from missing layers

SM03 dated V2 candidate: `mod/Data/XML/V2_Fields.xml` names the `_04_1918` art and terrain, Allied control, `_04_SHARED`, Faction1 attacker. No menu orientation, live XY, radius, ownership, player-first passability check, reserve exit, route or change after capture observed. Keep [survey requirements](../designs/map-analysis.md#reproducible-survey-route-lead-private-only) open. No template centroid treated as an exit.

`python3 tools/maps/mapgate.py graph maps/quentin/portal.json` → private `work/review/bellicourt.json`, exit 3 incomplete. 33 nodes / 46 edges, movement symmetry 0.975, no disconnected claim or single-node cut. Nearest **design staging** distances in drawn units:

| Claim | Allied west | Central east |
|---|---:|---:|
| Station | 11,398 | 11,816 |
| Village | 11,848 | 11,370 |
| Bridge | 10,982 | 10,982 |

All displayed alternate/best ratios 1.00. **Accept** west/east and three-claim spread as a first authoring target, with Central the intended historic view. **Reject** the nominal six independent routes as proof of actual choice. Both southern branches share the same surface. Both seats' nearest is Bridge; Station vs Village reverses between seats. Recheck the race using actual exits; preserve the northern option, avoid a compulsory centre and let one reserve move between claims. Compare a blocked deck, lost Village and contested Station separately. Avoid moving the tunnel or inflating incomes to solve a graph artefact. Scale, masks, cover, provenance and movement survey missing. No W1 production projection. No bank clearance, bed shortcut, route time or ownership observations yet.

## W3 → W5: keep the clean control

W3's clean TED, shared SOB/CPD/GPD and generated guide/height inputs were copied, **not linked**, to lead-only `work/review/terrain/` before worktree disposal. TED SHA256 `f20d2062fa6df9f01613f92c87ea33b2acf9e809c56c23882f622fbc09d169ff`; shared SOB `8dda3614b0c0526b9efca8b95510d35ce7d3ec896899f18d41f55086db5580eb`. Reproduce from [W3 instructions](editor.md) in a new private tree; no need to touch another worker's prefix. Preserve control and paint a separate working copy. No `_BASE` substitution. Editor validation and a subsequent real lead smoke remain separate gates.
