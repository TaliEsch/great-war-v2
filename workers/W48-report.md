# W48 · Offline LuaLS gate

- From root with W46 `bin` on PATH: `tools/lint/check-types` (LuaLS 3.19.4, Lua 5.1, through Hint).
- 58 tracked Lua files in isolated scratch VMs. Six shared modules changed only by annotations and spacing.
- Every run requires two integer type errors plus exact positive/negative controls for all three doc diagnostics.
- Shared V2 globals and returned APIs only: pinned LuaLS AST projects direct/nested methods and aliases onto supported signatures. Static exports, not runtime-generated APIs.
- W53: 152 doc findings are eight methods: `valid` and `step` in `Mechanics/{crises,front_memory,orders,preparation}.lua`. Annotate parameters and all return slots. No core doc gaps.
- Private fixtures: documented methods and partial private/test/harness helpers accepted. Removing docs from core and rule exports failed at original lines. No gameplay or API edits.
- Other rollout findings: 262 on this run, including 199 in `tools/lua/front_memory.lua`, four in Hooks and four in TESTFinish; optional-side counts vary. No baseline.
- Campaign sees Core and pure rules; pure sees Core types, not campaign bindings. Mutations to first and second rule IDs, versions and receipt types rejected separately.
- Rejected wrong host fields/arguments, cross-VM globals, symlinks, missing VM and incomplete zero-exit reports. TESTState clean; deliberately invalid getter rejected.
- Host records model project uses, not engine verification. No game or host install. Lead: integrate with single cleanup; preserve nonzero exit and file/line output.
