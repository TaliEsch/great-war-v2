## implementation_readiness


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

## codebase_details


*2026-12-15T20:49:36.890Z openai/gpt-6.3-astra*

# Codebase Details Review — D4 Champagne

**Mode:** REVIEW  
**Target:** `docs/designs/champagne.md:82–109`  
**Standard:** Implementation Readiness Standard  
**Verdict:** **Not implementation-ready.** The proposed timing arithmetic and stock event selection agree with the documented baseline. The remaining problems concern installation, state isolation, failure handling, test infrastructure and the evidence required for integration.

## Findings

### 1. Major — The data-first checkpoint cannot use the existing checker as specified

**Affected scope:** `docs/designs/champagne.md:88–91,99`  
**Evidence:** `tools/lua/check.py:14–39`; `docs/designs/strategy.md:121`.

The plan requires confirming the data boundary before the script boundary. However, the proposed instance immediately references `V2_Champagne.lua`, which is not created until step 4. The existing checker requires every linked instance's map script to exist under the mod's own `luaversions/current` directory. It also requires both localisation tags to exist.

Simply referencing the shipped script for an intermediate data-only test would not satisfy that checker either. Additionally, the current checker does not inspect additional game constants or Historical Battles registration.

**Required clarification:** Define a stable intermediate configuration, its script reference, the exact checker behaviour for that configuration, and its acceptance criteria. Specify how the paired tests remain runnable before candidate files exist without silently skipping missing candidate files once candidate validation is requested. Distinguish static registration checks from proof that the game selected the intended instance.

### 2. Major — Regenerating the text table also writes an excluded artwork file

**Affected scope:** `docs/designs/champagne.md:90,95`  
**Evidence:** `tools/lua/presentation.py:1–33`; `docs/tests/lead.md:20`.

The existing generator writes `mod/Data/Text/V2.csv` and then unconditionally renders and saves `mod/TheGreatWar_Mod.jpg`. The latter is outside the proposed write boundary. Identical artwork source does not guarantee an identical encoded file across environments.

The same problem applies to the rollback instruction to regenerate the table without the two new tags.

**Required clarification:** Specify a CSV-only execution path in the already-authorised `presentation.py`, preserving its existing default behaviour. Explicitly mark `mod/Data/Text/V2.csv` as a modified generated file and require the artwork to remain untouched. Document the corresponding generation command for both installation and rollback.

### 3. Major — The map interception and AI binding sequence is not exercised by the existing fixture

**Affected scope:** `docs/designs/champagne.md:91–92,99`  
**Evidence:** `tools/lua/champagne.lua:33–55,70–75,104–117`; `docs/tests/lead.md:33,39,44`.

The current fixture:

- Loads the stock map directly, without the proposed map-module `require` path.
- Installs `Send_AI_Function_Call` only after manager initialisation, and accepts only `AISetEventEnabled`.
- Calls `ai.LoadGameplayData` directly rather than through the map dispatch.
- Constructs `data.Managers` explicitly and calls both managers' `Init` methods itself.
- Provides a map instance-name double, but no explicit AI-side `PGGame.Get_Instance_Name` double in this fixture.

Consequently, retaining the current construction sequence could make the replacement manager appear effective even if the real binding sequence would bypass it. The source map describes a delayed setup, default data and subsequent scenario loading; it does not establish that a required map module sees the wrapper's global assignment or that the proposed AI module resolves in the real VM.

**Required clarification:** Specify the fixture's initial globals, module-resolution rules, dispatch capture, default/scenario load ordering and manager-binding checkpoint. Require evidence that the stock dispatcher actually reaches the replacement, and that the managers and phase-enablement path use the resulting object without the fixture supplying that result by construction. Define expected outcomes for unavailable names, missing module source, late installation and nil instance identity.

The genuine game loader and VM environment remain runtime dependencies, not facts established by this fixture.

### 4. Major — The live-event identity and compatibility contract is incomplete

**Affected scope:** `docs/designs/champagne.md:92–94`  
**Evidence:** `tools/lua/champagne.lua:14–20,44–46,56–62,104–108,142–147`; `docs/tests/lead.md:34–35,44`.

The baseline establishes the general event name, the use of public manager methods, deep-copied event definitions and a live trigger supplied through registration user data. It does not establish every proposed access path or compatibility predicate.

In particular, the allowed evidence does not independently confirm:

