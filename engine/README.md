# Deep Front · load-only check

## Interface
- [P103b](../docs/tests/E93.md) changed fields but lost the opponent. Before another change, can the intended server load and release an inert module?
- `version.dll` forwards 17 named/ordinal Win64 exports. It resolves the absolute system DLL per call, refuses self-resolution and preserves the callee's last error. Absent `GetFileVersionInfoByHandle` returns 0 / `ERROR_CALL_NOT_IMPLEMENTED`.
- One worker after the first forwarded call. No call means no probe. Only `InstanceServerG64.exe` beside the proxy, build 17044257 (full length and OS SHA-256 in `pin.hpp`).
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
- Failed prerequisites are silent. Reserve a new exclusive `step0-<pid>.log` before loading the host. Never overwrite. Two ASCII lines, LF terminated; example shape:

```text
utc=<YYYY-MM-DDThh:mm:ssZ> process=InstanceServerG64.exe pid=<decimal> revision=<40-lowercase-hex> build=17044257 match=1
host=1 host_abi=1 module=1 module_abi=1 hooks=0 shutdown=1
```

Zero means absent/failed except `hooks=0` (always). `shutdown=1` reports successful queries and both library releases **only**. Flush and close immediately. Missing, partial or stale evidence cannot establish success. Game exit needs separate proof.
