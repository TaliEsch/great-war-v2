# Bourlon · W12 offline evidence · 15 December 2026

> **Historical W12 (15 Dec) offline evidence.** Pre-W33 tool paths mentioned below (`tools/bourlon*`, `tools/relief_alt`, `tools/landscape`) were consolidated under [tools/maps/](../../tools/maps/README.md); treat as historical evidence, not a runnable CLI guide.

**Decision: keep only for an editor enquiry.** There are independent approaches and conditional responses in the sketch, but which responses fit the same allowance changes with interaction assumptions. No official movement survey, AI, calibration, editor or game runs. No change to D2, balance numbers or mod registration. [Precommit, freezes, import and assignment](../designs/bourlon.md) · [research](../research/bourlon.md).

## Repeat

Root `R=/home/tali/Tali/AI/GreatWar/twwf-wt-W12/tools/bourlon/.private` (real 0700 ignored, **not** `work`). `R/field/` is the handoff. From a fresh checkout on Linux with Python 3.14.4, NumPy 2.3.5 and Pillow 12.1.1; no game files. Confirm `git check-ignore tools/bourlon/.private/probe`, make that directory once with `mkdir -m 700 tools/bourlon/.private` if absent; never use a link or overwrite tags. From repo root, for **each** command row below obtain a separate ticket (short foreground timeout on wait; await admission if queued), then substitute that row for `ARGS`:

```sh
H=/home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs
/usr/bin/node "$H" wait 'Bourlon one job'
/usr/bin/node "$H" claim TICKET -- nice -n 15 taskset -c 0 env OPENBLAS_NUM_THREADS=1 /usr/bin/time -f '%e s' python3 -B ARGS
```

| ARGS | Measured wall, queue excluded | Coverage |
|---|---:|---|
| `-m tools.bourlon.test_field` | 0.30 s | 7 tests: registration, illegal role/grid/band/offset/overlap and spacing examples, blocked and wet, accepted and reversed assignment, 9 count states, segment/disc intersection, ordinary W2 controls |
| `-m tools.bourlon.build field` | 3.14 s | 33 matched + 9 lane challenges, 2 W2 views each, reserves, handover, raster and source checks |
| `-m tools.bourlon.build repeat` | 3.28 s | new process, byte comparison `diff -qr` identical |
| `tools/maps/mapgate.py graph tools/bourlon/.private/field/screen/lane-plain.json` | 0.04 s | CLI stdout `R/w2.json`, exit **3** incomplete as required |
| `-m tools.bourlon.contact contact` | 1.93 s | separate diagnostic after freeze, two resolutions × four disc searches |

n=1 process each, one nice +15 CPU. `cd "$R/field" && sha256sum --quiet -c SHA256SUMS` covers **134** files incl. `manifest.json` with source digests, versions, full plan, coordinates, anchors and destinations. SHA-256:

```text
34f1087af56b6768998a9b48749c3b5abc6d1e1c392802e281f8496942c8a6f4  SHA256SUMS
ff786f9b9357a8bf9d7b28102e7ef618b32ea916c18ab958654b362ad26197c0  manifest.json
3e8cd483c95b817920957a8688b7323e6ae77873de8fb04ddc5951a0aae8bfa7  V2_BOURLON_00_height.png
0767b447aefd2e8f4037a30ef98a15dab3497f577f4e8601502cc6870fd33f7c  V2_BOURLON_00_ground.tga
4e840061644185e668b32c484f042d408008346bf480c258ce92cd14f3d0493a  V2_BOURLON_00_guide.tga
755ca7a7a37ed3e3a0eb3d68f0aa79715e401fca3cadb057c275185f6782270a  V2_BOURLON_00.tga
57851235099ed70b0df1a427ad07d083747b95b810eb6c7900ff3c7daf887068  screen/lane-plain.json
6799da10f756bd36f4a66687477f9221aca9c3a8e74ca94dc70db887fc088697  screen/results.json
f10af953e76a04de620de4a64e59691639f7a03e6244d1ad2e11e682c9c9d2b2  challenge/results.json
6c407b460deb6e7b81b218689cc3de2b23e46d75ece54af0aa3995ee3474c164  challenge/handover.json
1b4a39847c5cc8ff44a02fa0f205a42791222f2b00e9f32d1372a7dececacf57  ../contact/contact-40.json
d227b99f239cf5ccd7ea5433d1c2c523bfd4d079f0eb086b093a602ae7fc0c97  ../contact/contact-80.json
```

