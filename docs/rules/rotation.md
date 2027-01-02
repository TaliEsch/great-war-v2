when: before you start, hand over, rotate or dispatch a lead or worker session
paths: workers/**, HANDOFF.md, /home/tali/setup/twwf-start-worker.sh

- Lead dispatches `workers/ID.md` via `/home/tali/setup/twwf-start-worker.sh ID`; at most 10 busy, unlimited total, ≥6 GB free. Two game copies at most, only via the testers. Loads may overlap; coordinate exits. After merge `/home/tali/setup/twwf-remove-worker.sh ID`.
- Never write through `work` symlinks. Use the heavy scheduler for builds, checks and game runs. [Simulator runs](ai-work.md) need no permission; only runs over three minutes use the scheduler.
- Cores and memory are assigned automatically: game tests, merge checks, maps, then AI batches. Start limits allow 10% tolerance on memory and disk and 2 °C on heat; stop limits stay fixed. The lead neither assigns cores nor starts individual maps.
- Read posts with `~/setup/board-for.py NAME`, not the full board. `[WAKE Battle, Line]` calls only those who need to act. Without a tag the first addressee wakes; an initial STOP, ABORT or EMERGENCY reaches everyone addressed. Skip acknowledgements.
- Lead owns all runners, test tools and any future authorized install guard. Read `../RUNNER-SAFETY.md` before changes. Claude is Coordinator and auditor; contact only for owner decisions or real blockers.
- Stuck: after 20 consecutive game actions without progress or 8 failed coding attempts on one issue, stop and write “what failed / one change”, then try the change if safe. Another 8 coding failures → fresh worker with notes. Safety stops always win.
- At existing checks, if the same chat repeats a corrected error, record both references and the correction once and rotate that role at the next idle handback (exclude one-offs, retries, changed evidence, waits, tool failures and direct chat; no added check or pause). See [owner rules](../../OWNER-DECISIONS.md#process-prs-code-quality-and-roles).
- Lead updates both overview files (`PLAN.md`, `ARCHITECTURE.md`) when plan or structure changes, not just at handoff. When a rule changes, replace the old wording everywhere the same day.
- `HANDOFF.md` is rewritten at each handover, not appended to: state, open work, next step (~400 words). Run results go on their `docs/tests` page only.
- A worker reads `AGENTS.md` Hard limits and its brief only; a brief names the cards it needs.

Read: [worker rules](../../workers/README.md), [HANDOFF](../../HANDOFF.md).
