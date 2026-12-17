## zoom_out


*2026-12-15T22:05:56.121Z openai/gpt-6.3-astra*

# Stage 8 · Zoom-Out Review · Douaumont — Two places, one reserve (F1)

**Persona:** Skeptical Architect  
**Mode:** REVIEW  
**Target:** `docs/designs/douaumont.md`, lines 1–123  
**Standard:** Zoom-Out Standard  
**Verdict:** **Revise before approving F1a.**

The objective is clear, historically grounded and consistent with the owner's complaint about repetitive battles. The surface abstraction, ordinary rules and single relocated position remain a sound direction. The proposed first implementation is disproportionately elaborate relative to the uncertainty it resolves.

The target is frozen. All three initial findings remain relevant; none can be credited as resolved by an intervening revision. Independent reassessment identifies one additional sequencing problem. No speculative fortress mechanics or unrelated feature expansion were detected.

## 1. Major — F1a implements a decision already determined by the document

**Affected scope:** Lines 92–121, especially 96–98, 102–110 and 114–120.

**Stage 5 status:** Confirmed, unresolved.

**Evidence**

The draft fixes the complete geometric input, permits no adjustment to rescue the layout and specifies a deterministic disposition. Independently applying its nearest-square calculation to the F position produces the following clearances in sketch units:

| Square half-side | Radius 1,800 | Radius 2,200 | Radius 2,600 |
|---:|---:|---:|---:|
| 400 | 1,284.15 | 884.15 | 484.15 |
| 800 | 842.73 | 442.73 | 42.73 |
| 1,200 | 440 | 40 | −360 |

The remaining constraints hold throughout the proposed range. At maximum extents, the claim separation is 3,200 and R's clearance to the fort is 1,040. Neither village interaction, field margin, orientation nor east-side restriction introduces another failure.

The nominal case passes. Eight of nine combinations fit. The sole failure is `F_fort` at radius 2,600 and half-side 1,200. Line 120 therefore already determines the result: **`sensitive`**.

These are mathematical deductions from the draft, not editor observations. `docs/tests/fort-feasibility.md:14–16,30,53` establishes why the actual footprint, attachment, interaction boundary and no-build area remain unknown.

**Simplicity rationale**

The offline rejection principle is worthwhile. The proposed maintained Python interface, malformed-input handling, fixture suite, versioned serialization contract, exit statuses and five-path change set are not necessary to execute it for this frozen layout.

The implementation would increase confidence in arithmetic without increasing confidence in the assumptions responsible for the decision. In particular, testing deliberately invalid geometry cannot establish whether an ordinary position fits the actual editor grid.

The permitted code search found W3's drafting convention in `tools/tools/maps/quentin/field.py:10–24`, but no equivalent disc-to-square checker in the supplied code. Importing that field generator would also introduce unrelated NumPy, Pillow and Quentin-specific behaviour. Neither duplication nor extraction into shared infrastructure is justified here.

**Simpler alternative**

Record the calculation, limiting cases and `sensitive` disposition directly in the design or a short evidence note. Preserve the prohibition on silently shrinking geometry. Request only the separately approved measurement already specified by line 120.

Reconsider automation if measured inputs or multiple genuinely variable layouts later create a repeated screening requirement.

## 2. Major — The acceptance criterion still permits a changed answer without an improved decision

**Affected scope:** Lines 8, 20–22, 36–38, 57–59, 66–67 and 88.

**Stage 5 status:** Confirmed, unresolved.

**Evidence**

Line 66 requires pressure-dependent preference changes for each seat and a matched difference between R and F attributable to placement. Line 67 additionally requires a costly post-contact change and a reason to replay.

These are useful safeguards, but they do not explicitly connect the improvement to the treatment ultimately retained. A pressure-dependent dilemma can already exist in R, while relocation merely changes which option wins in one circumstance or reduces the range of circumstances in which the other remains worthwhile.

The approved strategy distinguishes breadth from depth and requires the preferred condition itself to demonstrate the relevant trade-off (`docs/designs/strategy.md:36–40,119,247`).

The existing synthetic comparison provides a concrete warning: ordinary control already exhibits pressure-driven preference changes, while both apparent control-to-D2 winner switches disappear on independent repetition (`docs/tests/paired-objectives.md:63–65`; `docs/tests/lead.md:90–99`). Those results are not Douaumont evidence.

**Inference**

The proposed evaluation could attribute to relocation a strategic choice supplied independently by ordinary pressure. Rejecting an always-dominant fort at line 88 catches an extreme case, but not every weakened or merely displaced dilemma.

**Simplicity rationale**

This is a causal acceptance problem, not a request for more metrics. A more elaborate model cannot compensate for an ambiguous definition of improvement.

**Simpler alternative**

Make the retained layout responsible for demonstrating the benefit:

- On the same layout, show two genuinely feasible uses of one finite commitment after contact and a visible reason to reverse the choice.
- Against the matched reference, identify what the relocation changes about the achievable response or its opportunity cost.
- Require that difference to contribute to the worthwhile replay decision, rather than merely change a recommendation.

Before expanding the simulator, use measured route, access and occupancy information to reject layouts where no plausible competing commitment exists. Treat missing evidence as unresolved. Preserve the later calibrated comparison and short game checks for validation.

If R already supplies the worthwhile choice and F adds nothing, do not credit or retain F merely because the comparison produced a switch.

## 3. Major — The smaller controlled existing-field alternative remains unevaluated

**Affected scope:** Lines 16, 30–32, 45–57, 63–66 and 69–76.

