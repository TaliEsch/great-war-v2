# W34 · w/W34 · documentation only
- 4bdb2d0: `maps/README.md`, five field folders and three `editor/` folders; `mod/Data/luaversions/current/lua/MapScripts/README.md`.
- Reviewed unchanged `tools/twwf/{,tests/}README.md` (ee00733) and Lua `V2/{,Mechanics/}README.md`. Tactical migration remains open; no strategic write adapter.
- Inventory: 14 module folders, 22–33 lines each; checked headings and 90 relative links. Of 56 step files, 43 match registry pins; the other 13 are Belleau evidence only.
- Lead follow-up: `tools/twwf/README.md:9` needs two `run/view` arguments to show a comparison (`screen.py:353–361`); one only loads the baseline.
- Also disclose the preflight service stop under Side effects (`isolate.py:94–105,276–277`). The merged admission and running rule is valid CPU Tctl below 92°C.
- No game/editor, simulation or balance trial. No change to code, map inputs or packaging. No in-game claim.

## Lead drift check · 22 and 29 Dec
- On clean master set `L=mod/Data/luaversions/current/lua`; set `BASE` to the W34 squash for 22 Dec, then the recorded 22 Dec audit tip for 29 Dec.
- `git ls-files tools/twwf maps "$L" | grep -v '/README.md$' | xargs -n1 dirname | sort -u` lists candidate folders. Flag missing contracts, missing sections, broken links or lengths outside 20–40 lines.
- `git diff --find-renames "$BASE" HEAD -- tools maps mod` includes consumers, tests and registrations. Compare changed inputs, defaults, errors, state, outputs and pins to examples and negative controls.
- Flag stale guarantees, undocumented modules, untested branches and behaviour changes without same-branch README edits. Record HEAD, findings, owners and `tools/check` evidence under the lead's milestone review.
