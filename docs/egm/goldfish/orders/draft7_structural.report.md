
*2026-12-16T14:43:21.652Z openai/gpt-6.3-astra*

# Structural Goldfish — Stage 7 Review

**Target:** `docs/designs/orders.md`, lines 1–74  
**Revision:** `efc006e4c88c9b226268e7cd8ace4a7594c60f61`  
**Standard:** `feature-spec-standard.md`  
**Verdict:** Pass with one nit.

## Structural findings

### Nit — Template enumeration does not follow the stated journey order

**Affected scope:** Lines 31–33, 58 — Critical User Journeys; Presentation and rollback.

**Evidence:** The journeys introduce the offer and successful hold first (line 31), broken hold second (line 32), and unassessed outcome third (line 33). Line 58 lists the corresponding templates as `HOLD`, `BROKEN`, `HELD`, `VOID`, describing them as being “in journey order by meaning.”

**Rationale:** The enumeration reverses the successful and broken outcomes relative to their introduction. The identifiers themselves are intelligible, but the ordering instruction creates an unnecessary discrepancy for readers mapping presentation requirements to journeys.

**Recommendation:** List `HOLD`, `HELD`, `BROKEN`, `VOID`, or remove the claim about journey order.

## Structural audit

### Heading hierarchy

The document contains one H1, ten H2 sections and two H3 subsections.

- **H1:** Keep one open · a defence order on a returning campaign front (1)
  - **H2:** Overview (5)
  - **H2:** The Problem (9)
  - **H2:** Goals (15)
  - **H2:** Non-Goals (21)
  - **H2:** Open Questions (25)
  - **H2:** Critical User Journeys (29)
  - **H2:** Technical Plan (35)
    - **H3:** Evidence and missing links (46)
    - **H3:** Presentation and rollback (56)
  - **H2:** Alternatives Considered (60)
  - **H2:** Non-Functional Requirements (67)
  - **H2:** Additional Resources (71)

No skipped levels, misplaced subsections or duplicate headings.

### Standard compliance

| Required area | Evidence | Assessment |
|---|---|---|
| Problem statement | 7–13 | Present |
| Goals and non-goals | 15–23 | Present |
| Proposed architecture | 35–58 | Present |
| Alternatives and rejection rationales | 60–65 | Present |
| Risks and mitigations | 25–27, 48–58, 69 | Present |
| Security implications and scalability limits | 69 | Present |

The standard specifies required subject matter rather than an exact heading template. Separate Goals and Non-Goals sections are compliant. Risks and mitigations are distributed across the release gates, technical plan and non-functional requirements; the absence of a dedicated heading is not a violation.

### Formatting and links

- Unordered lists (17–19, 50–54, 62–65) and numbered journeys (31–33) use consistent Markdown syntax.
- The `text` fence (37–42) is correctly opened and closed.
- Inline code, emphasis and link delimiters are balanced. No tables require validation.
- All eight relative Markdown links (11, 44, 48, 73) resolve to documents present in the supplied revision.
- The three external URLs (73) match references in `docs/research/forts.md:13,19` and `docs/03-code-study.md:44`. External availability was not tested.

## Conclusion

**0 Blockers · 0 Majors · 1 Nit.** The feature specification satisfies the structural requirements of the supplied standard. No restructuring is required.

**Review boundary:** Findings are based on the pinned feature excerpt and permitted baseline documents. Mandatory repository startup instructions exposed project history and ledger information; neither was used as evidence for this assessment. The implementation section was not reviewed.
