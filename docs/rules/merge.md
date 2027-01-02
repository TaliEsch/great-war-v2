when: before you open, fix, review or merge a pull request, or push anything toward master
paths: .github/**, tools/check, tools/lint/**, REVIEW.md

- Only `../pr-open <branch> "type(scope): summary" --why "…"` and guarded `../pr-merge <branch>` (normally automatic) may touch GitHub. No direct push, `gh` or manual master merge.
- Give the owner 1–3 plain-English sentences on the problem or goal, not the implementation; same reason first in the squash.
- Fix findings and immediately `../pr-open <branch> --why "…"` again, even for older briefs. High must be fixed; fix quick low/medium or record PR and reason under Known debt.
- Submit code with `../pr-fast LABEL <branch> "type(scope): summary" --why "…"` from a clean worktree: the full local `tools/check` on the integrated branch runs beside the GitHub check and the review, and a hold blocks the merge until it is green on that commit. No repeat for docs, comments or lint only. Lead checks shared interfaces.
- The bot squashes automatically absent high/medium findings; it requires exact-tip `gemini-review` (docs-only precheck or Gemini approval) and `check` success. No bypass, force-push or deletion of master. Squash, start follow-ups from master.
- Reuse `tools/twwf` and the Lua core. Update changed module README contracts (20–40 lines, Interface/Invariants/Side effects) with behaviour.
- Conventional Commits. Branches `lead/<topic>` or `w/<id>` from master. To update active branches merge master into them.
- Strict lint: no suppressions, deleted tests or baselines. Config PRs require `lint-config` in the title and may only tighten.

Read: [REVIEW](../../REVIEW.md), [lint tools](../../tools/lint/README.md).
