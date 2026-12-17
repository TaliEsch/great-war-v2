# Bourlon · W26 movement probes (16 December 2026)

**Not a playable variant.** Lead stopped editor work after the north cycle for priority campaign play (owner 5f1b004). No further launches. Sparse W20 remains the reference. No scenery, preview repaint, registration, binary writer, installation or game test. [Design and reasons](../designs/bourlon-layer.md).

## Source and controls

Private base `twwf-wt-W26/work/`. W20 `checkpoint/manifest.json` 1,988 B SHA256 `47fbfef465fd49b94098e608276e3012d24b06ef8ba5c3c533575add98647d22`. `mapio.sparse` checked the eight files, four views and seven-file working overlay. `reference/height.png` is the W20 measurement (33,314 B, `abaceef2e8a18cf5f628edb01102e93fede28cc05610dfc5be5a142d6b6f7cb1`), not a new export. `survey.py` under that private base checks sparse saved roles, territory, both movement classes, reserves, e4 and other arrivals, W20 relief, five generated scripts and light/chroma against the grid. **960 assumed**, not re-derived: lead retains stock recheck. 272 `deploy.pair` points checked on sparse ground. None of those reference measurements proves an edited field.

Each launch used `tools/maps/studio/launch` under a heavy claim with its own editor-lock admission, thermal checks and private namespace. Initial NumPy import needed the two BLAS alternatives from already read-only `/usr`; `boot2` reached isolated init. Run tags below are under `runs/`. Full tall RGB crops: [movement overview](../../tools/maps/screen.py), half-open local bounds. Whole images and window trees are private, as are console, steps, overlay pins and native outputs.

- `noop` 102.90 s, peak 73.875°C. SHARED CPD re-emitted byte-identically; SHARED GPD alone differed, 1,433,347 changed bytes at equal length, new SHA256 `eb4b2bba613c28e1a3d7a40acfc75e58e27137e61d501924242302daed01ad21`.
- First `patch` stopped with a one-pixel miss (161,192); no save. `patchb` with slower Ctrl drag, 177.71 s, peak 84.375°C. `before.png` → `back.png`: 475 changes in [124,143) × [149,174), 432 solid blue. SHARED CPD 50,932 B `bb1f578d59b054d839355bc2f6abad27d663baae5958f3d5c77fff4d93784d22`, GPD 3,174,829 B `2702cbde605439f616c20555d8b497e4b58781559907e0f155703819e5e23005`. Other five overlay files unchanged. On our two CPDs only, read-only comparison of inflated payloads found an apparent 683 × 838 X-major plane: just XOR 4 in 2,120 cells [272,312) × [460,513), no other inflated changes. Header integrity and regenerated GPD opaque. Stopped direct format work; no claim about meaning, portability or write safety.
- `swatch` (separate sparse duplicate): wait for the **settled** `one.png`, not `brush.png` (still changing at the skirt). `one` → `back`: identical A bounds, 432 solid (37,235,140); input still displayed 0. B at viewport (1109,687)–(1177,769) missed despite displaying 2. `back` → `miss`: zero changed pixels, including the gap. Aborted without saving. No second colour, stable context ID or live effect established. No Brush credit.
- `north`: stepped movement only. Four generated drags from [strips.json](../../maps/bourlon/strips.json). `before` → `back1`, `back2`, `crown1`, `crown2`: cumulative changed counts 462, 852, 1,620, 1,932. `crown2.png` SHA256 `d67a7669e10bb7c604c6fcfe3296adb9e7b4676cb2a9a29edb7e4cb53c895114`. The editor received Save at 219.12 s; the 240 s alarm fired during the final wait. **No completion marker.** Quarantine `north/copy` regardless of apparent native deltas. No restart. An earlier overlapping slot attempt refused the private prefix lock before creating a run.

Review follow-up (offline only): `north.steps` is now unregistered. It preserves the old
probe positions, not the corrected generator. The later generator probes the exposed tail
of each second strip; no historical screen or receipt is evidence for the revised cadence.
`traffic` resolves to the same pinned `control.steps` bytes. No new runs.

## What can be measured

`screen.stepped` on `north/before` and `north/crown2` with `[screen.BLUE]*2` and the following measured unions found 1,795 solid pixels. These are fitted to the pre-save frames, **not** an independent prediction. The second crown strip's hidden overlap is not measurable from its union. No changed pixel in the 16-column central gap or elsewhere outside these masks.

```python
[[(123,145,145,166), (120,157,148,178)],
 [(164,143,196,167), (168,160,192,180)]]
```

`bourlon_sparse.clearances(full)` projected the entire footprint including blends: 9,141 cells north and 2,310 for A alone. Neither covers the road, village, western turn, central seam, eastern gap or protected pads. Repeated the 272-point check with each projected mask plus village; private `work/eval.py` → `work/measures`. This is a geometry comparison, not a readback. Reference only: maximum object height error 0.01471, layout error 1.32042, minimap full light/chroma 0.3037/0.4496 vs cropped 0.1713/0.2508. No new terrain or minimap authored.

## Private handoff — one movement probe only

`/home/tali/Tali/AI/GreatWar/twwf-wt-W26/work/layer/manifest.json` 2,990 B SHA256 `5bfe2bb352570c495e8edbe70bc5c3c134ced824c29a5d1b6da0e28fe86cd5d6`. W5 `intake.collect` reads eight private independent files; only the two `patchb` SHARED companions differ from W20. The preview is sparse. `patchb/before.png` SHA256 `06118763e1bfd30f1f0e6794adab9a9167dc20fdaef1a6e00c3de2681355ee39`, `patchb/back.png` `331b87288ff4e2d99eac173b304e7ba4d313c0126dd927df974999ee00cb76e8`. No post-save reopened views in this receipt. Keep the private tree pending lead capture; absolute manifest paths depend on it.

## Reproduction (offline only)

- From this checkout run `tools/check` under a heavy claim. The focused command is `python3 -B -m unittest tools.maps.tests.test_isolate tools.maps.tests.test_masks`. Synthetic mask controls include an interior blend, a ghost, a missing step, wrong swatch, touching components and disconnected steps.
- On the provisioned private tree only: `python3 -B -m tools.maps.screen patchb/before patchb/back` and `python3 -B -m tools.maps.screen swatch/back swatch/miss`. To authenticate a completed trace use `mapio.evidence(Path('work').resolve(), 'patchb', 'patch')`. This reconciles the **input** listing, screenshots and driver, not the saved result. Use the W5 receipt above for native output hashes.
- Registration of `control`, `traffic` and `classes` only pins possible later readbacks. None was launched. Do not promote this handoff without fresh independent full-mask comparisons, both movement classes, separate Brush swatches and surveyed ground, territory, approach and preview checks. Never infer engine behaviour from this evidence.
