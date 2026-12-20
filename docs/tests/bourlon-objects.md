# Bourlon · sparse evidence · 16 Dec 2026 (W20)

> **Historical W20 (16 Dec) sparse evidence.** Pre-W33 tool paths mentioned below (`tools/bourlon*`, `tools/relief_alt`, `tools/landscape`) were consolidated under [tools/maps/](../../tools/maps/README.md); treat as historical evidence, not a runnable CLI guide.

[Decision and limits](../designs/bourlon-objects.md) · [package](../../workers/W20.md) · pre-W33 `tools/bourlon_objects/` (superseded by [tools/maps/mapformat/sob.py](../../tools/maps/mapformat/sob.py))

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

Every job takes a **fresh** heavy wait/claim, nice 19 CPU 0, one render thread. One foreground `/home/tali/Tali/AI/GreatWar/editor-lock --game` per editor (exclusive coordination flag, **not** a game invocation): dispatch requires flock on `game.lock`; as W19, use the coordinator's built-in flock plus both slots rather than wrap another lock. More restrictive than ordinary two-slot scheduling. Retain parent locks, verify fdinfo, take local work lock. Process and service guards from `tools/maps/studio/isolate.py:21–96`; namespace-side mount/affinity checks in `preflight.py`; fresh private display, no host IPC/network. `prepare` hard-links **only** checked immutable Data from the authorised path (`tools/bourlon_finish/gate.py:14–40`), independently copies writable files. Overlay Data read-only **after** private game bind. Private prefix, empty underlying Custom_Maps, read-only map mount for reopens. CPUQuota 65%/10 ms, uclamp ceiling 200, below 62 °C in lock and inside namespace, kill at 85 °C or lost sensor (`tools/maps/studio/watch.py:9–35`), 120 s short/240 s tall driver deadlines. No hot retries.

Setup notes: VC cabinet reader warned of 9152 extra bytes; extracted MFC hash matched pin. First inert run caught archive extraction resetting private `x/` to 0755, fixed that directory only. Five guards in 0.339 s on final prelaunch run (manifest/links, inert locks, mounts and heat stops); geometry/intake precheck without editor. Boot `P/runs/boot` ready at 30.29 s, end 30.66 s, peak 81.125 °C. Editor times below use driver clock; temperatures sampled Tctl, not package power.

## Height

Lead drop `/tmp/opencode/v2-w20.pdbhaz_0`, 1,988-byte manifest `47fbfef465fd49b94098e608276e3012d24b06ef8ba5c3c533575add98647d22`. Recheck `P/checkpoint/manifest.json` plus all 12 entries and directory tree, 0700/0600 single-owner, no extra files or aliases. `P/sparse` contains only seven flat basenames: TED, both SOBs and their matching CPD/GPD pairs. Not the superseded SPARSE saves. No reliance on old route screenshots to identify the field. `tools/bourlon_finish/heightcheck.steps:1–35`, SHA256 `6e934f55d2b3cb00e7546c2d0047ce7f452e28a5549d2c8c7a1a500cccecb291`, **y=999** height export, not map Save As.

**Handoff**: `/home/tali/Tali/AI/GreatWar/twwf-wt-W20/tools/bourlon_objects/private/work/height/out.png`, 33,314 bytes SHA256 `abaceef2e8a18cf5f628edb01102e93fede28cc05610dfc5be5a142d6b6f7cb1`. Adjacent `proof.json`, 11,611 bytes `ec8266e319001b93c9f94f3fc3e6dbc24b7f5f816dbbafc6095e6d1ad6ffdd75` includes every file hash, telemetry summary and per-object errors. Directory 0500, files 0400. Copy the PNG by exact length and hash as height evidence **only**; no new mod file. Originals at `P/runs/h1/`: `overlay` and `complete` (seven unchanged SHA256s, latter file hash `544958bb450d7a22469a32659b8442e23665d1aa83acedf46b1627c28bfbeef0`), `steps`, `console`, `open`, `terrain`, `object`, `shared`, `movement`, `heights`, `export`, `exported` (each screen .png + window tree .txt). `bank.py` requires all commands including end and a live editor at teardown, RGB screens and matching titles including both Open dialogs, TED alone, TED + SHARED at 59.87 s, Save As at 92.36 s, same pair after export. Wine OLE marshal and prefix-copy diagnostics in logs, not clean logs. No crash or modal timeout. 99.70 s, 199 thermal samples, start 52.875 °C, peak 81.125 °C, bank 0.352 s.

All **572,354** pixels neutral RGB 683×838. Using `tools/maps/fields/relief.py:12–33`, `tools/maps/bourlon2/terrain.py:15–17,55–77` and `tools/bourlon_finish/field.py:30–42`: W14 Z×1110/255−570, then scale from zero to design peak, same orientation. Mean absolute difference **0.545275** byte, max **0.990997** (bounds 1/1.01). Both XML lists via `tools/maps/fields/intake.py:72–98`, `tools/maps/editor.py:22ff`, `tools/maps/skirmish.py:102ff`: 10 control + 20 shared including flags, no role review flags. Compare non-spawner names/XY to saddles anchors and parent offsets separately. At all 30 saved XY, max |SOB Z − W14| **0.014706** world units (<0.02); max |SOB Z − decoded export| **1.247170** (quantised). Reproduces W18 independently. This is not a fresh 272-point deployment survey, path test, balance simulation or gameplay validation.

## Objects only · duplicate

XML search is **not** an editor test. Independent dictionary cross-check (prepared offline, outside the prefix). From `tools/bourlon_objects`:

