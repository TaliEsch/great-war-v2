[W79 · Can the pair get back from Y or X?](../docs/research/ai-study.md#w79-can-the-pair-get-back-from-y-or-x)

- Offline only, private build 17044257. No CM09 claim coordinates or measured capture duration. Compare releasing the HQ pair at Begin, not inferred reactions.
- Heavy Python 3 controls: 108 combinations of centre distances 4300/4400/6000/8000/12000/16000/16700/18000/20000, speeds 165/205/315, assumed windows 15/30/60/90. Advance by speed/2 every 0.5 s until gap ≤0; compare steps to ceil(2 × nonnegative gap/speed). Arrival at loss is not early (16700,205,60).
- `X/Attributes.xml:4–9`, `GameConstants.xml:35,1580`, French member `Objects/Units/Allies/Unit_INF_French_00.xml:358–59` and formation agent. Conditional maxima, not measured pace.
- Reproduce with `tools.maps.editor.read_sob` on `SampleMods/SkirmishTestMap` and `TerrainEditorData/ModSampleFiles/MyNewMap_01_00/Phase01Mod_Data` `*_ALLIED_CTRL.sob`: XY Euclidean distances between named child flags and southern `MARKER_PLAYER_START` (Manual:2556,3037–58); subtract both tracking radii, none at reserve origin. Divide by 205, round once.
- CM09 check: all pairwise XY distances across `FIRING_TRENCH_BASIC*` entries in `L/TrenchTemplates/FAR_20x25_MAP_02_TMP_{SOUTH_000_PLAYER,NORTH_000}.lua` (`INSTANCE_TRENCH_LIST.lua:91–99`); these are template requests only.
