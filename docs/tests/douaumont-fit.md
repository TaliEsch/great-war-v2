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
