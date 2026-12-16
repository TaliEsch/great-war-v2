# Bourlon · sparse evidence · 16 Dec 2026 (W20)

[Decision and limits](../designs/bourlon-objects.md) · [package](../../workers/W20.md) · [scripts](../../tools/bourlon_objects/)

## Private stand

`P=/home/tali/Tali/AI/GreatWar/twwf-wt-W20/tools/bourlon_objects/private/work` (local evidence only, keep out of git and builds). Host Python 3.14.4, NumPy 2.3.5, Pillow 12.1.1, bwrap 0.11.1, xdotool 3.20160805.1. Private standalone TerrainEditor 0.204.822194 DX11, Proton 11.0-3 build 1795447021, Xvfb 2:21.1.22-1ubuntu1.3, software WineD3D. Pins in `prepare`/`gate.py`. No client access or game. Inner checkout at `f8ec246553c558fdf3a45ab38a0ad68181164058` (W14 geometry, W18 recipe, shared driver); outer `work` link never used. Reproduce from clean assigned checkout with those sources and the exact lead drop, fresh private directories, host prerequisites and launch authorisation **only**:

```bash
umask 077
B=tools/bourlon_objects
git check-ignore -v "$B/private/work/probe"
git clone -q --no-local --single-branch -b w/W20 . "$B/private"
cd "$B"
(cd private && git checkout -q --detach f8ec246 && printf '\n/work/\n' >>.git/info/exclude && git check-ignore -v work/probe && mkdir work)
./job prepare ./prepare
./job guard3 python3 -B -m unittest -v
./job boot editor init
./job h1 editor height
./job bank python3 -B bank.py h1
```

Every job takes a **fresh** heavy wait/claim, nice 19 CPU 0, one render thread. One foreground `/home/tali/Tali/AI/GreatWar/editor-lock --game` per editor (exclusive coordination flag, **not** a game invocation): dispatch requires flock on `game.lock`; as W19, use the coordinator's built-in flock plus both slots rather than wrap another lock. More restrictive than ordinary two-slot scheduling. Retain parent locks, verify fdinfo, take local work lock. Process and service guards from `tools/editor/isolate.py:21–96`; namespace-side mount/affinity checks in `preflight.py`; fresh private display, no host IPC/network. `prepare` hard-links **only** checked immutable Data from the authorised path (`tools/bourlon_finish/gate.py:14–40`), independently copies writable files. Overlay Data read-only **after** private game bind. Private prefix, empty underlying Custom_Maps, read-only map mount for reopens. CPUQuota 65%/10 ms, uclamp ceiling 200, below 62 °C in lock and inside namespace, kill at 85 °C or lost sensor (`tools/editor/watch.py:9–35`), 120 s short/240 s tall driver deadlines. No hot retries.

Setup notes: VC cabinet reader warned of 9152 extra bytes; extracted MFC hash matched pin. First inert run caught archive extraction resetting private `x/` to 0755, fixed that directory only. Five guards in 0.339 s on final prelaunch run (manifest/links, inert locks, mounts and heat stops); geometry/intake precheck without editor. Boot `P/runs/boot` ready at 30.29 s, end 30.66 s, peak 81.125 °C. Editor times below use driver clock; temperatures sampled Tctl, not package power.

## Height

Lead drop `/tmp/opencode/v2-w20.pdbhaz_0`, 1,988-byte manifest `47fbfef465fd49b94098e608276e3012d24b06ef8ba5c3c533575add98647d22`. Recheck `P/checkpoint/manifest.json` plus all 12 entries and directory tree, 0700/0600 single-owner, no extra files or aliases. `P/sparse` contains only seven flat basenames: TED, both SOBs and their matching CPD/GPD pairs. Not the superseded SPARSE saves. No reliance on old route screenshots to identify the field. `tools/bourlon_finish/heightcheck.steps:1–35`, SHA256 `6e934f55d2b3cb00e7546c2d0047ce7f452e28a5549d2c8c7a1a500cccecb291`, **y=999** height export, not map Save As.

**Handoff**: `/home/tali/Tali/AI/GreatWar/twwf-wt-W20/tools/bourlon_objects/private/work/height/out.png`, 33,314 bytes SHA256 `abaceef2e8a18cf5f628edb01102e93fede28cc05610dfc5be5a142d6b6f7cb1`. Adjacent `proof.json`, 11,611 bytes `ec8266e319001b93c9f94f3fc3e6dbc24b7f5f816dbbafc6095e6d1ad6ffdd75` includes every file hash, telemetry summary and per-object errors. Directory 0500, files 0400. Copy the PNG by exact length and hash as height evidence **only**; no new mod file. Originals at `P/runs/h1/`: `overlay` and `complete` (seven unchanged SHA256s, latter file hash `544958bb450d7a22469a32659b8442e23665d1aa83acedf46b1627c28bfbeef0`), `steps`, `console`, `open`, `terrain`, `object`, `shared`, `movement`, `heights`, `export`, `exported` (each screen .png + window tree .txt). `bank.py` requires all commands including end and a live editor at teardown, RGB screens and matching titles including both Open dialogs, TED alone, TED + SHARED at 59.87 s, Save As at 92.36 s, same pair after export. Wine OLE marshal and prefix-copy diagnostics in logs, not clean logs. No crash or modal timeout. 99.70 s, 199 thermal samples, start 52.875 °C, peak 81.125 °C, bank 0.352 s.

All **572,354** pixels neutral RGB 683×838. Using `tools/fields/relief.py:12–33`, `tools/bourlon2/terrain.py:15–17,55–77` and `tools/bourlon_finish/field.py:30–42`: W14 Z×1110/255−570, then scale from zero to design peak, same orientation. Mean absolute difference **0.545275** byte, max **0.990997** (bounds 1/1.01). Both XML lists via `tools/fields/intake.py:72–98`, `tools/maps/editor.py:22ff`, `tools/maps/skirmish.py:102ff`: 10 control + 20 shared including flags, no role review flags. Compare non-spawner names/XY to saddles anchors and parent offsets separately. At all 30 saved XY, max |SOB Z − W14| **0.014706** world units (<0.02); max |SOB Z − decoded export| **1.247170** (quantised). Reproduces W18 independently. This is not a fresh 272-point deployment survey, path test, balance simulation or gameplay validation.
