# Champagne · consolidation and traceability

Frozen target: [D4](../../../designs/champagne.md), `457a32e`, L1–109. Ten fresh reviews, no missing reviewers. [Inventive catalyst](draft5_inventive_catalyst.report.md): “No false compromise detected” is a valid result, not a failed review. [Comprehension paraphrases](draft6_comprehension.report.md) preserved. All stage reports remain unchanged.

**3 Blockers, 31 Major, 15 Nit** → 20 coordinated edits. [Resolution proposals and exact replacements](goldfish_review_report.md). Three independent blockers in implementation readiness invalidate automatic approval. No change to the design or AI in this checkpoint.

## Priorities

1. **Blockers.** Make unchanged registration separately runnable (I–K); require a prospective same-task policy comparison instead of a draw difference (C, S); use first-match dispositions with explicit rollback (T).
2. **Major.** Establish a stock decision window before building. Explain lifetime, timing, conditional versus pooled variance and indirect costs. Specify local identity, errors, cache isolation, production dispatch and deterministic test cases.
3. **Nit.** Name the fallback and public APIs, remove ambiguity, identify the official sample and replace simulation of a known discrete distribution with exact coverage.

## Matrix

Original finding number within each raw report. The highest linked severity sets the priority of a shared edit, not the severity of other findings.

