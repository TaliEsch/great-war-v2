# W21 · Bellicourt east Home, 16 December 2026 UTC

**Unchanged, unverified.** The editor opened the ordinary autumn SHARED layer but never showed a confirmed territory overlay for a no-wheel fit. No focus click on terrain, paint, writable map copy, save, candidate, reload or game trial. Keep the ordinary field. [Question and vetoes](../designs/east-home.md) · [lead trial](bellicourt-layers.md#lead--16-dec--home-boundary-trial).

## Private observations

Evidence root **P**: `/home/tali/Tali/AI/GreatWar/twwf-wt-W21/tools/east_home/private/work` (ignored, local only). `original/` retains the [assigned handoff](../../workers/W21.md), including the lead’s two reference images. `runs/TAG/` holds `steps`, `console`, PNGs and window trees; **do not deploy or run this evidence**. The branch retains notes only, not a launcher, driver, guard, analysis code or a working recipe. No extension to shared tools is proposed. The shared policy on master is `3531296`, `tools/twwf/thermal.py` via `tools/editor/isolate.py` and `tools/editor/drive.py`.

The initial 70.75°C refusal used an obsolete threshold. On reopen, admission required 0 < Tctl < 74°C, abort at ≥85°C or missing/invalid sensor. Each private editor session used a heavy claim, one shared `editor-lock` slot, CPU 0 nice 19, quota 49% / 10 ms, clamp 144, one LP thread, isolated Xvfb, private Proton 11.0-3 prefix and read-only Data. Map surveys mounted only the read-only copy as Custom_Maps. These were branch-local experiments, **not** validation of master’s consolidated launcher. Three further preflight refusals (`fit`, `fit2`, `fit3`) started no editor. The table gives first and highest logged namespace readings and one wall sample per actual launch.

|Tag|Seconds|Entry / peak °C|Last useful evidence|
|---|---:|---:|---|
|boot|31.312|71 / 81.75|`ready.txt`: editor build 0.204.822194|
|fit4|144.586|67.75 / 81|Regions before Ctrl+D; `stale.png` still shows Add Object|
|fit5|149.798|69 / 77.125|Ctrl+D before two Regions clicks; `stale.png` shows overhead terrain but Add Object remains|
|fit6|175.466|56.125 / 83|Movement first, Ctrl+D, then Regions; `movement.png` and `stale.png` show movement, not territory|

`fit6/shared.txt` names `V2_BELLICOURT_00.ted - V2_BELLICOURT_00_SHARED.sob`. In `fit6/console` the Regions click at 116.39 s is followed by an 18 s wait and a 39 s colour gate. `stale.png` at (348,708) is RGB (0,255,0), not Home (0,121,121). All three survey logs end at **`missing pane colour: await_rgb 348 708 0 121 121 …`**. A selected tab label alone cannot establish what the editor will paint. The remaining steps after that gate did not execute. Cause unknown. Stopped at the lead’s revision gate; no further launches.

## What the supplied panels suggest, not an editor result

`P/measurement.txt` is from the **lead’s** wheel-view image, not a calibration for the new camera. Silhouette x583..1543 on rows 810..849 gives centre x1063, not the assumed x1067. The sampled columns showed last solid Village y767 and first solid Home y785. Do not use those coordinates to drag.

`P/screen.txt` records a 2.066 s exploratory calculation on the supplied images, not measurements of a candidate. Following `tools/editor/bundle.py:82–125,142–173`, crop territory (104,521,410,898) and movement (101,369,413,754), exclusive right/bottom. `tools/editor/pockets.py:31–59` tests Home **and** clear at the midpoint, its 3×3 neighbourhood and separately along a centreline sampled at ≤40 game units. `tools/editor/seam.py:23–52` requires a solid extension, unchanged surroundings, no lost turns and a black gap to Village.

* The four proposed centres (6740/7700/8660/9620,1220) sample black. In six synthetic masks only, add Home on columns 227..261 or 222..268 from each of rows 174, 173, 172 through 175 inclusive. At a fixed depth those spans bound all accepted widths by inclusion; the membership tests are monotone at fixed movement. Two rows gain all four centres but none of their margins. Three gain all four margins and leave two black rows. Four give no additional centre and leave only one black row.
* With horizontal command, east inner / outer midpoint counts go from 3/5 each to 5/5 each. **Whole sampled lines remain 3/5 and 2/5** respectively. Straight continuations do not improve. For either tilted command, northern midpoint count rises from 1/5 to 3/5 but the northern straight still fails. No west change. The graph does not establish native attachment, orientation, footprints or protection.
* `P/screen/` holds nine paired W2 projections, both seats, no calibration. The exploratory analysis temporarily substituted ordinary skirmish roles in the survey module; it is retired, not an accepted integration path. Treat the numbers only as inspection priorities. Fixed W5 nodes, links and exit assignments mean no cost term changes with Home membership. Opening Station / Village / Bridge distances: west 12,568 / 13,268 / 12,402; east 12,986 / 12,790 / 12,402. Adding shoulders did not alter them. Moving M7 to west in the model raised east Village distance to 17,090. The projected north Village link passes close to (8660,1220); **check access rather than infer a blockage**. No AI, historical or tactical tuning.

Lead’s outstanding control check: establish actual command orientation and placement refusal in the game, then inspect M7 and the alternate shoulder on both sides of a transfer. No new worker pass or candidate promotion recommended.
