# First production Save As · 14 fields

Historical record. [River fields](ridge-saves.md) supersede the three Château-Thierry sets and
Thionville D3, including their movement counts. Ten other sets are unchanged.

Lead only. A Save As here rebuilds navigation, not the terrain. Each field's
README lists the ten checks, the input terrain digest and the recipe.
`a` is depth zero, `b` depth one, `c` depth two and `d` depth three.
The period verdict and the editor slot were agreed at 21:29 and 21:32 UTC,
24 December. This is not launch permission for a game or another session.

Use the [isolated crossing procedure](bezonvaux/README.md). From the verified
private editor take a fresh room, `quentin/init` and ready readback before
moving its six roots. Use the heavy scheduler and `tools/maps/studio/launch`
for each call, one at a time. No double lock. In the private crossing room only,
stage a clean TED and its SHARED SOB and CPD from [production](production.md),
plus dry GPD `c0421e36dc06311a74b93c9b97fa23705e57ac33129e7882fc0b83f0406d59ec`.
Use independent files, `_SRC_SHARED` for the three sidecars. Check the
manifest and record before hashes. Never open the game or a real prefix.

The recipes reuse the clicks and title checks of the private Metz pilot,
`map-save-steps-kept/metza/save.steps` (SHA-256
`bde22d20c4e4a5464d3f7b776f25cd4ced52e5f4cf1f299dad5e1dd84e71bcbc`).
Substitute the registered map name only. Run
`tools/maps/studio/launch TAG NAME/save`. Never edit or save the TED. Check
titles and images with `mapio.readback`, inspect the readback frames and check
`mapio.temperatures`. Stop on any unexpected file, change to an input or
altered CPD. Archive each set separately and leave the staging directory
empty between calls. Keep the original and saved layer hashes, verify the
native mesh against the movement mask, and check any outer bounds rounding
against the source before using a saved object layer. A clean editor readback
alone does not show that troops can move or that a campaign can load the map.

## Accepted sets · 24 December

- Verdun: [D0](verduna/README.md), [D1](verdunb/README.md), [D2](verdunc/README.md), [D3](verdund/README.md).
- Meaux: [D0](meauxa/README.md), [D1](meauxb/README.md), [D2](meauxc/README.md).
- Metz: [D1](metzb/README.md), [D2](metzc/README.md), [D3](metzd/README.md).
- Château-Thierry: [D1](chateauthierryb/README.md), [D2](chateauthierryc/README.md), [D3](chateauthierryd/README.md).
- Thionville: [D3](thionvilled/README.md), following Ornes.

Use `wave-` and the field code for the original receipts. A busy guard stopped
Thionville before launch. The approved retry used `wave2-thionvilled` after
checking the staged hashes again. Claude accepted the five corrected road
connections at 23:00 UTC. Use only the later `road-` receipts for `metzb`,
`verdunb` and `thionvilled`. The eleven other sets did not change.

### Reconstruct the six files

Use `finish.members` on the clean field. Take the TED, TGA and CTRL SOB
unchanged. Require the recorded Save As, unmodified inputs, an identical
backup of the saved SOB and three independent SHARED outputs. The CPD did
not change. Use the saved GPD, not the dry input. Read the saved SOB with
`sob.Objects`. Check the source and save have identical regions, cells,
slots, object identities and horizontal positions. Allow less than 0.011
units of vertical rounding. If any bound moved, require at most half a cell
(20 units), then call `bounds` with the original two vectors. It reparses
the result and rejects any unrelated change. No hand edits. In a fresh
private directory `route.art` must accept exactly the six `land.json` pins.

### Navigation evidence, not a play result

All 14: plane 36 matched the movement grid without ambiguity. All eight
entrances remained in the reserve. On every one of the 13 meshes each
command and objective is within four cells of the main open component.
On 15 and 17 every entrance and site is **in** that component. Measured by
rasterising triangle coverage at cell centres, excluding Brush, Pit and
outside cells, and labelling four-connected components. This does not
show that a particular unit can path there or that a trench will fit.

On 13–18, the only overlaps with those excluded cells are on 15 and 17:
2,843 at Vionville (`metzb`) and 661 on Côte 305 (`thionvilled`) on each
mesh. All are copied edge
reserve cells (lane 2). The parent has Brush and Movement together there.
The new field keeps Brush but does not block movement. No Pit or outside
cell is involved. Keep those counts in the report. Do not extend that
explanation to another mesh, map or cell without checking its actual parent.
