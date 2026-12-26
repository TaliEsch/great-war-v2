# Thionville · reproduce the private editor saves

## Depth 3 · Grémilly–Azannes water

[Water layout](d3-water.json) follows the Thionville survey (© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL) and the valleys on IGN’s *Carte d’État-Major* (1820–1866, Licence Ouverte 2.0). The period sheet supports the western valley, not two distinct channels all the way to the border. Keep the [saved Ornes](../ornes/land.json) `Region_Water_00` throughout the overlap, including the eastern pond inlet and open crossings. Wet terrain alone misses the brooks.

- After the 22,400 shift, the last captured row (Y −6900) has water at X −11640…−11560 and 2360…2480. At Y −6880 Curémont continues through X −11580 and the Orne through 2470. Normal widths 80 and 60 reproduce all seven cell centres. Both remain passable.
- The western traces share one inlet, fork on new ground and reunite at the T05 crossing. Ravin des Renards joins farther north. Curémont bends east of flag X at D65. The Orne leaves east; Curémont leaves north. No new inland sources.
- Checked the layout against the period overlay, clean road splines and movement cells. T05, T01, T02 and T06 remain open. This is a layout check, not an editor save or play-test.

## Retired test workflow

> **Retired after 18 Dec separate-map decision** (VALE/RIDGE single-terrain TEST workflow). Active Slice 2 map recipe: [maps/bezonvaux/README.md](../bezonvaux/README.md); paired code contract: [tools/maps/thionville/README.md](../../tools/maps/thionville/README.md).

## Interface
Use a fresh physical editor checkout as in [isolation](../../tools/maps/README.md). Supply private editor inputs (`work/{proton,game,x,home,inputs,prefix}`, empty prefix), the independently copied Belleau archive at `package.KITS['belleau']` under `work/`, and no old portal files. No profiles. From its root, `umask 077`; each line below under a separate heavy claim (lead only, one game or editor globally). Abort at the first problem.

```bash
python3 -B -m tools.maps.thionville.author height
tools/maps/studio/launch df-init quentin/init
tools/maps/studio/launch df-heights thionville/create
tools/maps/studio/launch df-generate thionville/generate
tools/maps/studio/launch df-reopen thionville/reopen
python3 -B -m tools.maps.thionville.author layers
tools/maps/studio/launch df-valecontrol thionville/valecontrol
tools/maps/studio/launch df-ridgecontrol thionville/ridgecontrol
python3 -B -m tools.maps.thionville.author reserve
tools/maps/studio/launch df-valesave thionville/valeground
tools/maps/studio/launch df-ridgesave thionville/ridgeground
python3 -B -m tools.maps.thionville.readback
```

## Invariants
- `V2_QC_PORTAL` here is only a dry transport for the Thionville height, not a second St Quentin field. Reopen and compare heights before copying the terrain. Preserve the six region declarations and untouched bits. Use the planned bounds on both layers.
- Do **not** use the source GPDs. Save As retains SHARED spawn bytes, regenerates navigation, and unexpectedly resets both vertical bounds to ±15540. `readback.assets()` restores two literal Vector3 values per SOB **in memory only**; it requires the uncorrected saves and prints the corrected file pins when run as a module. Native link indices can change across saves.
- [Reserve band](../../tools/maps/thionville/README.md): check both lips and x=+12440 in game. The east seam cell is excluded. A dry mesh or painted reserve is not a wall or a build permission.

## Side effects
- `author` creates a new image and source layers and replaces only the two untouched SHARED source CPDs at `reserve`. The wrapper writes private traces, images and editor output. `readback` writes no files.
- Optional visual diagnostics `thionville/{vale,ridge}{inspect,ownership}` reopen a final SHARED without saving. Keep zoom separate from Save As: one combined attempt stayed on the movement view. No game launch, settlement or promotion.

**Replay the data conversion.** At the conversion commit, under heavy in the same physical workspace as [P30](../../workers/P30.md), with the same native inputs, private ModTools source and `TWWF_CHECK_ENV`, compare the **entire** deterministic ZIP. Pin Lua, guide and revision bytes to the original. Temporary comparison only; never launch it.

```python
import os, tempfile
from pathlib import Path
from tools.twwf import package
with tempfile.TemporaryDirectory(dir=package.WORK) as tmp:
    _, sha = package.ground_archive('aeda3f6f0918d892ca37610d3860792c9896e3ed', Path(tmp), Path(os.environ['TWWF_CHECK_ENV']) / 'usr/bin/lua5.1')
    if sha != '0b822e0420e19093fb1e37284a067215af297ffd5ca15a368e913ce2db02c8e7': raise SystemExit('not P30')
```
