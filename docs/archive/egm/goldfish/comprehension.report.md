
*2026-12-15T17:11:27.022Z openai/gpt-6.3-astra*

# Comprehension Goldfish — Brainstorm report

## Returning to the sector

### 1. The order may change why I start, but not why I stop

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** In *A decision the player could describe*, the commander captures a qualifying point and considers stopping. But if the assignment is irrevocably credited at capture, its reward is already secured whether the commander stops or continues. The remaining decision may be exactly the stock decision about further losses, fatigue, National Will and the prospect of removing a star. The competing demand elsewhere could explain the change of mind entirely without the order.

This is a conjecture about the proposed incentive, not a finding about when the game awards credit. It matters because the experiment could produce a convincing account of a changed decision for the wrong reason.

**Ergonomic Requirement:** Distinguish the decision to undertake a battle, the commitment made before capture and the decision immediately after capture. At each point the player must be able to identify what is still at stake. If the order changes only the first two, retain it on those merits if worthwhile, but stop describing it as a new reason to end a battle.

### 2. A successful battle can leave four different questions unanswered

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** *The stock game already answers part of the brief*, *Theatre commander* and *Crossing the boundary and saving* describe distinct systems. I could complete an assignment, win a minor victory, leave the sector's stars intact and return without the deployment position I thought I had earned. None of those outcomes necessarily contradicts another.

Even after understanding the rules, I might not know which event earned the payment, whether losing the point again mattered, or whether the next visit will reflect anything I did. A generic success message would reinforce the wrong interpretation for R5 and R9.

**Ergonomic Requirement:** The player must be able to distinguish assignment credit, battle result, strategic progress and next-visit consequences using the actual result and campaign displays. Before committing, they must know whether capture alone or possession at a later point counts. Afterward, ask them to predict what they will find on returning. If the relevant outcome cannot be communicated reliably, narrow the promise rather than lengthening the briefing.

### 3. An optional order can quietly become compulsory manual play

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** S09 already treats automatic resolution as an escape from repetitive battles. A tactical assignment that cannot receive credit through automatic resolution could make the player feel obliged to fight precisely the battles they wanted to skip. A warning would make that obligation understandable without making it enjoyable. The documented possibility of expiry without a failure pane compounds the ambiguity.

**Ergonomic Requirement:** Before choosing how to resolve a battle, the player must understand whether each route can satisfy the assignment and what passing it up costs. Distinguish a voluntary refusal from an unwanted manual battle undertaken to avoid forfeiting a reward. If the latter becomes routine, prefer an objective whose completion does not depend on the resolution method, even if the tactical wording tests well.

### 4. The staff choice may ask me to remember information I cannot inspect

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** The proposed two-way choice depends on contrasting resource positions. *Theatre commander* distinguishes the strategic supply bank, regional capacity and battle budget. *Borrow the decision, not the setting* explicitly cautions against assuming access to the map from a choice pane.

I could correctly predict both payments and still have no idea whether either payment would let me support the sector that needs it. An eloquent staff argument might actually make this worse by suggesting a local benefit that a regional limit prevents.

**Ergonomic Requirement:** A choice must be decidable using information available when it is presented, or information the player can inspect without committing. Ask not only “What will my balance be?” but “What can I now do that I otherwise could not?” If the latter depends on inaccessible information, choose another trade-off. Do not solve it with more persuasive dialogue.

### 5. A different opening is not necessarily a discovery the player can make

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** In *A different opening problem*, the author knows which two formations moved. A new player has no equivalent comparison. A returning player may interpret a familiar formation being absent as a recruitment, arrival or availability problem, particularly given F5. Neither player necessarily sees the new opportunity.

**Ergonomic Requirement:** The alternate start must make sense without knowledge of the original deployment. A player should be able to identify two plausible commitments and the constraint preventing both from the current position alone. If the interesting difference is apparent only when comparing starting files or reading a list of changes, the variant has not established a more intelligible opening.

## Challenging the diagnosis

### 6. I may understand the campaign perfectly and still dread the next battle

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** S15, S20, C1 and C2 give reasons to suspect that repetition occurs after deployment. The proposed decision test could register success because I choose a different sector while I still perform the same sequence of actions once there. Conversely, it could miss a substantially better battle because I chose the same sector and committed the same resources.

**Ergonomic Requirement:** Treat the player's first meaningful revision of their battle plan as a separate measure of variety. Ask what they expected, what they observed and what they changed as a result. Distinguish adapting to an opponent from compensating for an order that did not work.

Two bolder directions deserve consideration if that distinction changes the diagnosis:

