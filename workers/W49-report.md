# W49 · offline reference gate
- `python3 -B -m tools.twwf.game_data --stock work/game/ModTools/src --manual work/web/manual.txt` (defaults); CI: replace both flags with `--project-only`.
- Heavy claim: both modes reported 48 XML links and 18 distinct Lua API symbols; private ~0.5 s CPU. Nine synthetic tests and strict Ruff exercised. No launches or private artifacts.
- Checks `mod/` XML, case-folded typed definitions, collisions, Modify, Variant chains, factions, effects, states, classes, component/entry types, registrations, scripts and project text IDs.
- Stock index excludes unrelated non-XML `Enum` inputs. Unknown project vocabulary fails; not full schema, assets, stock load order, Lua fixture IDs or per-ZIP activation.
- Lua 5.1 + luacheck AST: lexical scope, static imports, map callbacks, PG aliases, literal member access and call vs data. Dynamic API keys and unknown globals fail.
- Private evidence: reachable public bindings from selected pglua roots, sandbox PG fields, single-line manual signatures and required map definitions. CI checks only project-declared dependencies.
- Not argument/signature checking, whole-program data flow, arbitrary callback/table contents, VM availability or gameplay. Extend contracts and tests alongside new bindings.
- Lead: wire both modes into `tools/check` with the existing check environment; full gate, CI and independent review pending.
