# Thionville · reproduce the private editor saves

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