```bash
set -eu
umask 077
mkdir private/work/xml
dest=$PWD/private/work/xml
(
  cd "$HOME/.steam/debian-installation/steamapps/common/TheGreatWar/ModTools/src/xml"
  set -- GameObjectFiles.xml Objects Special_FX Effects
  test -z "$(find "$@" -type l -print -quit)"
  find "$@" -type f -iname '*.xml' -exec cp --parents --no-preserve=mode -t "$dest" {} +
)
pdftotext -layout private/work/game/TerrainEditorData/EditorManual.pdf private/work/manual
./job dictionary2 python3 -B catalogue.py
# Only after banking height:
./job duplicate python3 -IB gate.py catalogue
./job guards5 python3 -B -m unittest -v
./job o1 editor objects
./job review python3 -B review.py o1
```

First copy command had invalid find syntax, corrected with `-t`. Initial scan stopped on lower-case `name` in Special_FX (0.167 s); normalised attribute keys. `P/xml/GameObjectFiles.xml` SHA256 `3d3c5c029ff02ae0f105bcbe3abf11c70acf8d14aa915d52055b70d32501889d`, lines 233–236 include both prop dictionaries. `catalogue.py` follows the 159 distinct File references, parses 2,655 ObjectTypeClass entries (not assumed unique), searches name, variant and AssetName/.alo text for 23 broad substrings, including false positives. 0.326 s. `P/dictionary.json` SHA256 `6125adb39c24cf950653755cdf7741bc89f8737b6b286731f73db42ed6c6b1e2` has results and individual file hashes. All 276 hits lack direct PositionComponent and variant: 275 Decoration from Props_Test and one palm-tree night sky (`Objects/Props/Skydomes.xml:67`). Not proof that other names or engine defaults are impossible.

* `P/xml/Objects/Props/Props_Test.xml:1373–1623`: 19 `p_tree_Cluster_*` entries (seven live/size variants and twelve destroyed variants), Decoration. For 00 the summer/fall model, winter alternative, scale and client IsOpaqueNonOccluding are under ActorAnimationComponent. No positive evidence for a static placeable SOB type. Dead cluster at 768–779 even has ToppleComponent.
* `P/xml/Objects/Misc/Markers.xml:13–46`: start markers have position, but no explicit PlaceableByEditor is required in the base marker's own definition. Thus we don't filter by presence of that attribute alone. `Objects/Props/Destroyable/Props_Base_Destroyable_Object.xml:10–42,439–454`: barn derives from DestructibleProp template with PlaceableByEditor **and** TrackPassability true. Search control only, not a substitute.
* `P/catalogue` is a new seven-file copy, not a link to sparse. `catalogue.steps` SHA256 `c832dbc09763539e35fa27eb99cac394c7f380ac210f7eff2f56b35d20150b8a`: same open sequence, tall mode; Objects tab at (1236,62), upper search (155,121), select text, type, wait, capture. No choice confirmed, terrain click, save or Props interaction. First added pin inserted in wrong tuple, caught on inert import; corrected, six inert tests in 0.113 s including recipe restriction.

**Objects decision: stop before placement.** `P/runs/o1`, 131.13 s, 262 Tctl samples, 58.000 °C start, 81.125 °C peak (outer gate first observed 72.625 °C and waited). `complete` identical to h1; SHARED still `6aef642fef262efc41faff393f21b9d94f3789007ea762816ec26b5cb8dfdff7` (SOB), `a1bf7959ed3b4b5fd24917763c6c3427f784755f07f89e6ddb49122656058b07` (GPD). `P/o1-screens.json` SHA256 `337a52892a7c0fc7cef2776e8aef511084dc208c64b4808da8c409efb6716153` indexes all screen, window tree, overlay and console SHA256s. `review.py` rechecks the input, recipe, command log, titles, modal, dictionary, equality of ten result crops and distinct controls. Initial receipt 0.327 s, then added crop check: re-run refused overwriting receipt (0.772 s); now compares existing receipt byte-for-byte, 0.804 s. No editor retry.

Read `objects.png` (upper pane), `search.png` (unfiltered) then `q_<term>.png` and `.txt` in recipe order. The results are in the centred **Search Tree** window (533×463 at 534,582), not the unchanged top-left pane. Inspected both text and rows, Wild Card mode, both match checkboxes on, Search ALO Names off. `P/o1-terms.png` (input strips, SHA256 `5283e1f035ba0e40081d06129f10127b072029ccb4fb1f9fda6d747c70288e49`), `P/o1-queries.png` (row strips, `4d6243a4868a0b2bce045fa468517c9b1f98ba2f2be48ab81150b98395928424`, first slot unused).

* First control `MARKER_PLAYER_START` showed the marker plus its FACTION1_NO_HQ alternative. Last control `P_FARM_BARN_00_DESTROYABLE` showed one barn. Neither control licenses placing that object. The first demonstrates a suffix match; don't assume middle-of-name matches.
* Between them, **zero displayed rows** each for `TREE`, exact candidate `P_TREE_CLUSTER_00` (`q_P_TREE_CLUSTER_00.png` SHA256 `86aabee5d958918fdc163add82d77162e14968a37c1d0c8edf8dc7754d729145`), `CLUSTER`, `FOREST`, `WOOD`, `BIRCH`, `BUSH`, `HEDGE`, `GROVE`, `ORCHARD`. Result areas (551,617) to (1034,932) exclusive pixel-identical. Targeted tests in this build, not exhaustive enumeration of arbitrary aliases. The independent substring scan above includes mixed-case internal matches and model references.

No evidence of a supported nonblocking woodland **Object**. No new SOB, before/after branch, movement or region change, second-reopen claim, design change or balance experiment. Keep W18's sparse evidence separate from any future visual or gameplay experiment.
