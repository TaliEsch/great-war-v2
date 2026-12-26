# File and folder names

Read this only when you create a file or folder. A working rule from Tali (24 Dec), not a gate: no lint or build step enforces it. Existing names stay unless two of them clash.

The game sees one flat list of names, so the name itself says where a file belongs (the [BEM](https://en.bem.info/methodology/naming-convention/) idea).

**Game files** (`mod/`, test kits, maps, textures)
- `V2_<Area>_<Part>[_<Variant>].lua`: area is the mechanic, part its job, variant a side or case. Example: `V2_Carry_Data`, `V2_Front_Allied`. CamelCase words, single underscores, no dots.
- Never the same name twice, ignoring capitals and folder, across the mod, its kits and the base game. In P218a a request for `Mechanics/history.lua` got `V2/History.lua`. A file that replaces a base game file on purpose is listed here: `SetupEmptyUI.lua` (thin UI boot hook for the 5th Options `MODS` tab).
- Test kits `V2_TEST_<Area>_<Subject>.lua`. Drivers that are never packed: `test_<area>_<subject>.lua`.
- Maps `V2_<REGION>_D<depth>_<PLACES>_<YEAR>`, plus `_ALLIED` or `_GERMAN` only if the map belongs to one side.

**Everything else**
- A name says what the file does, one job per file. No `new`, `final`, `copy`, `tmp`, `old`, `2`.
- Python `lower_case.py`, tests `test_<subject>.py`; shell tools `lower-case`.
- `docs/tests/<subject>.md`, `docs/designs/<subject>.md`; runs `P<number><letter>`.
- Branch `<who>/<what-it-does>`, its worktree the same with `-`. Studies `gq-<subject>`.

**Folders** go by subject, not by file type: `tools/<subject>/`, `maps/<region>/`. A new top-level or `tools/` folder needs the lead. After a merge, copy out unique files, then the worktree may go.
