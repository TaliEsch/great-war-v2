# Bourlon Wood · W14 offline balance screen, 16 December 2026

> **Historical W14 (16 Dec) offline balance screen.** Pre-W33 tool paths mentioned below (`tools/bourlon*`, `tools/relief_alt`, `tools/landscape`) were consolidated under [tools/maps/](../../tools/maps/README.md); treat as historical evidence, not a runnable CLI guide.

**Keep `saddles` for one ordinary editor trial. Drop `rides`. Do not promote D2.** Opening costs are unchanged from lane. The case for omitting the remaining infill is a cheaper *alternative* around an eastern closure, not a faster ordinary attack. Neither map fixes the western closure reliably. Both seats depend heavily on side entrances. [Frozen choices and editor card](../designs/bourlon2.md) · [historical constraints](../research/bourlon2.md). No official survey, calibrated AI, game, editor, W1 export or claim of release eligibility.

## Controls and interpretation

`control/` runs W12 unchanged. SHA-256 of `results.json`, `handover.json`, `contact-40.json`, `contact-80.json` matches [W12:28–37](bourlon.md#repeat). Sealed west: centre attacks S→X 20029 and N→A 21031, disjoint multiples 1.459/1.398. X at 2200, owner/other before and after handover: 9062/11191 unchanged on W12 graph vs 5832/11223 → 9363/5832 on 40 (5872/11229 → 9363/5872 on 80). N west reserve g26→A costs 14347 vs 6525 on either raster. This motivated changing the **test** before attributing the discrepancy to the village.

W14 reruns lane and exactly [two alternatives](../../maps/bourlon2/options.json). All units are design travel costs, **not seconds**. Two searches share a mask, not a route network or algorithm implementation. No relief speed effect, actual stand slowdown, combat, congestion, formation radius, vision, cover, deployment or ability to stand at these coordinates assumed known. Same claims and ordinary roles in every comparison. No game balance values, clocks or forces changed.

* [Masks](../../tools/maps/bourlon2/terrain.py): 40 pitch inside ±11400/14500. Block six town groups and remaining infill +240 square dilation (porous drops infill block only). Closed half-width 800 claim squares **never transit**. `plain` cost ×1; `costly` trees ×2; `dense` porous ×3; `commands` excludes ±1840 at both HQs (nearest samples); `fixed` removes e6–9. Cut Y [−200,200], west X ≤−3960, east ≥3760, crest between; `slowWest/East` corresponding wing + trees ×2. `sealed`/`reverse` = west/east cut + fixed + porous ×3. Other cases have five starts each e0–2/6/7 south, e3–5/8/9 north. One original point lost transfers just its matching e6/7/8/9 for A/B/X/Y. Off-duty exits are not sources; no assumed wall there.
* [Mesh](../../tools/maps/bourlon2/models.py): eight headings, pitch 960, explicit links ≤2100 from each origin. Nearest-sample steps ≤16, both cardinal neighbours checked at diagonal changes, length × mean sampled weight. One virtual terminal per W2 partial graph, not a linked network of four sinks. Final radial links up to 2000 to first disc contact (already inside costs ε). This samples entry, **not** an exact interception solver on every intermediate edge; a path may reach the disc sooner. W2 centre symbol isn't drawn travel: use costs, not its final segment length, ascent or profile. W2 forward results checked against reverse search for every active exit and seat, opening and each transfer at 2200. Centre control alone allows the target's own square on a terminal leg, no through movement.
* [Grid](../../tools/maps/bourlon2/grid.cpp): independent eight-neighbour reverse Dijkstra on all legal 40 or 80 samples, ties for nearest origin to lower coordinate, no diagonal through blocked cardinal neighbours. Length × mean endpoint weight. Seed every legal sample within radius, or for centre charge straight to target from first row along its pad faces. Rounding, headings, terminal treatment, side of a narrow gap, lowest-cost ties and exit placement can all change the result. 1800/2200/2600 discs are sensitivities, **not** inferred from hover geometry ([W6:28–30](fort-feasibility.md)).
* [Crossing test](../../tools/maps/screen.py) (formerly `tools/maps/bourlon2/screen.py`): given one shortest attack, remove a square sweep ±800 about samples on it at |Y|≤1600 (except within 1200 of target centre), rerun for cheapest surviving attack. Allows same launch; different from [W2:175–211](../../tools/maps/topology.py) interior-node and edge exclusion, which can allow physically close approaches. [Stricter audit](../../tools/maps/bourlon2/independent.py) at 2200 removes that sweep along the **entire** path, endpoints included. Different start, zero common exact edges required. Neither optimises a joint pair, proves continuous clearance, nor says the detour is safe. Shared length = exact undirected segments, so near-parallel lanes, partial segments and crossing diagonals can still be contested.

## Passage and convergence

All active exits reached each claim. `compare/NAME-CASE/results.json` and `held/saddles-withheld/results.json`: `MODEL-RADIUS` (0 centre), `origins`, `costs`, `opening` (owner/other), `lost`, `attacks` (including bypass witnesses), `role`, `ranking`, `shared`, `response`. Four opening `LETTER.json` graphs and four `LETTER-w2.json` report groups per directory. W2 gate always **incomplete**. `audit/NAME-CASE.json` contains full-path witnesses for `open`, `lost-*` (trade), `restore`, `advance` (after taking other enemy point); fixed starts need only open. All 1788 strict comparisons found alternatives (576 lane, 636 saddles, 576 rides), **not necessarily cheap**.

Ordinary 2200, saddles = lane. Order S→X,Y then N→A,B. Ratios vs own cheapest attack.

| View | Best | Separated crossing × | Separate whole route × | East minus west S / N |
|---|---|---|---|---|
| mesh | 10889 10917 10741 11157 | 1.049 1.022 1.054 1.032 | 1.455 1.383 1.477 1.426 | +28 / +416 |
| 40 | 11223 11214 11063 11454 | 1.020 1.020 1.025 1.020 | 1.366 1.363 1.414 1.356 | −9 / +391 |
| 80 | 11229 11221 11069 11461 | 1.032 1.032 1.032 1.031 | 1.410 1.408 1.416 1.399 | −8 / +392 |

* Each uses its corresponding side e6/7/8/9; the cheap alternatives **reuse those exits**. On 40, crossing X coordinates best → alternate: −6680→−5160, 5880→4600, −6520→−8200, 6120→4600. They share 2263/3055/1498/3055 of approach with best (mesh 4722/6079/6244/4722). Between opposing best attacks no common exact edges on mesh or 40; on 80, 1120 west and 1520 east. Near coincidence matters even at zero exact overlap: western mesh crossings differ by only ~17. No cheap fully independent **launch** on either wing. At 40, west N→A goes 11063→15639. Don't promise relief if the side entry itself is suppressed.
* Positive delta favours west. Within ±400 call it unresolved: neither seat resolves in 10/12 plain model/radius combinations; only N west in two (mesh centre/2200). Without tolerance they do both pick west in three mesh views, but not at 1800 or on either grid. Rides splits S east/N west in 12/12; 40 deltas −1529/+1751. Yet B relief 5357 vs 11934 attack and X 5186 vs 11783; both exceed 2× on all three 2200 views. This fixes a preferred direction per seat rather than showing responsive choice. Worst ordinary full alternate 1.609 mesh, 1.536 at 40. Reject.
* Costly and dense stands, occupied commands or a crest cut alone change none of the four saddles best attacks at 2200; don't infer use of the crown. No sides: 40 attacks 15103/15062/15175/15302, strict multiples 1.077/1.048/1.061/1.048, no clear common preference. Removing just the matching launch by transfer is consequential too. Minimum same-flank min/max (relief vs relief or attack vs attack) plain .867 mesh, .970/.963 grids. No plain 2200 attack over twice relief; west or slowWest flags **A and X**, east or slowEast **B** and on mesh also **Y**. Symmetry does not prevent safe homes.

Affected targets only, west X/A or east Y/B, saddles 2200. Each cell = **best → crossing alternative**, not whole-route cost.

| Stress | Mesh | 40 | 80 |
|---|---|---|---|
| slowWest | 13350→17917, 13784→18497 | 12564→15395, 13114→16475 | 12618→15647, 13161→16807 |
| slowEast | 13045→18396, 13247→18780 | 11977→14934, 12334→14955 | 12064→15411, 12444→15372 |
| sealed | 16564→24580, 16082→20027 | 16163→16561, 16010→18033 | 16170→16625, 16010→18297 |
| reverse | 15986→23649, 16530→23648 | 15791→16099, 16031→17622 | 15797→16586, 16037→17979 |

* Under either wing cut with or without doubled canopy both seats prefer the other wing at 2200 in all three views. In sealed/reverse they pick the open side **12/12 each**, unlike plain. In sealed, mesh X separated crossing 1.43–1.48 vs grid ~1.03 across radii; W2 alone calls mesh viable at 2200 (1.047 by node separation). Strict X 1.555 vs 1.025/1.028. No robust west fix. Reverse Y/B strict 1.629/1.431 mesh vs 1.219/1.296 at 40, 1.249/1.317 at 80. Even the crossing alternative for reverse B gets **worse** on mesh vs lane (20560→23648); W2 flags no cheap disjoint bypass. Mesh spacing and the detour mask can miss narrow openings; neither model proves access.
* Decision evidence vs lane: **slowEast** strict Y/B cost 22157/22256→18396/18780 mesh; 18759/19307→16071/16952 at 40; 18791/19304→16370/17186 at 80. At 40, same best crossing near X 3720, but strict alternates cross at 1880/2080 rather than 720/520 (crossing-only: 2880 for both). That's the reason to test a gap, not the near-identical fastest arrivals. Check access and line of sight through the eastern break first; if the alternate is no better than lane in practice there is no reason to replace it.

## Handover and interaction

Saddles plain, 40 grid at 2200. Each row is one separate loss, original owner/other; compare starting **from exits still owned**, not a unit teleported from the lost claim. Last column is the price for the new owner to threaten the remaining home. No simultaneous allocation or capture duration.

| Lost | Opening | After | Restore via different launch & path | Trade west / east | Threat |
|---|---|---|---:|---|---:|
| A | 5657/11063 | 9503/5657 | 10663 | 15103 / 11214 | 11454 |
| B | 5923/11454 | 9542/5923 | 10271 | 11223 / 15062 | 11063 |
| X | 5832/11223 | 9363/5832 | 10503 | 15175 / 11454 | 11214 |
| Y | 6093/11214 | 9782/6093 | 10511 | 11063 / 15302 | 11223 |

All four transfers invert the relief lead in plain. X mesh 6493/10889→9448/6493, 80 grid 5872/11229→9363/5872. Direction holds at centre, 1800 and 2600 too. Same on lane: this agreement comes from a less sparse model, **not** wood removal. X at 40: restoring costs 11673/9816/9363/8927 across centre/1800/2200/2600; best trade 13751/11881/11454/11012. Mesh 2600 instead costs 9042 to restore, already flipping a 9000 conclusion. At 2200 in all three views and all four losses, 7000/9000 from entrances give neither order, 12000 gives both. Restore is cheaper but the opponent can reinforce there earlier. Opposite-wing trade is cheaper than same-wing trade, not necessarily cheaper than the opponent's follow-up: on losing X at 40, trading to B costs 240 more than the new threat to Y. Under sealed/reverse, transfer cannot change entrances; at 40 restoration fits 12000, no trade does.

**Separate reserve test**, identical one movable reserve per seat. West/east S g22/g62 at (−5200 or 4640,−5480), N g26/g66 at the same X,+5480. Assume other home stays held. Per [W12 count counterfactual](bourlon.md#choice-and-timing-sensitivity), holding two originals already qualifies; after one loss, restore or hold one and gain one, inaction fails; after both lost a trade alone fails. These are conditional reach tests, not predictions of enemy behaviour or the ordinary result.

Eight responses in order `S west loses A,B; S east loses A,B; N west loses X,Y; N east loses X,Y`. `r` only restore, `t` only trade, `b` both, `n` neither. Plain saddles **7000 / 9000**; 12000 always `bbbbbbbb` here.

| Contact | Mesh | 40 | 80 |
|---|---|---|---|
| Centre | rnnrrnnr / rntbrnnr | rnnrrnnr / bttbbttb | rnnrrnnr / rntbbttb |
| 1800 | rntbrnnr / bbbbbtbb | rntbbtnr / bbtbbtbb | rntbbtnr / bbtbbtbb |
| 2200 | bttbrntb / bbbbbtbb | bttbbttb / bbbbbbbb | bttbbttb / bbbbbbbb |
| 2600 | bttbbttb / bbbbbbbb | bttbbttb / bbbbbbbb | bttbbttb / bbbbbbbb |

At 2200 the N west reserve can trade at A for 7251 mesh vs 6525 both grids, restore Y for 9119 vs 8692/8682. At 2600 some starting probes already touch local discs. Sealed 2200 at 7000: `rntbrntb` mesh vs `rntbbttb` grids; reverse `btnrrnnr` vs `bttbbttb`. At 9000 sealed `rrbbbtbb`, reverse `bbbbbtbb` on mesh vs all both on grids; 12000 all both. **No stable conditional split.** No evidence that any one allowance matches the actual hold check. Do not retime it.

## Withheld and first rejection checks

After `88668a5` only saddles got the withheld case: remove e1 and e4 together, village +640 **total**, commands ±1840, trees ×2. Initial `hold` stopped at grid-start guard (1.21 s). **g26 is inside the enlarged village exclusion**. Kept this failure, no relocation: `held` records unavailable in all 12 views, six rather than eight reserve choices. No other start waiver; original comparison replay identical. The eight retained map exits all still reach every goal. This is not a second independent holdout. At 2200 the A:X relief ratio drops to .578 mesh, .646/.644 grids. X opening relief→recovery 9736→11233 mesh, 8758→10700 at 40, 8782→10749 at 80; mesh exchange 11157 now beats restoration, grids 11454/11461 do not. Grids place opening X relief near 7000 at 2600, mesh still 9336.

No forced crossing, but material **dominance** warning. W2 for N→A marks the NW approach dominant at opening and after B or Y transfer (e.g. omit `p-11_6` at opening: 11073→16656); crossing-only bypass 11986 still shares 5125. At 40/80 strict cost 16235/16275. Worst strict opening multiple held 1.678 mesh, 1.468/1.470 grids. X crossing-only mesh even reaches ~1.37 at centre/1800. Of 424 saddles W2 seat results, these three dominant and reverse B comprise all non-viable-bypass labels. Lane and rides each 384 viable by W2 alone. Do not trade a stronger real village choke for the simulated eastern gain.

**Lead gates:** [import card](../designs/bourlon2.md#import-card--for-lead-not-a-game-install). Decoded source checks only: 683×838 RGB height, colour and guide; 1024² RGBA preview. Height grey 150…209, max forward gradient .154, entirely dry. W12 height/ground hashes unchanged. All pairs of 26 design locations checked; control separation ≥5520 along at least one axis, including A–X 5600 and B–Y 5520. Confirm no dual progress at actual interaction spacing. Command radius 1600, claims 800, exit sweep 400; N to e4 ~2271 vs 2000, **boxes overlap by 60 along X**, nominal linked band margin as little as 425. Validate spawn bands, connected territory, start assignment, actual footprints, ownership and four handles in both directions. No overlap of painted road strokes with intended yards or stands and all five clear rectangles preserved in source masks, not necessarily after brush strokes.

Reject on failed registration, paths, dominant NW access in ordinary play, actual obstruction at e4, missing lateral transfers, bad dispatch, or one position covering all choices. Compare sparse and actual stands vs lane, including exits before/after loss, legal widths, interaction, contact positions, cover, visibility, UI and terrain survey per [W2](../designs/map-analysis.md). Then full analyser, held-out timing calibration and paired seeded simulator trials both AI seats under matched forces/pressure including doing nothing, restore, trade, and short private lead smoke per BRIEF:137–150. Measure error, outcome, decision diversity and early resolution; require different sensible answers to pressure before considering D2. **None of those live or calibrated results exist here.**

## Reproduction

`R=/home/tali/Tali/AI/GreatWar/twwf-wt-W14/tools/maps/bourlon2/.private` (real 0700 ignored; **not** `work`). Kit `R/field/`. Python 3.14.4, NumPy 2.3.5, Pillow 12.1.1, g++ 15.2.0 C++17 `-O3`; no installs. Seeds 19171123 (W12 ground) and 19171124 (preview), deterministic searches; no battle samples. From repository root on fresh checkout confirm `git check-ignore tools/maps/bourlon2/.private/probe`, create `mkdir -m 700 tools/maps/bourlon2/.private` once; no links, new tags only. Use a fresh ticket per job (short foreground wait, await admission if queued); rows below give `MODULE ARGS`:

```sh
H=/home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs
/usr/bin/node "$H" wait 'Bourlon W14 one job'
/usr/bin/node "$H" claim TICKET -- nice -n 15 taskset -c 0 prlimit --as=1073741824 -- env OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 TMPDIR="$PWD/tools/maps/bourlon2/.private" /usr/bin/time -f '%e s %M KiB' python3 -B -m tools.maps.bourlon2.MODULE ARGS
```

| MODULE ARGS | Wall s / peak KiB (one process each; excludes queue) | Coverage |
|---|---|---|
| `control control` | 3.15 / 96940 | W12 9 challenges, interaction + two grids; no compiler, used default TMPDIR |
| `screen compare` | 54.75 / 93512 | 3 fields × 12 cases × 3 models, extra radii plain/sealed/reverse; 189 rows, 576 W2 reports |
| `screen held saddles` | 3.81 / 93944 | 12 rows, 20 W2 reports |
| `independent audit` | 33.21 / 93792 | 37 cases × 3 models, 1788 pairs incl. transfers |
| `test_field regression` | 4.57 / 93988 | 5 fixtures: role/assignment, bad layouts, corner isolation, pad-safe paths, choices and missing staging |
| `build field` and `build repeat` | .31 / 139812 and .34 / 139488 | two clean source builds |
| `screen replay` | 50.67 / 93788 | after unavailable-probe handling |

Within claimed jobs `diff -qr` identical for field/repeat and compare/replay. `sha256sum --quiet -c SHA256SUMS` in each evidence directory. SHA-256 of lists and field contents:

```text
3bce41ff316adcc7d8c1e78a7310ac38b9c512b91302e24a3eb129653b24fb68  control/SHA256SUMS
0db4da1313a9e424291fbb4bfde209f6a5076b4611f4c31c8c0bfe58eedbaba8  compare/SHA256SUMS
bc85328aa5f067791166d693ecfd3caf5546a432e9b51f3e35f8de896ea86536  held/SHA256SUMS
54e8c9f5ffae09e4cb4c17f9c6a74efe2a3118e71f35a618ce27ddfd372e8e33  audit/SHA256SUMS
2d658b7d3159c5d10658263df0710a8eef58ee7ef7434992aeb5fea6906af627  field/SHA256SUMS
7f5047969d733507238ce9040c5c77487133b605357114a4f9008926778d5661  V2_BOURLON_01.tga
0767b447aefd2e8f4037a30ef98a15dab3497f577f4e8601502cc6870fd33f7c  V2_BOURLON_01_ground.tga
edcecc7859066eab116a5326d87e45bf1c87d20ee4c093ac2fb4a1bc39647bc5  V2_BOURLON_01_guide.tga
3e8cd483c95b817920957a8688b7323e6ae77873de8fb04ddc5951a0aae8bfa7  V2_BOURLON_01_height.png
3385b8cbfdd5c72dec067b935a9d94a1fa9b00aabfef7a56c0ce86fb52040ccd  manifest.json
```
