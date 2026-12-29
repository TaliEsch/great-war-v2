when: before you start, hand over, rotate or dispatch a lead or worker session
paths: workers/**, HANDOFF.md, /home/tali/setup/twwf-start-worker.sh

- The lead dispatches `workers/ID.md` via `/home/tali/setup/twwf-start-worker.sh ID`; at most 10 busy, unlimited total, at least 6 GB free. Two game copies at most, only via the testers. Loads may overlap. Coordinate exits. After merge `/home/tali/setup/twwf-remove-worker.sh ID`.
- Never write through `work` symlinks. Use the heavy scheduler for builds, checks, sims and runs.
- Lead owns all runners, test tools and any future authorized install guard. Read `../RUNNER-SAFETY.md` before changes. Claude audits; contact only for owner decisions or real blockers.
- Stuck: after 20 consecutive game actions without progress or 8 failed coding attempts on one issue, stop and write "what failed / one change", then try the change if safe. Another 8 coding failures: fresh worker with notes. Safety stops always win.
- At existing checks, if the same chat repeats a corrected error, record both references and the correction once. Rotate that role at the next idle handback. Exclude one-offs, retries, changed evidence, waits and tooling failures. No added check or pause. Preserve normal intervals, the Coordinator’s ten-hour minimum and direct chat. See [owner rules](../../OWNER-DECISIONS.md#active-rules).
- Lead updates both overview files (PLAN, ARCHITECTURE) with plan or structure changes, not just at handoff.
- `HANDOFF.md` is rewritten at each handover, not added to: state, open work, next step, about 400 words. Run results go on their `docs/tests` page only.
- A worker reads AGENTS.md and its brief only. A brief names the cards it needs.

Read: [worker rules](../../workers/README.md), [HANDOFF](../../HANDOFF.md).
