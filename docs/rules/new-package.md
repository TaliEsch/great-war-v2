when: before you build, name, seal or install a mod package, test kit, add-on or map file
paths: mod/**, tools/package.py, tools/twwf/package.py, tools/lua/V2_TEST*, maps/**

- Lua file names are unique ignoring capitals and folder across the mod, its kits and the base game; the game finds files by name alone. See [NAMING](../NAMING.md).
- Prebuild, check and hash final engine sources in private scratch before sealing; rebuild if any engine input changes ([SANITY](../SANITY.md#new-runs)).
- No game content, binaries or files over 5 MB in git. Only `engine/specs/*.spec` and `*.maps` may be public.
- Signed installer is the sole master switch (no in-game master switch; never put DLLs in the Workshop mod ZIP). Installer source goes through normal review; built DLLs and installer may go in an untagged draft release marked unsigned test build. No tag or public release until Tali says so.
- DLL work is always allowed when needed: expose generic Lua hooks for other mods and keep most gameplay in Lua (battle AI replacement has full DLL freedom).

Read: [runner README](../../tools/runner/README.md), [engine README](../../engine/README.md).
