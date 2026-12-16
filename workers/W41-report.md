# W41 · offline staging only · 16 Dec 2026
- `w/W41`, baseline `846b6ea`, code `a2df567175b6`: `tools/runner/game-*`, contract and `tools/twwf/tests/test_runner_input.py`. No deployment or game proof.
- Sources: [brief](W41.md#L3-L7), [owner](../OWNER-DECISIONS.md#L131-L146), host `RUNNER-SAFETY.md` and six named entry scripts only. No live queries, capture, input or profile access.
- Compared with `../game-front-check:5–9`: missing/ambiguous Shell state blocks; require exact game field and stable active ID, same ID after movement. Canonical X 1–1279, Y 1–719, valid button before motion.
- `game-focus` no longer sends Esc or retries activation. Requires one matching window, verified close and foreground. Strict parsing/timeouts may refuse previously accepted desktops. Markers redact app names and resample on restart.
- `game-shot OUT.png` keeps 1280×720 and `-full.png`, invokes existing host capture by interface only. Fresh plain names; private 0700 run under owned, non-shared-write `play-evidence` beside invoked entry. No overwrites or redirected outputs.
- Heavy claim `python3 -B -m unittest tools.twwf.tests.test_runner_input` (3.14.4): 10 offline tests, 6.089 s. Temporary fake-only PATH/HOME, process audit, synthetic PNG headers, mocked parent/time. Initial harness rejected fake absolute spawn; constrained it to the disposable bin.
- Unverified: real GNOME/X reply formats, capture backend, socket, desktop timing. A foreground sample cannot exclude overlays or a change during dispatch. Fresh visual inspection remains mandatory.
- Lead next: full gate and independent exact-tip review; only when idle consider pinned activation preserving entry paths, rollback and a separately dispatched P check. No shared plan or test-contract changes here.
