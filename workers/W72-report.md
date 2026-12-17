# W72 · offline map formats

- [Commands and inputs](../tools/maps/mapformat/README.md). Ten stock SOBs round-trip, including Vimy 745 × 838 and Skirmish 683 × 838. Marker #3 +40 X changed two bytes only. Region bit erasure is independent of object moves. No buildability or engine claim.
- Lead owns scripted reopen; no live access. Binary companions and terrain under investigation.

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
