# W48 · Offline LuaLS gate

- From root with W46 `bin` on PATH: `tools/lint/check-types` (LuaLS 3.19.4, Lua 5.1, through Hint).
- 57 tracked Lua files; separate scratch VMs for campaign, pure rules, tactical, TEST, probes and harnesses.
- Six V2 modules: annotations and spacing only; compared nonblank, non-annotation lines against HEAD before commit.
- Every run requires two `assign-type-mismatch` errors (string and fractional number assigned to integers).
- Private fixture: clean run; rejected wrong host field/argument, seven cross-VM globals, symlink and incomplete zero-exit report. Untracked malformed Lua stayed outside.
- Cleanup worker: 261 diagnostics across 16 files on the merged run (219 nil checks; 199 total findings in `tools/lua/front_memory.lua`). No baseline.
- `V2/Hooks.lua`: four optional round/start flows after custom validation. `V2_TESTFinish.lua`: 2–4 optional side and two negative scale types. Remaining 251 in offline harnesses, including 11 duplicate-set-field in `test_state.lua`; rerun for lines.
- Review: Core state opaque; regional fields optional. Pure rules see Core types, not campaign bindings. Campaign imports both checked libraries.
- Scratch mutations: wrong rule ID/version and receipt rejected through campaign registration; missing VM and inflated progress totals rejected.
- Merged #48: required `V2_TESTState.lua` checked clean. Private mutations rejected a mistyped getter, finish and offline globals, and a missing state workspace.
- Host records model project uses, not engine verification. W47 enforces per-file permissions. No game or host install.
- Lead: integrate after single cleanup; preserve nonzero exit and file/line output.
