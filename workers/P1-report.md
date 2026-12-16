# P1 · Bellicourt retest · 16 Dec 2026

**Refused before launch** under [P1](P1.md). `../real-game-run:21` invokes `editor-lock --game`.
`../editor-lock:8–13` requires `twwf-userdata-guard.sh snapshot` before play and calls `restore` afterward. Neither script confirms an isolated test profile for the whole run.
Separate safety issue: `../real-game-run:33` checks ≥92°C but does not stop on a missing reading.
No runner invocation, staging, profile access, frames or retry. No new observations of movement, crossing Y or ownership; this is not evidence of a blocked route.
Lead notified for operator handoff. Require confirmed isolation and fail-closed temperature checks before the [retest](../docs/tests/day2-results.md#retest--bellicourt-only).
