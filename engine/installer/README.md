# Great War V2 Native Installer

Standalone C++20 installer for the Great War V2 native engine component (`version.dll` proxy + `tgwv2_modules/` DLLs and `.spec`/`.maps` files).

## Layout
- `target_build.spec`: pinned target game build metadata (no game-version constants hardcoded in C++ headers).
- `src/`: C++20 source files (`main.cpp`, `installer_ops.*`, `pe_fingerprint.*`, `steam_detect.*`, `journal.*`, `sha256.*`, `version.h`).
- `res/`: Windows manifest (`asInvoker`) and version resource (`installer.rc`).
- `build.sh`: offline builder targeting Windows x64 (`TGWV2-Setup.exe`) and Linux x64 (`tgwv2-setup-linux`) via `$TWWF_CHECK_ENV` (`zig c++`), writing outputs outside tracked source directories.
- `install-linux.sh`: Steam Deck / Linux Desktop Mode wrapper that invokes `tgwv2-setup-linux` and prints the Proton `WINEDLLOVERRIDES="version=n,b" %command%` launch option.

## Behavior
- Fail-closed build fingerprint check against `target_build.spec` (process name, PE32+ image size, timestamp, file size, CodeView PDB GUID/age, and SHA-256).
- Requires the complete Step 4 payload (`version.dll`, `TGWV2Host.dll`, `TGWV2_DeepFront.dll`, `TGWV2_LuaBridge.dll`, `step2.spec`, `step2.maps`, `bridge.spec`, `carryover.spec`).
- Publishes `version.dll` **last** on install and removes `version.dll` **first** on uninstall, leaving the game directory byte-identical to stock.
- Refuses ambiguous multi-library installs, read-only folders, foreign `version.dll` files, and externally modified V2 files unless `--force` is passed.

## Offline tests
```bash
TWWF_CHECK_ENV="$PWD/work/checks" python3 -I tools/engine/test_installer.py -v
```
