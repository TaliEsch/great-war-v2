# Deep Front · load-only check

## Interface
- [P103b](../docs/tests/E93.md) changed fields but lost the opponent. Before another change, can the intended server load and release an inert module?
- `version.dll` forwards 17 named/ordinal Win64 exports. It resolves the absolute system DLL per call, refuses self-resolution and preserves the callee's last error. Absent `GetFileVersionInfoByHandle` returns 0 / `ERROR_CALL_NOT_IMPLEMENTED`.
- One detached worker started from proxy `DllMain(DLL_PROCESS_ATTACH)` (with an idempotent fallback in forwarded calls), only when the host executable basename is `InstanceServerG64.exe`. Every other process returns immediately without spawning a thread, reading files or writing breadcrumbs. Host and module keep the no-op `entry.cpp`.
- Only `InstanceServerG64.exe` beside the proxy, build 17044257 (full length and OS SHA-256 in `pin.hpp`), may load `TGWV2Host.dll`.
- Sibling `tgwv2_run.marker`: exactly four ASCII lines, LF after each, no BOM. Example with a synthetic directory:

```text
enable=1
step=0
run_id=P104
log_dir=Z:\private\play-evidence\P104\loader
```

## Invariants
- ID `P[1-9][0-9]*[a-z]?` matches the final run folder. Absolute `Z:` route, at least one component before `play-evidence`, `[A-Za-z0-9_.-]+`, no trailing dots or reserved devices. Directory ≤238 bytes including drive, leaving room for a 10-digit PID.
- Only the `version.dll` leaf accepts ASCII case variation. Directories match exactly. Only `tgwv2_modules` beside the proxy, `TGWV2Host.dll` → `TGWV2_DeepFront.dll`, system-only dependency search.
- Host API v1 checks size and revision. Its probe queries module ABI v1 with the same revision. No hook, game-state change, option parser or detach work.
- [Runner boundary](../ARCHITECTURE.md#conditional-engine-fallback): the guard alone must verify physical paths, DLL identities, private marker and new evidence directory outside the install, prevent aliases/substitution and prove restoration. The marker is not authentication.

## Side effects
- A private thread reference keeps the proxy alive until `FreeLibraryAndExitThread`. No waits on caller or loader lock in `DllMain`.
- Non-server processes stay silent. Inside `InstanceServerG64.exe`, failures before creating `step0-<pid>.log` (or loading `TGWV2Host.dll`) emit one `OutputDebugStringA` line (`tgwv2:step0 pid=<decimal> fail=<stage> err=<decimal>`) with no paths or usernames and preserve `GetLastError()`. Reserve a new exclusive `step0-<pid>.log` after reading `tgwv2_run.marker` and before checking proxy path and build pin; refuse to load `TGWV2Host.dll` unless `path=1` and `match=1`. Never overwrite. Two ASCII lines, LF terminated; example shape:

```text
utc=<YYYY-MM-DDThh:mm:ssZ> process=InstanceServerG64.exe pid=<decimal> revision=<40-lowercase-hex> build=17044257 trigger=attach marker=1 path=1 match=1 pin_err=0
host=1 host_abi=1 module=1 module_abi=1 hooks=0 shutdown=1
```

Zero means absent/failed except `hooks=0` (always) and `pin_err=0` (matched). `shutdown=1` reports successful queries and both library releases **only**. Flush and close immediately. Missing, partial or stale evidence cannot establish success. Game exit needs separate proof.
