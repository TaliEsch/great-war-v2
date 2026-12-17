# W72 · offline map formats

- [Commands and inputs](../tools/maps/mapformat/README.md). Ten stock SOBs round-trip, including Vimy 745 × 838 and Skirmish 683 × 838. Marker #3 +40 X changed two bytes only. Region bit erasure is independent of object moves. No buildability or engine claim.
- Lead owns scripted reopen; no live access. Reproduce the 9,213,361 B Skirmish edit (offsets 1725–1726) with `python3 -B -m tools.maps.mapformat move work/game/SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects/PUB_20x25_MAP_01_00_ALLIED_CTRL.sob 3 x -8591.274414`. `TWWF_SKIRMISH_SAMPLE=work/game python3 -B -m unittest tools.maps.tests.test_mapformat` pins both hashes.

## Navigation · offline only
Under a heavy claim, from the repository root:
```sh
s=work/game/SampleMods/SkirmishTestMap/Data/Art/Maps
b=work/W26-4fafd33; f=Data/Art/Maps/Passability/V2_BOURLON_01_SHARED.gpd
m=tools.maps.mapformat
python3 -B -m "$m" gpd
python3 -B -m "$m" unflag "$s"/Passability/*SHARED.gpd 0 0 0 0 0
python3 -B -m "$m" zones "$s"/ServerObjects/*SHARED.sob "$s"/Passability/*SHARED.cpd
TWWF_SKIRMISH_SAMPLE=work/game python3 -B -m unittest tools.maps.tests.test_gpd
python3 -B -m "$m" mesh-diff "$b/checkpoint/$f" "$b"/runs/noop/copy/*SHARED.gpd
python3 -B -m "$m" mesh-diff "$b"/runs/noop/copy/*SHARED.gpd "$b/layer/$f"
```
- Ten GPDs round-trip. Skirmish SHARED: 13 meshes × 546 slots; one triangle flag 1→0 changes that byte and CRC only (3,404,797 B, SHA-256 59817aad6923… → 2ecc10352e59…, full pins in test). Mesh roles and extra polygon words unknown.
- W26 no-paint save changes links and firstLink, not geometry. [Patchb](W72-cpd-report.md) removes tile (8,15,0) on meshes 13–18 and reshapes neighbours; 3 and 21 also change. Editing CPD alone does not update navigation.
- Under centred projection `floor(world/40 + cells/2)`, all ten Skirmish SHARED magnets meet a region and primary CPD bytes 1:3 = (0,2), **not** (4,0). Lane 2 = 2 occupies 65,121 cells including 27/26-cell bands inside the horizontal skirt. Confirmed by the matched editor saves below.

## MapSpawnZone · matched editor saves
```sh
r=../lead-format-room/work/runs; m=tools.maps.mapformat
python3 -B -m "$m" cpd-diff "$r"/reserve-{control,edit}/copy/*SHARED.cpd
python3 -B -m "$m" reserve "$r"/reserve-control/copy/*SHARED.cpd 273 459 311 512
python3 -B -m "$m" mesh-diff "$r"/reserve-{control,edit}/copy/*SHARED.gpd
python3 -B -m "$m" diff "$r"/reserve-{control,edit}/copy/*SHARED.sob
TWWF_RESERVE_RUNS="$r" python3 -B -m unittest tools.maps.tests.test_cpd
```
- `reserve` reproduces the editor CPD exactly (50,677 B 8a8b82663b9f… → 50,942 B a7683159924e…, full pins in test): 2,014 primary lane 2 bytes 0→2, no other decoded changes. Requires both target and movement lanes clear.
- SOB identical. GPD drops (8,15,0) on meshes 0,13,14,16,18,19, reshapes adjacent tiles and also changes geometry on 3 and 21. Do not substitute the old navigation layer or infer legal entry from this interior brush experiment.

