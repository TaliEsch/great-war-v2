
*2026-12-15T17:53:34.997Z openai/gpt-6.3-astra*

# Style Goldfish — Stage 9 draft review

**Mode:** REVIEW  
**Scope:** `docs/designs/strategy.md`, lines 145–193 inclusive. Detailed Implementation Plan only.

## Findings

### 1. Major — Forecast collection and classification use different observation points

**Affected scope:** Lines 162–163, 170, 184.

**Evidence:** Line 162 instructs the operator to ask before deployment and at first observable contact. Line 170 requires classification at four stages, including “before choosing battle,” and adds `unsettled` for a forecast “revised again.” Line 163 records the first unexpected event, not necessarily the last revision.

**Style rationale:** The classification vocabulary is more precise than the collection instructions. An operator cannot reliably distinguish a forecast made before choosing battle from one made before deployment using the specified prompts alone. It is also unclear when a revision belongs to “later” rather than `unsettled`, given that the classification already asks when the prediction held through the remainder.

**Editorial requirement:** Align the named observation points across collection and reporting. Distinguish a forecast that eventually stabilises from one that never does, and specify how an unobserved stage is recorded.

### 2. Major — Step 3B introduces a prospective requirement after the observation window

**Affected scope:** Lines 162–164, 168, 174, 182.

**Evidence:** Step 3B expressly uses the existing campaign record rather than a new campaign. It requires an independently recorded prediction before selecting a staff offer. Neither the encounter fields nor step 1 instructs the operator to collect that prediction when the offer appears. The forecast in line 162 concerns battlefield demand and commitment.

**Style rationale:** The instruction arrives after the operator has completed the campaign observations and chosen the aftermath route. A reader following execution order could encounter an eligible offer without recording the evidence subsequently required. The resulting omission is not equivalent to an offer being `absent`.

**Editorial action: RELOCATE.** Put the time-sensitive collection instruction where the operator encounters the offer. Retain the interpretation and routing criteria in step 3B.

### 3. Major — “If L alone works” has no single operational meaning

**Affected scope:** Lines 176–180, 186, 188.

**Evidence:** Line 176 permits testing 3A when only L is independently identified. Line 178 then says, “If L alone works, recommend the existing linked setup, not a split campaign test.” Elsewhere the plan distinguishes availability, valid comparison, observable contact and a repeat signal. Line 186 prohibits claims for a contrast with missing controls.

**Style rationale:** “Works” could mean that L is accessible, that the opponent functions on it, or that L produces the desired player response. These are different observations with different implications. In particular, accessibility of L alone does not establish its comparative merits. The static evidence in `docs/03-code-study.md`, line 143, explicitly distinguishes the existence of the definitions from menu visibility and connectivity.

**Editorial action: CALIBRATE.** Name the evidence required for the linked-setup recommendation and distinguish it from permission to continue with 3A.

### 4. Major — The decision list mixes precedence rules with unconditional reporting duties

**Affected scope:** Lines 184–189.

**Evidence:** Line 184 directs the operator to “Apply the first applicable rule.” Items 1–3 contain stopping conditions and recommendations. Item 4 instead requires recording the strongest rival explanation and the observation that would reverse the decision, followed by restrictions on subsequent work.

**Style rationale:** Under a literal first-match reading, an operator who reaches a decision in items 1–3 never reaches item 4. The same list also places “Missing controls → no claim for that contrast” alongside study-wide stops, although line 176 explicitly allows another contrast to proceed independently.

**Editorial requirement:** Separate study-wide stops, restrictions on individual comparisons, mutually exclusive recommendations and duties that apply to every decision. Make the scope of each stop explicit.

### 5. Major — The reporting vocabulary does not cover all stated comparison outcomes consistently

**Affected scope:** Lines 155, 166, 178, 180, 184, 188.

**Evidence:** Line 155 establishes `U`, `blocked`, `invalid`, `absent` and `observed`. Line 178 introduces “inconclusive” for unexplained lack of contact; line 180 introduces “contaminated” for retained intention. Line 184 requests counts of “usable” and “unknown” observations, while line 188 routes on “No signal in either.”

**Style rationale:** The text does not explicitly map the additional outcome terms to the reporting codes or distinguish an unavailable verdict from an observed negative signal at the final routing point. An operator could reasonably classify an inconclusive encounter as either `U` or `invalid`, or treat two unavailable comparisons as yielding no signal. That undermines the distinction the record format expressly intends to preserve at line 151.

**Editorial requirement:** Use the declared codes consistently, identify whether each applies to a field, encounter or comparison, and distinguish a tested negative result from an unavailable comparison in the decision wording.

### 6. Nit — Subjective decision terms are disconnected from the recorded answers

**Affected scope:** Lines 164, 172, 174, 182, 187.

**Evidence:** Line 164 specifies a yes/no/unsure replay answer and a paraphrased reason. Subsequent rules use “willingness to replay,” “worth replaying,” “understandable choices,” “legible but uninteresting” and “an engaging fight.”

**Style rationale:** These expressions shift between the player's reported judgement and the operator's interpretation. “An engaging fight” in particular is not explicitly tied to the recorded replay answer or another stated player assessment. A reader must infer whether these are equivalent criteria.

**Editorial requirement:** Use the recorded answer consistently where it is the intended criterion. Attribute other judgements to the player or identify the observation that supports them.

### 7. Nit — The implementation boundary is repeated beyond its operational use

**Affected scope:** Lines 147, 151, 157, 189, 191.

**Evidence:** Line 147 excludes implementation and runtime setup. Line 151 limits repository output to the notes. Line 157 specifies the access gate and prohibits creating the environment or changing services. Line 189 prevents automatic follow-up. Line 191 closes with another exclusion of builds, automated game tests and new tooling.

**Style rationale:** The access gate and follow-up restriction govern concrete decisions and should remain at those points. The final sentence of line 191 largely restates the established output and implementation boundary inside a paragraph otherwise devoted to checking the record. It adds no record-validation instruction.

**Editorial action: DROP** the redundant closing reminder, retaining any distinct exclusion in the initial scope boundary.

## Overall assessment

The plan uses restrained language and generally distinguishes static evidence from observations that would require an authorised run. The principal editorial risks are inconsistent outcome terminology and instructions appearing after the operator needs them. These affect reproducibility and decision routing more than tone or sentence-level brevity.

**Finding count:** 0 Blockers, 5 Major, 2 Nit.
