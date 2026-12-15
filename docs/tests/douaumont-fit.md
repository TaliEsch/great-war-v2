# Douaumont F1a · how close can the position be?

15 December 2026 · [Approved design](../designs/douaumont.md) · [History](../research/forts.md) · [Stock evidence](fort-feasibility.md)

**Sensitive.** At the nominal sizes the near-fort position clears the assumed control area by **442.73 local units**. At the largest sizes it intrudes by **360**. This is a reason to measure, not a reason to shrink a stock claim. Keep the existing French Forts unchanged. No map registered, no verdict on legal placement or tactical value.

## Paper fit

V (Village), T (Fort), R (shoulder) and F (near fort) project to pixels (257,356), (425,482), (425,361), (511,459). Village is northwest of the fort. Both alternative squares lie wholly east, even with half-side 1,200. R and F centres lie **4,840.00** and **3,560.90** from T respectively, a difference of **1,279.10**. They never coexist. These are sketch distances, not paths or metres.

The physical minimum takes the lesser of eight axis margins, one claim gap and four square-to-claim clearances. Values displayed to two decimals where needed; decisions taken before rounding. Positive required. The failures column includes the separate orientation, east and contrast checks.

| Radius | Half-side | Gap | Least edge | R–V | R–T | F–V | F–T | Minimum | Failures |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1800 | 400 | 4800 | 4160 | 4520 | 2640 | 8644.90 | 1284.15 | 1284.15 | — |
| 1800 | 800 | 4800 | 3760 | 4120 | 2240 | 8131.36 | 842.73 | 842.73 | — |
| 1800 | 1200 | 4800 | 3360 | 3720 | 1840 | 7623.80 | 440 | 440 | — |
| 2200 | 400 | 4000 | 4160 | 4120 | 2240 | 8244.90 | 884.15 | 884.15 | — |
| 2200 | 800 | 4000 | 3760 | 3720 | 1840 | 7731.36 | 442.73 | 442.73 | — |
| 2200 | 1200 | 4000 | 3360 | 3320 | 1440 | 7223.80 | 40 | 40 | — |
| 2600 | 400 | 3200 | 4160 | 3720 | 1840 | 7844.90 | 484.15 | 484.15 | — |
| 2600 | 800 | 3200 | 3760 | 3320 | 1440 | 7331.36 | 42.73 | 42.73 | — |
| 2600 | 1200 | 3200 | 3360 | 2920 | 1040 | 6823.80 | -360 | -360 | F–T only |

Independent check: the fort-to-F offset is (3,440, 920). At half-side 1,200 the perpendicular falls within the square, leaving 2,240 horizontally. Only radius 2,600 conflicts. At half-side 800 the horizontal gap alone exceeds every radius tested. All other physical margins remain positive even at maximum sizes. The nominal gap is 4,000; F–T is `hypot(2640,120)−2200`. Eight fits in nine probes **isn't an estimated success probability**. The tracking distance in the shipped XML is not a measured capture boundary.

### Reproduce

