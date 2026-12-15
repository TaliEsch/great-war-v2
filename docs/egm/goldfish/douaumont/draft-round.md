# Claude dispatch · F1 Douaumont surface review

EGM review, uninterrupted direct dispatch. Freeze `docs/designs/douaumont.md` (123 lines) for this round. Give each fresh session **only** its named prompt, not this note, a parent conversation or brainstorm context. Each basename below takes `.prompt.md` as input and `.report.md` as output here. Claude saves the returned text; reviewers are read-only. Keep the original strategy review untouched. All new reports go under `docs/egm/goldfish/douaumont/`. Run stages in order; inside each stage use independent contexts in parallel where possible.

| Stage | Prompt basenames | Stage artifact in this directory |
|---|---|---|
| 5 | `draft5_zoom_out`, `draft5_inventive_catalyst` | `zoom_out_report.md` |
| 6 | `draft6_comprehension` | `comprehension_report.md` |
| 7 | `draft7_design_critic`, `draft7_structural`, `draft7_style` | `critic_report.md` |
| 8 | `draft8_zoom_out` | `intermediate_zoom_out_report.md` |
| 9 | `draft9_implementation_readiness`, `draft9_codebase_details`, `draft9_style` | `implementation_readiness_report.md` |

Join raw reports in the listed order under role labels for each stage artifact; single reports are verbatim copies. Preserve any “No false compromise detected” and both comprehension paraphrases. **Stage 8 needs the complete Stage 5 artifact on disk**; do not substitute any earlier strategy or brainstorm report. Retry a failed reviewer once in a fresh session, then record `Failed Reviewers` and `<name>: not run` rather than filling the gap. If Stage 5 is entirely unavailable flag Stage 8 blocked. No draft edits or resolution between stages. Return the reports to this project and signal completion for consolidation, traceability and EGM resolution.
