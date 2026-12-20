
*2026-12-15T20:45:52.516Z openai/gpt-6.3-astra*

# Structural review — Champagne · A second demand (D4)

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md`, lines 1–81 inclusive  
**Standard:** Feature Specification Standard  
**Verdict:** Revision required — 2 Major findings, 1 Nit. No Blockers.

## Structural map

- H1 · Champagne · A second demand (D4) — line 1
  - Author and status — lines 3–4
  - H2 · Overview — line 6
  - H2 · The Problem — line 12
  - H2 · Goals — line 18
  - H2 · Non-Goals — line 24
  - H2 · Open Questions — line 28
  - H2 · Critical User Journeys — line 34
  - H2 · Technical Plan (Architecture) — line 41
    - H3 · Alternatives Considered — line 64
    - H3 · Non-Functional Requirements — line 70
    - H3 · Additional Resources — line 74
    - H3 · Future Improvements — line 78

The hierarchy is sequential, with no skipped levels. The standard specifies required subject matter rather than an exact heading template. Nesting alternatives and non-functional requirements beneath architecture is therefore acceptable. The document covers all applicable subject areas, although two substantive inconsistencies weaken the connection between them.

## Findings

### 1. Major — The proposed verification does not distinguish a timing-induced decision from an existing difference between mission types

**Affected scope:** Overview, lines 8–10; Goals, line 21; Critical User Journeys, line 37; Technical Plan, lines 56–62.

**Evidence:** Line 21 requires a change in the better second commitment under the same visible pressure and asks whether that differs from stock. Line 37 illustrates reconsideration after a short task versus committing before a reply after a longer task. Line 62 acknowledges that the underlying task durations already differ. The baseline research confirms different base durations independently of the proposed change (`docs/tests/lead.md:32`). The approved strategy distinguishes a genuine change of decision from two memorised answers (`docs/designs/strategy.md:36–40`).

**Discrepancy and rationale:** The journey changes the initiating task as well as the expected response timing. A player could make exactly the illustrated choices under stock rules because the tasks themselves have different durations and opportunity costs. Conversely, learning one fixed answer for each task would satisfy the journey's illustrative contrast without necessarily adding depth.

The goal mentions comparison with stock, but the journey does not establish what comparison would demonstrate the claimed improvement. This leaves the central player benefit less precisely specified than the scheduling mechanism.

**Required clarification:** State a feature-level acceptance condition that compares the same initiating task and comparable visible circumstances against stock, identifies a genuinely available second commitment and its opportunity cost, and requires evidence that the changed response affects that decision. Distinguish this from simply learning a fixed response for each task. No implementation procedure or trial count is necessary here.

### 2. Major — The variance claim contradicts the specified delay distribution

**Affected scope:** Overview, line 8; Technical Plan, lines 56–62.

**Evidence:** The table divides the stock range of 31–46 seconds into two equally sized, disjoint ranges of 31–38 and 39–46 seconds. Line 62 states that equal use of both groups would cancel the mean change, **not** the change in variance. The stock research describes an integer draw spanning sixteen outcomes (`docs/tests/lead.md:35`).

**Discrepancy and rationale:** Under the uniform integer-draw model implied by the table's means, an equal mixture of the two proposed distributions reproduces the entire stock delay distribution. Each of the sixteen possible delays again has probability 1/16. Both the aggregate mean and aggregate variance are unchanged.

What changes is the variance **conditional on mission type**. Each proposed group has variance 5.25 s², compared with 21.25 s² for stock. The difference between the groups' means supplies the remaining 16 s² of aggregate variance when they are equally represented.

This distinction matters to the feature's rationale and verification. An aggregate comparison could correctly find no distributional change while the proposed type-dependent behaviour is operating exactly as intended.

**Required clarification:** Distinguish conditional predictability from aggregate variance. Describe the four-second figure as the magnitude of the conditional mean shift, and identify mission-conditioned comparisons as the relevant evidence. Preserve the warning about uneven usage and exploitation.

### 3. Nit — The packaging question omits the existing mod-category constraint

**Affected scope:** Goals, line 22; Open Questions, line 31; Critical User Journeys, lines 36 and 39; Technical Plan, lines 43–54 and 72.

**Evidence:** The proposed entry belongs to Historical Battles. The existing V2 manifest declares a Skirmish mod and describes two Skirmish entries (`mod/TheGreatWar_Mod.xml:4–9`). Its configuration currently registers additional instances only (`mod/Data/XML/ModConfig.xml:3–6`). The baseline explicitly identifies mixed-category compatibility as unproven (`docs/tests/lead.md:45`). The owner requires one private mod folder (`BRIEF.md:90–92`).

**Discrepancy and rationale:** The document correctly identifies historical registration and progress isolation as open questions, but it does not explicitly connect them to coexistence with the existing Skirmish content in the same V2 package. A historical entry working in isolation would not settle that integration question.

This is a minor omission because the existing nonlocal-effect prohibition already provides a general rejection rule.

**Suggested clarification:** Extend line 31 or the first user journey to require that the historical variant coexist with the existing V2 Skirmish entries without making either inaccessible or changing their behaviour.

## Standard compliance

- **Problem statement:** Present. The overview establishes the intended player decision and acknowledges that the proposed effect may be too small. The problem section explains why activating the unused definitions is not equivalent to restoring a finished feature.
- **Goals and non-goals:** Present and appropriately bounded. The document distinguishes a private historical variant from changes to the general AI, economy, campaign or progression.
- **Proposed architecture:** Present. The diagram and accompanying prose identify the relevant components, data flow, isolation boundary and ownership of scheduling. The exceptional supply model and retained-signal behaviour are acknowledged.
- **Alternatives considered:** Meets the mandatory alternatives rule. Lines 66–68 identify viable alternatives and concrete reasons for rejecting them. The author does not attribute rejection to an unsupported maintainer decision. Preserving stock remains an explicit fallback.
- **Risks and mitigations:** Substantially present across the overview, open questions, architecture and non-functional requirements. The specification addresses isolation, compatibility, hidden state, action failure, predictable timing, performance and fallback behaviour. The variance error and mixed-category omission require the corrections above.
- **Verification:** Present in principle, but the central decision-quality criterion requires the clarification in Finding 1. The document correctly avoids claiming that successful scheduling establishes gameplay benefit.

## Formatting and link audit

The heading levels, metadata bullets, ordered journeys, alternatives list, fenced architecture diagram and three-column timing table are well formed. The relative resource paths and cited heading anchors correspond to the supplied baseline. No malformed Markdown, unclosed fence, broken table structure or unsupported external-link dependency was identified.

## Overall assessment

The specification has a coherent structure and a defensible scope. Its strongest feature is the explicit willingness to reject the change if it produces only a measurable timing difference. The remaining major work is to make that rejection criterion logically discriminating and to correct the statistical explanation supporting the architecture. Neither requires expanding the feature into an implementation plan.
