# File and folder naming

Short rules for NEW files. They write down what the repo already does; nothing is renamed now.

## What the research says (public pages)
- BEM `block__element_modifier`: the block name is the namespace, separators show the part. [BEM naming](https://en.bem.info/methodology/naming-convention/)
- Python: "Modules should have short, all-lowercase names." [PEP 8](https://peps.python.org/pep-0008/#package-and-module-names)
- C++: lower case, words joined by underscores, specific names (`http_server_logs.h`, not `logs.h`). [Google C++ guide](https://google.github.io/styleguide/cppguide.html)
- Lua: "Files should be named in all lowercase." [Lua style guide](https://github.com/Olivine-Labs/lua-style-guide)
- Game assets: `Prefix_BaseName_Variant_Suffix`, folders by feature, not by type. [UE5 style guide](https://github.com/Allar/ue5-style-guide)
- Folders by feature keep one subject together; by type is simple but scatters it (blog summary). [Package by feature](https://phauer.com/2020/package-by-feature/)
Adapted, not copied: the game sees ONE flat list of names (BEM's problem), so the area goes into the name.

## 1. Game files (mod/, test kits, maps, textures)
- Lua names are unique ignoring capitals AND folder, across the mod, its kits and the base game. The game looks up by name alone: in P218a (24 Dec) a request for `Mechanics/history.lua` was answered from `V2\history.lua` ("Found file ... in alternate location", Mod_Log_16000.txt:14).
- Only exception: a file that replaces a base game file on purpose, listed by name. Today there is none: no file under `mod/` shares a name with the stock Lua tree. The log lines naming `TGWUtils.lua` show the engine trying three places in turn (`./pglua`, the mod folder, `Data/Scripts`); that is a lookup order, not a replacement.
- The lead's clash check in the kit build enforces this. This page does not add a second one.
- Same for map and texture files.

## 2. One pattern for new game files
`V2_<Area>_<Part>[_<Variant>].lua`. CamelCase words, a single underscore between levels, no dots, no other symbols (the engine already loads `V2_MarchRules.lua`, `front_memory.lua`).
- Area = the mechanic (`Carry`, `History`, `Orders`); Part = its job (`Wire`, `Hold`, `Data`, `Rule`, `Hook`); Variant = side or case (`Allied`, `German`).
- Examples (old, then new): `Mechanics/history.lua` -> `V2_History_Rule`; `History.lua` -> `V2_History_Hook`; `historyData.lua` -> `V2_History_Data`; `Mechanics/carry.lua` -> `V2_Carry_Wire` (+ `V2_Carry_Hold` if split); `carryData.lua` -> `V2_Carry_Data`; `Survey.lua` -> `V2_Survey_Field`; `MapScripts/V2_FrontA.lua` -> `V2_Front_Allied`; `V2_MarchRules.lua` -> `V2_March_Rules`.
- Names say what the file does, one job per file. No `new`, `final`, `copy`, `tmp`, `old`, `2`. Never two names that differ only in capitals.

## 3. Other patterns
- Test kits packed into a game archive: `V2_TEST_<Area>_<Subject>.lua` (old `V2_TESTCarry`; the packer already builds `V2_TEST_<role>_<name>`). Offline drivers (run with `lua5.1`, never packed): `test_<area>_<subject>.lua`. They must never reuse a mod name (`orders.lua`, `survey.lua`).
- Python: lower case, underscores; tests `test_<subject>.py`. Shell tools: lower case with hyphens.
- Maps: `V2_<REGION>_D<depth>_<PLACES>_<YEAR>` (as `V2_MEAUX_D1_ETREPILLY_THEROUANNE_1916`), add `_ALLIED` or `_GERMAN` only if the map is side specific. Folder `maps/<region>/`, lower case.
- Test documents: `docs/tests/<subject>.md`; designs `docs/designs/<subject>.md`. Run names: `P<number><letter>`, one folder under `play-evidence/`.
- Branches: `<who>/<what-it-does>` (`claude/limit-tests`); its worktree is the same with `-` for `/`. Studies: `gq-<subject>`, one per question.

## 4. Folders in the repo
- `mod/` the installed mod only. `engine/` native add-on, specs, installer. `maps/` map sources and `editor.json`. `docs/` rules, designs, tests, archive. `workers/` agent rules.
- `tools/<subject>/`, one subject per folder (OWNER-DECISIONS, 17 Dec): `lint` (gate parts), `lua` (kits and drivers), `maps` (all map tooling), `runner` (game session scripts), `twwf` (packaging, data, tests), `sim`, `engine` (build and spec checks). `tools/check` is the gate entry.
- No new top-level folder and no new `tools/<subject>` without the lead. No game files, saves, keys or private data in the repo.

## 5. Outside the repo (next to it)
- `twwf-extended` main checkout; `lead-`, `claude-`, `gemini-<topic>` worktrees; `gq-<subject>` studies; `play-evidence/P<n>`; `tester1`, `tester2`; `reviews/`; `master-docs` (timer refreshed, never remove).
- A worktree goes after its PR is merged and unique files are copied out; the coordinator checks the worktree table. Never follow or delete `work/` from outside.

## 6. Ten old names worth changing later (not now)
Risks common to all: the kit lists in `tools/twwf/package.py`, `require` strings, and saved games (the sandbox saves its loaded module list, so a renamed module breaks old saves).
1. `Mechanics/history.lua` vs `History.lua`: the live clash (P218a). Low risk for kits; saves hold the module name.
2. `Mechanics/orders.lua` vs `Orders`: same pair, same risk.
3. `Survey.lua` vs `tools/lua/survey.lua`: rename the driver (no save risk).
4. `tools/lua/block.lua`, `crises.lua`, `offset.lua`, `preparation.lua`, `relief.lua`, `salvage.lua`: drivers only; rename to `test_*`. Check `tools/observer.py` and `tools/finish.py` (they name `front_memory`).
5. `tools/lua/front_memory.lua` (named in observer.py line 39).
6. `V2_MarchRules.lua`: named by the map registry and kits.
7. `MapScripts/V2_FrontA/B/C.lua`: map registry and campaign data name them.
8. `V2_TESTCarry.lua` and other `V2_TEST<Name>`: about 56 kit names, listed in `package.py`.
9. `carry.lua` (2,708 lines): rename together with any split.
10. `V2_BELLEAU.lua`, `V2_CAMBRAI.lua`: capitals only; map xml and game menus read them.
