# What touches the trench behind X?

Before a paid turn, check which neighbouring trenches we must keep connected. [The first placement](advance.md#first-placement--20-dec) returned one Basic, not its neighbours. A drawing, a socket at the right height or a route through another trench cannot identify a direct attachment.

**One untouched May deployment.** On clean master under heavy, `python3 -B -m tools.finish --TEST joints`. General **V2_TEST joints**, FIELD / JOINTS, 13 mod files, 15 hashes. No extension, camera, Begin, payment, digging or other order. Only [P118](../../workers/P118-contract.md), first Allied attack on Thionville. No feature credit. Not a C4 attempt.

## Read the deployment HUD

The [Sites](sites.md) pages now replay one snapshot of three Basic firing trenches at the first stock objective setup. Read rows two and three together. Order may wrap. Record every ID and bit. The IDs apply only to this battle.

- `X links +n self 00` and `X #id 3380,13220`. The extra count excludes X and the two Basic neighbours. Each position rounds to the nearest unit. Internally all three must be within one unit per axis, German, facing south (270° within half a degree), alive, undamaged and garrisonable. No occupancy or HP claim.
- `W #id 1460,13220` and `X>W ab W>X cd`. Each digit describes **one native connection point**, 0 then 1. `10` means the other trench occurs only at point 0, `01` only at point 1. `00` means not returned at either, `11` at both. The first pair reads X, the second reads W. Never assume which point is west.
- `E #id 5300,13220` and `X>E ab E>X cd`. Require single-ended, reciprocal attachments to both neighbours, at **different** ends of X. No self-hit. Every point union must equal an independent all-points query on the same trench.
- One `+i #id X>ab` and `C x,y` (base) or `C01 x,y` through `C05 x,y` pair per extra communication trench. This measures the X end only. More than four extras: count but no partial list. No missing, unknown, repeated or double-ended contacts for full acceptance. No inference of an empty strip from zero hits.
- `Sites / setup` and the original `V2_TEST T0 Y? M0 local A/B 1253/1195`. Check field identity, costs, controls and logs separately. `??` is a failed reading, not `00`; `X links ?` with `Check line` means the census could not establish the three positions. A clear miss can rule out this reader without proving the ground has no connections.

Build 17044257: `lua/pglua/Libs/PGGame/ObjectManipulation.lua:98–109` (collector), `lua/lua/AI/AITarget.lua:96` (all points), `Trench_Firing_Basic.xml:1918–1933` (two points), `lua/lua/TrenchTemplates/FAR_20x25_MAP_02_TMP_NORTH_00{0,1,2}.lua` (expected centres). Use the [native reader](../../mod/Data/luaversions/current/lua/MapScripts/V2_Joints.lua), not pathfinding. No placement, renumbering or terrain changes.
