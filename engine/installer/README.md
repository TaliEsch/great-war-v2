# Great War V2 Native Installer

Standalone C++20 installer for the Great War V2 native engine component (`version.dll` proxy + `tgwv2_modules/` DLLs and `.spec`/`.maps` files).

## Interface
- `engine/installer/target_build.spec` — pinned target game build metadata (process name, PE32+ image size, timestamp, file size, CodeView PDB GUID/age, and SHA-256). No game-build constants are hardcoded in C++ headers.
- `engine/installer/build.sh [windows|linux|all] <absolute-out-dir>` — offline builder using `$TWWF_CHECK_ENV` (`ziglang 0.17.1`) with `umask 077`. Requires an explicit non-symlink absolute output directory outside the checkout and `work/`.
- `TGWV2-Setup.exe [install | uninstall | status] [--game-dir <path>] [--steam-root <path>] [--payload-dir <path>] [--workshop-dir <path>] [--build-spec <path>] [--force]` — Windows x64 (`x86_64-windows-gnu`, static runtime, `asInvoker` manifest) and Linux x64 (`tgwv2-setup-linux`) CLI + interactive menu.
- `engine/installer/install-linux.sh` — Steam Deck / Linux Desktop Mode wrapper that invokes `tgwv2-setup-linux` and prints the Proton `WINEDLLOVERRIDES="version=n,b" %command%` launch option.
- Offline test suite: `TWWF_CHECK_ENV="<abs-checks>" python3 -B -m unittest tools/engine/test_installer.py -v`.

## Invariants
- Fail-closed build verification against `target_build.spec` before any write; mismatches refuse without modifying the target directory.
- Requires the complete Step 4 payload (`version.dll`, `tgwv2_modules/TGWV2Host.dll`, `tgwv2_modules/TGWV2_DeepFront.dll`, `tgwv2_modules/TGWV2_LuaBridge.dll`, `tgwv2_modules/step2.spec`, `tgwv2_modules/step2.maps`, `tgwv2_modules/bridge.spec`, `tgwv2_modules/carryover.spec`), rejecting symlinks, unsafe relative paths (`.`, `..`, `\`, absolute/drive paths), and collisions with `TGWV2/tgwv2_install_journal.json` or `tgwv2_modules/workshop.spec`.
- Publishes `version.dll` **last** on install (after any generated `tgwv2_modules/workshop.spec`) and removes `version.dll` **first** on upgrade/uninstall.
- In-place upgrades back up all previously journaled files, deactivate the old `version.dll` first, remove obsolete files and empty obsolete directories, and atomically replace `TGWV2/tgwv2_install_journal.json` without pre-deleting the existing journal (`MoveFileExW` on Windows, `rename` on POSIX); any failure rolls back to the prior state.
- Refuses ambiguous multi-library installs, read-only folders, foreign `version.dll` files, and externally modified V2 files unless `--force` is passed.

## Side effects
- `install` writes only the verified payload files, generated `tgwv2_modules/workshop.spec` (when `store_dir` and `workshop_root` resolve safely), and `TGWV2/tgwv2_install_journal.json` inside the target game directory (using a transient `TGWV2/.tgwv2_upgrade_backup` directory during upgrades that is removed on completion or rollback).
- `uninstall` deletes every journaled file (starting with `version.dll`), deletes `TGWV2/tgwv2_install_journal.json`, and prunes empty installer-created directories, restoring the game directory byte-for-byte to stock.
- `status` is strictly read-only.
- `build.sh` writes compiled binaries only to `<absolute-out-dir>` with mode `0700` and cleans up its temporary scratch/Zig cache on exit.
