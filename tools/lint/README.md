# Repository quality tools

## Interface
- `tools/check` owns the gate; CI uses it for every PR. Run from the repository root.
- `install-lua DIR` provisions pinned Linux executables below a private check environment.
- `check-lua` runs luacheck and selene. `check-types` runs LuaLS on project sources only.
- The lead integrates the formatter and Ruff; the rollout is not complete until the gate is active.
- `TWWF_CHECK_ENV` identifies the tool environment. Never use the owner's Steam installation.

## Invariants
- All tracked Python and Lua are in scope, including helpers, tests and developer harnesses.
- Preserve the restricted Lua 5.1 game environment; no host library access for mechanics.
- Formatting is automated before PR submission; CI independently checks, never reformats.
- No suppression, violation baseline, skipped files, disabled checks or deleted tests.
- Config changes need a `lint-config` title, review, and may only get stricter.
- Missing tools and broken diagnostics fail the gate. No silent fallbacks or ignored errors.
- Passing this gate does not certify gameplay or replace independent review.

## Side effects
- Setup downloads pinned dependencies outside version control, never game files.
- Keep private caches, temporary inputs and reports out of source control.
- PR preparation may create a single `style: format` commit on the named author branch only.
- No network during checks, game launches, editor launches or profile access.
- Static vulture/jscpd checks run with the gate; mutation testing is a separate report-only user timer.
- Nightly checks must skip game/editor activity and unsafe temperature, leaving the checkout alone.
