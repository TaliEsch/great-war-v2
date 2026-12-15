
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
