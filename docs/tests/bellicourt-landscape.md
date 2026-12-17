# Autumn field · W17 verification, 16 Dec 2026

Scope: [design and sources](../designs/bellicourt-landscape.md). Editor-only, ordinary ALLIED_CTRL. No activation, client or game. The [Cloud stop](lead.md#2206-gmt--gamescope-opens-stop-at-steam-cloud) remains in force.

## Isolation and reproduction

`D=/home/tali/Tali/AI/GreatWar/twwf-wt-W17/tools/landscape/private` is a fresh physical local clone (`git clone --no-local`, `w/W17` from `f82dc2b`, with worker scripts copied under `tools/landscape/`), because outer `work` was a symlink. Do not use it. In D, `umask 077`, local `.git/info/exclude` `/work/`, `git check-ignore work/probe`, real 0700 `P=$D/work`. Preserve P for lead. `tools/landscape/prepare` once in a **fresh** root only. Checks the drop and copies to `P/original/maps` per [contract](../../workers/W17.md), including eight names/sizes/hashes under a pinned manifest. New game root, only the specifically authorized immutable Data inventory linked locally, never from Steam. Read-only nested bind verified inside before X. No launch via Steam. Each tag has separate `P/runs/TAG/{console,input,steps,evidence/}`; reader maps read-only, writer copies separate. Scripts pin SHA-256 of recipes (`recipes.sha256`); no interactive input. All screenshots and map files stay private.

Host Python 3.14.4, NumPy 2.3.5, Pillow 12.1.1; bubblewrap 0.11.1, xdotool 3.20160805.1, Xvfb 2:21.1.22-1ubuntu1.3, 1600×1600 (`tall`) or 1600×1050, depth 24. Public editor `d9b08a85535e22a04ba8cd3780d1f5a44dd8060ce55bf7190f847bf4a61554e7`, private Proton 11.0-3, software WineD3D, LP_NUM_THREADS=1. Manual PDF SHA-256 `6ba6a20e64c9ba22479254c0c27db3ee0c303621597aac81f80de77911f6cd10`. New heavy admission per job from D:

```sh
h=/home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs
/usr/bin/node "$h" wait 'W17 LABEL'
/usr/bin/node "$h" claim TICKET -- taskset -c 0 nice -n 15 COMMAND ARGS
# COMMAND ARGS: tools/landscape/prepare
# env OPENBLAS_NUM_THREADS=1 python3 -B -m unittest discover -s tools/landscape
# tools/landscape/launch TAG RECIPE_STEM [CANDIDATE_TAG]
```

`launch` takes one editor-lock for the foreground tree. Never add another. Parent FD, process, service, prefix lock and Tctl checks; namespace teardown before release. Fresh session per tag; driver limits 240/120 s tall/short; <74°C before, abort at ≥85°C or sensor loss. First eight inert guard tests before X. `scout1` refused at 74.375°C before X; added passive cool admission (six readings below 69°C before slot); not an automatic launch retry. Times below from the driver log (seconds, excluding queues, passive admission, preflight and teardown), Tctl peak sampled each 0.5 s, not a continuous maximum.

Research copies in P, read-only inputs to human review, never editor mounts: `sheet.jpg` SHA-256 `9801257f14fe4dd7c000986b3dc8846cb295b1d27d8e72fdd1432db65ae3eff7` (square 29 crop x1260–1820 y200–587), `abmc.pdf` `67a5f18ff8c6311a6683a6bb4e62c710133303cc05576eefe4ab92cbe5455ffb` (`pdftotext -layout`, lines 113–118, 265–272). URLs in design.

## Admission and preliminary geometry

`scout2` from cold prefix stopped automatically (85.125°C, 41 s, loading terrain; Wine OLE and prefix diagnostics in console). Changed the workload, **not** the 85°C cutoff: private foreground `systemd-run --user --scope --quiet -p CPUQuota=56% -p CPUQuotaPeriodSec=40ms` between passive admission and editor-lock (inert probe: `cpu.max` 22400 40000), PNG compression level 1, longer settle times. No host setting changed. Source recipes as actually run under P, including any superseded ones.

`env OPENBLAS_NUM_THREADS=1 python3 -B tools/landscape/clearance.py 6000,5300 6350,5290 6460,5600 -7650,7810 -7650,8170 -4860,-5250 -4240,-5580` (0.842 s wall), 11 tests (0.850 s wall incl startup). Two initial discovery errors (other test_watch ahead on sys.path; appended editor path instead, synced to D). Using exact continuous centre segments, **reject centres** of NW and SW: 284 from a survey link and directly on painted lane endpoint, respectively. NE centre 580 from route; target east part of stain instead. Include all 46 designed links + 10 provisional exits + 6 alternative shoulders (`tools/maps/studio/survey.py:37–71`), controls & parents from supplied XML; independent Basic and Depth runs from `tools/maps/studio/cross_stage.py:34–79`. No W2/W1/game inference, no changed costs or mechanics. A tactical recognition test rather than a simulated balance change: ask lead to locate the east return, western lane and deck from approach height without pausing or relying on the overview; compare with undecorated field, reject misleading silhouettes.

## Camera and model calibration (no writes)

Each row is one fresh `tools/landscape/launch TAG RECIPE` against original. `python3 -B tools/landscape/look.py TAG IMAGE ... -b LEFT TOP RIGHT BOTTOM` makes a temporary inspection crop; score original PNGs only. Compare unselected views with `python3 -B tools/landscape/delta.py TAG/IMAGE TAG/IMAGE ...` (count pixels where any channel changed by more than threshold). Editor FPS counter often 0 while updating textures; minor drift expected. Status area `1036,1581–1460,1600`, prop tree `0,233–320,350`, selection/model area `5,707–498,838`.

Tag | recipe | s | °C | result
---|---|---:|---:|---
scout3 | scout | 141.78 | 80.375 | Search hit; gizmo/dots alone insufficient
focus1 | focus | 176.81 | 81.25 | no birch in expanded Map Objects; Space gives play framing
pan1 | pan | 178.81 | 81.875 | pan sign reversed (SW); `low`→`away` zero pixels >40
switch1 | switch | 209.07 | 82 | `hover`→`away` zero >40 at cluster; adjacent **single** works: `another` status Decoration, 5066,3123,261; `both` gizmo, `clear` upright thin green tree (crop 631,699–904,971); not a save
loc1 | loc | 195.10 | 82.375 | selection 04 not 05, pan missed, centre 4,−273, no visible tree

The list scrolls as rows are clicked; verify type in-frame. Focus, render and mouse updates lag; neither starting colour nor model preview proves final appearance. The manual's Object Control pane remained Invalid even with some gizmos. Don't infer persistence from that view either.

## Pilot: first accepted **method**, not for shipping

One east birch in the original eight-file writer. `launch pilot1 save-pilot` → `launch read1 view-ne pilot1` and `launch zoom1 zoom pilot1` (201.06 / 139.43 / 189.98 s, peaks 84 / 84.375 / 84°C). Editor title build 0.204.822194 DX11, TED only open. No sidecar or preview drift. Ctrl+D, 38 wheel-down, centre click, Alt-right from (1067,828) to (1373,482), Space. Shift+left at (1067,828), deselect, then reselect trunk at (1067,799). Save via File, verify no star. TED 1,317,989 → 1,318,223 bytes `838b5c9fda8cb94b7ca20067d6a657c0db40c47e216d6306ccb713c53d76d019`. Both `pilot1/confirmed` and read-only `read1/confirmed`: `P_TREE_BIRCH_07_04_000`, model `P_TREE_BIRCH_07_04`, XYZ (6363,4808,257), offset 0 (−0 on reopen), angles 0/0/0. Fixed editor size, upright narrow irregular crown, slender light trunk, no intervention on season or tint. Preview black, not indicative.

`P/runs/TAG/evidence/IMAGE.png`, same framing, single-tree crop x963–1180 y492–870. Compare `pilot1/approach-ne` → `pilot1/clear` → `zoom1/clear`, then `pilot1/near-ne` → `pilot1/low` → `zoom1/level1`. At >40, first appearance 2767 px (1048,704–1099,830) and 3533 (1035,660–1113,854); reopened vs immediate 207 and 336, restricted to tree area. Fine leaf motion and editor hover wire, not bit identity. Wheel **bursts** can coalesce differently (`read1/low` more magnified); use single detached steps. `zoom1/level5` inspection closer again. `clearance.py 6363,4808 ...` seven proposals 2.208 s incl claim; pilot 943 route, 951 Depth, 2276 Basic, 4749 nearest command, 2643 road/rail. No inference of a collision box.

`sw1 sw` (186.66 s / 84.5°C) tested overhead; `confirmed` reads 04 at (−4210,−5741,253) after (905,1048); camera after selection not repeatable. `groves1 save-groves` stopped on starred title after 211.11 s (83.125°C, three visible responses, menu still open, original hash). `groves2 save-stagger` (216.07 s, 84°C) Ctrl+S saved but only two indicated; reject on count regardless of reopen. `count2 census groves2` refused 74°C before X. Reduced foreground cap to 50%, eight consecutive readings below 64°C before requesting slot (temperature guard inside unchanged).

## Group calibration

The first `count2` refusal left a run directory; the next attempt refused to reuse that name. Fresh `count3 census groves2` (147.02 s, 82.5°C) positively selected only `_04_000` and `_04_001` at a (6434,4872,257) and d (−4498,−5845,253); b/c/e Invalid. Rested vs `pilot1/approach` 84 px >40. `groves3 save-stand` (214.70 s, 84°C) repeated 04 and tried consecutive placements; status settled to only one. A moving preview can **add one to Objects**. Detect the counter only after moving away and deselecting. Resting digit hashes 0..4 taken from `groves1/{chosen,b,a,c,e}` (the glyph at x1109–1131 y1584–1597, not the count of saved props). Require visual re-selection regardless of this feedback. Limit fresh writes to two asymmetric pairs and always restart from original. No attempts at direct terrain record edits.

`count4` and `pair2` refused during passive admission; no X. `pair1 save-pairs` (147 s / 79.625°C) correctly aborted **before save** when the counter went backwards: preview at one site moved to the next then vanished (37→34→0 px >40). Reduced foreground quota again to 46%, ten readings <61°C. `count5 census groves3` read-only 147.39 s, 80.875°C: selection blanks and shifted scale, reject. Increased wheel-down to 60 to seat camera at limit. `pair3 save-group` (180.95 s, 81.75°C) started Shift while outside the viewport; zero persisted changes in view >80, refused save. Try starting with cursor over terrain, hold Shift and move between placements. All observations bounded to these captures; do not assume the underlying editor event behaviour.

Replay notes: use each committed `.steps` with its matching driver version. Earlier failures are not required to reproduce the candidate. Unsuccessful, archived writer tags are never new inputs for a further save. All exports use the mounted evidence directory, not the prefix's default Documents.

## Time-box handoff · review only

`pair4` no cool window before X. Set private quota 44%, six readings <66°C before slot, unchanged thermal guards. `pair5` failed title at 48.96 s / 76.625°C; lengthened waits. `pair6 save-hold` 197.46 s / 80.625°C and `census6 pairs pair6` 159.83 / 80.5; `pair7 save-slow` 215.92 / 81 and `census7 pairs pair7` 159.96 / 82.125. Four counted, three visible after fresh opens; e not selectable. Reject both. Behaviour consistent with a one-site lag even holding Shift. `save-prime.steps` starts over e, then visits a b d e, deselects, selects e and Ctrl+S saves the TED. No sidecar open for writing.

Final sessions (one each, same command wrapper above):

* `pair8 save-prime` 203.35 s / 80.5°C. `census8 pairs pair8` 159.96 / 80.0. `pair8/pick` → `census8/rested` 139 pixels >40, bounds x888–1319 y611–1059; 114 >80. Rested PNG SHA-256 `f2cf68336c603a196459f5d50d62bdef95ac1ebdd95d8b07127284311287f2d7`. Reopened `census8/{a,b,d,e}` show model P_TREE_BIRCH_07_04, suffix 001,002,003,000 respectively, zero angles and offset −0. Frame hashes in `proof.py:CENSUS`.
* `east8 east pair8` 174.22 / 80.625. `still` and `near` at x725–1445 y420–1060: two separated upright olive crowns and pale trunks at edge of dark stain, both visible without selection. SHA-256 `06d84e99c78c0fa311f944ce28465b9fae46daa5dd3dbd67b1c164b2e1f209e0` and `3192c16f1e73d459033ecda95c950d82af1a9a5dad2ecc5b8653c7afaa410de5`. `west8 west pair8` 173.99 / 79.625 **missed**; `shifted` near southern edge, `still` no pair in centre. Do not treat as confirmation at play height. `ground0 crossground` 185.31 / 80.375 original control captured only.
* `env OPENBLAS_NUM_THREADS=1 python3 -B tools/landscape/proof.py` 0.850 s incl claim, rechecks writer, reader evidence, saved site distances and eight-file inventory; emits **review only** `P/pair8.json`, not full playback. All six companions and TGA byte-identical. No manual edits to files.

XYZ | nearest route | Basic | Depth | lane
---|---:|---:|---:|---:
6521,4938,257 | 1101 | 2243.4 | 753.7 | 5654.4
6390,5605,253 | 970 | 1632.3 | 914.9 | 6082.2
−4559,−5925,253 | 861 | 1797.3 | 1797.3 | 739.1
−4268,−5422,253 | 1152 | 2375.1 | 2375.1 | 616.5

Minimum to command 4813, claim 5625.1, reserve 6289, road/rail 2710.2, cut 1468, edge 5919. Tightest paid margin only 3.7 beyond design buffer; veto on any visual or physical encroachment. At lead time-box, candidate layer/mark/export comparisons and western close view **outstanding**; keep original active.
