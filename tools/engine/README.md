# Engine offline tools (Steps 0, 1, 2, 3, and 4)

## Interface

From a clean repository root under heavy admission, set `TWWF_CHECK_ENV` to the absolute pinned [check environment](../lint/c.txt). Use umask 077 and an owned physical 0700 disk directory outside the checkout and shared work area. No symlink components.

- `tools/engine/build "$private/fresh"` — absolute, nonexistent output under that directory. Builds the guarded [Step 0–4 extension](../../engine/README.md) (`version.dll`, `tgwv2_modules/TGWV2Host.dll`, `tgwv2_modules/TGWV2_DeepFront.dll`, `tgwv2_modules/TGWV2_LuaBridge.dll`). No install step and no private spec or map-table files included.
- `tools/engine/test "$private"` — separate synthetic Wine run covering Step 0 load/export scenarios, Step 1 read-only observation/fail-closed hook scenarios, Step 2 depth >= 2 map-swap and fail-closed guard scenarios, Step 3 SaveLoad-safe Lua bridge / cross-VM KV / fail-closed prologue scenarios, and Step 4 combined carry-over primitive / occupied-trench refusal / tactical-return vs manual-reload scenarios. Use simple ASCII components and enough room for the marker path. Requires the isolated headless Wine binaries and GNU binutils on the development host.
- `tools/lint/check-c` separately enforces the C++ gate. None of these commands verifies gameplay.

## Invariants
- The builder archives only named production inputs from the clean revision; compiler environment is empty except fixed tool and private scratch settings. No alternative pins, compiler options or test switches accepted as input.
- Zig 0.17.1 targets x86_64-windows-gnu, C++20, no CRT startup. Four eight-argument exports use the pinned MinGW template symbols in `version.def` (`version.cpp` and `version.def` are frozen after Step 0).
- `audit` is internal to the builder. It checks PE architecture, exact export names and ordinals (`version.dll` 17 exports, `TGWV2Host.dll` `tgwv2_host_get_api`, `TGWV2_DeepFront.dll` `tgwv2_module_carryover`, `tgwv2_module_get_info`, `tgwv2_module_observe`, and `tgwv2_module_swap`, `TGWV2_LuaBridge.dll` `tgwv2_module_bridge` and `tgwv2_module_get_info`), system-only imports, revision, production fingerprint, Step 0/1/2/3/4 marker strings, absence of debug/TLS directories and unwanted strings, and that `VirtualProtect`/`VirtualAlloc` stay absent from `version.dll`, `TGWV2_DeepFront.dll`, and `TGWV2_LuaBridge.dll` (only `TGWV2Host.dll` installs the atomic near-relay trampolines). These are regression checks, not a substitute for review.
- Tests first build production, then change **only a disposable archived copy** of the pin for the synthetic executable. The test fingerprint must be absent from production.

## Side effects
- Successful build leaves only `version.dll`, `tgwv2_modules/TGWV2Host.dll`, `tgwv2_modules/TGWV2_DeepFront.dll`, and `tgwv2_modules/TGWV2_LuaBridge.dll` (0600). GNU `mv` publishes the staged directory by rename only, without replacing even a late empty destination. Never package or commit binaries.
- Test uses a new temporary home, prefix and Wine server without desktop variables. No game or existing prefix. Teardown targets only that server; inspect scratch if interrupted.
- The fake exercises Step 0 proxy exports/unload, Step 1 atomic hook installation and read-only observation, Step 2 depth >= 2 instance lookup/override and fail-closed guards, and Step 3 SaveLoad-safe Lua bridge attachment, read-only `V2Engine` proxy, `Ping`/`Get_Info`/`Log`/`Safe_Invoke`/cross-VM `KV_*` primitives, `log_only` enforcement, and API/hook prologue fail-closed guards, comparing per-process evidence byte for byte or requiring silence. This cannot establish Proton routing, real server activity or clean game shutdown.