| Issue | Stage / role · original # | Severity | Finding | Edits |
|---|---|---|---|---|
| 1 | [9_implementation_readiness · 1](draft9_implementation_readiness.report.md#L15) | Blocker | The data-only prerequisite has no executable checkpoint | I, J, K |
| 2 | [9_implementation_readiness · 7](draft9_implementation_readiness.report.md#L79) | Blocker | The decision screen cannot produce a reproducible preference verdict | C, S |
| 3 | [9_implementation_readiness · 8](draft9_implementation_readiness.report.md#L91) | Blocker | Verification outcomes do not resolve to one disposition | T |
| 4 | [5_zoom_out · 1](draft5_zoom_out.report.md#L10) | Major | Establish decision feasibility before building the historical variant | A, H, I, J, S |
| 5 | [5_zoom_out · 2](draft5_zoom_out.report.md#L31) | Major | The proposed decision test can mistake a different random outcome for a different decision | C, D, S |
| 6 | [6_comprehension · 1](draft6_comprehension.report.md#L14) | Major | The lifetime of a response event is unclear | B, R |
| 7 | [6_comprehension · 2](draft6_comprehension.report.md#L22) | Major | The four recognised types and three playable types are not reconciled | B, R |
| 8 | [6_comprehension · 3](draft6_comprehension.report.md#L30) | Major | The private verification workflow assumes undocumented project setup | H, I |
| 9 | [7_design_critic · 1](draft7_design_critic.report.md#L15) | Major | The proposed comparison can mistake existing mission differences for a new decision | C, D, S |
| 10 | [7_design_critic · 2](draft7_design_critic.report.md#L36) | Major | Narrowing the delay can change which target or action survives validation, not just when the player sees a response | E, R, S |
| 11 | [7_design_critic · 3](draft7_design_critic.report.md#L50) | Major | The variance argument is mathematically incorrect for an equally weighted mixture | E |
| 12 | [7_structural · 1](draft7_structural.report.md#L31) | Major | The proposed verification does not distinguish a timing-induced decision from an existing difference between mission types | C, D, S |
| 13 | [7_structural · 2](draft7_structural.report.md#L43) | Major | The variance claim contradicts the specified delay distribution | E |
| 14 | [7_style · 1](draft7_style.report.md#L12) | Major | The headline timing claim conflates request delay with visible response time | A, K |
| 15 | [7_style · 2](draft7_style.report.md#L21) | Major | The variance claim is incorrect under the natural pooled interpretation | E |
| 16 | [8_zoom_out · 1](draft8_zoom_out.report.md#L12) | Major | Establish the decision window before building the variant | A, H, I, J, S |
| 17 | [8_zoom_out · 2](draft8_zoom_out.report.md#L37) | Major | Require a changed reason to wait, not merely a different realised action | C, D, S |
| 18 | [9_codebase_details · 1](draft9_codebase_details.report.md#L13) | Major | The data-first checkpoint cannot use the existing checker as specified | I, J |
| 19 | [9_codebase_details · 2](draft9_codebase_details.report.md#L24) | Major | Regenerating the text table also writes an excluded artwork file | K |
| 20 | [9_codebase_details · 3](draft9_codebase_details.report.md#L35) | Major | The map interception and AI binding sequence is not exercised by the existing fixture | L, Q |
| 21 | [9_codebase_details · 4](draft9_codebase_details.report.md#L54) | Major | The live-event identity and compatibility contract is incomplete | M, N |
| 22 | [9_codebase_details · 5](draft9_codebase_details.report.md#L75) | Major | Duplicate registration does not have a defined deactivation mechanism | N |
| 23 | [9_codebase_details · 6](draft9_codebase_details.report.md#L86) | Major | Restoration and nested dispatch rules leave an observable failure path undefined | O |
| 24 | [9_codebase_details · 7](draft9_codebase_details.report.md#L99) | Major | The expanded test matrix needs changes to shared doubles and explicit expected state transitions | R |
| 25 | [9_codebase_details · 8](draft9_codebase_details.report.md#L116) | Major | Separate environments alone cannot prove that cached imports remain uncontaminated | Q |
| 26 | [9_codebase_details · 9](draft9_codebase_details.report.md#L127) | Major | Runtime integration and decision evidence lack a reproducible acceptance rule | C, H, S, T |
| 27 | [9_implementation_readiness · 2](draft9_implementation_readiness.report.md#L25) | Major | Regenerating the text table also writes an excluded file | K |
| 28 | [9_implementation_readiness · 3](draft9_implementation_readiness.report.md#L35) | Major | Manager replacement and registration rejection lack complete failure semantics | M, N, Q |
| 29 | [9_implementation_readiness · 4](draft9_implementation_readiness.report.md#L47) | Major | Re-entry and exceptional dispatch have conflicting instructions | O, R |
| 30 | [9_implementation_readiness · 5](draft9_implementation_readiness.report.md#L57) | Major | The paired fixture does not specify how to prove the real binding path | L, Q |
| 31 | [9_implementation_readiness · 6](draft9_implementation_readiness.report.md#L67) | Major | Several required edge cases have no unambiguous test oracle | R |
| 32 | [9_style · 1](draft9_style.report.md#L12) | Major | The map wrapper has an ambiguous referent | L |
| 33 | [9_style · 2](draft9_style.report.md#L20) | Major | Re-entry has two apparently different dispositions | O |
| 34 | [9_style · 3](draft9_style.report.md#L28) | Major | The offline acceptance claim exceeds the stated verification boundary | I, Q |
| 35 | [5_zoom_out · 3](draft5_zoom_out.report.md#L56) | Nit | Replace the large random timing sample with exhaustive paired coverage | R |
| 36 | [6_comprehension · 4](draft6_comprehension.report.md#L38) | Nit | The variance claim does not identify which distribution it describes | E |
| 37 | [6_comprehension · 5](draft6_comprehension.report.md#L46) | Nit | The map wrapper's target is ambiguous | L |
| 38 | [6_comprehension · 6](draft6_comprehension.report.md#L54) | Nit | The Vimy sample has no locator | J |
| 39 | [7_structural · 3](draft7_structural.report.md#L57) | Nit | The packaging question omits the existing mod-category constraint | C, K, S |
| 40 | [7_style · 3](draft7_style.report.md#L30) | Nit | The opening misidentifies the number of opponents | A |
| 41 | [7_style · 4](draft7_style.report.md#L38) | Nit | “Anything” overstates the unused listener's input scope | B |
| 42 | [7_style · 5](draft7_style.report.md#L47) | Nit | The proposed player decision is initially stated as an established opportunity | A, D |
| 43 | [7_style · 6](draft7_style.report.md#L56) | Nit | The alternatives repeat authorship and obscure the stock fallback | F |
| 44 | [7_style · 7](draft7_style.report.md#L64) | Nit | The future direction uses an undefined abstraction | G |
| 45 | [8_zoom_out · 3](draft8_zoom_out.report.md#L68) | Nit | Replace sampled timer verification with exhaustive paired coverage | R |
| 46 | [9_style · 4](draft9_style.report.md#L38) | Nit | The proposed description blurs scheduling and visible arrival | K |
| 47 | [9_style · 5](draft9_style.report.md#L48) | Nit | The statistical acceptance threshold depends on an implicit ordering | R |
| 48 | [9_style · 6](draft9_style.report.md#L56) | Nit | The decision screen introduces its observation prerequisite before the access gate | H, S |
| 49 | [9_style · 7](draft9_style.report.md#L66) | Nit | Missing antecedent for “progress” | P |

## Edits

| ID | Original lines | Task | Issues |
|---|---|---|---|
| A | 8–10 | Timing is a hypothesis, not an arrival guarantee | 4, 14, 16, 40, 42 |
| B | 14–16 | Distinguish eligibility, scheduling and recurrence | 6, 7, 41 |
| C | 20–22 | Keep decision and packaging claims falsifiable | 2, 5, 9, 12, 17, 26, 39 |
| D | 36–37 | Compare the same mission first | 5, 9, 12, 17, 42 |
| E | 62–62 | Correct pooled variance and expose indirect costs | 10, 11, 13, 15, 36 |
| F | 66–68 | Make stock the explicit default | 43 |
| G | 80–80 | Name the fallback | 44 |
| H | 84–84 | Check access and stock opportunity first | 4, 8, 16, 26, 48 |
| I | 88–88 | Give each stage a runnable checker | 1, 4, 8, 16, 18, 34 |
| J | 89–89 | Separate unchanged registration and positive identity proof | 1, 4, 16, 18, 38 |
| K | 90–90 | Text-only workflow and unchanged gate | 1, 14, 19, 27, 39, 46 |
| L | 91–91 | Name the dispatcher and reject duplicate loads | 20, 30, 32, 37 |
| M | 92–92 | Specify pristine cache and method surface | 21, 28 |
| N | 93–93 | Define live identity and registration transitions | 21, 22, 28 |
| O | 94–94 | Define guard lifetime, error cleanup and listener inputs | 23, 29, 33 |
| P | 95–95 | Record scope and rollback | 49 |
| Q | 99–99 | Exercise production binding and shared-cache isolation | 20, 25, 28, 30, 34 |
| R | 101–103 | Exhaust the discrete scheduler and define trace oracles | 6, 7, 10, 24, 29, 31, 35, 45, 47 |
| S | 105–105 | Require progress proof and a prospective decision reversal | 2, 4, 5, 9, 10, 12, 16, 17, 26, 39, 48 |
| T | 107–107 | One disposition in precedence order | 3, 26 |
