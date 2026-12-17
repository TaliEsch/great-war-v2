# Belleau · authoring and access evidence

W7 · 15 December 2026 · [design, sources and placement key](../research/belleau-design.md) · **Waist for a first editor check; hold Fork back.** Offline design screen only. No game, editor, live AI, calibration sample or real navmesh. Both layouts have alternatives in the open sketch, but home reinforcement is much cheaper than reaching away. Especially on Fork, similar burdens for mirrored roles conceal very unequal races to the same place.

## Reproduce without any game data

From the repo root, Python 3.14.4, NumPy 2.3.5, Pillow 12.1.1, Linux. Use a fresh tag (no overwrite, no `work` access). Run each payload inside an admitted foreground job. On this host `/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait 'W7 reproduction'`, then same helper `claim TICKET --` followed by the payload. A grouped example:

```bash
bash -ec '
  time python3 -B -m unittest tools.maps.woodland.test_woodland
  time python3 -B -m tools.maps.woodland.build new01
  time python3 -B -m tools.maps.woodland.build new02
  cd tools/maps/woodland/.private
  diff -q new01/SHA256SUMS new02/SHA256SUMS
  cd new01
  sha256sum -c SHA256SUMS
  sha256sum SHA256SUMS
'
```

`tools/maps/woodland/build.py:24–91` creates a local mode-0700 directory under ignored `.private`, refuses a linked root, writes and re-reads neutral RGB `BW.png` and `{waist,fork}.tga`, `manifest.json` (source hash, frame, placements, zones, tests), then for each stem `S`:

