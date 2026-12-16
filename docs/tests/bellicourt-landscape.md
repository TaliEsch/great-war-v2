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

`env OPENBLAS_NUM_THREADS=1 python3 -B tools/landscape/clearance.py 6000,5300 6350,5290 6460,5600 -7650,7810 -7650,8170 -4860,-5250 -4240,-5580` (0.842 s wall), 11 tests (0.850 s wall incl startup). Two initial discovery errors (other test_watch ahead on sys.path; appended editor path instead, synced to D). Using exact continuous centre segments, **reject centres** of NW and SW: 284 from a survey link and directly on painted lane endpoint, respectively. NE centre 580 from route; target east part of stain instead. Include all 46 designed links + 10 provisional exits + 6 alternative shoulders (`tools/editor/survey.py:37–71`), controls & parents from supplied XML; independent Basic and Depth runs from `tools/editor/cross_stage.py:34–79`. No W2/W1/game inference, no changed costs or mechanics. A tactical recognition test rather than a simulated balance change: ask lead to locate the east return, western lane and deck from approach height without pausing or relying on the overview; compare with undecorated field, reject misleading silhouettes.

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