Three 683×838 RGB rasters (height PNG, ground and guide TGA), 1024² RGBA TGA preview. Every save decoded and compared. Dry range 150…209, max raw forward-difference gradient norm .154, not an editor steepness or fidelity result. No overlap between road strokes and proposed village/wood; clear rectangles checked around each bypass and the west gap. Ground only has fields, chalk roads, track and yards (`paint.py`, RNG seeds 19171123/24). Neither canopy nor markings go in height or ground. The small post-freeze road dogleg avoids a yard, has **no** effect on graphs. `R/study,hold` superseded v1 (`1d1dca4`); `R/wider,extra` provisional v2 freeze/holdout (`fe28f73`); use **field only** for inputs. Separate `contact` controls don't change the bundle.

## Model and comparisons

`screen.py` constructs v1 `partial` graphs in design units; `screen/NAME.json` input, `-w2.json` literal, `-roles.json` pairs A↔X west, B↔Y east (compare same-flank relief vs relief and attack vs attack). For each, `results.json` has `costs` in ABXY order, `attacks` (witness and disjoint multiple), `single`, `moves`, `transfer` and `response`; `challenge/` same format. Fixed relief, staging budget and geometry apart from named changes. 9×9 junction array with 64 cell hubs, four spokes, grid neighbours, discard unreferenced nodes. Costs undirected planar length to claim centres before the interaction test. Lane plain: **141 nodes / 368 edges**, five starts per seat e0–2/6–7 and e3–5/8–9; never the command, ring or road colour. No production or free redeployment.

**Mask provenance:** intended interior only. Rasterise the [design polygons and rectangles](../../maps/bourlon/field.json) at 40 per cell using Pillow, nearest samples every ≤20 per segment. Hypothetical hard town and unremoved `plug` patches dilated by 6 samples (240, square); `porous` removes plug blocking only. Discard a whole link on blocked sample or on named 400-deep cross-cut at Y=0 (west up to −3960, crest −3960…3760, east beyond). Multiply length by `1+(factor−1)×fraction of samples in stand` with factor 1 ordinary, 2 costly or 3 dense porous. Base has both plugs, lane removes west, shoulder removes east. No speed implied by trees, paint, height, territory or region settings. No other obstruction in the ordinary comparison; goals may be transit. Exits proposed, not active spawns. Not all shortcuts or formation widths represented. `sources` + `notes` describe conjecture; `provenance` supplies geometry and height only. Actual movement/source, calibrated scale, full survey, cover, both seat visibility and game UI coverage and respective provenance missing, not zero. No W1 export.

Nearest costs rounded, four **attacks** S→X/Y and N→A/B; last column W2 mean min/max (literal / roles). In all ordinary layouts nearest **relief** S→A/B 7820/8097, N→X/Y 11262/8262. All 42 states retain paths from every enabled start and both seats still reach all surviving goals under each single node removal. That is not safety against combinations or evidence of gameplay parity.

