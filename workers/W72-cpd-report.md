# W72 · CPD movement, offline only

Under a heavy claim from the repo root, set `m=tools.maps.mapformat` and `s=work/game/SampleMods/SkirmishTestMap/Data/Art/Maps/Passability/PUB_20x25_MAP_01_00_SHARED.cpd`.

- `python3 -B -m "$m" cpd` reconstructs ten stock CPDs exactly. `ranges "$s"` identifies the directory suffix. `paint "$s" 272 460 273 461` changes one cell (135580 → 135585 B); `TWWF_SKIRMISH_SAMPLE=work/game python3 -B -m unittest tools.maps.tests.test_cpd` pins both hashes.
- `python3 -B -m "$m" calibrate work/W26-4fafd33/layer/Data/Art/Maps/Passability/V2_BOURLON_01_SHARED.cpd` authenticates W20 from `maps/editor.json` sparse handoff, lists all seven source pins and predicts W26 patchb before reading it. W20 50677 B → 50932 B `bb1f578d59b054d839355bc2f6abad27d663baae5958f3d5c77fff4d93784d22`: exactly `[272,312) × [460,513)` (2120 zeros → 4). All unknown record bytes preserved. Single cell → 50683 B `03bcc50f0cf002d36144896dc22a2b32149739ebf482ae3a2e76bfa47be4becd`.
- Lead: on independent W20 copies with identical companions, reopen and save untouched, one-cell and rectangle arms without strokes. Compare each saved CPD to its input (`diff` then `cpd`); repeat untouched to isolate GPD churn. No engine claim.