## Terrain · offline only
```sh
s=work/game/SampleMods/SkirmishTestMap/Data/Art/Maps
b=work/W26-4fafd33/checkpoint/Data/Art/Maps; m=tools.maps.mapformat
python3 -B -m "$m" terrain
python3 -B -m "$m" bump "$s"/*.ted 36 341 419
python3 -B -m "$m" tint "$s"/*.ted 341 419 64 128 192
for d in "$s" "$b"; do
  python3 -B -m "$m" registration "$d"/ServerObjects/*SHARED.sob "$d"/Passability/*SHARED.cpd "$d"/*.ted
  python3 -B -m "$m" zones "$d"/ServerObjects/*SHARED.sob "$d"/Passability/*SHARED.cpd
done
TWWF_SKIRMISH_SAMPLE=work/game TWWF_BOURLON_TED="$b/V2_BOURLON_01.ted" python3 -B -m unittest tools.maps.tests.test_ted
```
- Four stock TEDs round-trip. Skirmish 903,234 B 2d50b25d4432… → bump 903,235 B 687f4ec125be… or tint 903,231 B 6be31e43a16b…; each touches one decoded sample only. Tests pin full identities. Palette, prop and track references are read, not regenerated.
- W20: all 572,354 samples match reversed image rows for height planes 36/37/39 (truncate scaled relief) and BGRA colour (RGB from `earth()`). CPD secondary `[x,y,1:5]` float32 matches those elevations exactly; not universal (Skirmish differs). Plane 38 and other byte rasters remain independent.
- W20 and Skirmish reserve bounds `[30,653) × [31,808)`; all ten W20 magnets hit a single region and reserve. W20 has 2,055 multi-owner cells overall and 1,320 reserve cells with no owner. This is a raster comparison, not a boundary tie-break or gameplay test.

## W20 texture · matched editor saves
```sh
r=../lead-format-room/work/runs; m=tools.maps.mapformat
python3 -B -m "$m" terrain work/game/{SampleMods,TerrainEditorData/ModSampleFiles} "$r"/texture-{control,edit}/copy/*.ted
python3 -B -m "$m" terrain-diff "$r"/texture-{control,edit}/copy/V2_BOURLON_01.ted
python3 -B -m "$m" texture "$r"/texture-control/copy/V2_BOURLON_01.ted 352 420 17
TWWF_TEXTURE_RUNS="$r" python3 -B -m unittest tools.maps.tests.test_ted
```
- Lead's `bourlon/bare` vs `bourlon/tint` (060b2f9): one click, 36:823 `[420,352]` 0→17 (`wt_grass_02_d`), no other leaf or directory changes. Reproduced both directions (1,093,182 B bcfeb6dc99c3… ↔ 1,093,193 B 73019cb3746a…). Both surfaces 2. Don't regenerate 824 by guessing: Vimy disagrees with the palette at 22,845 cells on each plane; Skirmish at 34,523 on plane 37 alone.

## Navigation coverage · native Save As, not play
Use lead's private Thionville `Custom_Maps` export (slice-export 39dcef6, portal dry + both visits before and after Save As). Set `TWWF_SLICE_MAPS` to that **private export**, never a live profile. Bash, under heavy:
```sh
r=../lead-format-room/work/runs; m=tools.maps.mapformat; d=$TWWF_SLICE_MAPS
for f in "$r"/reserve-edit/copy work/W26-4fafd33/layer/Data/Art/Maps/Passability; do
  python3 -B -m "$m" occupancy "$f"/*SHARED.{cpd,gpd} --before "$r"/reserve-control/copy/*SHARED.{cpd,gpd}
done
for v in VALE RIDGE; do
  s=$d/V2_THIONVILLE_$v
  python3 -B -m "$m" occupancy "$s"_CTRL.{cpd,gpd} --reference "$d"/V2_QC_PORTAL_SHARED.{cpd,gpd}
  python3 -B -m "$m" occupancy "$s"_SHARED.{cpd,gpd} --before "$s"_CTRL.{cpd,gpd}
  python3 -B -m "$m" border "$v" "$s"_SHARED.{cpd,gpd}
  for k in SRC_SHARED SHARED CTRL; do
    python3 -B -m "$m" zones "$s"_"$k".{sob,cpd}
    python3 -B -m "$m" gpd "$s"_"$k".gpd
  done
done
TWWF_RESERVE_RUNS="$r" TWWF_SLICE_MAPS="$d" python3 -B -m unittest tools.maps.tests.test_occupancy
```
- `overlap` maps lane 1 + 256 × lane 2 to [covered,total]. `--before` tracks centre coverage inside/outside changed lanes; `--reference` requires identical CPD and matching decoded meshes by tile key except link tables and firstLink. W20 reserve removes every painted centre from 0/13/14/16/18/19; W26 movement 4 from 13–18 instead. Neither proves which mesh a unit uses.
- Both CTRL match dry. Both SHARED CPDs survive exactly; source GPDs still dry, **native** VALE 3,285,277 B efb803c82416… and RIDGE 3,282,813 B 858a58200603… exclude all 52,520 reserve centres on those six meshes. Native SOB bounds revert to full height. GPD still extends beyond both visits.
- Both visits: all ten native magnets hit reserve and one owner each. Planned lanes (magnet order, `[covered,length]` runs) reach covered exits on all meshes; only 1/2/15/17/20 cover all 30 samples throughout. Test both rear lips and x=+12440: this unpainted east boundary column remains covered on 2/3/21, unlike x=−12440. Don't treat the ring as a wall.