| Layout / state | S→X | S→Y | N→A | N→B | ratios |
|---|---:|---:|---:|---:|---|
| all plain, costly, porous, dense or crest cut | 13392 | 13554 | 13347 | 13770 | .656 / .914 |
| all starts 520 inward | 13067 | 13223 | 13391 | 13439 | .641 / .908 |
| all fixed ends only | 17022 | 17005 | 16862 | 17245 | .674 / .986 |
| base west | 20075 | 13554 | 21601 | 13770 | .530 / .897 |
| lane west | 15684 | 13554 | 18035 | 13770 | .587 / .882 |
| shoulder west | 20075 | 13554 | 20614 | 13770 | .534 / .908 |
| base, lane east | 13392 | 19562 | 13347 | 21041 | .559 / .900 |
| shoulder east | 13392 | 15310 | 13347 | 15475 | .622 / .915 |
| base, shoulder slowWest | 23135 | 13554 | 23928 | 13770 | .503 / .906 |
| lane slowWest | 16650 | 13554 | 19710 | 13770 | .568 / .876 |
| base, lane slowEast | 13392 | 22602 | 13347 | 23234 | .535 / .911 |
| shoulder slowEast | 13392 | 15803 | 13347 | 15968 | .614 / .915 |
| lane held (no sides + crest cut ×2) | 17022 | 17005 | 16862 | 17245 | .674 / .986 |
| lane **sealed** (no sides + west cut, porous ×3) | 20029 | 17005 | 21031 | 17245 | .615 / .976 |

* Plain: no universal approach. Best attacks respectively use e6 west, e7 east, e8 west, e9 east. S and N share g14 west, h74 east, not the centre. Attack bypass multiples 1.125/1.010/1.263/1.123, no forced intermediate. Neither side needs the crest for a shortest attack; **not** a sight test. Both slightly prefer west. S's margin falls from 162 to just 11 or 1 with opposite ±280 XY hub perturbations (`challenge/lane-±280-None`); even reverses by 17 with fixed ends. No meaningful ranking at that resolution. Largest ordinary single-node penalties +46% S (e6→A loss), +42% N (e9→Y loss). Removing centre approaches has no impact on the four nearest attacks; the village does not protect X cheaply from both entrances: e3→X 11262 versus e8→X 13469.
* Literal plain A/B/X/Y ratios .586/.588/.841/.610; only X avoids .8 warning. Even role pairing flags A:X relief (.694). Ordinary attacks all below 2× relief; that's still a substantial home lead. In lane west or slowWest, A exceeds 2×, and east or slowEast **both** B and Y exceed 2×, a safe-home risk. No reason to treat cheap defence as automatically good. Moving all staging points inward leaves relief 7495/7766 and 10799/7931; test actual inboard positions rather than accepting the implied race. With no side starts, extra HQ exclusion squares ±1840 around both commands leave nearest costs as fixed ends; not a clearance proof.
* Lane reduces western closure penalty vs both other layouts with no ordinary benefit. Worst slow-cut attack 23234 vs 23928 in both others. Shoulder is much better against eastern cuts but loses cheap independent Y/B detours there (1.430/1.432). Lane slowWest X bypass 1.390; shift hubs −280/+280 along X and oppositely Y and that changes to 1.437/1.319. SlowWest S→X 16090–17492 and N→A 19385–20115 on displaced meshes; slowEast S→Y up to 23776. **Sealed after freeze** both western bypass ratios 1.459/1.398; both seats favour east despite high role symmetry. Not a clear winner. No post-holdout retuning.

## Choice and timing sensitivity

[Current D2:3–31](../../mod/Data/luaversions/current/lua/MapScripts/V2_CAMBRAI.lua) inspects at 180 game seconds; [V2_Field:67–90](../../mod/Data/luaversions/current/lua/MapScripts/V2_Field.lua) classifies live owners. Synthetic truth table for exactly 2:2: (original held, opposing held) succeeds only at (2,0/1/2) or (1,1/2); (0,2) fails. No banking. Unopposed holding succeeds trivially. This does not prove the ordinary result or an incentive to risk moving; no bonus for losing deliberately.

One reserve per seat at X −5200 or 4640, Y −5480 S / +5480 N. Suppose **one** home already lost and other stays held. Compare restoration with nearest exchange under the **same** allowance; also measure direct A↔B and X↔Y transfer. Doing nothing after a loss fails the count. Independent orders, no contact time, simultaneous opposition, cost of abandoning the other home, congestion, income, damage or conversion to 180 s. Plain centre distances:

