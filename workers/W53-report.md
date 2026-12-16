# W53 · strict cleanup

- Python, Lua and staged runner helpers now share the strict checks without exceptions. No live runner, game or editor activity.
- Restored fresh layer images, first-free lock selection and malformed Store rejection; covered ctypes signatures, archive metadata and test discovery.
- Offline: `tools/check` 196 + 4; Ruff including shared docs, formatting, luacheck, Selene, Vulture and clone checks clean. LuaJIT compiled 58 sources.
- Synthetic field and simulation outputs matched master across 18 comparisons. Four extra legacy cases require private stock inputs; five map cases skipped by their existing conditions.
- LuaLS: shared types and exports clean; three diagnostics in the separate `tools/lint/selene-std.lua` checker referred to lead. No checker changes here.
- Next: lead review and exact-tip CI. Offline coverage is not gameplay evidence.