Use the [scheduler and preflight](../designs/douaumont.md#target-files-and-order) for every run. 17044257 private export. Timed serial batch on CPU 0, nice 15, CPython 3.14.4 `-B`, LuaJIT 2.1.1761786044, `time.monotonic()` around each child including startup, not queue time. Private outputs `work/f1/tmp8hspxb_1/`. Calculation 0.0130 s:

```python
from itertools import product
from math import dist, hypot
V,T,R,F=(-3360,2520),(3360,-2520),(3360,2320),(6800,-1600)
pts=V,T,R,F
assert [(341+x/40,419-y/40) for x,y in pts]==[(257,356),(425,482),(425,361),(511,459)]
assert V[0]<T[0] and V[1]>T[1] and dist(V,T)==8400 and dist(R,T)>dist(F,T)
print('R F delta',dist(R,T),dist(F,T),dist(R,T)-dist(F,T))
rows={}
for r,h in product((1800,2200,2600),(400,800,1200)):
    assert min(R[0],F[0])>h and all(v%40==0 for p in pts for v in (*p,r,h))
    edges=[b-abs(v)-s for p,s in zip(pts,(r,r,h,h)) for b,v in zip((11360,14460),p)]
    gap=dist(V,T)-2*r
    margins=[hypot(*(max(abs(x-y)-h,0) for x,y in zip(site,claim)))-r
             for site,claim in product((R,F),(V,T))]
    all13=edges+[gap]+margins
    assert len(all13)==13 and min(all13[:-1])>0
    assert all(old>=min(all13) for (a,b),old in rows.items() if a<=r and b<=h)
    rows[r,h]=min(all13)
    print(r,h,gap,min(edges),*margins,min(all13))
assert len(rows)==9 and rows[2200,800]==hypot(2640,120)-2200
assert [(k,v) for k,v in rows.items() if v<=0]==[((2600,1200),-360)]
```

## Does the existing game represent the distinction?

**Lua smoke, not a game run** · `python3 -B tools/lua/check.py --d4 stock` 2.1065 s including the other scenarios. [Fixture](../../tools/lua/fort.lua) called from `tools/lua/replay.lua`. Run the private export's `lua/lua/MapScripts/FAR_20x22_MAP_03.lua` in a fresh restricted global table and `lua/pglua/Design/Misc.lua` in the harness. Real `RegisterCPMapData`, `UpdateCPointsOwned`, `VictoryCPCheck`, list search and flip logic. Simulated object references, teams, notifications, clock state, translation and widget endpoint. Supply a maximum of four (two ordinary claims and two headquarters), one object of each kind per side. This tests a proposed subset, **not** the full SM09 object list or native setup.

* 16 four-transfer sequences × both human seats, **128** live claim flips. Real handlers register on all four references, initially count two per side and emit the expected totals after each flip. Either point can reverse without the other changing or the end timer firing. Overlapping challenges keep the clock paused until the second settles. An ordinary loss followed by losing that same side's headquarters requests timeout in all four seat/loser combinations. This says nothing about occupancy or the settlement award.
* Malformed trace: repeat a completed notification without changing the owner. The count disagrees with the reference even though the sum is still four. The handler toggles a flag; **never replay a synthetic capture into live logic** or infer current ownership from event count. No evidence the game delivers duplicates.
* Fixed split SM09 dispatch, not its other variant: exercise `Build_20x25_MAP_02_Fort_Guns` at both orientations from both seats. Intercept asset requests **before** spawning, load their actual template tables. South receives A+B, north C, independent of human seat. For each faction, A has 7 basic positions of 18 entries, B 13/23, C 19/38. Count the unsuffixed and numeric-suffix `FIRING_TRENCH_BASIC` names. Within each table the smallest distance from one such entry to any other entry is about 800.01. This is centre spacing, not an attachment radius. Counting suffixed names alone undercounts B and C.
* A transform in a table does not prove we can move that entry alone. `xml/Objects/Prototype_Test/Trench_Firing_Basic.xml` (84–105, 497ff, 1895–1902) distinguishes broad-phase data, attachments and capacity. None establishes the required empty footprint at either location. No evidence for an unchanged charge, automatically retained connections, a legal independent move or an AI response. Prefer a single fixed-field measurement before any new terrain.

**Map analyser** · `python3 -B tools/maps/mapgate.py sob` with both private `SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects/*.sob` in lexical order, 0.1334 s. Four ordinary claims, two starts on the control layer and ten spawn magnets on shared, consistent with [W6](fort-feasibility.md). Exit 3, `incomplete`: no validated assignments, movement, cover, height, visibility or range survey. This sample is not SM09 or Verdun.

`graph` on each version-1 partial sketch (name `R` or `F`, `units=sketch`, `scope=partial`, `edges=[]`, nodes `village` objective A at V, `fort` objective X at T, `site` at R or F, all `x,y` as above): 0.0503 / 0.0565 s. Both exit 3 `incomplete`, isolated nodes, unserved component, symmetry unknown. No supported scale, surveyed edges, exits, class-specific movement, visibility, cover, height, range or layer provenance. Do not connect the dots and call them playable routes.

**Simulator** · `python3 -B -m tools.sim.paired --src work/game/ModTools/src --build 17044257 --allied french --trials 300 --seed SEED`. Two 14,400-history batches. Seed 271828 (2.9923 s): 6, 2, 9 outright preference changes in 16 situations for ordinary/D1, ordinary/D2 and D1/D2 respectively. Seed 314159 (2.4670 s): 5, 0, 10. The [W4 policies](paired-objectives.md) react to objective changes. The model has **no input for this relocation, occupation or two-claim field**. R and F would have identical inputs; those counts are a control, not F1 predictions. No F1 win rate, side-bias estimate or calibration error available.

**Real smoke: blocked.** The [last isolated stock launch](lead.md#2206-gmt--gamescope-opens-stop-at-steam-cloud) tried to load a remote profile. Do not reconnect the owner's Steam client. A private prefix alone cannot meet the storage requirement. No game/editor launch for this study. No claimed proof of loading, objective visibility, independent capture in play or balance.

## Decision

Request only a bounded, separately approved **measurement**: establish actual footprint, connection and no-build limits for one ordinary empty position on a fixed proxy or disposable editor blank. Do not move the flags to make it work. Before a field build require a safe game route, independently changing claims, retained charges and ownership, verified approaches and competing uses of a real reserve for both seats. A failed legal move or no meaningful choice leaves stock in place.

## F1b · measure before placing · 15 Dec, 23:03 GMT

**Keep the near-fort site on hold.** There is now a useful bound: the exported trench outline alone fits at the proposed centre. The larger placement indicator might not. On the stock tutorial even the painted centre is as much as 189 units from its object. A sketch snapped by eye is not proof. This is an offline survey of the supplied editor files, **not** an attachment trial, a new map or permission to add one.

Reproduce from repo root under the same scheduler as above: `taskset -c 0 nice -n 15 /usr/bin/time -f '%es' python3 -B tools/maps/fort_bounds.py` (Pillow, private export and `TerrainEditorData/ModSampleFiles`, 0.12 s including startup). Retain the control point *child* positions, not the spawner offsets. Do not publish the images.

* **Claim guide.** [Editor manual](https://hosting.zaonce.net/thegreatwar/modding/TGW-MAP_Editor.pdf) pp. 63–64 and `MyNewMap_01_00/Color_ControlPoints.tga` versus `Phase01Mod_Data/Art/Maps/ServerObjects/*_CTRL.sob`: 683 × 838 over 27,320 × 33,520. For each A/B/X/Y, measure exact yellow (255,251,64) and orange (255,63,16) core pixels within ±80 px of `(341+x/40,418.5−y/40)`. Four identical yellow bounding boxes 98 × 98 px (3,920 square) and orange 47 × 41 (1,880 × 1,640). Box centre errors against the child positions in order: yellow **98/102/189/149**, orange **172/179/113/86** units rounded. Labels, outlines, antialiasing and half-pixel origin matter. The orange no-build hex is not the control circle. Neither core width supersedes the 2,200 server tracking distance. In particular don't reduce it to 1,960 to buy room.
* **Physical proxy.** `ModTools/src/xml/Objects/Prototype_Test/Trench_Firing_Basic.xml`: 75 attachment coordinates (from :497), 47 inner boundary points (:2017) and 40 outer (:2212). Maximum distance from local origin: 788.78, 794.13 and **803.28**. No overrides of those outer coordinates, generic attach points or passability extent found in five declared variants. The long axis of the nodes differs from the boundary's, so use orientation-independent envelopes, **not** a claimed world transform. `RequiresAttachPlacement=false` (:1775) is not evidence that a neighbour can connect. Check terrain and friendly region separately (:1868–79).
* **At the proposed unsnapped centres**, subtracting 2,200 and a rotation-independent buffer from the centre distance gives these conservative lower bounds for each *assumption*. A negative lower bound means possible overlap, not a confirmed collision.

| Buffer assumption | Radius | Shoulder margin | Fort margin |
|---|---:|---:|---:|
| Furthest exported local point | 803.28 | 1,836.72 | 557.62 |
| Passability rectangle 875 × 250 interpreted as half-extents (:1784) | 910.01 | 1,729.99 | 450.89 |
| Planning decal collision 2,050 × 300 interpreted as full dimensions (:1850) | 1,035.92 | 1,604.08 | 324.98 |
| Same values interpreted as half-extents | 2,071.83 | 568.17 | −710.94 |

* **Alignment.** Both faction triangle cells are 480 × 800 (`GameConstants.xml`:8324,8357), placement `TriangleGridDoubleSize` (:1837 in the trench file). In the six fixed `FAR_20x25_MAP_02_TMP_FORT_{A,B,C}_0{1,2}.lua` files, 78 basic trench records have rounded facings 31° (8), 90° (25), 149° (10), 211° (8), 270° (17) and 329° (10). Each of the six type variants has only one observed heading here. Don't round stored transforms or assume a free rotation. The grid numbers alone don't give the vertex origin or legal snaps. A 480-unit displacement towards the claim would already exhaust the 451-unit passability allowance.

**Next falsifier:** on a separately cleared blank/editor trial take exact configurator coordinates, save, reopen, remeasure against child centres. Test one ordinary attachment on each end at each alternative site with identical neighbouring ground. Reject a site with a displaced claim, lost join or no-build conflict; don't use map paint to override placement. Only a private game can confirm exits, simultaneous claim contribution, charge, opposing access or the AI response. No advantage inferred from these lengths.

## F1b · centre alignment and the one-change rule · 15 Dec, 23:26 GMT

**Do not assume either proposed centre is a legal snap. Do not move a connected piece and assume it keeps the same neighbours.** This makes a first *isolated* empty position test more important than a terrain build. No new field, placement request, player data or real game here.

`python3 -B tools/maps/fort_grid.py` under the previous scheduler, 0.10 s including an independent LuaJIT count. Read `ModTools/src/lua/lua/TrenchTemplates/FAR_*x*_MAP_*TMP*.lua`, **136 files**. The script reads only plain Basic and Communication rows and checks totals. Separately `work/gridread.py` used `setfenv(assert(loadfile(file)),{})()` for each trusted private file and counted both prefixes with `pairs`, including suffixed variants; found the same 5,361 / 2,008 and 78 SM09 Basics. Repeated layouts, faction copies and partial tables count as records, not independent observations.

* **Pattern.** Round each Basic centre to the nearest unit (largest per-axis residual ≤0.04). Reduce `(x,y)` modulo `(960,1600)`, twice the cell sizes. Only `(20,1220)` or `(500,420)` occurs. For `FAR_20x*`: 2,240 and 2,100 records respectively; other sizes: 548 and 473. Both phases contain all six rounded facings in each group. Don't extrapolate to shorter pieces: even among Communication rows, 24 Y values depart by 16 from the predominant `20 mod 400` pattern. `GameConstants.xml`:8311–8360 specifies cells, not these phases.
* **Nearest observed pattern, not an edit.** For each site check floor/ceiling on both axes of both phases. R's closest centre would be (3380,2020), shift 300.67 (runner-up 679.41); F's (6740,−1980), shift 384.71 (runner-up 593.97). Their distance contrast to T falls from 1,279.10 to **1,117.18**. For a 2,200 claim the four earlier buffer assumptions now give R margins 1,536.76 / 1,430.03 / 1,304.13 / 268.21 and F **419.58 / 312.85 / 186.95 / −848.97**. All village margins positive. The 187-unit small decal allowance is less than one measured guide discrepancy. Do not infer acceptance from paint. No change to the frozen sketch.
* **Neighbour check.** `Objects/Prototype_Test/{Trench_Firing_Basic.xml:1918–33,Com_Trench_Triangle_Test.xml:379–94}` give two connector offsets at ±90°, length 960/480 respectively. Try projecting perpendicular to stored facing. Compare the raw trigonometric projection to one quantised to the nearest 240 X / 400 Y, and a reflected diagonal as negative control. Within each of the six SM09 A/B/C tables independently, count Basic ends near any *other* Basic/Communication end. For distance <0.1 the quantised convention gives 0/34/44 records with zero/one/two nearby ends; reflection 48/28/2; literal rotation 78/0/0. At <2 the literal result is 68/10/0; at <64 it agrees with the quantised result. The other two don't change. These cutoffs are probes, **not native tolerances**. The export supports a geometric association but cannot establish how the engine connects or whether an empty standalone object functions.
* **Cheap rejection.** Projected centres are 5,223.94 apart. A *single fixed* neighbouring Basic or Communication segment cannot meet both positions under either of these short-range endpoint models: even four 960 offsets plus two 64 tolerances span only 3,968. Different existing neighbours, native auto-links and standalone use are separate questions. No invented connecting works: that would change the comparison. Require a cleared proxy to confirm independent placement, actual costs, exits, occupancy, connectivity and no influence on ownership before considering a field. If an extra piece or charge is necessary in either arm, stop.

## F1b · Are all stock positions connected? · 15 Dec, 23:47 GMT

**No, if we mean proximity to other pieces in the same template.** There are stock requests worth observing without changing a map. This does **not** mean the game builds them or that they function in isolation.

`python3 -B tools/maps/fort_isolation.py` under the same scheduler (0.67 s, 59,564 KiB). Take the 120 distinct `PLAYER_` and `AI_` references from `ModTools/src/lua/lua/TrenchTemplates/INSTANCE_TRENCH_LIST.lua` (15 families, both directions, three AI variants). Resolve only unique case-insensitive stems: six MAP_06 20×22 AI names use capital X in the list rather than lower-case x. No assumption about runtime case folding. Exclude separate fort packs, other starting works, the other side, terrain and HQ. Repeated rows count; no independence assumed.

* **No close end**: neither projected endpoint within 64 of another Basic/Communication endpoint, accepting even mixed grid/literal matches. **Clear**: nearest *other centre of any type in this file* more than 2,048 away. This second condition implies at least 128 separation between these projected endpoints by the triangle inequality. It does not exclude joins to other objects. Synthetic controls: end-to-end pair at 1,920, plus an unrelated nearer centre.

| List role | Basics | No close end | Clear | Files with clear / total |
|---|---:|---:|---:|---:|
| Player north | 648 | 11 | 2 | 2 / 15 |
| Player south | 610 | 19 | 11 | 5 / 15 |
| AI north | 1,906 | 47 | 15 | 6 / 45 |
| AI south | 1,963 | 38 | 9 | 6 / 45 |

* **Observe without editing.** The South user templates already exercised in the [bridge](lead.md#2322-gmt--startup-through-both-template-decisions) include one such request on French Woods (nearest 3,200) and two on Farms (3,732 and 3,341 rounded). The stock `FAR_20x22_MAP_03.lua:1560–1761,2736–42` tries every entry on acceptance and allows failures. A request trace is not proof of a successful build, and other works can supply neighbours. First verify the right template, placement, absence of links and costs on unchanged ground; if not visible, mark unknown. No position moved or selected for F1.
* **Separate sample sanity check.** `SampleMods/SkirmishTestMap/Data/` stock example, not `MyNewMap`. Match the actual four `_CTRL.sob` children against north/south `PUB_…_PLAYER` Basics; same-side non-player files are byte-identical. None of the 85 Basics is clear by the second condition. Seven of 48 north and four of 37 south centres are within 2,200 of a child (nearest **17.61** and **954.77**). Its `MapScripts/PUB_20x25_MAP_01_00.lua:360–426,1076–81` attempts the whole table and handles failure, even crediting initial supply unlike normal skirmish. Don't infer a geometric no-build radius, cost or success from the sample. Keep the stricter F1 separation to avoid confounding position and ownership, not as a rule for every game map.

Further geometric screening can't establish the missing native facts. Keep the field on hold. No editor or game run.
