
*2026-12-15T20:49:07.759Z openai/gpt-6.3-astra*

# Implementation Readiness Review — D4 Champagne, Stage 9

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md:82–109` — Detailed Implementation Plan only  
**Standard:** Implementation Readiness Standard  
**Verdict:** **Not implementation-ready.** The intended timing change is precise, but the prerequisite checkpoints, listener failure semantics and promotion decision still require independent design choices.

This is a read-only document and source review. Findings distinguish the supplied evidence from inferred execution risks. No game material was inspected or tests executed.

## Findings

### 1. Blocker — The data-only prerequisite has no executable checkpoint

**Affected scope:** Lines 84, 88–92, 99, 107.

**Evidence:** Line 88 requires confirmation of the data boundary before the script boundary. Line 89 immediately references the new map script, which is not created until line 91. The existing checker requires every registered map script to exist (`tools/lua/check.py:24–33`). The approved strategy explicitly requires proof of the selected instance in presentation and simulation, with unchanged and disabled comparisons, before a script change (`docs/designs/strategy.md:121`). The real gate is currently blocked before the menu.

**Finding:** There is no defined intermediate configuration for proving the new registration independently of the behavioral change. An operator must decide whether to inherit the stock script temporarily, introduce a forwarding-only script, or proceed directly to the complete candidate. These are materially different checkpoints. Static XML validation cannot establish the required simulation identity.

**Guidance:** Specify the exact data-only configuration, permitted files and assertions for that phase, how the simulation instance is positively identified, and the evidence required before advancing to the behavioral implementation. State explicitly what offline preparation may proceed while the real registration proof is blocked. Keep every checkpoint independently runnable.

### 2. Major — Regenerating the text table also writes an excluded file

**Affected scope:** Lines 90, 95.

**Evidence:** `tools/lua/presentation.py:16–20` writes the CSV, then lines 22–33 regenerate `mod/TheGreatWar_Mod.jpg` unconditionally. The plan requires retaining existing artwork and permits no other project file changes.

**Finding:** The existing regeneration procedure writes outside the declared boundary, even if the resulting JPEG happens to be identical. It also introduces Pillow and font requirements unrelated to the requested text change.

**Guidance:** Define a text-only generation path within the already permitted `presentation.py`, give its invocation, and require verification that the existing artwork remains untouched. Use the same path for rollback.

### 3. Major — Manager replacement and registration rejection lack complete failure semantics

**Affected scope:** Lines 92–94, 99.

**Evidence:** Line 92 requires an uninitialised manager with all expected public functions. Line 93 requires unchanged delegation, successful installation, and rejection of altered shape or duplicate registration as inactive. The existing evidence establishes cached public imports, per-manager initialisation and synchronous callback evaluation (`docs/tests/lead.md:44`). The fixture creates a new public table on each relevant import (`tools/lua/champagne.lua:16–19, 43–47`).

**Finding:** The plan does not define the exact pre-initialisation predicate, required method inventory, or transition after an initially successful installation encounters a second matching registration. Merely delegating the second registration unchanged could leave the first wrapped callback active. Conversely, suppressing it could change stock registration behavior. Reporting inactivity does not resolve either problem.

The existing fixture's fresh import tables also cannot, without modification, demonstrate that cached references remain unmodified.

**Guidance:** Define the manager acceptance predicates and registration state transitions, including rejection before installation and invalidation after installation. Specify whether each failure delegates, disables the wrapper for subsequent calls, or aborts the candidate. Require a cached-import identity fixture and assertions covering the original table, effective manager, registered callback count and behavior after rejection.

### 4. Major — Re-entry and exceptional dispatch have conflicting instructions

**Affected scope:** Lines 94, 102.

**Evidence:** Line 94 says both “No change on ... re-entry” and “Reject unexpected nested dispatch during the change rather than permit leakage.” It also requires temporary mutation, one original callback invocation, restoration and error propagation.

**Finding:** A nested invocation while the narrowed delay is installed cannot safely be treated as ordinary unchanged delegation without potentially observing the temporary values. The operator must choose whether to reject the nested call, abort the outer call, restore before delegation, or disable future intervention. The listed callback-error test does not specify the nested case or subsequent behavior.

**Guidance:** Define the exact guard lifetime, nested-call disposition, error propagation and post-error activation state. Add forced nested-dispatch and callback-error traces asserting original-call counts, delay restoration, guard release, subsequent dispatch behavior and absence of unintended scheduling. Distinguish rejection of the candidate from normal stock fallback.

### 5. Major — The paired fixture does not specify how to prove the real binding path

**Affected scope:** Lines 88, 91–93, 99, 102.

**Evidence:** The existing harness directly invokes `ai.LoadGameplayData` (`tools/lua/champagne.lua:54–55`), reduces the event set to three (`57–62`), manually constructs the manager table (`72–73`), explicitly initialises managers (`104–107`), and provides a map dispatcher accepting only `AISetEventEnabled` (`111–117`). The documented stock sequence instead includes delayed data loading and subsequent manager binding (`docs/tests/lead.md:33, 39, 44`).

**Finding:** The new plan correctly requires exercising dispatch before binding and verifying manager identity. It does not specify which production binding steps must execute rather than be reconstructed by the fixture. An operator could manually put the candidate manager into both consumers and obtain the expected identity without proving that the production loader does so. The reduced event set also cannot establish that unrelated events remain unchanged.

**Guidance:** Define the fixture boundary explicitly: identify the production calls to execute, the native or unrelated operations permitted to be stubbed, and the checkpoints for original import, substituted module, bound manager and phase enablement. Specify a separate preservation check for unrelated events and cached imports. Require a negative control in which substitution or binding is deliberately absent and the activation assertion detects it.

### 6. Major — Several required edge cases have no unambiguous test oracle

**Affected scope:** Lines 94, 101–103.

**Evidence:** The existing fixture treats any non-nil object as valid, always returns successful fake creation and sorts timers solely by execution time (`tools/lua/champagne.lua:32, 77–96`). The baseline documents target replacement and headquarters fallback (`docs/tests/lead.md:43`), and retained launch readiness (`:34–37`).

**Finding:** The plan precisely specifies fresh endpoints and one retained-signal trace, but not the expected scheduling, target selection or branch classification for invalid targets, failed rolls followed by another signal, overlapping input during a pending request, and same-tick timer ordering. For example, an invalid primary target does not necessarily imply no creation when fallback remains valid. The current timer ordering does not deliberately exercise both tie orders.

The statistical gate also does not specify how to classify unsupported or empty scheduled samples, or whether per-pair scheduling disagreement is allowed when aggregate counts match.

**Guidance:** Provide a compact trace matrix specifying inputs, initial readiness, draw sequence, timer ordering, expected intervention, schedule/request/creation counts and target outcome. Where stock behavior is the oracle, state exactly which observations must match it. Define the paired quantile mapping, scheduling agreement requirement and treatment of missing or unsupported samples.

### 7. Blocker — The decision screen cannot produce a reproducible preference verdict

**Affected scope:** Lines 103–107.

**Evidence:** Line 105 requires two affordable options and a repeatable change in the preferred second action. It correctly forbids inventing utility, windows or calibration. The supplied baseline establishes that request timing alone cannot identify the triggering input (`docs/tests/lead.md:37`), and that the fixture does not measure gameplay benefit (`:39`). The strategy distinguishes actual costly choices from nominal alternatives (`docs/designs/strategy.md:32, 38–40, 137`).

**Finding:** The plan does not determine who or what establishes preference, the observable criterion for preferring commitment over waiting, the minimum matched observations, or the treatment of contradictory results. Nor does it specify how an autonomous operator establishes the relationship between an internal request, a visible reply and the lost alternative.

Two operators could receive the same timing evidence and reach different conclusions about whether a meaningful decision changed. The 10,000-input test cannot resolve this because it measures dispatch timing rather than opportunity cost.

**Guidance:** Define the admissible evidence source, matching controls, observation order, decision criterion and minimum repeat requirement. Specify how to record no reply, an unobservable request, an expired opportunity, conflicting preferences and an always-winning routine. If a defensible preference comparison cannot be obtained within the permitted short observations, require an explicitly non-promotable outcome rather than an inferred benefit.

### 8. Blocker — Verification outcomes do not resolve to one disposition

**Affected scope:** Lines 84, 95, 99, 103, 105, 107.

**Evidence:** The plan uses several distinct outcomes: stop, inactive, failed study, reject, unknown, unverified and blocked. It requires isolation before integration but does not provide a precedence rule or complete integration condition. The baseline identifies unresolved progress storage and mixed-category compatibility (`docs/tests/lead.md:45`), as well as the current pre-menu failure (`:48–50`).

**Finding:** The following cases have no uniquely specified disposition:

- Offline checks succeed and the scenario starts, but phase three is unreachable within the smoke-test limit.
- Listener installation is logged, but no qualifying branch is observed.
- A credible decision change is observed, but progress separation cannot be established.
- An implementation defect is established before a later access interruption.
- A supported setup works alongside another setup classified as inactive or unsupported.

The plan also requires rejection of shared or untestable progress separation without specifying the positive evidence needed to establish separation. Fresh profiles alone do not demonstrate that stock and variant progress are independently keyed within a profile.

**Guidance:** Supply an ordered, first-matching disposition table covering safety interruption, unavailable prerequisites, demonstrated defects, unsupported setup, insufficient evidence, measured negative and complete acceptance. Define the required private observations for progress separation and the immediate abort conditions. For each disposition specify whether the candidate remains isolated, is rejected, may be integrated, or requires rollback, and which evidence and tests remain in the main branch. Make the two-hour timebox a scheduling rule, not a substitute for a verdict.

## Readiness summary

The draft already provides a useful file boundary, exact instance and module names, a narrow intervention point, mathematically specified delay bands, retained-signal controls and a clear prohibition on treating offline timing as gameplay proof.

The principal remaining work is to turn those requirements into **independently executable checkpoints, deterministic failure behavior and a single evidence-based integration decision**. The present runtime blockage is not itself a design defect; the unresolved issue is what the operator is authorised to implement, prove and conclude while that blockage persists.
