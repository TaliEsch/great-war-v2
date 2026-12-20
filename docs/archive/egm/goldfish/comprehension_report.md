## comprehension


*2026-12-15T17:45:42.818Z openai/gpt-6.3-astra*

## What this proposes

Find out why repeated battles stop being interesting before deciding whether to modify the game. First observe ordinary campaign play, then compare two layouts on the same terrain and two responsibilities on the same layout, or investigate campaign consequences if the battles themselves remain enjoyable. Look for a costly change of plan that survives a second encounter and makes the player want another. Use the observations to recommend an existing way to play, request one further experiment or stop.

## How the existing system works, per this document

The campaign determines where battles occur and which forces are available, while the battle definition determines the playable ground, objectives and starting arrangements. The computer opponent makes local decisions within spending and reserve constraints and can reconsider its targets. The campaign processes results through regional stars, National Will, orders and other consequences; field works can survive without transferring the right to deploy farther forward. Automatic resolution bypasses manual combat and has its own outcome rules.

## Findings

### Major — The forecast record cannot establish every proposed prediction stage

**Affected scope:** Lines 23, 162–164, 170, 184.

**Evidence:** The study asks when predictability begins, including whether it begins before choosing a battle. The prospective recording instructions request a forecast before deployment and a reassessment at first observable contact. The classification subsequently includes “before choosing battle” and “later,” as well as `unsettled` if the forecast was revised again.

**Discrepancy and rationale:** A forecast recorded before deployment does not establish what the player knew before selecting the battle. Nor is there a specified way to identify when a later prediction became stable, as distinct from a prediction revised more than once. The retrospective question about when the player knew the outcome is not distinguished from prospective evidence for this classification. Two operators could assign different stages to the same recorded encounter.

### Major — The aftermath route needs observations that the campaign phase does not explicitly collect

**Affected scope:** Lines 161–164, 168, 174, 182, 187.

**Evidence:** Step 3B must use the existing step 1 record, not a new campaign. It requires both staff alternatives, an independently recorded prediction before selection, and an assessment of understanding after a plain restatement. The step 1 recording instructions cover forecasts of battle demands and commitments, but do not instruct the operator to collect those staff-choice observations when an offer appears.

**Discrepancy and rationale:** The operator learns that these observations are required after the phase in which they can be obtained. A staff choice could have appeared and been resolved during ordinary play without producing the evidence needed for the clarity decision. The document does not distinguish that missed observation from an offer that never appeared.

### Major — The staff-choice example may fall outside the study window

**Affected scope:** Lines 102, 168, 182.

**Evidence:** Each fresh campaign is observed for at most four player turns or three manual battles. The named Central offer is eligible in rounds 6–27. Step 3B cannot extend the campaign record.

**Discrepancy and rationale:** The document does not explain how rounds relate to player turns or where round numbering begins for either starting year. If they advance together from round one, the named offer cannot appear within the observation window. That is an inference, not an established fact about the game. A new reader cannot determine whether this is a realistic example for the first study or only a candidate for later work.

### Major — The aftermath decision requires a distinction between histories without specifying the histories

**Affected scope:** Lines 62, 95, 166, 182, 187.

**Evidence:** Step 3B follows the first prospective manual battle with a recorded next turn and compares its pre-battle and post-battle state. The final decision requires an “observable distinction between histories.” The roadmap describes two otherwise comparable histories for a later follow-up.

**Discrepancy and rationale:** A change over time within one campaign and a difference between two campaign histories are different observations. It is unclear whether an attributable change in one campaign is sufficient to request the feasibility study, or whether the operator must already have found a comparable second history in the campaign record. The distinction determines whether the same evidence warrants a request or a stop.

### Major — The linked-layout recommendation has no defined success rule

**Affected scope:** Lines 166, 178, 188.

**Evidence:** A repeat signal requires a different commitment from a matched ordinary case. Step 2 defines the space signal for the split layout against the second linked layout, then says to recommend the existing linked setup “if L alone works.” The final decision rules cover a space signal, a responsibility signal and neither signal.

**Discrepancy and rationale:** The linked layout is the ordinary comparator in the defined space test. The reader is not told whether to reverse the comparison, use a different criterion for the linked layout or treat an enjoyable linked replay as sufficient. It is also unclear whether a linked-only success ends the study with a stock recommendation or enters the no-signal branch.

### Major — Two mandatory service prerequisites assume local knowledge

**Affected scope:** Lines 123, 130–133, 157, 186.

**Evidence:** The runtime prerequisites require “Inkling stopped and Qwen left on.” Neither name is explained in the document, and the resource descriptions do not identify where those services or their required states are documented. An uncertain prerequisite blocks all runtime phases.

**Discrepancy and rationale:** A new operator cannot tell what these names denote in this environment, why their states matter to the study or what independent confirmation would satisfy the requirement. The prohibition on changing services is clear; the missing information concerns recognising and confirming the prerequisite, not operating the services.

### Nit — The unit of the retrospective exclusion is ambiguous

**Affected scope:** Lines 155, 162, 168, 172–174.

**Evidence:** The same player takes part throughout four fresh campaigns. The first unprompted campaign battle is retrospective and excluded from forecast counts. Several routing decisions depend on prospective battles.

**Discrepancy and rationale:** “First” could mean once for the entire study or once per fresh campaign. With at most three manual battles in each campaign, the difference materially affects the available observations. State which sequence resets the exclusion.

### Nit — The Verdun transition is described differently in the feature and the plan

**Affected scope:** Lines 80, 168.

**Evidence:** The feature describes a transition from taking a point to holding it and gaining another. The plan stops at the first transition from holding one point to pursuing another.

**Discrepancy and rationale:** The first description suggests that retaining the first point and pursuing the second become responsibilities together. The second suggests an intervening holding phase. A reader cannot tell whether the operator should stop when the first point is taken or wait for a subsequent change in instructions.

### Nit — The final decision list mixes alternatives with a common reporting requirement

**Affected scope:** Lines 184–189.

**Evidence:** The operator is told to apply the first applicable rule. Rule 4 instructs the operator to record the strongest rival explanation and the observation that would reverse the decision.

**Discrepancy and rationale:** Read literally, selecting an earlier rule bypasses rule 4, including when recommending a follow-up. The wording of rule 4 suggests it may instead be intended for every decision. Separate it from the alternative branches if it is a common reporting requirement.