- The precise live link from `user_data.self` to `.Event`, and the accessible reference used to identify the original `LAUNCH_SIGNAL` function.
- The public-method inventory required by the replacement manager or the exact predicate distinguishing an uninitialised manager from a partially initialised one.
- Whether the complete event collection is available when the relevant registration occurs.
- The precise stored fields and default representations for target setting, initial wait, repeat, second mission and difficulty adjustment.
- The exact signal payload field spelling `data.Object_Type_Name`.

The fixture checks `event.Triggers[2].ReadyStatus` after dispatch, not the complete proposed registration-time structure.

**Required clarification:** Make the private-export compatibility inspection an explicit prerequisite. Record the exact field paths, identity comparisons, required methods, permissible absent/default values and initialisation-state predicate before implementation. Specify that an unavailable identity reference or inaccessible required field blocks installation rather than allowing a weaker name-only match.

These are unverified dependencies, not demonstrated incorrect identifiers.

### 5. Major — Duplicate registration does not have a defined deactivation mechanism

**Affected scope:** `docs/designs/champagne.md:93–94,99,102`  
**Evidence:** `docs/tests/lead.md:34,44`; `tools/lua/champagne.lua:104–108`.

The plan calls for rejecting duplicate registration as inactive while delegating registration once and never manufacturing another registration. It does not explain what happens when the first registration has already installed a wrapped callback and a second qualifying registration arrives.

Reporting the second attempt inactive does not itself deactivate the first callback. Delegating a second registration might also change the listener count. The allowed baseline does not establish automatic deduplication or an unregister operation.

**Required clarification:** Define the installation state transition for the first match, subsequent match and post-installation incompatibility. Specify whether the candidate run aborts or an existing wrapper becomes permanently passive, and what happens to the incoming registration in each case. Test the resulting callback behaviour and listener counts after the duplicate, not merely the diagnostic.

### 6. Major — Restoration and nested dispatch rules leave an observable failure path undefined

**Affected scope:** `docs/designs/champagne.md:94,102`  
**Evidence:** `docs/tests/lead.md:34–35,43–44`; `tools/lua/champagne.lua:83–98,152–161`.

The proposed temporary mutation is consistent with the documented synchronous selection of timer length. However, the listener contract says both that re-entry must cause no change and that unexpected nested dispatch must be rejected.

During the protected call, the live action already contains the narrowed delays. Delegating a nested call unchanged could therefore expose the narrowed values to an evaluation that should use stock timing. The baseline does not establish that nested evaluation is impossible.

The plan also does not define the restoration target if callback processing changes the action reference, or the order of guard clearing, field restoration, diagnostics and error propagation.

**Required clarification:** Specify the guard's scope and check order, the exact saved action reference and original field values, and the outcome of nested dispatch before any ordinary delegation. Require cleanup of both fields and the guard on every error path, followed by a subsequent stock-timed evaluation proving no leakage. Explicitly retain stock changes to target, readiness and timer state rather than attempting a broader rollback.

### 7. Major — The expanded test matrix needs changes to shared doubles and explicit expected state transitions

**Affected scope:** `docs/designs/champagne.md:88,99–103`  
**Evidence:** `tools/lua/champagne.lua:23–32,56–103,130–161`; `docs/tests/lead.md:35–39,43`.

The current fixture is sufficient for its documented stock examples but cannot distinguish several proposed test outcomes without additional instrumentation:

- It removes all events outside the three selected listeners, so it cannot establish that unrelated events remain unchanged.
- Object validity is simply non-nil, and the reinforcement double always succeeds and asserts the configured spawn target. The source map describes delayed target rereading and possible headquarters fallback.
- The fake timer queue sorts only by timestamp. Equal-time ordering is not explicitly controlled.
- The random double selects a fixed roll and either endpoint; it does not record draw purpose or consume paired quantiles.
- The reinforcement trace records an API attempt, not separate scheduling, delayed eligibility, API failure and successful creation outcomes.

Most importantly, the plan names prior failed rolls, overlapping pending requests and same-tick ordering without specifying the expected readiness, target, scheduling and restoration results for those cases. A callback occurring during a pending request is not equivalent to an independently fresh input.

**Required clarification:** Define the additional doubles, observation points and expected state transitions. Include controlled invalid-target and fallback cases, deterministic tie ordering, an unrelated-event sentinel, and separate counters for draws, schedules, delayed checks, attempts and successful fake calls. For the seeded comparison, specify the per-pair quantile-to-integer mapping and isolation/reset procedure. Preserve the existing stock cases as independent regression controls.

