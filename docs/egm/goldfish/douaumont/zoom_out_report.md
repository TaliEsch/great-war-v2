## zoom_out


*2026-12-15T21:59:56.839Z openai/gpt-6.3-astra*

# Zoom Out Review · Douaumont · Two places, one reserve (F1)

**Persona:** Skeptical Architect  
**Mode:** REVIEW  
**Target:** `docs/designs/douaumont.md`, lines 1–123  
**Standard:** Zoom-Out Standard  
**Verdict:** Revise before approving F1a.

The objective is sufficiently clear. The historical situation supplies a credible reason to distinguish possession of ground from occupation of a position, and the proposed comparison preserves ordinary rules. The principal problem is that the first implementation would produce a result already derivable from the design, while the more consequential question — whether the relocation creates a different decision after contact — remains unnecessarily distant.

Three major findings. No blockers or additional minor findings.

## 1. Major — The proposed geometry program has an answer already

**Affected scope:** Lines 22, 48–50, 92–121, particularly 96–98 and 114–121.

**Evidence**

The draft fixes all four centres, the field limits, both sets of extents and the calculation. It prohibits moving a marker to rescue the result. The nominal and limiting cases can therefore be evaluated directly from the document.

For the F position relative to the fort, the absolute coordinate differences are 3,440 and 920. Applying the specified nearest-square-edge calculation gives:

| Square half-side | Nearest distance to fort centre | Clearance at radius 1,800 | At 2,200 | At 2,600 |
|---:|---:|---:|---:|---:|
| 400 | 3,084.15 | 1,284.15 | 884.15 | 484.15 |
| 800 | 2,642.73 | 842.73 | 442.73 | 42.73 |
| 1,200 | 2,240 | 440 | 40 | −360 |

Values displayed approximately; these are deductions from the proposed geometry, not editor measurements.

The other constraints cannot overturn this result:

- The smallest claim-to-claim gap is 3,200.
- The smallest R-to-fort clearance is 1,040.
- Both village-to-position clearances remain positive even at maximum extents.
- Both positions remain east of the centreline and inside the proposed field margins.
- The orientation and relative proximity conditions are fixed and satisfied.

Thus eight rows fit and one fails, specifically `radius=2600, half=1200`, for `F_fort`. The disposition under line 120 is already **`sensitive`**.

The design itself acknowledges that neither the square footprint nor the capture boundary is measured (line 104). `docs/tests/fort-feasibility.md:15–16,30,53` distinguishes tracking distance, walkable interaction area, no-build hexes and attachment.

**Simplicity rationale**

The proposed function, input validation, dedicated unit tests, versioned JSON contract, exit codes, deterministic serialization and five-path change set do not resolve the uncertainty responsible for the result. They formalise a calculation made on deliberately invented bounds.

A small offline clearance check is sensible before spending editor time. A maintained command-line application for this frozen, single-use calculation is not. The distinction matters particularly under the project schedule in `BRIEF.md:95–109`.

The permitted code search found the coordinate convention in `tools/tools/maps/quentin/field.py:10–24`, but no equivalent disc-to-square checker in the supplied code. That absence does not establish a need to create one. Importing the Quentin generator would introduce unrelated dependencies and field-specific behaviour.

**Simpler alternative**

Replace F1a's implementation contract with a short calculation and sensitivity note in the design or its evidence record. Preserve the nominal clearance, the limiting case, the reason for uncertainty and the prohibition on silently shrinking stock geometry.

Request the separately approved disposable editor measurement specified by the draft's own `sensitive` disposition. If measured geometry later needs repeated screening across several genuinely variable layouts, reconsider automation then.

This retains the useful rejection test without creating software whose decision is known before implementation.

## 2. Major — The comparison needs a cheaper test of whether relocation adds a decision, not merely changes an answer

**Affected scope:** Lines 8, 20–22, 36–38, 57–59, 64–67, 73 and 88.

**Evidence**

The owner's complaint is repetition and little strategy (`OWNER-DECISIONS.md:11–14`). The approved strategy distinguishes breadth from depth: a different answer on another layout is not itself evidence of a meaningful decision within either layout (`docs/designs/strategy.md:36–40,119,247`).

Line 66 requires a preference switch across pressure for each seat, plus a switch between R and F at matched pressure. It does not explicitly require that the placement-dependent switch improve the decision on the version retained.

The distinction is material. The following hypothetical result satisfies the stated switch conditions:

| Visible situation | R recommendation | F recommendation |
|---|---|---|
| Lower ridge pressure | Village | Fort |
| Higher ridge pressure | Fort | Fort |

R changes with circumstances. Relocation changes the answer in one matched circumstance. Yet F has removed the dilemma rather than deepened it. The same pattern could occur for both seats. Line 88's rejection of a fort that always wins helps with this particular case, but does not specify how to distinguish a useful new trade-off from a displaced or diminished one more generally.

