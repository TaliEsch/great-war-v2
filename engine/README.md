# Deep Front · Step 0 (load-only), Step 1 (observe) & Step 2 (deeper-map swap)

## Interface
- [P103b](../docs/tests/E93.md) changed fields via post-load `Switch_Instance` but lost the German opponent and corrupted HUD Supply. Step 0 proves the local server loads and releases an inert module; Step 1 observes battlefield selection without mutation; Step 2 swaps to a deeper battlefield on the first battle-selection call when and only when the data table exported from Lua maps `(region, depth >= 2, faction)` to a valid tactical instance.
- `version.dll` forwards 17 named/ordinal Win64 exports. It resolves the absolute system DLL per call, refuses self-resolution and preserves the callee's last error. Absent `GetFileVersionInfoByHandle` returns 0 / `ERROR_CALL_NOT_IMPLEMENTED`.
- One detached worker started from proxy `DllMain(DLL_PROCESS_ATTACH)` (with an idempotent fallback in forwarded calls), only when the host executable basename is `InstanceServerG64.exe`. Every other process returns immediately without spawning a thread, reading files or writing breadcrumbs. Host and module keep the no-op `entry.cpp`.
- Only `InstanceServerG64.exe` beside the proxy, build 17044257 (full length and OS SHA-256 in `pin.hpp`), may load `TGWV2Host.dll`.
- Sibling `tgwv2_run.marker`: exactly four ASCII lines, LF after each, no BOM, `step=0`, `step=1` or `step=2`:

```text
enable=1
step=2
run_id=P106
log_dir=Z:\private\play-evidence\P106\loader
```

- When `step=1`, `version.dll` reads private `tgwv2_modules\step1.spec` (`schema=1`). When `step=2`, `version.dll` reads private `tgwv2_modules\step2.spec` (`schema=2`) and the Lua-exported map table `tgwv2_modules\step2.maps` (`schema=1`, LF-only ASCII, no BOM, no reparse points, `depth >= 2` only). Public source carries no build-specific RVAs, prologue byte runs, reverse-engineered struct offsets, or hardcoded region/map rules.

## Invariants
- ID `P[1-9][0-9]*[a-z]?` matches the final run folder. Absolute `Z:` route, at least one component before `play-evidence`, `[A-Za-z0-9_.-]+`, no trailing dots or reserved devices. Directory ≤238 bytes including drive, leaving room for a 10-digit PID.
- Only the `version.dll` leaf accepts ASCII case variation. Directories match exactly. Only `tgwv2_modules` beside the proxy, `TGWV2Host.dll` → `TGWV2_DeepFront.dll`, system-only dependency search.
- Three-layer rule: C++ provides the hook primitive and engine lookup only; which map belongs to which `(region, depth, faction)` comes solely from `step2.maps` (exported from Lua data tables). No Lua VM hook or sandbox loophole.
- Step 2 enforces `depth >= 2` twice (both during `maps.hpp` parse and at call time), always passes Call 3 (`reverse=1`) through untouched, resolves replacement instances strictly via the game's own CRC lookup function after live prologue and singleton vtable checks, validates every candidate pointer (vtable, name, IEEE CRC32, non-strategic flag), preserves `*out_marker_index` when `marker=-1`, and never writes raw bytes into game structs.
- Fail closed on every mismatch (pin, path, marker, spec, map table, `SizeOfImage`, hook or lookup prologue, module ABI, unreadable struct/vtable, `depth < 2`, unknown region, missing map, or strategic map): stock map returned verbatim with a logged reason.
- [Runner boundary](../ARCHITECTURE.md#conditional-engine-fallback): the guard alone must verify physical paths, DLL identities, private marker, private spec, map table and new evidence directory outside the install, prevent aliases/substitution and prove restoration.

## Side effects
- A private thread reference keeps the proxy alive until `FreeLibraryAndExitThread`. No waits on caller or loader lock in `DllMain`.
- Non-server processes stay silent. Inside `InstanceServerG64.exe`, failures before creating `step<0|1|2>-<pid>.log` (or loading `TGWV2Host.dll`) emit one `OutputDebugStringA` line (`tgwv2:step<0|1|2> pid=<decimal> fail=<stage> err=<decimal>`) with no paths or usernames and preserve `GetLastError()`.
- **Step 0 (`step0-<pid>.log`)** and **Step 1 (`step1-<pid>.log`)** formats are unchanged.
- **Step 2 (`step2-<pid>.log`):** two header lines written under the host log lock before any event, followed by one flushed ASCII `event=swap` line per battlefield selection call:

```text
utc=<YYYY-MM-DDThh:mm:ssZ> process=InstanceServerG64.exe pid=<decimal> revision=<40-lowercase-hex> build=17044257 step=2 trigger=attach marker=1 path=1 match=1 pin_err=0
host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none table=1 table_err=none entries=<N> mode=swap hooks=1 hook_err=none armed=1 shutdown=0
utc=<YYYY-MM-DDThh:mm:ssZ> event=swap seq=1 stage=preview caller_rva=0x<hex> reverse=0 obj_id=<u32> front=<u32> read=ok rida=<i32> region=<i32> faction=<ALLIED|GERMAN|UNKNOWN> cur_stars=<i32> max_stars=<i32> depth=<i32> front_age=<i32> battle_count=<i32> stock_marker=<i32> final_marker=<i32> stock_map=<NAME> stock_crc=0x<08x> inst_valid=1 chosen_map=<NAME> chosen_crc=0x<08x> override=<0|1> reason=<token>
```

When Step 2 fails closed before arming, `armed=0`, `hooks=0`, host/module are released (`shutdown=1` if loaded and freed), and the log is flushed and closed immediately. When armed (`armed=1 shutdown=0`), the host remains resident and flushes every `event=swap` line immediately so launcher termination loses no bytes.