## Skirmish CTRL · carriage only
Under heavy, private build 17044257 `work/game` copy; no overlay, package or disk edits:
```sh
for mode in stock sob ted cpd gpd combined shared-stock shared; do
  python3 -B -m tools.maps.mapformat quartet work/game "$mode"
done
TWWF_SKIRMISH_SAMPLE=work/game python3 -B -m unittest tools.maps.tests.test_quartet
```
- [Input](../tools/maps/mapformat/reopen.py) and [output](../tools/maps/mapformat/quartet.py) SHA-256 pins, suffixes `.ted`, `_ALLIED_CTRL.{sob,cpd,gpd}`. Each single edit replaces only its layer; combined is their union. The original six modes read only these four parts. Check `quartet.verify(mode, parts)` **after extraction** on bytes, not float equality.
- SOB #3 south start +40 X (file offsets 1725–26). At destination cell (126,129), TED BGRA (50,39,156,255)→(255,255,0,255) (group 1 payload 2077451–53); CPD secondary elevation −317.333984375→−317.334014892578125 (decoded body 5679836), no movement or reserve edit.
- GPD mesh 0 tile (3,3,0) vertex 3 elevation +0→−0 (file offset 103972 and CRC 8–11). No triangle, link or numeric coordinate changes. These probes test byte carriage, not layer consumption, visibility, loading or safe navigation. Lead owns guarded reopen and game route.
- `shared-stock` adds stock `_SHARED.{cpd,gpd}` (Skirmish passability prefix). `shared` keeps `combined` and marks those two files too. CPD 135,580→135,585 B, same elevation step and decoded offset. GPD 3,404,797 B, sign byte 87918 plus CRC. SHARED tile (3,3,0) mesh 0 triangle 1 (0,2,3) contains both the destination and the cyan cell centre (−8600,−11580); vertex 3 is a corner of that triangle, **not** the centre. See `SHARED_PINS` and `SHARED_EDITS` in `quartet.py`.

## Neutral middle · not a build test
Under heavy, with the private roots above:
```sh
s=work/game/SampleMods/SkirmishTestMap/Data/Art/Maps; m=tools.maps.mapformat
python3 -B -m "$m" waist "$s"/ServerObjects/*SHARED.sob "$s"/Passability/*SHARED.cpd -2400 2400 --cut "$s"/ServerObjects/*CTRL.sob
TWWF_SKIRMISH_SAMPLE=work/game TWWF_SLICE_MAPS="$d" python3 -B -m unittest tools.maps.tests.test_waist
```
- Manual pp. 72–75: friendly ownership necessary at trench midpoint; gaps can also break trench travel. Report **input** on 683×838 SHARED: all columns in aligned world Y [south,north); [Basic](../tools/maps/fort_grid.py) centres within bounds fall exactly on X seams. Count east claims; compare west neighbours. Witnesses agree across seam with CPD lanes 1–2 zero, not necessarily diggable.
- Skirmish: cuts 10,698 claim cells incl. 19/153 midpoints (try Allied 02 at 3860,−1980 vs unchanged stock). SHARED SOB alone e8fec514db4e… → 3441520df5c9…, 9,305,926 B; refuses starts, captures or magnets in strip. VALE [−8000,−3200) and RIDGE [3200,8000) before and after native save: 153/153 already unclaimed, 141 clear pairs each. Control radii, slopes and engine placement untested.

