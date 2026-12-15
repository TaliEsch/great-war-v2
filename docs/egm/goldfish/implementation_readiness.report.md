
*2026-12-15T17:12:27.570Z openai/gpt-6.3-astra*

# Compatibility and rollback — Implementation Readiness

Mode: BRAINSTORM

## Smallest defensible compatibility promise

**A fresh campaign, one experimental configuration, one supported game build.** A campaign may be resumed only with the same experiment version and active mod configuration with which it started, and only after that configuration passes save/load testing.

Returning to stock means disabling the experiment and starting a clean stock campaign. It does not mean continuing the experimental campaign without the mod. Changing experiment versions likewise means starting again unless a particular upgrade path has been demonstrated separately.

This is a proposed compatibility boundary, not a claim that even same-version resumption works today. None of the readings establishes a general save migration contract.

## Migration and compatibility risks

### 1. A reversible installation is not necessarily a reversible campaign

**Severity:** Blocker  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** The modding map, “Crossing the boundary and saving,” documents engine-managed saves but no verified schema or migration contract. The 2.1.0 update introduced an option to load mismatched mods while requiring new saves for its own changes. Those two facts make the distinction particularly important.

An experimental campaign could retain changed deployment, outstanding assignments, earned rewards or altered strategic circumstances after its definitions disappear. A successful load would not establish that the campaign remained correct.

**Migration Requirement:** Establish separate stock and experimental campaign populations from the outset. Never require an existing stock campaign to enter an experiment. Retire experimental saves with their configuration; do not attempt to reverse earned consequences, edit saves or rely on the mismatch option. A future exception requires evidence for the specific transition, including subsequent turns and campaign completion, not merely reaching the strategic map.

### 2. Reusing an objective ID can conceal a change in meaning

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** The proposed limited order retains an existing event ID. The modding map, “Theatre commander,” distinguishes scheduling, queued presentation, duration, recorded completion and faction rewards. “Crossing the boundary and saving” establishes that objectives can be saved and loaded. It does not establish whether an outstanding strategic event remembers its original definition or consults the current one.

A campaign crossing versions could therefore present an old instruction with a new completion condition, reinterpret partial progress, or satisfy a later dependency for an achievement the player never actually made. These are possibilities, not observed defects.

**Migration Requirement:** Treat a change in objective meaning as a new campaign version even when its identifier is unchanged. Within one version, require consistent behaviour across an unread offer, an active assignment, progress, expiry, completion and subsequent reloads. Check downstream references as well as payment. If the original event has dependencies that require its original meaning, reject that substitution.

The staff-choice experiment is a useful contrast: unchanged outcomes reduce this risk, but only if the original text identifiers are not shared by unrelated choices and both result panes remain truthful.

### 3. Mod selection does not establish which rules are running

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** “What shipped, and how the loader works” documents different rules for duplicate mod identities, replacement paths and additional XML. Two versions can be confused through duplicate discovery; two modifications can interact without one simply replacing the other. A visible experiment title cannot establish that its intended definitions reached both presentation and simulation.

**Migration Requirement:** Support one standalone experiment initially, with a distinct version identity and no other active mods. Establish an observable gameplay difference and its disappearance in a clean stock start. Do not overwrite a previous experimental version and assume existing saves still refer to equivalent content.

If combined configurations become desirable, treat each supported ordering as a separate compatibility claim. Conflicting results between orders, mixed instructions and outcomes, or an unexplained difference after disabling are stop conditions. No Workshop dependencies are necessary to establish the initial promise.

### 4. A starting deployment is a campaign fork, not a toggle

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** “Theatre commander” distinguishes shared regional definitions from campaign-specific starting files. Starting formations also affect regional supply capacity, while fatigue and attacked-state settings affect recovery. A nominal exchange of equal forces could alter more than initial reach. A shared definition could unintentionally affect the other start.

There is also no evidence that enabling the experiment during an existing campaign would relocate anything correctly.

**Migration Requirement:** Limit the alternate deployment to new campaigns in its declared start. Require the other start to remain unchanged and the original deployment to return on a fresh disabled start. Verify both player seatings, including the AI controlling the relocated forces. Reject any variant that reapplies starting positions on reload, changes unrelated regional conditions, breaks opening events or depends on a new campaign instance without its associated AI and event mappings.

The unchanged start is a valuable negative control, not merely another balance sample.

### 5. Auto-resolve may create a second, incompatible version of an order

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** The tactical capture objective is documented, but equivalent auto-resolve evidence is not. The tactical-to-strategic reports described under “Crossing the boundary and saving” do not establish final point ownership or even that the same evidence exists for a simulated battle. S09 explicitly connects repetition with choosing auto-resolve.

An optional assignment could silently make manual play economically preferable. It could also change the meaning of declining a battle without changing any displayed reward.

**Migration Requirement:** Establish whether manual and simulated results can satisfy the same stated condition. Compare against the original optional task, an ordinary minor victory and a campaign opportunity deliberately left unresolved. Include capture followed by loss or withdrawal, repeated capture and reload around the result.

If equivalent credit cannot be established, accept a manual-only assignment only where an existing comparable restriction is clearly communicated before commitment and introduces no new systematic advantage. Otherwise select a strategic condition. Do not infer capture from a victory category simply to produce parity.