| reserve | restore west | restore east | trade west | trade east |
|---|---:|---:|---:|---:|
| S west | 2760 | 10929 | 8360 | 14884 |
| S east | 10983 | 2600 | 15140 | 8120 |
| N west | 2600 | 12447 | 8200 | 16517 |
| N east | 10872 | 2840 | 14916 | 8360 |

Direct transfers 9843/9847 become 12148/12219 under costly trees even though nearest attacks do not change. At 7000 only local relief works (opposite loss: neither); at 9000 both responses fit for local loss, **only exchange** for opposite loss (four of eight cases each). At 12000 either fits except N west→lost Y (trade only). Under sealed at 9000 western reserves can only restore nearby, cannot answer opposite loss; eastern reserves can trade across the line instead of restoring west. A single cut can make one staging decision predictable. No claim that these budgets are achievable.

## Interaction and handover

[W6:15,28–30](fort-feasibility.md): 4400 square hover and 2200 tracking are not guaranteed interaction geometry. A–X 5600, B–Y 5520, no overlap even for 2600 half-extent squares. Smaller than public example opposing minimum 10216.67. Check dual progress with one company across each gap. `challenge/handover.json` treats radii 1800/2200/2600 as discs on plain mesh, stops on first edge intersection, excludes all four goal vertices as transit. For each original loss transfer exactly e6/7/8/9 respectively; five other starts on new owner's side unchanged. Order original owner / opponent; last column cheapest exchange by original side after loss.

| 2200 | opening | after handover | exchange |
|---|---|---|---:|
| A | 5620/11147 | 9222/5620 | 11354 |
| B | 5897/11570 | 9285/5897 | 11191 |
| X | 9062/11191 | 9062/11191 | 11570 |
| Y | 6062/11354 | 9525/6062 | 11147 |

Handover makes recovery relatively harder except X. At 9000, disc entry now allows **all** S orders and both from N east, but N west (g26) needs 14347 to trade at A and 13286 to restore Y. Its direct route through X vanished: g26 only links g16, g27 and X. Even 1800 or 2600 leaves that west problem (14747/13947 to A). At 2600 two starting reserves already touch a disc. Do not read those distances as observed legal positions.

Separate diagnostic declared at `ef41119`, `contact.py`: same ordinary buffered town/plug, exclude four **closed** 800 half-pad squares; no goal transit. Eight-neighbour 40 and 80 grids, nearest origin (lower coordinate on ties), no corner cutting, from every legal cell in each 2200 disc. No fine control added to selection. At 40, X opening **5832/11223**, after switch **9363/5832** (80: 5872/11229 → 9363/5872); N west to A **6525** at both resolutions. The supposed village pocket and ineffective X handover are likely mesh artefacts. All four opening relief costs at 40 are 5657–6093 versus attacks 11063–11454; lost-point recovery now 9363–9782. At **both** resolutions all eight situations admit both responses at 9000, and the conditional split appears at **7000** instead. The fine check does not rescue the fixed test. Timing, static hold and loss cascades matter more than apparent role symmetry. Keep ordinary field investigable; do **not** promote this as a tested D2 choice.

## Falsifiers for lead

First reject before battle if the preview, faction location, command attachment, deployable territory, marker ownership/count or template selection is wrong. After setup reject dual-claim tracking, free early resolution, blocked e4 or other exit, lost side icons not matching eligibility, stalled handover/recapture, unopposed automatic holds, or central visibility erasing every bypass. Measure actual commands, seams, spawn and first legal interior points before and after every loss, legal interaction widths, widths past occupied markers (especially X), ground costs in both directions, sight/cover and game UI masks per [W2:64–69](../designs/map-analysis.md). Repeat with/without actual stands, sparse layout and both seats. Require full W2 inventory/survey and calibrated held-out timings before policies. Then compare matched ordinary and D2 hold/restore/exchange histories under equal rosters and varying pressure in calibrated paired simulator runs, check AI from both sides, record frequencies, error, early ends and short isolated lead smoke per BRIEF. Retire if one answer dominates, success requires an opponent doing nothing, or no credible response window survives. None done here.