## Dry elevations
Under heavy, `TWWF_SLICE_MAPS` as above, with original VALE source SOB/GPD and [kit pins](../maps/thionville/ground.json):
```sh
export TWWF_W20_CHECKPOINT=work/W26-4fafd33/checkpoint
d=$TWWF_SLICE_MAPS; w=$TWWF_W20_CHECKPOINT; m=tools.maps.mapformat
python3 -B -m "$m" terrain-diff "$d/V2_THIONVILLE.ted" "$w/Data/Art/Maps/V2_BOURLON_01.ted"
python3 -B -m "$m" elevation "$d" "$w"
python3 -B -m "$m" elevation "$d" "$w" --candidate
python3 -B -m unittest tools.maps.tests.test_elevation
```
- W20 ↔ Thionville: 569,571/572,354 different heights; all six CPDs reconstruct exactly from TED `36:820 × 0.048828125` for secondary elevation, preserving every other byte before compression. Swapping heights reproduces dry CTRL both ways. All 7,098 dry tiles match by key except links. Across all six GPDs, vertical metadata, tile bounds and vertex heights are zero, no extra vertices or connections.
- **Hypothesis only:** keep the exact native SHARED GPD for the **same** dry slice, frame, movement and reserve mask. RIDGE→VALE changes lane 2 at 88,400 cells and non-link data on meshes 0/3/13/14/16/18/19/21. Never swap the visits. No evidence for water, obstacles, newly impassable slopes, another mask or engine safety.
- Lead-only control: [elevation.candidate](../tools/maps/mapformat/elevation.py)`(Path(d), Path(w))` returns four names→bytes; `verify(parts)` checks all pins. Stage in empty private scratch, **new names only**, verify again. `V2_ELEVATION_VALE.ted` (524,582 B) changes only four 820 grids to W20; 821, colour and unknowns stay Thionville. `_SRC_SHARED.cpd` (53,770 B) equals W20 CTRL plus VALE band. Source SOB (including heights and old internal names) and dry source GPD unchanged. Not a playable set.
- In an isolated lead recipe explicitly select new TED and source SOB, stop on binding ambiguity. Save SOB As `V2_ELEVATION_VALE_SHARED` once, no paint or TED save. Require unchanged inputs, saved CPD identical to trial CPD and `mesh-diff` against **native VALE SHARED** with metadata false, no added/removed/nonlink tiles on any mesh. Not yet run.

## Dry transfer
Under heavy with the same pinned private export:
```sh
python3 -B -m tools.maps.mapformat transfer "$TWWF_SLICE_MAPS"
TWWF_SLICE_MAPS="$TWWF_SLICE_MAPS" python3 -B -m unittest tools.maps.tests.test_{transfer,ted,elevation}
```
- VALE→RIDGE: all 52,520 reserve cells translate +280 rows (8,320 shared in place). Clearing either ring exactly restores dry CTRL records. GPD metadata stays fixed at (−12420,−15500); every occupied key bounds absolute vertices on a 21×26 grid, 1,200 units/30 cells per tile except final width 880 and height 1,080. +11,200 is **nine tiles plus 400**, not a tile shift.
- `vertices` (unique coordinates) and `triangles` (unordered corner triples with multiplicity) exclude VALE CTRL geometry on both sides. Mesh 0: 84/112 added vertices match at that offset, **0/212 triangles**; zero translated added triangles on all eight affected meshes. Use the native SHARED bake at each exact mask, not dry CTRL or a shifted template. Whole-tile moves untested. Relief-only reuse still a hypothesis, not engine evidence.
- Re-encoding generated `thionville.relief.height()` from north-up bytes via `−570 + 1110 × pixel/255`, reverse rows, truncate world height / STEP on 36/37/39: identical TED. Plane 38 differs in 450,471 cells; preserve it unless independently supplied. No derivation of 38 or 821. For CPD use decoded base × STEP, not pre-quantized height.

