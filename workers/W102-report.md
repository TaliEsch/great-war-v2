# W102 · Field record and drills

- `carry.lua` (2,722 → 1,761 lines) keeps the ordinary archive, packet codec, contacts, delivery and event. `with_drills` extends a copy. `V2_Carry_Advance` owns the wound, strip, paint and first march; `V2_Carry_Return` owns holds, recovery, later crossings, detachment and scripted pair validation. No sibling imports.
- Only Carry settlement kits and explicit harness drills load both factories. Standalone Rampart and both player seats use bare Carry. No changes to pinned adapters, player module lists or lint settings.
- Lua 5.1 comparison against the original `test_carry` and `test_after_battle` fixtures: byte-identical outputs for 255 packets, 109 claims and 10 stamp pairs. All 732 recorded results matched after sorting table keys and removing only the source location from holdover errors. Committed exact ordinary/128-row packet, stamp and validator isolation checks.
- Offline: scheduled `tools/check` at `ef32dc00` including front, memory, breach and all three Verdun modes. Rechecked all 108 package tests after integrating `9025d2c0`. No game or editor. Lead retains the sealed two-seat replay.