### 8. Major — Separate environments alone cannot prove that cached imports remain uncontaminated

**Affected scope:** `docs/designs/champagne.md:92–93,99`  
**Evidence:** `tools/lua/champagne.lua:16–20,33–48`; `docs/tests/lead.md:44`.

The source map explicitly describes cached public imports. The fixture's `public(lib)` creates a new table per invocation, and its AI import override calls that helper directly. A stock run in a wholly separate environment can therefore appear unaffected even if candidate code would modify a shared cached table in the game.

The proposed replacement's principal isolation guarantee is precisely that it does not modify the cached manager or shared function tables.

**Required clarification:** Add a cache-preserving negative-control fixture alongside the independent runs. Capture the original imported manager, public function references and relevant stock definitions; verify their identity and contents after candidate installation, registration, failure and subsequent stock loading. Distinguish the expected new VM-global manager binding from mutation of the cached original.

### 9. Major — Runtime integration and decision evidence lack a reproducible acceptance rule

**Affected scope:** `docs/designs/champagne.md:84,95,105,107`  
**Evidence:** `docs/tests/lead.md:15–16,37–45,50`; `docs/designs/strategy.md:100,137,165–167`; `BRIEF.md:103–107,135–152`.

The plan correctly acknowledges the current launch block and refuses to substitute offline replay for game proof. However, it does not completely define what permits integration after access becomes available.

The source map specifically leaves mixed mod categorisation, historical card indexing and progress separation unproven. Fresh stock, variant and disabled runs alone do not specify how to detect progress aliasing or confirm that the original Champagne entry still runs unchanged while V2 is enabled. The existing metadata remains categorised as skirmish.

The decision screen also requires a repeatable change without defining the minimum comparable observations, the matching conditions, or how an unobservable request time is distinguished from a visible response. The documented retained-signal behaviour means visible timing cannot independently identify the triggering input.

**Required clarification:** Define the minimum eligible comparisons, matched settings, observable evidence and disposition for missing or ambiguous observations. Include an enabled-mod original-Champagne control, an explicit private progress-separation check and a clear distinction between menu/start success, verified installation, verified decision change and integration eligibility. If the short run cannot establish a required fact, retain the isolated candidate without promotion.

## Verified consistency

The following details agree with the allowed baseline and do not warrant findings:

- Build `17044257`, the `FAR_HSTY_1915_Second_Champagne` instance, the `FAR_HSTY_1915_SCND_CHMPGN01` script stem and its `_data` module.
- `Champgn01_AirSuperiority_Allied` as the sole enabled member of the three listeners, enabled at phase three in the stock fixture.
- Human Central and French AI roles, the existing single active primary objective, and the documented historical append precedent.
- The existing `AdditionalInstancesXMLFiles` registration, `V2_Fields.xml`, current `VersionLow` of `2`, and UTF-16 CSV structure with 23 columns.
- Stock delay range 31–46, proposed ranges 31–38 and 39–46, and corresponding conditional mean shifts of −4 and +4 seconds.
- The retained-signal requests at 151 and 331, isolated supply and probability controls, and distinction between the three playable inputs and the fourth robustness input.
- The existing Python LuaJIT entry point, required library and private-export root.

## Evidence boundary

The proposed new files are not treated as missing-current-file defects. References to `tools/lua/replay.lua`, `PLAN.md`, `PROGRESS.md` and proprietary export contents were assessed only through the authorised baseline; their contents were not independently inspected.

No direct contradiction of established stock event behaviour was found. The principal readiness failure is that the plan requires several guarantees whose implementation and verification mechanisms remain unspecified or unproven. Those gaps require resolution before a fresh implementer can execute the plan without making independent design decisions.

## style


*2026-12-15T20:49:50.393Z openai/gpt-6.3-astra*

