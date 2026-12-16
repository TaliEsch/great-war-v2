# W47 · offline Lua gate

- Run `tools/lint/check-lua` from root in the `tools/check` environment with Selene 0.33.0 on PATH. The driver sets both complexity caps to 15. Lead replaces the legacy Lua lint and sandbox blocks with this call at rollout.
- Selene uses luacheck’s resolved per-file policy; only named offline harnesses get Lua 5.1. Missing tools, host/TEST leaks, read-only writes, unknown paths, unused arguments/variables/values, shadowing and a 121-character line were exercised in private fixtures.
- Master `447f458` (53 Lua): strict driver exits 1. Luacheck 86: 42 complexity (12 under mod/), 31 length, 9 unused, 4 shadowing. Selene 1,802: 1,062 multiple statements, 693 missing assertion messages, 34 complexity, 5 `_G`, 4 shadowing, 3 unused, 1 unbalanced assignment.
- Isolated #48 (`79a444b`, 55 Lua): TEST state scoped separately from finish. Legacy invocation clean on 23; strict counts 87 / 1,834 (+1 length, +24 multiple statements, +7 assertion messages, +1 `_G`).
- Route diagnostics to the single cleanup worker after formatting. No source cleanup, host install or gameplay here.
