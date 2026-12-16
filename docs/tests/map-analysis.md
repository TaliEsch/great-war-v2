# Map screen · evidence, 2026-12-15

W2 · [method, schema and import checklist](../designs/map-analysis.md) · [SM03 provenance and geography](../research/woodland-terrain.md). Python 3.14.4, Linux, no third-party packages. Private local build per [03](../03-code-study.md#evidence-boundary-and-navigation) (Steam 2109370, 17044257). No game/editor launch, profile use, copied gameplay tests, or balance changes. **0 real path traces, 0 AI trials here**; no calibration or balance claim.

## Replay

Run from root in a project heavy-job slot (`wait` with short timeout; then `claim TICKET -- bash -eu -c '…'` with the payload below). `tools/maps/work/` is ignored; `game` below is a private independent read-only copy containing `ModTools/src`, `SampleMods/SkirmishTestMap`, `TerrainEditorData/ModSampleFiles` and `Data/{MAPS,CONFIG}.MEG` (955 files; CONFIG not required). Omit `--game …` for standalone controls. No private data in the tests.

```sh
mkdir -p tools/maps/work
export TMPDIR="$PWD/tools/maps/work"
python3 -m unittest discover -s tools/maps
python3 tools/maps/measure.py --game tools/maps/work/game
```

`measure.py` times five fresh sequential CLI processes per case with `perf_counter_ns`, from before launch to captured JSON bytes and process exit, checks status, parses outside timing, 10 s timeout. No disk cache flush. 35 CLI runs, not 35 independent maps. W2 run at `b7c2e1f` code state (wall ms, three decimals; workload and machine dependent):

| Input | Median | Min–max | Returned |
|---|---:|---:|---|
| fork (7 nodes, 8 edges) | 31.285 | 30.733–32.433 | screened, synthetic |
| detour (same, one cost changed) | 31.482 | 30.291–33.656 | review |
| 512-node chain, 511 edges, goal index 256 | 88.723 | 87.655–96.913 | review |
| SkirmishTestMap, 2 SOBs | 93.450 | 92.347–95.027 | incomplete |
| tutorial Phase01, 2 SOBs | 102.260 | 96.952–103.192 | incomplete |
| tutorial Phase02, 2 SOBs | 102.438 | 100.795–106.215 | incomplete |
| SM03 inventory, private subset | 40.701 | 39.418–41.342 | incomplete |

The two-object-file runs time parsing and inventory, **not** unseen movement. The chain stresses repeated single deletions. Individual payloads to regenerate JSON (inventory returns 3):

```sh
G=tools/maps/work/game
T="$G/TerrainEditorData/ModSampleFiles/MyNewMap_01_00"
python3 tools/maps/mapgate.py graph tools/maps/fixtures/fork.json
python3 tools/maps/mapgate.py sob "$G"/SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects/*.sob
python3 tools/maps/mapgate.py sob "$T"/Phase01Mod_Data/Art/Maps/ServerObjects/*.sob
python3 tools/maps/mapgate.py sob "$T"/Phase02Mod_Data/Art/Maps/ServerObjects/*.sob
python3 tools/maps/mapgate.py woods "$G"
```

## Decision controls

18 `unittest` cases, 0.031 s runner time, in `tools/maps/test_mapgate.py`. `test_against_exhaustive_simple_paths` enumerates simple paths on 100 seeded seven-node draws (seed 1918), checking minimum, disjoint alternative, individual internal cuts and expensive node deletions against a non-Dijkstra oracle. Other cases include edge cuts, malformed inputs, hash/ID and grid checks on generated XML, corrupt name-table lengths, CLI/W1 no overwrite, unknown vs false, point masks, swap and paired goals. The original XML miniature exercises the surveyed code path only, not a real survey.

* Fork: both nearest costs 10, symmetry 1.0. Best by ID and independent bypass both cost 10. Best climbs 2, descends 1, mean height 1.25, cover 0.25, own/opposing visibility 1/0.75, game coverage 0.5/0.75. Bypass climbs 1, descends 0, mean height 0.25, cover 0.5, visibility 0.5/0.25, coverage 0.5/0.25. The low path has more cover but sacrifices own visibility. Turn on Allied visibility at `a2` only: now its bypass dominates this profile, **same costs**, warning. W1 alone would miss that change.
* Change `west–a2` cost 5 → 8.5 → 9. Allied alternative 10 → 13.5 (inclusive) → 14 (over threshold); Central alternative stays 10. Both shortest costs still 10. Expensive replacements on `a1` and both incident path edges, no absolute cut. Delete `west–a2`: forced via `a1`. In a separate crossing case two cheap paths each replace only part of the chosen spine; no fully disjoint path but no compulsory internal node/edge either.
* Instead make `west–a1` cost 2: 7 vs 10, symmetry 0.7, signed difference −3 → +3 on seat and mask swap. Add A and X at mirrored branches to the original fork: same-goal mean 5/9, role-paired 1; matching changes interpretation, not travel. Remove all links to B: isolated, both unreachable on the declared complete graph, W1 nulls. With partial scope these become unknown and projection is refused. A disconnected secondary exit warns even if another reaches the goal.

## Real editor evidence

Private root `G` above. Follow `SampleMods/SkirmishTestMap/Data/XML/PUB_20x25_MAP_01_00_Instances.xml:10–18,44–82`: both variant definitions reuse the same art/terrain; SHARED dictates passability, not CTRL despite its own CPD/GPD. In `Data/Art/Maps/ServerObjects/PUB_20x25_MAP_01_00_{ALLIED_CTRL,SHARED}.sob` (SHA-256 prefixes `a76dbe7524ef`, `e8fec514db4e`):

* Headers :7–24, SHARED :3652–3667: total 27,320 × 33,520; bounds ±12,440 by ±15,540; region frame 683 × 838 at 40. Bounds therefore not the whole raster, nor a proven walkable rectangle. CTRL :49/96,140/187 two command markers. :278/281/327/374/425 and +298-line steps: four nested captures and four parents. First parent XY exceeds child's by 75 on each axis; do **not** pick the first vector. SHARED :96/145/192 at 307-line intervals: ten magnets plus ten parents, five children each side of Y=0, no inferred allegiance. :3166–3621 six green markers named for forests. :3679–3832 region names include third captures and water despite only four capture objects. No automatic third goal or terrain costs.
* Geometric check only: use nominal A↔X, B↔Y per [manual](https://hosting.zaonce.net/thegreatwar/modding/TGW-MAP_Editor.pdf) pp. 38, 63–64. For each pair of nested capture XY vectors `p,q`, residual from a 180° rotation about frame centre = `norm(p+q)`. A/X **10,085.58**, B/Y **511.64** game units. Z differences about 0.01 and 0.00 respectively. Thus not a simple rotated copy, even though the XML calls the map even. This is **not** movement symmetry or evidence of an unfair seat. No connections inferred.
* `T/Phase{01,02}Mod_Data/Art/Maps/ServerObjects/MyNewMap_01_00_*.sob`: 10 CTRL records each, 20 vs 31 SHARED records including parents (same 10 magnets); PUB 10 + 26. Counts include both spawner and payload, not companies. `T/Color_*.tga` are drawing guides (manual pp. 60, 69, 72), not measured layers. `T/Phase02_Height_Map_00.png` is a real teaching input (pp. 89–91: −570 to 540). With FFmpeg 8.0.1 `ffmpeg -loglevel error -i "$T/Phase02_Height_Map_00.png" -pix_fmt rgb24 -f rawvideo -` to private bytes, size 683 × 838 × 3; equal channels, grayscale spans 0–255. Registration sanity check: `i=floor(x/40+683/2), j=floor(y/40+838/2)` at Phase02 capture markers and both flips of each axis, linear gray interpolation gives about −4 vs object Z=0 in **all** orientations. Flat samples do not identify axes or prove terrain heights. Not substituted into the gate. FFmpeg was exploratory only.

All three inventories report `movement`, `spawn_assignments`, `objective_assignments`, `height`, `cover`, `visible`, `artillery` missing. Logical files exist but their binary movement layout is not described in the manual. No route count, reachability, W1 map projection or gametime inferred. SM03 specifically also lacks a verified frame and loose objects; [source audit](../research/woodland-terrain.md). Untracked local evidence `tools/maps/work/{pub,ctrl,woods}.json` can be regenerated with the commands above. Not dependencies.

## Outstanding balance work

No ground truth: error unmeasured, not zero. Lead should use the [survey checklist](../designs/map-analysis.md#reproducible-survey-route-lead-private-only) on exactly the selected stock and V2 packages. Record observed legal arrival vs predicted reachability on both seats and held-out corridors, discrepancies of path length on comparable traces, then resurvey/refine. Verify equivalent cost semantics before W1. Run both seats, paired policies under low/high pressure with stock vs changed goal; check decision reversals, tradeoffs, casualty/Will drift and the model's calibration separately. Require a short isolated game smoke (correct field, bindings, objective, arrivals and no script errors). An unresolved lane, one-sided viable route, dominant routine, altered sight state or unverified phase is a reason to withhold sign-off, not to tune thresholds until green.

## 16 Dec · four-claim intake

[Design](../designs/map-analysis.md#16-dec--40--before-a-corridor-survey) · [tool](../../tools/maps/skirmish.py) · [private controls](../../tools/maps/test_skirmish.py). From root, under the heavy-job wrapper, `python3 -B -m unittest discover -s tools/maps` (18 existing and five new cases, including mutations) and `python3 -B tools/maps/skirmish.py work/game/SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects PUB_20x25_MAP_01_00`. For a new field use the corresponding private directory and stem. The latter reads two XML files; no bearer of a `screened` map-gate result. Exit 0 = matching role screen, 1 = review, 2 = outside contract. Even 0 requires GUI comparison and both live seats. No public game files in these tests; the five require the private samples.

* PUB pair (hash prefixes `a76dbe7524ef`, `e8fec514db4e`): two direct starts south 000 / north 001, four distinct script-named children (A/B negative, X/Y positive Y) and ten white magnets; no role discrepancies. A direct marker is not a command receipt. `ENEMYPLAYER` on **all four** claim parents matches the sample, not four German points. The sample also reuses `SPAWNER_000` across layers. Keep IDs file-local, use `anchor` in W2 only with the exact returned `files` hashes, bind by child name and XY and separately establish each movement offset. Never send the parent ID or position to Lua. Ten `Mnnn` names preserve editor suffixes; no link to W7's exit list order.
* Tutorial `T/Phase{01,02}Mod_Data/Art/Maps/ServerObjects MyNewMap_01_00` (same `T` as above): both have the same role set but five and seven review items. Both CTRLs retain `MyNewMap_05` TED and `_05_00` control names, empty allegiances on both direct markers and a region list on control. Phase02 also has stale `_04` TED and `_04_00` SHARED names. **Not** evidence of loader rejection. Don't rewrite a tutorial export to silence warnings. Check matching names, clean separation and actual paint after reopening a newly authored pair.
* In-memory negatives: wrong suffix, duplicate, centreline, facing, allegiance (including layer header), destination magnet, misspelt home, changed extent; on each layer a disabled parent, delayed activation, reduced child chance. Shifting a white child inward alone triggers manual p.69 reserve-band review, moving only its green flag doesn't move the anchor. Check **both** positions in editor. Narrow comparisons with current exports, including literal settings, not a general validator. No binary/raster parsing. A matching result cannot attest the TED, sidecars, grid snap, overlapping regions, membership, which flanks switch, timing, visibility, AI reach or player supply. Preserve [the startup gates](lead.md#16-dec--0014-gmt--new-skirmish-starts).

## 16 Dec · 00:23 GMT · start alignment

[Question](../designs/map-analysis.md#16-dec--41--start-alignment-before-deployment) · [read-only comparison](../../tools/maps/start_alignment.py). From root, scheduled `python3 -B tools/maps/start_alignment.py --bellicourt work/review/wave3.6qAwMzuX/bellicourt/Data/Art/Maps/ServerObjects` (omit optional path outside lead checkout). Uses [two stock phases](douaumont-fit.md) from Basic rows as a **hypothesis**, not an HQ snap rule. Check both dimensions of each phase jointly; for the nearest two lattice points, on each axis take floor, ceiling and one step beyond each. More distant candidates already have at least two closer choices with the other coordinate unchanged. Exact and half-period tie controls. All numbers world units; projections ignore terrain and occupancy.

* [Editor manual](https://hosting.zaonce.net/thegreatwar/modding/TGW-MAP_Editor.pdf) pp.59–62, read the actual screenshots: 000 (−8617,−9977), 001 (**−1417**,11623), both 45.01°, both 4.24 from predicted centres. Tutorial Phase01 **and** Phase02 controls at 1241/1332: 000 matches; 001 **−1471**,11623 (54 apart; nearest centre −1420,11620, gap 51.09). Not a reason to alter any sample, or an acceptance tolerance. PUB differs from both, gaps 11.80/26.87. Separate wider historical Vimy start files at 49/52 and 236/239: marker and child agree in XY, deviations 9 and 0, but angle 45.010986 for each marker and **90.022003** each child. The discrepancies do not demonstrate auto-correction.
* `ModTools/src/xml/Objects/Prototype_Test/Trench_HQ_Triangle.xml`:1194–99,1314–29,3101–06,3189–3204 both default HQs double size, fixed default 90°, two connector records like Basic. Project at 90°, not marker facing. In the official skirmish example, using actual markers vs hypothetical nearest centres, integer vs literal projected ends (51 south / 65 north Basic or Communication rows; player and AI tables identical per side), **no close match**: nearest endpoint gaps across these alternatives at least 1635 south and 892 north. Not an error verdict. Other types, unseen start assets and native corrections not tested. A stock template can't serve as a positive control for the ability to attach an adjacent segment manually.
* W7 Waist **hold both starts for verification**. S (−4240,−11360) → nearest (−3820,−11580) distance **474.13**, next 583.10. N (4240,11360) → (4340,11620) **278.57**, next 660.30. W7 Home seam, reserve edge (p.69 approximate 1043 band), nearest same-side planned exit from centre, nearest exit from either projected end: S original 1760/3137/4377/3586, hypothesis 1980/2917/4321/3501; N original 1760/3137/4240/3462, hypothesis 2020/2877/4021/3221. These are offsets, **not** passability, connection or clear footprint. No change to W7 or W9. W7 graph begins at exit proxies, not commands. W12 control and actual W5 markers match predicted centres exactly, other nearest 932.95; retain the same checks there.
* First require overlay on a disposable duplicate, both sides, before and after reopen. Preserve the exported predecessor. Record exact marker, actual child or generated command, terrain, footprint and observed attachment to either side separately. Don't move a marker to force a number, assume a terrain pass or transfer a prior movement survey. Re-evaluate all edited sites and layout costs before deployment. No real launch or field approval.