# D4 Champagne · Stage 9 · Style review

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md`, lines 82–109 only  
**Verdict:** 3 Major, 4 Nit, no Blocker.

## Findings

### 1. Major — The map wrapper has an ambiguous referent

**Affected scope:** Line 91, step 4.

**Evidence:** The instruction names the phase function, `MapData` and `Send_AI_Function_Call`, then says “leave the original function in place” and “Save the function locally and wrap it”. The stock fixture distinguishes the phase callback from the dispatcher (`tools/lua/champagne.lua:111–122`).

**Style rationale:** Two functions are in scope. The argument triple identifies the dispatcher by implication, but the operator should not have to infer which function is being replaced. Name the wrapper target explicitly at the assignment instruction.

### 2. Major — Re-entry has two apparently different dispositions

**Affected scope:** Line 94, step 7.

**Evidence:** “No change on […] re-entry” precedes “Reject unexpected nested dispatch during the change rather than permit leakage.”

**Style rationale:** The first instruction suggests unchanged delegation; the second suggests rejection. The distinction between ordinary re-entry and nested dispatch while the action fields are temporarily modified is not explicit. An operator could reasonably apply either instruction to the same callback. State the distinguishing condition and the required disposition for each case.

### 3. Major — The offline acceptance claim exceeds the stated verification boundary

**Affected scope:** Line 99, “Offline, no game.”

**Editorial action:** `CALIBRATE`

**Evidence:** “Assert all earlier entries and baseline cases still work.” The existing checker verifies registration, text references, paths and selected field attributes (`tools/lua/check.py:13–39`). The baseline explicitly distinguishes fixture execution from actual HUD visibility, VM imports and in-game confirmation (`docs/tests/lead.md:5,22,26`). The real-game gate remains blocked before the menu (`docs/tests/lead.md:48–50`).

**Style rationale:** “Still work” conflates passing offline regression checks with functioning in the game. Limit the offline assertion to the properties and replay cases actually exercised. Reserve an operational claim about earlier entries for the appropriate runtime evidence.

### 4. Nit — The proposed description blurs scheduling and visible arrival

**Affected scope:** Line 90, step 3.

**Editorial action:** `CALIBRATE`

**Evidence:** The proposed description says a fresh French response “can come earlier […] later”. The baseline establishes timer selection and requests to a fake creation API, not successful arrival (`docs/tests/lead.md:35–39,43`). Line 101 itself distinguishes scheduling, delayed requests and successful fake creation.

**Style rationale:** “Come” naturally reads as a visible arrival. The direction of the verified change concerns the scheduled delay; the comparison baseline is also implicit. Keep the description’s claim at that level unless runtime observation supports the stronger reading. The separate warning that a response is not guaranteed is justified.

### 5. Nit — The statistical acceptance threshold depends on an implicit ordering

**Affected scope:** Lines 101 and 103, offline verification.

**Evidence:** Line 103 gives “−4/−4/+4 respectively” without naming the three playable types in that sentence. Line 101 establishes one ordering, whereas the current fixture iterates harassment first (`tools/lua/champagne.lua:136`).

**Style rationale:** The expected association can be reconstructed, but an operator translating the prose into assertions could instead follow fixture order. Associate each expected shift directly with its input type or group.

### 6. Nit — The decision screen introduces its observation prerequisite before the access gate

**Affected scope:** Lines 105–107.

**Editorial action:** `RELOCATE`

**Evidence:** Line 105 requires a private observation of legal options and displayed costs. Line 107 subsequently states that access is blocked and that an unreachable phase-three opportunity leaves the decision unverified. The latest baseline records no game observations (`docs/tests/lead.md:50`).

**Style rationale:** The availability of the observation determines whether the operator can perform the decision comparison. Put that dependency at the point where the comparison begins, distinguishing use of an existing observation from collection during an authorised short run. Keep the full isolation instructions at the runtime gate; they need not be repeated.

### 7. Nit — Missing antecedent for “progress”

**Affected scope:** Line 95, step 8.

**Evidence:** The step requires modifying `PROGRESS.md` and ends with “never edit progress.” The immediately preceding instruction concerns private profiles. The project brief requires progress-document updates while protecting game saves and profiles (`BRIEF.md:85–87,103–105`).

**Style rationale:** The intended distinction is inferable, but the same word denotes two different records within one step. Qualify the final prohibition as referring to saved game or profile progress.

## Overall assessment

The plan is direct and largely free of promotional language, subjective judgments and filler. Its main editorial weakness is compression: several instructions leave the operator to reconstruct a referent, condition or comparison from surrounding sentences.

The repeated distinction between script evidence and game evidence is warranted where it changes an acceptance decision. The isolation, blocked-access and rollback instructions likewise serve concrete operator decisions. No separate removal of those safeguards is recommended.

