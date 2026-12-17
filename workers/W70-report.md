# W70 · Thionville trench reader · offline

- [Reader and row key](../tools/lua/README.md): `read(2420,-1180)` → e.g. `B02 2420,-1180 @90 F1 001 0/1`. Faction1 owns it; Faction2 has the sole company. No claim about who built it or who won.
- Build 17044257: `Design/Misc.lua:610–637` radius pattern; `Libs/PGGame/{ObjectManipulation.lua:24–85,163–293,Players.lua:122–133,TGWUtils.lua:79–101}` for centre, states, owner and counts. Iterate directly to reject overflow.
- [Synthetic replay](../tools/lua/work.lua), Lua 5.1 and LuaJIT, with and without stock sandbox: snapped and multiple centres, owner/occupant disagreement, destruction, duplicate/stale refs and failed reads. No native restoration or game evidence.
- Lead: wire into TEST only. Compare blank → paid → occupied at expiry against the earliest pre-build return and deployment. `none` means no match returned, not proof of erasure; a matching row alone cannot exclude reconstruction.