### 6. A remembered consequence needs a reliable account of what happened

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** “Theatre commander” describes generic and outcome-specific completion signals. “Crossing the boundary and saving” distinguishes new-game and load paths, and documents JSON interfaces without establishing ownership, restore order or per-save isolation.

A follow-up could be offered twice, inherited by another campaign, attached to the wrong sector or offered after ownership has changed. These risks exist even when the follow-up itself pays nothing: consuming an available assignment slot is already a consequence.

**Migration Requirement:** Prefer consequences derived from authoritative current conditions. Require the same eligible next choice after uninterrupted play and after reload, including two campaigns resumed alternately. Missing or ambiguous history must produce ordinary stock behaviour, not a guessed result. Do not introduce a private history in an unverified shared persistence field.

A documented, isolated persistence mechanism with reliable restoration and a defined missing-version fallback would change this decision. Until then, reject designs whose correctness requires permanent new records.

### 7. Permission to read game data does not establish a safe runtime boundary

**Severity:** Blocker  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** OWNER-DECISIONS.md authorises game-data reading for private modding and supersedes the narrower research assumption. It does not establish that a copied executable uses separate Documents, Steam identity, cloud storage, settings or profiles. The modding map identifies multiple possible save locations and potential Proton redirection.

**Migration Requirement:** Keep this review research-only. Before future execution, establish that the authorised test environment isolates every relevant owner-facing location and complies with BRIEF.md. Stop if that cannot be demonstrated. Do not use a real campaign to discover where writes occur.

The owner's last-resort position on native injection is not approval of a particular intervention. An unavailable XML or Lua capability is a reason to reconsider the feature or seek a separate decision, not to expand the experiment's permissions automatically.

## Directions worth challenging the hypothesis with

### A. A different battle problem without a different campaign

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** S15, S20 and C2 leave open the possibility that the repeated tactical solution, rather than the strategic incentive, is the principal source of boredom. A campaign order could make the player fight more of precisely the battle they dislike.

Consider a standalone pair of engagements on comparable ground: one about holding while relief arrives, another about recovering an exposed position under an existing time constraint. The interest comes from changing what constitutes a satisfactory use of the same force, not from adding a campaign reward.

**Migration Requirement:** Keep this an independent scenario comparison until the objective and opposing AI can finish reliably in both roles. The cost is substantial mission, map and AI validation, but campaign migration exposure is much smaller. If the owner changes their tactical approach here but not under a limited campaign order, that would justify prioritising battle types over additional events.

### B. An opponent that reacts to the kind of battle being fought

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** Rather than merely varying an opening priority, consider an opponent that changes its local commitment after a visible setback: preserving a threatened position in one situation and contesting another available objective in another. This could interrupt a rehearsed sequence midway through the battle. “Field commander” documents AI managers and control-point changes, but not that an arbitrary change of plan preserves all standard behaviour.

**Migration Requirement:** Keep any adaptive policy confined to a mission and dependent on current, legitimately available battle information. A resumed battle must not forget a decisive condition or repeat a completed response. If that cannot be established, use distinct fixed mission policies instead.

The cost is high: distinguishing purposeful restraint from a stalled manager, checking both roles, and assessing whether altered spending damages subsequent campaign play. A visible change in the player's response without higher enemy allowances would justify that cost more convincingly than a higher AI win rate.

### C. A campaign that remembers commitments rather than captured terrain

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** R5 and R9 want a different battlefield after success. A distinct, potentially worthwhile alternative is a campaign in which concentrating forces produces a later dilemma elsewhere: the commander's previous allocation changes which requests are credible now. The enduring fact is where resources were committed, not an invented claim that a hill remained occupied.

This would test whether the player values consequences more than additional assignments. It could also become an invisible punishment for concentrating forces if the game cannot explain why the later request appeared.

**Migration Requirement:** Separate a version based on present force distribution and existing regional conditions from one requiring remembered promises. The former could survive reload without a new history if the relevant state is reliably available. The latter must wait for evidence that commitments can be identified, restored and retired correctly.

The cost ranges from moderate conditional-event work to a large cross-campaign persistence problem. If present conditions produce the same decision with less state, prefer them. If only exact held ground satisfies the owner, acknowledge that this alternative does not meet that need.

### D. A linked operation with a fixed geography and a changing role

**Severity:** Major  
**Dimension:** Migration & Backward Compatibility

**Compatibility Hazard:** A more ambitious answer to repeated maps is to return to the same damaged ground with a different responsibility: first secure an objective, later protect a withdrawal or relieve its defenders. The familiar terrain becomes useful knowledge rather than reused scenery. This borrows continuity from Close Combat and changing initiative from Verdun without requiring continuous territorial conquest.

The documented battlefield stages, orientation-specific templates and retained terrain make changing a sector's map identity particularly risky. A sequence that depends on a compulsory second battle could also contradict campaign developments.

**Migration Requirement:** Preserve the battlefield identity throughout an operation. A later role must remain legal for the actual owner, direction and campaign situation; otherwise the sequence ends without penalty. Require a return visit after reload, changed ownership, an intervening unrelated battle and a case where the expected return never occurs.

The cost is high because map compatibility, mission completion, opposing behaviour and campaign scheduling all meet here. A successful standalone engagement would justify investigating that integration. It would not establish that existing campaign saves could acquire the operation safely.
