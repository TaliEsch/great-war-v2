## comprehension


*2026-12-15T20:44:21.224Z openai/gpt-6.3-astra*

## What this proposes

Create a separate, single-player version of Second Champagne in which the French AI's response to a fresh air mission tends to come earlier against balloon busting and air superiority, and later against harassment. Preserve the original response probability, shared cooldown and number of requests. The intended benefit is a meaningful choice for the Central player between committing another air mission immediately and waiting for more information. Keep the original scenario available and withhold the variant from release unless its isolation and gameplay value can be demonstrated.

## How the existing system works, per this document

The historical scenario enables one general French air-response listener at phase three, leaving two independently configured listeners dormant. The general event combines a launch signal, a chance check and a 180-second cooldown, and can retain readiness from an earlier input while other conditions are unmet. When the event schedules a response, it requests a French air superiority mission after a random 31–46 seconds; that request does not guarantee creation or visible arrival. The map and AI operate in separate Lua environments, with the map instructing the AI to load scenario-specific data.

## Findings

### Major — The lifetime of a response event is unclear

**Affected scope:** The Problem, lines 14–16; Goals, line 20; Detailed Implementation Plan, lines 93–94 and 102.

**Evidence:** The general event has one action with `MaxFires=1` and “no repeat.” The retained-signal test nevertheless expects requests at both 151 and 331 seconds. The document also distinguishes launch readiness, scheduling and delayed execution without explaining when the cooldown starts or what clears readiness.

**Inference:** The action limit presumably applies to an individual activation rather than the entire event lifetime, and the cooldown apparently starts before the delayed request. Neither relationship is explicit. A new reader cannot reconstruct why the second request is permitted or derive its expected time from the stated rules.

### Major — The four recognised types and three playable types are not reconciled

**Affected scope:** Technical Plan, lines 56–62; Detailed Implementation Plan, lines 94, 101 and 103.

**Evidence:** The listener contract names three aircraft suffixes. Verification introduces a fourth recognised type, bombing, described as “otherwise gated,” then requires statistical testing per playable type with three expected mean shifts. The document never explains the bombing gate or explicitly identifies the playable set.

**Inference:** Bombing appears to be recognised by the original creation filter but unavailable to the human player in this scenario. A reader must supply that distinction to understand why bombing belongs in the endpoint tests but apparently not the statistical tests.

### Major — The private verification workflow assumes undocumented project setup

**Affected scope:** Verification plan, lines 99 and 107.

**Evidence:** Both verification stages require a “claimed heavy slot.” The real-game stage additionally requires a “shared game lock,” “Inkling off” and “Qwen left up.” None of these project-specific prerequisites is defined or accompanied by an identified setup reference.

**Inference:** These appear to be coordination and isolation requirements rather than ordinary game settings. A new team member cannot determine how to obtain the required permissions and resources, establish the required state or recognise when it is safe to proceed.

### Nit — The variance claim does not identify which distribution it describes

**Affected scope:** Technical Plan, lines 56–62; Detailed Implementation Plan, lines 94 and 103.

**Evidence:** Line 62 says equal use of both groups cancels the mean change but not the change in variance. The two stated uniform delay ranges partition the original uniform range into equal halves.

**Inference:** Variance decreases within each group, but an equally weighted mixture of the two scheduled-delay distributions reproduces the original distribution, including its variance. The statement is understandable if it refers to variation within each mission group, but misleading if it refers to the combined responses.

### Nit — The map wrapper's target is ambiguous

**Affected scope:** Detailed Implementation Plan, line 91.

**Evidence:** The step identifies both the stock phase function and `Send_AI_Function_Call`, then instructs the implementer to leave “the original function” in place or save and wrap “the function.”

**Inference:** The subsequent three-argument matching rule suggests that `Send_AI_Function_Call` is the intended wrapper target. Naming it explicitly would remove the need to infer which of the two functions is being intercepted.

### Nit — The Vimy sample has no locator

**Affected scope:** Detailed Implementation Plan, line 89.

**Evidence:** The XML instructions say to follow the Vimy sample's shape. They provide a precise file and line range for the original Champagne constants, but no equivalent locator or link for the Vimy sample.

**Inference:** A newcomer cannot tell whether the intended example is another stock historical entry, an official mod sample or an existing project implementation.

