when: before you build, name, seal or install a mod package, test kit, add-on or map file
paths: mod/**, tools/package.py, tools/twwf/package.py, tools/lua/V2_TEST*, maps/**

- Lua file names are unique ignoring capitals and folder, across the mod, its kits and the base game; the game finds files by name alone. See [NAMING](../NAMING.md).
- Prebuild, check and hash the final engine sources in private scratch before the seal; rebuild if any engine input changes ([SANITY](../SANITY.md#new-runs)).
- No game content, binaries or more than 5 MB in git.
- Installer source goes through normal review. Built DLLs and installer may go in an untagged draft release, marked as an unsigned test build. No tag or public release until Tali says so.
- Mostly Lua. Code belongs in the DLL only where it must, with the reason noted. Hooks stay generic for other mods.

Read: [runner README](../../tools/runner/README.md), [engine README](../../engine/README.md).
