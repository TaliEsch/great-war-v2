# Building a Native Add-On (DLL Mod) for Great War V2

This guide shows mod authors how to package a native Windows x86_64 add-on that loads through Great War V2's built-in DLL loader.

> **Security notice:** Native DLL mods run native code with full access to the player's computer — they are **not** sandboxed. Every third-party DLL mod starts **switched off** until the player explicitly ticks it in the **Mod Manager → DLL MODS** tab, confirms the native-code warning, and restarts the game. Great War V2's own built-in features start **on** and cannot be turned off by third-party mod lists.

---

## 1. Workshop Folder Layout

Place your manifest and x86_64 Windows DLL in the root of your Workshop item directory (never bundle `version.dll` or `TGWV2Host.dll` — those ship only through the Great War V2 installer, and never touch game licence or program files):

```text
<workshop_item_folder>/
├── tgwv2_dll.json
└── TGWV2_ExampleHello.dll
```

### Manifest Schema (`tgwv2_dll.json`)

```json
{
  "mod_id": "example_hello",
  "name": "Example Hello Add-On",
  "version": "1.0",
  "dll": "TGWV2_ExampleHello.dll",
  "target_build": 17044257,
  "abi": 1,
  "requires": []
}
```

- `mod_id`: lowercase ASCII identifier (`a-z`, `0-9`, `_`, `.`, `-`, max 64 chars).
- `dll`: plain `.dll` filename in the same folder (no slashes, no `..`, no symlinks/reparse points).
- `target_build`: must match the game build (`17044257`). Mismatches are blocked before load.
- `abi`: must match the loader ABI (`1`).
- `requires` *(optional)*: up to 8 `mod_id` values that must load before your DLL (cycles and missing dependencies are skipped).

---

## 2. Entry Point & Host API (`abi = 1`)

Third-party DLLs load **only** in `InstanceServerG64.exe` (never in `ClientG64.exe`). Export `tgwv2_workshop_init_host`:

```cpp
extern "C" __declspec(dllexport) DWORD __stdcall tgwv2_workshop_init_host(
    const tgwv2::WorkshopHostApi* api, const char* mod_id);
```

Return `1` on success, or `0` to refuse startup cleanly (the loader unloads your DLL and switches it off automatically as `init_failed`).

`WorkshopHostApi` (`engine/workshop_loader.hpp`) provides two bounded init-time helpers (no raw `lua_State*` is passed):

1. **`api->write_log(mod_id, msg)`** — appends one sanitized line (`<= 256` bytes) to `loader-report.txt`.
2. **`api->register_lua_hook(mod_id, hook_name, fn)`** — registers up to 4 string-in (`<= 256` B) / string-out (`<= 512` B) hooks per mod (16 total across all mods):
   ```cpp
   using WorkshopLuaHookFn = DWORD(__stdcall*)(const char* arg, char* out_buf, DWORD out_cap);
   ```
   Return the number of bytes written (`< out_cap`, NUL-terminated) on success, or any value `>= out_cap` (such as `out_cap`) to signal failure/overflow (returning `0` when `out_cap > 0` returns an empty string `""`). Server Lua can invoke registered hooks via `ModStore.call_mod_hook(mod_id, hook_name, arg)` (backed by read-only, save-blacklisted `TGWV2.Mod_Call`).

See the complete working example in `engine/examples/example_hello_dll.cpp` and `engine/examples/tgwv2_dll.json`.

---

## 3. Building & Safety Guarantees

Build an x86_64 Windows DLL with MinGW-w64 (or `zig c++ -target x86_64-windows-gnu`). Because the loader uses `LoadLibraryExW(..., LOAD_LIBRARY_SEARCH_SYSTEM32)`, only Windows `System32` DLLs can be imported dynamically; link C/C++ runtimes statically (or use `-nostdlib` as `tools/engine/common.sh` does) so `libgcc_s_seh-1.dll` / `libstdc++-6.dll` do not cause `load_failed`:

```bash
# Static runtime linkage with MinGW-w64:
x86_64-w64-mingw32-g++ -std=c++20 -O2 -shared -static -static-libgcc -static-libstdc++ \
  -Iengine engine/examples/example_hello_dll.cpp -o TGWV2_ExampleHello.dll

# Or zero-runtime linkage matching tools/engine/common.sh:
zig c++ -target x86_64-windows-gnu -std=c++20 -O2 -fno-exceptions -fno-rtti -shared -nostdlib \
  -Iengine engine/examples/example_hello_dll.cpp -lkernel32 -lntdllcrt -Wl,--entry,DllMain \
  -o TGWV2_ExampleHello.dll
```

- **Default off:** Subscribing alone never loads your DLL.
- **Update re-confirmation:** The loader records your DLL's SHA-256 when enabled. If a Workshop update changes the binary, loading pauses (`Updated - confirm again`) until the player re-enables it.
- **Crash & init-failure recovery:** Returning `0` from `tgwv2_workshop_init_host` or crashing during startup automatically switches off your mod on the next launch and informs the player in plain words in **DLL MODS**, while Great War V2's own built-in features stay on.
