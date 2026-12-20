# Step 0 offline tools

## Interface

From a clean repository root under heavy admission, set `TWWF_CHECK_ENV` to the absolute pinned [check environment](../lint/c.txt). Use umask 077 and an owned physical 0700 disk directory outside the checkout and shared work area. No symlink components.

- `tools/engine/build "$private/fresh"` — absolute, nonexistent output under that directory. For [the load check](../../engine/README.md) only. No install step.
- `tools/engine/test "$private"` — separate synthetic run. Use simple ASCII components and enough room for the marker path. Requires the isolated headless Wine binaries and GNU binutils on the development host.
- `tools/lint/check-c` separately enforces the C++ gate. None of these commands verifies gameplay.

## Invariants
- The builder archives only named production inputs from the clean revision; compiler environment is empty except fixed tool and private scratch settings. No alternative pins, compiler options or test switches accepted as input.
- Zig 0.17.1 targets x86_64-windows-gnu, C++20, no CRT startup. Four eight-argument exports use the pinned MinGW template symbols in `version.def`.
- `audit` is internal to the builder. Check PE architecture, names and ordinals, system dependencies, revision, production fingerprint, hook count and absence of debug/TLS directories and known unwanted strings. These are regression checks, not a substitute for review.
- Tests first build production, then change **only a disposable archived copy** of the pin for the synthetic executable. The test fingerprint must be absent from production.

## Side effects
- Successful build leaves only `version.dll`, `tgwv2_modules/TGWV2Host.dll` and `tgwv2_modules/TGWV2_DeepFront.dll` (0600). GNU `mv` publishes the staged directory by rename only, without replacing even a late empty destination. Never package or commit binaries.
- Test uses a new temporary home, prefix and Wine server without desktop variables. No game or existing prefix. Teardown targets only that server; inspect scratch if interrupted.
- The fake exercises the proxy exports and unload, then the script compares per-process evidence byte for byte or requires silence. This cannot establish Proton routing, real server activity or clean game shutdown.