There is also a cheaper intermediate question than the complete model proposed at line 66. `docs/designs/map-analysis.md:32,73–80` already provides route costs, individual exits and route alternatives, while explicitly warning that minimum distances cannot establish capacity or actual arrival. `docs/tests/paired-objectives.md:51–65` provides a precedent for matching pressures and finite commitments. Its results show that pressure alone can cause preference changes under ordinary rules, and that apparent improvements over control can disappear on repetition.

**Inference**

The draft risks attributing strategic variety already supplied by ordinary pressure to the relocation. It also risks commissioning a route-and-occupancy model before establishing that there is even a plausible decision window in which the two placements differ.

Neither risk establishes that relocation is ineffective. They establish that the proposed sequence lacks a cheap way to reject an ineffective relocation.

**Simpler alternative**

Define the first substantive comparison around one observable post-contact decision:

1. Identify the first visible competing demands while one affordable, uncommitted company remains legally available.
2. Record the current ownership, the visible threat, the two feasible uses of that company and the normal opportunity each would forgo.
3. Compare R and F at that same decision state, with the same company availability and pressure. Ask whether the changed position alters an achievable response, its timing, or the cost of abandoning the alternative.
4. Repeat under one contrasting visible demand on the same layout, from each seat.

Use measured route and occupancy evidence to reject cases where the position is irrelevant, one choice is compulsory, or ordinary construction removes the distinction. Do not infer a deadline from distance alone. If the necessary timing or occupancy evidence is unavailable, classify the comparison as unresolved.

Only a surviving discrepancy warrants the more expensive paired-policy investigation. Retain the later calibrated simulator, analyser and short game requirements for actual approval; this is a smaller **falsification** step, not a substitute for validation.

Require the retained treatment to exhibit a repeatable, costly post-contact trade-off attributable to the changed placement, rather than merely coexist with an independently observed pressure switch. If R already supplies the worthwhile decision and F does not add one, prefer R or the available stock situation instead of crediting the relocation.

## 3. Major — The alternatives omit a smaller controlled treatment on an existing field

**Affected scope:** Lines 16, 30–32, 45–57, 63–66 and 69–76.

**Evidence**

The draft correctly rejects the two shipped French Forts variants as a clean comparison because their control and movement references differ. It then moves directly to a new historically inspired field with its own geometry, two-point arrangement, dated settings, four role templates and eventual registration.

Those are separate feasibility questions. The alternatives table compares stock unchanged, decoration, new incentives and interiors, but does not assess **one fixed existing package with only one already-budgeted position moved**.

The supplied baseline supports investigating this intermediate option:

- `docs/designs/strategy.md:125–129` recommends one changed arrangement on familiar terrain before building another field and treating terrain, movement and templates as a compatibility unit.
- `docs/tests/fort-feasibility.md:36–40,46` identifies real stock trench packages, the danger of unintended template fallback and the possibility of comparing two focal claims while keeping other objectives fixed.
- `docs/tests/lead.md:20–22` records an existing restricted harness capable of exercising exported template selection and both player orientations. It does not establish physical placement or gameplay.
- `docs/tests/editor.md:26–36` establishes an isolated editor round trip, not a generic arbitrary-map treatment pipeline. `tools/editor/isolate.py:55–57,74–85` explicitly restricts recipes and expected map stems; `tools/editor/create.steps:44–73` is specific to Quentin.

**Inference**

Using a compatible fixed package could separate the underlying placement hypothesis from three additional sources of failure: an unsupported two-point subset, a new instance's template dispatch and an unverified February-specific setup.

There is no evidence in the supplied baseline that this modification is supported on an existing field. It would therefore be wrong to promise that route or assume the current editor recipes can execute it unchanged. The omission is the absence of a feasibility decision between the two approaches, not the absence of a working implementation.

**Simpler alternative**

Add an explicit alternative before commissioning a new field:

> On one positively identified existing package, can a private, reversible variation move one legal empty position while retaining the same terrain, movement, active objectives, ownership, budget and role bindings?

If yes, use that comparison to investigate the placement mechanism first. Treat the additional objectives as fixed background, not as evidence for Douaumont's proposed two-point configuration. A positive result would justify investigating the historically grounded field; it would not make the proxy a Douaumont reconstruction.

If no, record the specific incompatibility and proceed to the smallest disposable blank described in `docs/tests/fort-feasibility.md:53`.

For either route, reuse the existing isolation boundary, template-selection checks and map inventory/survey interfaces where applicable. Do not generalise the entire Quentin authoring pipeline merely to attempt one comparison.

## Recommended disposition

Keep the historical framing, standalone scope, ordinary rules, reversible comparison and separation between occupation and ownership. They address the right problem without speculative fortress mechanics.

Replace the proposed first implementation with:

1. **Document the already-determined sensitive geometry result.**
2. **Resolve whether a fixed existing package can support the one-position treatment.**
3. **If necessary, request a separately approved blank-editor measurement of the actual limiting constraints.**
4. **Establish a plausible, costly post-contact decision window before expanding the model or commissioning the complete field.**

The offline arithmetic is useful as a note. The next valuable evidence concerns what the editor can actually place and what that placement permits a player to decide differently.

## inventive_catalyst


*2026-12-15T21:58:27.503Z openai/gpt-6.3-astra*

No false compromise detected

