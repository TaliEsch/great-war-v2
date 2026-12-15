
*2026-12-15T22:03:43.846Z openai/gpt-6.3-astra*

# Structural review — Douaumont F1 · Stage 7

**Target:** `docs/designs/douaumont.md`, lines 1–89 inclusive  
**Standard:** `feature-spec-standard.md`  
**Verdict:** Revision recommended. No structural blocker to the proposed geometric feasibility study. Two major ambiguities remain in the eventual feature acceptance criteria.

## Structure and standard compliance

The target contains one H1, seven H2 sections and six H3 subsections.

- H1 — Douaumont · Two places, one reserve (F1) (1)
  - H2 — Overview (6)
  - H2 — The Problem (12)
  - H2 — Goals (18)
  - H2 — Non-Goals (24)
  - H2 — Open Questions (28)
  - H2 — Critical User Journeys (34)
  - H2 — Technical Plan (Architecture) (41)
    - H3 — One field, one difference (43)
    - H3 — What would justify keeping it? (61)
    - H3 — Alternatives Considered (69)
    - H3 — Non-Functional Requirements (78)
    - H3 — Additional Resources (82)
    - H3 — Future Improvements (86)

Heading levels are sequential and logically nested. The standard specifies required subject matter rather than exact heading names, levels or ordering. The placement of alternatives and non-functional requirements under architecture is therefore compliant.

The alternatives evaluation is substantive. Lines 71–76 document benefits and concrete rejection rationales for four alternatives, including retaining stock. None improperly attributes a rejection to a maintainer.

Risks and mitigations are distributed across the problem statement, open questions, architecture and non-functional requirements. A separate risk heading is not mandatory. The document addresses operational isolation, reversibility, compatibility, misleading presentation, uncertain engine behaviour and the limits of the existing models.

The numbered lists, bullets, fenced diagram, alternatives table and relative Markdown links are well formed. All eight linked destinations correspond to supplied baseline documents.

## Findings

### 1. Major — The pressure-response requirement does not explicitly apply to the treatment being retained

**Affected scope:** Goals, line 21; What would justify keeping it?, lines 66–67; Future Improvements, line 88.

**Evidence:** Line 66 requires a reproducible preference switch across pressure for each seat and a switch between R and F at matched pressure. It does not specify which version must exhibit the pressure-driven switch. Line 88 rejects an always-preferred fort or an ineffective placement. The strategy distinguishes situational depth on the same layout from differences between layouts (`docs/designs/strategy.md:36–40`).

**Inference and rationale:** The stated criteria could be read as satisfied when both seats respond to pressure in R, while F consistently favours the village and differs from R under one pressure condition. Placement would demonstrably affect preference without preserving the situational choice that motivates the feature. The explicit rejection of an always-preferred fort does not cover every such fixed answer.

Require pressure-dependent choice for each seat **within F itself**, separately from the matched R/F placement contrast. This is a feature acceptance condition, not a request for a detailed experimental protocol.

### 2. Major — Balance measurements lack an explicit rejection rule

**Affected scope:** Goals, line 22; What would justify keeping it?, lines 65–67; Future Improvements, line 88.

**Evidence:** The specification requires controlling for outcomes, checking ordinary results, supply, losses and side bias, and excluding an easier win as evidence of replay value. It explicitly rejects several access failures. It does not explicitly reject a treatment that creates a repeatable one-sided outcome advantage despite introducing a genuine decision.

The supplied fortress feasibility baseline expressly rejects repeatable one-sided outcome or loss drift beyond matched stock variation (`docs/tests/fort-feasibility.md:55`). The strategy makes the same distinction between preserving numerical settings and preserving balance (`docs/designs/strategy.md:165–167`).

**Inference and rationale:** A treatment could satisfy the decision and replay requirements while materially favouring one faction. Recording that advantage is not equivalent to making it disqualifying. The owner requires balanced maps as well as interesting ones (`OWNER-DECISIONS.md:19–22`).

State that persistent one-sided drift outside the predeclared acceptable comparison range prevents retention, and that insufficient evidence prevents a balance claim. Numerical thresholds can remain deferred to the later protocol.

### 3. Nit — The architecture diagram obscures the dependency on earlier live observations

**Affected scope:** One field, one difference, lines 47–55; What would justify keeping it?, lines 63–67.

**Evidence:** The diagram presents survey and role checks, paired modelling and short smoke in that order. The referenced survey requires observed in-game visibility, coverage and legal arrivals (`docs/designs/map-analysis.md:42,65–69`). The model comparison is inconclusive without calibration, which also requires independent live observations (`docs/tests/simulator.md:59–76`).

**Inference and rationale:** A fresh reader could interpret the final smoke as the first required runtime observation and assume that the preceding gates can be completed entirely offline. The prose does not prohibit earlier observations, so this is a dependency clarification rather than a demonstrated circular requirement.

Distinguish prerequisite live survey and calibration evidence from the final comparative smoke in the architectural flow. Preserve the separate approval boundary for everything beyond the geometric study.

## End-to-end assessment

The primary design chain is coherent: repetitive battles motivate a scarce commitment; historically divided possession supplies competing demands; an unchanged field with one relocated stock position isolates the proposed intervention; survey, paired comparison and live observation address progressively stronger claims.

The specification correctly separates geometric plausibility from editor support, runtime compatibility and demonstrated player benefit. Its historical limitations, exclusion of custom rewards, preservation of ordinary rules and willingness to retain stock are consistent with the supplied evidence.

The outstanding issues concern **what evidence authorises keeping F**, not how to implement it. Neither major finding requires expanding the initial study, specifying code changes or supplying experimental results before design approval.