- **An opponent whose intentions become readable during play.** A mission-local Lua experiment could contrast an opponent that visibly commits early with one that retains more of its existing allocation for a later response. The interesting experience is recognising that the familiar opening no longer warrants the familiar commitment. The cost is substantial: behaviour must remain credible, legal and distinguishable from inactivity or privileged resources. *Battle AI* documents relevant managers, not proof that either behaviour can be delivered. If the player can distinguish the policies only from an author's explanation, reject them.
- **A battle with a different problem of space.** Consider a purpose-built scenario in which two separated objectives are both accessible but supporting both is difficult, contrasted with one where the same resources can serve either. This could change what the player watches and when they reconsider deployment without changing unit strength. The cost is terrain and objective design, credible opponent behaviour, both orientations and, for campaign use, continuity on return. If players still settle into the same sequence after learning the layout, additional maps would buy novelty rather than depth.

### 7. Remembering yesterday's assignment is weaker than inheriting yesterday's problem

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** The completion-list experiment in *A past that matters* tests whether I can understand what happened. R5 and R9 ask for something stronger: whether yesterday's success changes what I can attempt today. A dispatch that remembers my success but offers an interchangeable task may make the absence of actual continuity more conspicuous.

**Ergonomic Requirement:** Separate recognition of the past from a consequence of the past. For any claimed consequence, the player must be able to name an available action or constraint that differs because of the earlier result.

A bolder possibility is a **short campaign operation with alternative obligations**. A verified local success might make relief or consolidation the next eligible assignment, while an unsuccessful attempt leaves a renewed effort competing with commitments elsewhere. The aim is to let the player anticipate a different next problem, not simply collect another reward. The cost is reliable outcome attribution, meaningful alternatives on both branches, changed ownership, expiry, automatic resolution and reload handling. It also risks making one branch consistently preferable.

If the owner specifically wants a captured position to affect deployment, investigate that as a separate, more expensive direction. Evidence of final possession and safe deployment rights would change my assessment; a capture count would not. Neither a branching dispatch nor a remembered sector name satisfies that request.

## Future content author

### 8. The author can write a valid event that tells an untrue story

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** *Theatre commander* distributes responsibility across the event definition, offer rules, faction tables, result presentation and completion signals. An author may reasonably assume that defining a regional request makes it regional, that tracking completion guarantees visible feedback, or that a choice's narrative can describe a later consequence. The documented interfaces do not establish those implications.

Reusing a scheduled event introduces another risk: an existing condition or later reference may still depend on its former meaning. A successful appearance and payout would not expose every such mistake.

**Ergonomic Requirement:** Every authored assignment needs one intelligible account of who can receive it, why it appears now, what counts, what does not count, when it ends, who receives the outcome and what later content depends on it. Distinguish rules enforced by the game from claims made only in text. A future author should be able to establish those facts before writing faction-specific prose. If the available evidence cannot support the story, change the story or abandon the substitution.

### 9. “Nothing happened” is not an actionable authoring result

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** *What shipped, and how the loader works* and *One concrete extension path* describe several independent reasons why a change might appear ineffective. A replacement can be shadowed, a variant can escape a parent modification, an event can be ineligible or displaced, and an outcome can occur without the expected presentation. These cases have very different remedies. A visible mod title or a completed battle establishes little about which occurred.

**Ergonomic Requirement:** The authoring workflow must distinguish at least four questions: Was the intended content loaded? Was it eligible and offered? Did the qualifying action register? Was the correct consequence applied and shown? For each, identify the available evidence and the next useful check. Where the documented tools cannot distinguish two failures, label the result inconclusive rather than inviting speculative changes to rewards, eligibility or scripts.

### 10. The comparison itself can teach the player the intended answer

**Severity:** Major  
**Dimension:** UX & Developer Ergonomics

**Usability Friction:** *Future comparison protocol* asks the player to explain sector selection and stopping intentions repeatedly. Those are useful questions, but they also direct attention to the very trade-offs the proposal hopes players will discover. A participant may learn to look for a stopping point because the experiment keeps asking about one. Hiding all prose introduces the opposite problem if it removes the only explanation of the rule.

**Ergonomic Requirement:** Include an unprompted opportunity to encounter each change before asking targeted questions. Compare narrative framing against concise wording that preserves the same actionable information, not against an unexplained mechanic. Record separately whether the player noticed the opportunity, understood it, acted differently and wanted another encounter of that kind. A player who can explain the design after prompting but would normally ignore it has demonstrated comprehension under instruction, not an improved reason to return.
