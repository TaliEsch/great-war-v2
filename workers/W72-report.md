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
