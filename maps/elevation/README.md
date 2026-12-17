# VALE · change the elevation, keep the pathing mask

## Interface
- Lead only, heavy claim, no game or other editor. Use a new physical checkout with no `work` entry. `SOURCE` is the private absolute editor scratch from [Skirmish](../sample/README.md). `SLICES` is the physical [Thionville](../thionville/README.md) Custom_Maps folder including the source layers. `W20` is the sealed `work/W26-4fafd33/checkpoint` directory.

```bash
set -eu; umask 077; export OPENBLAS_NUM_THREADS=1
mkdir -m700 work
python3 -EsB -m tools.maps.mapformat.prepare "$SOURCE"
tools/maps/studio/launch relief-init quentin/init
python3 -B -m tools.maps.mapformat.relief "$SLICES" --stage "$W20"
tools/maps/studio/launch relief-save elevation/save
python3 -B -m tools.maps.mapformat.relief "$SLICES" --compare
```

## Invariants
- [W72 control](../../workers/W72-report.md#dry-elevations): W20's four height planes on VALE, the corresponding dry CPD heights and same reserve band. Identical source objects, source navigation and all unrelated terrain layers. Authenticate all four inputs before opening. Require an empty destination and create new files only.
- Compare native Save As to the ordinary VALE save: CPD exact; check all GPD meshes by key, not allocation order. Report link churn separately. Reject metadata, geometry, polygon and non-link differences. This checks only the dry test relief, not water, cliffs, active pathfinding or ownership. No re-use of output objects or in-game promotion.

## Side effects
- Writes private scratch, prefix, runs and one new SHARED layer. Inspect the original terrain, shared and complete frames. No package or deployment.

## Result · 17 Dec 16:48 UTC
- `30f6771` opened and saved the W20 heights on VALE. All three views showed terrain without a warning, peak 89°C. `Backup` contained one timestamped byte-identical SHARED SOB. `--compare` now verifies that optional copy rather than discarding it. A second, wrong or changed file is a failure.
- CPD identical. GPD `efb803c82416…` → `5653b696d7da…`, both 3,285,277 bytes. All 13 meshes differed only in links and first-link indices; no change in navigation geometry or metadata. No inference about other slopes, connectivity or movement in play.
