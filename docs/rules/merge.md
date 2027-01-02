when: before you open, fix, review or merge a pull request, or push anything toward master
paths: .github/**, tools/check, tools/lint/**, REVIEW.md

- Only `../pr-open`, `../pr-fast` and guarded `../pr-merge` (normally automatic) may touch GitHub. No direct push, `gh` or manual master merge.
- Give the owner 1–3 plain-English sentences in `--why` on the problem or goal, not the implementation; the same reason leads the squash.
- Submit code with `../pr-fast LABEL <branch> "type(scope): summary" --why "…"` from a clean worktree: the full local `tools/check` runs beside GitHub `check` and review, holding merge until all three are green. Docs, comments or lint-only changes use `../pr-open` with no local check repeat. Lead checks shared interfaces.
- Fix `[high]` findings and immediately resubmit; only open `[high]` findings hold a merge. `[medium]` findings go into the author’s follow-up PR (or Known debt with PR and reason).
- The bot squashes automatically on exact-tip `gemini-review` (deterministic precheck for Markdown-only) and green `check` with zero open `[high]` findings. No bypass, force-push or deletion of master. Squash, then start follow-ups from master.
- Reuse `tools/twwf` and the Lua `V2/` core. Update changed module README contracts (20–40 lines: Interface / Invariants / Side effects) with behaviour.
- Conventional Commits. Branches `lead/<topic>`, `w/<id>` or `claude/<topic>` from master. Merge master into active branches to update.
- Strict lint: no new suppressions, deleted tests or baselines. Config PRs require `lint-config` in the title and may only tighten.

Read: [REVIEW](../../REVIEW.md), [lint tools](../../tools/lint/README.md).
