# W86 · Hand over HQ

The optional May Allied Thionville objective asks the player to bring a second company into HQ, then free the first alive. Five matching one-second checks by 90 s; no reward, outcome change or retry. [Entry](../mod/Data/luaversions/current/lua/MapScripts/V2_Handover.lua) plus `V2/{Config,Core,Hooks,Log,Store,Util,Mechanics/relief,Mechanics/reliefData}.lua`; no TEST imports.

[Offline replay](../tools/lua/handover.lua) exercises the entry, Core and stock forwarding, including the final second, substitution, loss, unreadable facts and cancellation. Private mode uses build 17044257 sandbox and objective setup. Fresh set per `TGWUtils.lua:121`; a missing ID never counts as leaving. [E21](../docs/tests/E21.md) shows two companies fit, not that this assignment works. Still needs live evidence for row 4, HQ identity, departure readings and timer cadence.