**Stage 5 status:** Confirmed, unresolved, with a qualification concerning feasibility.

**Evidence**

The draft correctly identifies why the two shipped French Forts variants cannot isolate placement: their control and movement references differ. It also proposes an unchanged split French Forts benchmark at line 64.

Neither addresses the narrower alternative of holding **one** positively identified existing package fixed and varying only one already-budgeted position.

Relevant baseline evidence:

- `docs/designs/strategy.md:125–129` favours controlled changes on familiar terrain before authoring further fields.
- `docs/tests/fort-feasibility.md:36–40,46` identifies existing trench packages, template dispatch hazards and the possibility of keeping other objectives fixed.
- `docs/tests/lead.md:20–22` records existing restricted template-selection checks for both player orientations.
- `docs/tests/editor.md:26–36`, `tools/editor/isolate.py:55–57,74–85` and `tools/editor/create.steps:44–73` establish a bounded Quentin workflow, not a generic editor capable of modifying arbitrary stock packages.

**Inference**

A compatible existing-field treatment could investigate the placement mechanism without simultaneously depending on a new two-point arrangement, new instance dispatch and February-specific configuration.

The supplied evidence does **not** establish that this alternative is technically available or cheaper to execute. The omission is the lack of a feasibility decision, not failure to implement an established solution.

**Simplicity rationale**

The underlying gameplay hypothesis and the historical Douaumont field are related but separable investments. Requiring them to succeed together unnecessarily multiplies potential failure causes if a controlled existing-field comparison is available.

**Simpler alternative**

Add one explicit alternative to the existing assessment: determine whether a private, reversible variation of one compatible package can relocate the same empty position while preserving the remaining works, movement, objectives, budgets and role bindings.

If supported cheaply, investigate the mechanism there first. Do not present that proxy as historical Douaumont evidence. If unsupported or more expensive than a disposable blank, record the incompatibility and proceed directly to the bounded blank study.

Do not build a generic map-editing framework to obtain this shortcut.

## 4. Major — The later evidence sequence needs an explicit boundary between editor proof and live proof

**Affected scope:** Lines 30–32, 48–54, 63–67 and 120–121.

**Stage 5 status:** Additional finding from independent reassessment of the unchanged target.

**Evidence**

The architecture places survey and role checks before the paired model and short smoke. Line 63 requires editor and configurator support before registration. Line 121 requires independently changing claims and distinct reachable approaches before commissioning the rest of the field.

However, the reused map gate distinguishes an editor inventory from a completed survey:

- `docs/designs/map-analysis.md:40–42,58,64–69` requires verified exits, live ownership-dependent observations and game-derived visibility and coverage evidence.
- `docs/tests/editor.md:34–40` demonstrates reopening and terrain inspection, not live access or ownership behaviour.
- `docs/tests/lead.md:105–111` reports no observed menu access or calibration and a tightly bounded private runtime.

**Inference**

The proposed sequence risks demanding live evidence from a pre-registration or incomplete field that cannot yet supply it. The baseline does not establish that the configurator or a disposable blank can independently demonstrate all those properties.

This is not evidence that the official route is impossible. It is a missing dependency boundary in the proposed follow-up.

**Simplicity rationale**

A gate should demand only evidence obtainable at that stage. Otherwise the project may expand a disposable editor check into an unofficial playable prototype, or build a simulator before its required observations exist.

**Simpler alternative**

Separate the existing evidence requirements by capability:

1. **Editor-only:** measure footprint, grid compatibility, interaction separation, attachment and authoring constraints. Reject obvious conflicts.
2. **Minimal separately approved playable probe, if necessary:** establish instance identity, actual ownership changes, legal exits and observable access. Leave unavailable evidence unresolved.
3. **Survey and paired evaluation:** complete the applicable map gate and use measured observations before drawing gameplay conclusions.

Retain the final short smoke, calibration and reversal requirements. Do not expand F1a to perform any of these later activities.

## Scope-drift and complexity audit

**No intervening changes assumed.** There is no basis for attributing particular passages to comprehension or critic additions.

The frozen draft retains appropriate boundaries:

- The February framing and distinction between ownership and occupation follow `docs/research/forts.md:25–28,36`.
- The single surface, ordinary position and unchanged victory rules match the bounded feasibility direction in `docs/tests/fort-feasibility.md:5,46`.
- Interiors, linked scenes, special benefits, campaign integration and new AI behaviour remain excluded.
- Existing survey, simulator and isolation mechanisms are referenced rather than replaced.
- The private, reversible scope and operational safeguards are proportionate.

The detailed arithmetic, validation edge cases and output protocol at lines 96–121 constitute genuine excess implementation scope, not merely awkward wording. Conversely, the historical qualifications and warnings against interpreting sketch geometry as gameplay evidence are useful and should remain.

No additional findings are warranted for phrasing, stylistic detail or speculative future improvements.

## Recommended disposition

**Retain the F1 direction. Replace F1a's proposed software deliverable with the already-determined sensitivity assessment.**

Before authorising further construction:

1. Record the sensitive geometry result and its measurement limits.
2. Assess the fixed-package alternative without commissioning new infrastructure.
3. Request the smallest separately approved measurement capable of resolving the actual placement uncertainty.
4. Distinguish editor evidence from live evidence and require a placement-dependent improvement on the retained layout before investing in the complete model or field.

The project needs evidence that moving one ordinary position creates a better decision. It does not presently need a maintained application to establish that one assumed square intersects one assumed disc.

