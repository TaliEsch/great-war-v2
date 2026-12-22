# Repository quality tools
## Interface
- The Commission VM alone may call Add/Remove Strategic Region Effect for the construction lock. No currency, event-start or extension access. Only the isolated upkeep campaign VM adds `PGServer.Modify_Player_Currency` for [one payment per side per month](../../docs/tests/longwy.md). Limit its reports to eight keys through the stock strategic manager. No custom dialog, direct event-start, AI, build or regional-effect writes there.
- [Token](../../docs/tests/token.md) has six named restart calls. C2 and [C3](../../docs/tests/advance.md) share Carry and Return. Only Revisit and Advance request omission of copies. Sweep reads only the stock result. Place requests a Basic. Only the separate Line VM adds network creation and a read of the main battle timer. Pin both creation booleans in each adapter. No timer writes. Place reads health and occupancy, not balances. The shared `beach` VM reads visit, players and Supply only, with no bridge. Only `landing` may call the five-argument [site query](../../docs/tests/landing.md). It checks IDs, logs and consumes packets. No PGServer, placement or health writes. Only the isolated `paint` VM may write and check `c3.paint` on the first field. No other keys there. No refunds, ownership changes or moves in these TEST VMs. Only [Wound](../../docs/tests/damage.md) may set HP. It can also read HP and occupancy and log. Deploy can wrap only the phase and stock trench timer callbacks. Check arity and reject the setter in all other probes. Only `V2_TESTEntrench` in its own `entrench` VM can call `Misc.GiveTacticalSupply` (LuaLS pins 24). All other probes reject it. Only Links reads `Get_Trench_Links` by numeric ID. Only Claims reads the terrain mask by coordinates and region name by bit index. No direct bridge or imports there. Advance must specify region 32 and depth 2. No generic invocation, file access or new player permissions.
- Only `V2_TESTSwitch` can register, queue and release the named start cue or pass the explicit five strings; `V2_TESTDefault` is restricted to the one-string form of the same redirect. Neither can load, set ownership or move objects.
- `tools/check` owns the gate; CI uses it for every PR. Run from the repository root. It accepts parts (`c`, `lint`, `tools`, `maps`); CI runs one parallel job per part, and no arguments run everything.
- `install-lua DIR` and `install-clones DIR` provision pinned Linux executables under the same owned mode-0700 venv (absolute path). Install once, before running offline checks.
- `check-lua` runs luacheck and selene. Only the TEST phase adapter can shorten the initial timer. Only the isolated TEST command VM can request HQ destruction. Only the TEST offer VM sees `AIEventTest`, restricted by LuaLS to the German surrender request. HUD handles are strings. The separate Approach VM can read the defence manager and stock role data, report to console and write TEST rows; no direct order, kill or purchase API. Only the private route VM may pair the skirmish tick with a regular-company scan, position and ID readback; no order or reward API. The separate wallet VM can wrap layout and read currency, reserve and population but cannot change them or call results. `check-types` runs LuaLS on project sources only. The tactical persona receipt and wire/control-point helpers run under the pure policy without host names.
  Put the pinned `bin` on PATH. LuaLS checks tracked Lua 5.1 through Hint in isolated scratch VMs. `luarc-exports.json` adds docs only for shared `mod/.../lua/V2/` globals and returned APIs,
  including Mechanics. Document parameters and return slots; use a doc line for no-arg void exports.
  This extra pass excludes private locals, tests and harnesses. Ordinary type checks still apply. The Bread entry has its own VM for report listeners, one timer, opening checks and the literal Amiens event. No balance setters. Drill alone can combine both wallet readings with the deployment timer. Parapet can ask only `V2_TURN_AT_X`. Neither VM can spend, build or use the link.
- Install Ruff with `uv pip install --python "$TWWF_CHECK_ENV/bin/python" --require-hashes -r tools/lint/ruff.txt`.
- `check-c` gates C/C++ (placement, binaries, suppressions, clang-format, zig `-Werror`, strict clang-tidy);
  `engine/` targets Windows, `tools/` Linux. Install `c.txt` like Ruff, with `--only-binary :all:`.
- `tools/lint/quality format|check|ruff` applies formatting, verifies it, or checks all tracked Python.
  Ruff also checks public class, method and function docstrings in `tools/twwf`, `tools/maps/mapformat` and `tools/maps/{drive,isolate,mapio,screen,variant}.py`; only this pass
  excludes private helpers and the tests and harnesses directories.
- `pr-open` runs `preflight BRANCH` from master. The gate rejects unformatted branches. It needs the named branch checked out and tracked files clean. No commit for an unchanged tree.
- `TWWF_CHECK_ENV` resolves from the caller before changing directories; default: main checkout `work/checks`. Ruff-only mode needs no Lua tools. Refuse unresolved merges or tracked symlinks.
## Invariants
- All tracked Python, Lua and C/C++ are in scope, including helpers, tests and harnesses. C/C++ only in `engine/` or
  `tools/`; vendored code in `engine/third_party/<name>/` with LICENSE and provenance, never linted.
- LuaLS 3.19.4 misses direct table methods. Its parser projects static exports onto the supported
  local-function form, preserving original locations. Controls require both clean and missing docs.
- Check each literal campaign registration separately; iterating merges unlike types in LuaLS.
- Only `V2_TESTOffset` may request a Y change. Check arity and numeric target; no direct object search, clock edit or ownership setter. The shared Settlement library has no host globals.
- Only private `V2_TESTSalvage` can request `Set_Owner_Player` (two references). Check denial in all other probe VMs; no scoring, point, kill, clock or direct getter privileges here.
- Preserve the restricted Lua 5.1 game environment; no host library access for mechanics. Only `V2_TESTBounds` can read the playable rectangle. `V2_TESTWork` can read named command objects and collect by classification for the Dig and Sites positive controls. The isolated `V2_TESTSites` formatter has no host globals. The Joints formatter shares its empty host. Only `MapScripts/V2_Joints.lua` can collect at a connection point. No player, server or mutation APIs.
- The dedicated `V2_Handover` VM can query trench occupants and manage a game timer, never override scoring or issue unit orders. Host Lua is restricted to offline replays. M1 splits strategic, tactical and common receipt scripts. No stock manager writes, player orders or cross-role globals; check both negative probes and per-file host declarations.
- Formatting is automated before PR submission; CI independently checks, never reformats.
- No suppression, violation baseline, skipped files, disabled checks or deleted tests.
- Config changes need a `lint-config` title, review, and may only get stricter.
- Local stock inputs always come from main. Worker `work/` links never receive output. Missing inputs fail.
- Passing this gate does not certify gameplay or replace independent review.
## Side effects
- Setup downloads pinned dependencies outside version control, never game files.
- Keep private caches, temporary inputs and reports out of source control.
- PR preparation may create a single `style: format` commit on the named author branch only.
- Local checks stay offline. CI provisions pinned tools only in its temporary venv.
- No game, editor, profile or Steam access. Only local data/API and sample checks read private reference data. Vulture, jscpd and their negative controls run with the gate; mutation testing is a separate report-only user timer. Nightly reports queue; pause mutation for game/editor activity or ≥85°C. Only active time counts.