* `S.json` [W2 v1](../designs/map-analysis.md#author-a-graph), `S-gate.json` from the **actual** CLI `python3 -B tools/maps/mapgate.py graph tools/maps/woodland/.private/new01/waist.json` (repeat with `fork.json`). Expected exit **3 incomplete**, parsed by builder. No W1 projection: uncalibrated units, partial survey. `S-stress.json` has costs by scenario then seat then A,B,X,Y; `null` = no candidate path in the modified sketch, not measured unreachability. `S-sensitivity.json` has literal and same-flank gate comparisons and individual relay costs. `S-fine.json`, `S-fine-gate.json`, `S-fine-stress.json` repeat on the denser graph with the same `topology.analyse`; `S-overlap.json` compares both resolutions.
* W7 reference folders `tools/maps/woodland/.private/{june,repeat}`. 10 offline controls **0.306 s** wall; **0.546, 0.534 s** per complete bundle including interpreter, both CLI runs and writes, excluding queue. Identical 20 entries; SHA-256 of `SHA256SUMS` `369b74752970fcd9498f78012764cb58cef3f1638eac9ce9eba1a90f84236b20`. Includes height `67a3ba135a749ab3629cfffc66457baa34b94b594c571fbb73526f4bfe80102e`, Waist TGA `ad884a2c2cde2591788e6dcf5acd1d198dcfc733afd1658c9d21647c748d4ce7`, Fork TGA `2fc70100a65ae726f7406e2949d6071e909d8debf02c71214f86b9c163e78e7f`. Compare bytes in this environment only. No generated files in git.

### Geometry checks

`terrain.py:78–111`, `test_woodland.py:13–113`. All 572,354 samples dry, decoded min **43.765**, max **431.176**, maximum encoding error 2.17647. Across all adjacent axis pairs max step 4.353 (one code); forward XY difference norm divided by 40 on 682×837 corners, p99 and max both 0.15390 due to quantisation. Reject steps >6 or norm >0.18 as *design* regressions, not terrain legality. The guide and PNG read back pixel-identically to their respective arrays. Test flips, transpose, overflow, flood, isolated spike, letter centres/arrow, zone and band mistakes, tag escape, partial/projection guards, segment intersections, alternate paths, relay ranks and footprint overlap. All ten flags between proposed boundaries and exits inside, all graph segments inside the convex nominal interior, sites in named regions and ≥4000 apart from each other and commands within each plan. Not a placement radius test.

Before painting, check at least these three non-collinear samples with a fourth withheld. Pixel `(col,row)` → quantised Z: Belleau edge `(333,73)` 56.824; Lucy `(127,727)` 213.529; Bouresches `(596,578)` 239.647; hold out southern shoulder `(363,577)` 426.824. Check also north lobe `(316,311)` 374.588 vs east fold `(531,373)` 204.824. An early check assumed Lucy higher than Bouresches. The sources establish **both below the high wood**, not the relative order of two schematic village centres. Test the supported constraint, not that assumption. Reopen height may refit to actual min/max: compare normalised shape and actual displayed range as in [W3](editor.md#measured-not-inferred), not raw byte equality. A rotation, offset beyond one cell, unexplained rescale, wet patch or inverted relief stops registration.

## Path results

`access.py:1–51`, `tools/maps/topology.py:94–147,173–210,233–336`. Optimistic null model for comparison: **every** segment of an open rectangular mesh with split diagonals, not sampled walkability. Same geometry, two different assignments of four objectives. 9×13 intersections + 96 centres = 213 nodes, 596 links; halve each interval for 809/2344. No diagonal overpass. Local planar cost; node height nearest quantised pixel, not a modifier. Inboard origins three rear and two lateral per seat. No movement, brush, collision, cover, visibility, coverage, turnover or time observations. Those layers remain missing, not zero; relative profile preference null. Dijkstra from all that seat's origins. W2 bypass deletes best interior vertices **and edges**, can start at the same or a different exit. A second origin is a separate sensitivity (not necessarily a different corridor).

Coarse values rounded: **best / disjoint bypass / second-cheapest origin**, then accumulated positive node Z changes along best. Every origin reaches every goal (40 relations per layout at each resolution). No single internal vertex/edge choke on any best path; all 16 coarse choices have bypass ≤1.35×, also on refinement. This is easy on an unpainted lattice.

| Layout · goal | Allied costs | +Z | Central costs | +Z |
|---|---:|---:|---:|---:|
| Waist A | 5931 / 6825 / 10000 | 0 | 13961 / 14477 / 18800 | 100 |
| Waist B | 9709 / 10613 / 12428 | 139 | 13246 / 13726 / 16446 | 239 |
| Waist X | 12999 / 13463 / 16736 | 109 | 9419 / 10375 / 12639 | 135 |
| Waist Y | 14265 / 14802 / 18948 | 78 | 6281 / 7205 / 10148 | 0 |
| Fork A | 7559 / 7559 / 7840 | 70 | 18021 / 21528 / 21299 | 200 |
| Fork B | 3194 / 4160 / 7600 | 4 | 14656 / 17889 / 19600 | 83 |
| Fork X | 14531 / 17361 / 19600 | 0 | 3046 / 4000 / 7600 | 17 |
| Fork Y | 18270 / 21235 / 21022 | 178 | 7348 / 7348 / 8160 | 131 |

* **Pairing changes the answer.** Compare opposite seats under a half-turn of roles (not rotated art): A↔Y, B↔X. Waist outer vs outer, inner vs inner; Fork wood-end vs wood-end, lateral vs lateral. Mean min/max 0.969 and 0.976; no W2 warning in these pairings. But same-flank A↔X, B↔Y gives **0.784 and 0.612**, home comparisons below 0.8 in both. Literal A↔A etc. **0.581 and 0.312**, all four warn in both. No claim that equivalent roles see equivalent ground: e.g. Fork A Allied mean path Z 337 vs Y Central 97. Waist X Allied +109 vs B Central +239. Neither vertical sign nor a slope cost inferred. Nearest home A/Y on Waist, B/X on Fork. Nearest away X/B on **both**, next Y/A, not evidence for different opening preferences.
* **Revision record.** Early `probe02` Fork B/X near (7840,−4400)/(−8000,4400) gave direct diagonals with 1.414 bypass ratios and two dominant flags. Moved them toward village/ridge to Y ±6000, included these rows in both meshes; this actually worsens the home shortcut despite reducing the bypass ratio. Not a controlled improvement. Retain this version for stress only. The same-flank comparison was the initial pairing and is retained explicitly; the half-turn score is not a substitute.
* **Space vs line.** At finer resolution best lengths unchanged to rounding, but maximum bypass multiple falls from 1.151 to 1.075 on Waist, 1.313 to 1.157 on Fork. Adjacent lines may use the same space. `access.py:121–156`: rasterise points within 400 of either line, discard within 1200 of either start and the goal, count intersection/union at 40-unit spacing. Illustrative width only. Waist Allied A overlap **10/4048 → 383/3332**, Fork Allied B **110/1172 → 145/834**, Central X Fork **92/1034 → 119/713**. More nominal bypasses, less spatial independence. Even no overlap cannot establish usable width. Cropped calculation matched earlier full-canvas `probe04` digest.

### Joint loss of space and exits

`access.py:54–92`, `design.json:50`. Three hypothetical closed boxes span Y ±640, divided at X ±4000. Names west, wood, east denote bands, **not** masks of actual vegetation. Delete every edge intersecting any selected box (including through-crossings and tangencies), not just nodes. Repeat expanded 800 each way as a conservative square buffer, not a game radius. Seven nonempty subsets × two widths plus four single lateral eligibility losses and rear-only = 19 variants per layout per mesh, 76 total (608 seat–goal queries). All single and double bands still allow both sides to every claim. Full-width negative control cuts all four away relations each time (32 missing across eight cases), all home relations remain. A single untested narrow link in a real map could reverse this.

* Waist, coarse centre lines: removing wood alone leaves every minimum unchanged. West+wood makes Allied X **18846** vs Y **14265**; wood+east makes Central B **18599** vs A **13961**. These reversals also hold on refinement and with the buffer. But wood alone buffered changes Allied X to **14373** just beyond Y **14265**; finer mesh X **13686**, so **discount** that switch. Rear-only raises nearest away to 16879/16668; dropping just A's lateral eligibility flips Allied toward Y and dropping Y's flips Central toward A. Exits can matter as much as terrain.
* Fork: west alone flips Allied toward Y (X 19417 vs Y 18270); east alone flips Central toward A (B 19789 vs A 18021), both repeated on refinement. With west+wood buffered, Allied X rises to 26465; wood+east buffered Central B to 26396. Removing only B's or X's lateral origin raises its home cost to 7600. This sensitivity and the exceptionally short baseline home path argue **against** commissioning Fork first. No simulated transfer to the other seat; actual eligibility must be observed.

### One commitment, two destinations

`access.py:103–118`, [W4 decision cases](paired-objectives.md#where-the-commitment-changes). Hold a named home at risk and a named away gain needing continuity fixed. Compare distances for **one already present** abstract commitment, not a fresh spawn. Probe X positions −5600, −2960, 0, 2640, 5200 at Y −2120 Allied / +2120 Central, excluding exact goals. Changing origin alone can reverse which of those two destinations is nearer:

| Layout / seat | Home vs away | First X: distances | Second X: distances |
|---|---|---|---|
| Waist Allied | A vs X | −5600: 2280 vs 5506 | 0: 6376 vs 5761 |
| Waist Central | Y vs B | 5200: 2280 vs 5444 | 0: 6048 vs 5506 |
| Fork Allied | B vs X | 0: 9135 vs 11937 | −5600: 14663 vs 9150 |
| Fork Central | X vs B | 0: 9223 vs 11798 | 5200: 14423 vs 9328 |

Caution: across **all 18** probes the closest of *either* home is nearer than the closest away. At Waist Allied X=0 merely changing the threatened point from A to B cuts home distance to 2640; Central X=0 changing Y to X cuts it to 2960. Thus **which** home matters, not an automatic away preference. Without a live challenge the sacrifice is unproven. No ranking of outcomes, latency conversion, calibrated time or AI claim. W4's artificial clocks and probabilities were not imported.

## Falsifiers and remaining gates

1. Lead: in a separate authorised, locked private editor check, import the height only and confirm datum, registration and the independent sample above before tracing Waist. Preserve a clean baseline. Inspect movement and brush contexts after reopening, ensure two distinct usable corridors of sufficient width from both seats, check true sites/commands/exits, automatic placement, ownership and region edges. If the neck is compulsory, no real clearance or unequal home lock-in, revise the **layout** or defer rather than change game values.
2. Re-survey with the [W2 checklist](../designs/map-analysis.md#reproducible-survey-route-lead-private-only), including actual legal exits before/after changes, movement classes, transfer cases, relief, cover and both observation masks. Repeat static checks, W4-style paired decisions with measured inputs under swapped roles and differing pressure, compare with/without duty and flat control. Reject if the same opening always dominates, pressure never competes or preferences depend only on mesh spacing. No projection from these graphs.
3. Short private lead smoke: verify intended map/guide removed, both seat assignments, AI arrivals at alternate points, no script errors or stalls, normal score/clock, visible home pressure, same-ref uninterrupted gain, loss/reset, bank and end order. A single appearance does not validate depth; require observed trade-off and replay preference. Until then this is neither a playable map nor a balance result. No game/editor launch in W7.