## Dry contours
Under heavy, with the private inputs from [dry elevations](#dry-elevations):
```sh
python3 -B -m tools.maps.mapformat contours "$TWWF_SLICE_MAPS/V2_THIONVILLE.ted" e9a4bb9812486e603f622c109d5df1fdd2bf9a26059846e8a041fb4c7038af4c \
  --holdout "$TWWF_W20_CHECKPOINT/Data/Art/Maps/V2_BOURLON_01.ted" bcfeb6dc99c33165b1c193ad4b4f6f8c8499404c0c3cea05a3dbde8aa48f50ed
python3 -B -m unittest tools.maps.tests.test_contours
```
- `38:820` behaves like a raised, smoothed surface, not a copy. Starting at `36:820`, each of 300 synchronous steps keeps the larger of the current sample and the nearest integer (ties up) of its 3×3 `[1,2,1]` separable average, holding the outer edge fixed. Thionville: 1,468/572,354 misses (−6…0 encoded); held-out W20: 3,153 (−10…0). Both beat 299/301 steps. **Preserve native 38.**
- `36:821` looks contour-related. Learn the modal byte for six signs relative to base height (four diagonals, east, north, edge clamped), excluding last two rows/columns. Thionville: 57 classes, no contradictions. W20: all 568,418 seen cells correct, 898 unknown. Both: `37:821 = 38:821`, `39:821 = 255`. Thionville alone differs between 36 and 37 on 1,518 penultimate row/column cells; W20 has no such band. No rendering or gameplay interpretation proved.

- Same `contours` command: `heights.extension` continues from pass 300 until exact stability or pass 600. `best` = fewest wrong and earliest pass; `peak` = most original misses fixed together, first such pass, and original matches lost then. `never` counts original misses not hit even once; `still_low` separates lag from overshoot. All misses eventually hit, but neither improves globally. Thionville peaks at 857 recovered on 319, losing 36,209; W20 at 1,114 on 346, losing 26,459.
- `selective` freezes cells exactly matching native after 300 and each further pass. Stops on equality, overshoot, stability or 600. Exact at 324 and 355 respectively with **no clipping**. This is a feasibility control using the answer, **not** a predictor. A single extra pass count cannot explain either field.

- `heights.peaks`: largest absolute error per half, measured from each side (centre column goes west). Insets: Thionville east 28; W20 west 26, east 27. `extension.columns` tests picking a different **snapshot** of the global run per column. `tightest` = X, earliest pass without undershoot, latest without overshoot, bounded to 300–600 (601/299 mean impossible). 34 columns incompatible on Thionville (X=641 needs ≥310 and ≤300); 122 on W20 (X=39 needs ≥332 and ≤312). This does not exclude a sweep that feeds updates back into neighbouring columns.

## Dry copies
One isolated import, lead only. Follow [VALE](../maps/elevation/README.md) through `prepare` in a fresh room. Separate heavy claim per command. Keep `loaded`, `saved`, `complete` readbacks; stop on any warning beyond the scripted size confirmation. No movement generation or game.
```sh
python3 -B -m tools.maps.mapformat.render elevation "$PWD/work/inputs"
tools/maps/studio/launch trough-init quentin/init
tools/maps/studio/launch trough-create thionville/create
# TED = private V2_QC_PORTAL.ted from this create; SHA = lead-recorded SHA-256
python3 -B -m tools.maps.mapformat contours "$TED" "$SHA" --copies elevation
```
- Require [generated](../maps/elevation/relief.json) heights on 36/37/39. Flat 155 surrounds four identical troughs down to 151. `train.heights.scores` counts nonzero pass-300 errors per window and signed differences from the centre error raster after aligning the quarter turn. `outside` counts misses elsewhere.
- Before import: misses only near X=31/651 suggest a boundary effect. Matching nonzero patterns including the rotated copy favour a local, direction-independent rule. Zero everywhere is inconclusive. Neither outcome authorizes replacing native terrain.
- Native 40,033 B, `SHA=6d73f0002fd4b13fbbba27eab373621b0ee5e524984b86c9e24c1e723ebcdd04`. `TWWF_TROUGH_TED="$TED" python3 -B -m unittest tools.maps.tests.test_contours` pins this control. All direct heights exact. Pass 300: centre and turned exact; west and east each 1,125 misses (−2…0 encoded); none elsewhere. 34 incompatible columns (X=22 needs ≥305 and ≤303). The same hollow depends on position. This does not identify the exact boundary rule.
- In aligned coordinates, `mirror` lists earlier copies matching the X-reversed signed error exactly. East mirrors west. Each has `mass` (signed sum) −1,214; reflecting its own errors changes 442 cells in X (`xflip`), none in Y (`yflip`).
