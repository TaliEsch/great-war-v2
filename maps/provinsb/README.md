# provins-d1 · SHARED Save As

`provinsb/save` opens `V2_PROVINS_D1_FLAIX_1916` from the dry source. [Procedure](../first-saves.md). TED `221d08cfde4eb0a38a7a18759ff6b08c462b81641e03d8565a193f3f6d1f2a66`.

1. Keep the first battlefield, `FAR_20X22_MAP_05`. Load its 1916 ground as the parent, not a regenerated opening.
2. Advance 480 rows south. Keep the 240 captured rows including the rim.
3. Move the captured headquarters to (7220, 8420). Preserve the stock army sides.
4. Keep the [surveyed lanes and settlements](../provins/README.md). No extra roads on the captured strip.
5. Leave the captured brush in place. Preserve the height of each inherited prop relative to the terrain.
6. Keep the water and road approaches open as surveyed. The strip check found no changed water cells or flooded road samples in play.
7. Keep living cover. Blocking woodland occupies 9.17% of the middle band.
8. Recheck the four flags, both headquarters, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. Take the farm road through Flaix or follow the longer highway past the high shoulder. The woods screen the approaches but leave the field tracks open on both sides. No play claim.

## Reproduction

Use the [production procedure](../production.md) with the registered layout, yard fringe, the survey mask `f548f65bbe95d0d5ca21efaf5926faa78da8f23f91d58dc1054a0a915e773813` and projected styles `97295964209d8557b05f22ba153d44a1bfa1603a5a0673f717831e78b721f074`. Pass `--places ../provins/provins-d1-places.json` with stock bounds. Use survey 4 geodata. Supply stock ground and scenery, not a custom parent directory.

## Ground review

Independent review by Claude (Coordinator), 1 January 2027, board 19761. The colours and relief blend into the stock terrain. The dry check connected 76 points including 66 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The largest offset error among 374 inherited passive objects is 0.000141 units.

Private evidence, SHA-256:

- Stock terrain: `766d4809d57a389d074e4df9afb154e249e1b7708d367bc9c4eaf91907da1dff`
- Relief beside stock: `a49c40e9e4f2a916b7288e54a333807bde5ce0f128359401ea9ed4cb8d395ec4`
- Paint beside stock: `75eb5900536f90b1ad35cdacf2ca968ffbf7e7ebbe78dbb85154408e67feb586`
- Reviewed sheet: `746ce9f2c25c50092f5b0e47bff1688715a411b574639c6103b2db5f92915d47`
- Parent receipt: `d0fd14abe19cc95e812ba4a0375c5f429303e439714a297fe58b35e6abe3782c`
- Strip, water, scenery and lanes: `045f3d907589d701218732979d5ff8201c9c90884f5193d64ad5287ea66105be`
