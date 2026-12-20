# Deep Front · Step 0 (load-only) & Step 1 (read-only battlefield observation)

## Interface
- [P103b](../docs/tests/E93.md) changed fields but lost the opponent. Step 0 proves the local server loads and releases an inert module; Step 1 observes which battlefield the server selects and the values it decides from, without changing any game state or return value.
- `version.dll` forwards 17 named/ordinal Win64 exports. It resolves the absolute system DLL per call, refuses self-resolution and preserves the callee's last error. Absent `GetFileVersionInfoByHandle` returns 0 / `ERROR_CALL_NOT_IMPLEMENTED`.
- One detached worker started from proxy `DllMain(DLL_PROCESS_ATTACH)` (with an idempotent fallback in forwarded calls), only when the host executable basename is `InstanceServerG64.exe`. Every other process returns immediately without spawning a thread, reading files or writing breadcrumbs. Host and module keep the no-op `entry.cpp`.
- Only `InstanceServerG64.exe` beside the proxy, build 17044257 (full length and OS SHA-256 in `pin.hpp`), may load `TGWV2Host.dll`.
- Sibling `tgwv2_run.marker`: exactly four ASCII lines, LF after each, no BOM, `step=0` or `step=1`. Example with a synthetic directory:

```text
enable=1
step=1
run_id=P105
log_dir=Z:\private\play-evidence\P105\loader
```

- When `step=1`, `version.dll` also reads private `tgwv2_modules\step1.spec` (LF-only ASCII, no BOM, no reparse point, fixed schema v1). Public source carries no build-specific RVAs, prologue byte runs or reverse-engineered struct offsets.

## Invariants
- ID `P[1-9][0-9]*[a-z]?` matches the final run folder. Absolute `Z:` route, at least one component before `play-evidence`, `[A-Za-z0-9_.-]+`, no trailing dots or reserved devices. Directory ≤238 bytes including drive, leaving room for a 10-digit PID.
- Only the `version.dll` leaf accepts ASCII case variation. Directories match exactly. Only `tgwv2_modules` beside the proxy, `TGWV2Host.dll` → `TGWV2_DeepFront.dll`, system-only dependency search.
- Host API v1 checks size and revision. `step=0` queries module ABI v1 and releases both DLLs immediately with zero hooks. `step=1` verifies live PE `SizeOfImage` and exact target prologue bytes before `TGWV2Host.dll` installs one read-only detour via a W^X trampoline; `TGWV2_DeepFront.dll` reads engine memory via `VirtualQuery`-guarded checks, returns the unmodified stock pointer and `*out_marker_index`, and restores `GetLastError()`.
- Fail closed on every mismatch (pin, path, marker, spec open/read/parse, `SizeOfImage`, prologue bytes, module ABI, unreadable struct or vtable): zero overrides, stock behaviour preserved.
- [Runner boundary](../ARCHITECTURE.md#conditional-engine-fallback): the guard alone must verify physical paths, DLL identities, private marker, private spec and new evidence directory outside the install, prevent aliases/substitution and prove restoration. Neither the marker nor the spec is authentication.

## Side effects
- A private thread reference keeps the proxy alive until `FreeLibraryAndExitThread`. No waits on caller or loader lock in `DllMain`.
- Non-server processes stay silent. Inside `InstanceServerG64.exe`, failures before creating `step<0|1>-<pid>.log` (or loading `TGWV2Host.dll`) emit one `OutputDebugStringA` line (`tgwv2:step<0|1> pid=<decimal> fail=<stage> err=<decimal>`) with no paths or usernames and preserve `GetLastError()`.
- **Step 0 (`step0-<pid>.log`):** two ASCII lines, LF terminated, flushed and closed immediately:

```text
utc=<YYYY-MM-DDThh:mm:ssZ> process=InstanceServerG64.exe pid=<decimal> revision=<40-lowercase-hex> build=17044257 trigger=attach marker=1 path=1 match=1 pin_err=0
host=1 host_abi=1 module=1 module_abi=1 hooks=0 shutdown=1
```

- **Step 1 (`step1-<pid>.log`):** two header lines written under the host log lock before any event, followed by one flushed ASCII `event=observe` line per battlefield selection call (`override=0` always):

```text
utc=<YYYY-MM-DDThh:mm:ssZ> process=InstanceServerG64.exe pid=<decimal> revision=<40-lowercase-hex> build=17044257 step=1 trigger=attach marker=1 path=1 match=1 pin_err=0
host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=observe hooks=1 hook_err=none armed=1 shutdown=0
utc=<YYYY-MM-DDThh:mm:ssZ> event=observe seq=1 stage=preview caller_rva=0x<hex> reverse=0 obj_id=<u32> front=<u32> read=ok rida=<i32> region=<i32> faction=<ALLIED|GERMAN|UNKNOWN> cur_stars=<i32> max_stars=<i32> depth=<i32> front_age=<i32> battle_count=<i32> marker=<i32> stock_map=<NAME> stock_crc=0x<08x> inst_valid=1 override=0
```

When Step 1 fails closed before arming, `armed=0`, `hooks=0`, host/module are released (`shutdown=1` if loaded and freed), and the log is flushed and closed immediately. When armed (`armed=1 shutdown=0`), the host remains resident and flushes every `event=observe` line immediately so launcher termination loses no bytes.
