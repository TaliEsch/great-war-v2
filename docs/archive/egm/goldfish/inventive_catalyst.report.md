
*2026-12-15T17:10:49.230Z openai/gpt-6.3-astra*

## 1. A limited success that changes the decision to stop

**Severity:** Major

**Dimension:** Contradiction Elimination & Inventive Transforms

**Contradiction:** Reliable credit for an achievement regardless of the eventual battle result versus making that achievement change the value of continuing the battle.

The distinction matters in the concept brief’s “A decision the player could describe.” Imagine the commander has just captured the qualifying point. If the reward is now secure whether they stop or continue, it belongs on both sides of the comparison. Unless it changes what they can afford, it cancels out. The ordinary reasons to pursue a Great Victory remain.

The order could still change whether the commander *starts* the battle or which point they pursue. That is a different effect. The documented capture objective does not establish a new reason to stop. Existing minor victories already affect Will, and subsequent reinforcements cost more (“The stock game already answers part of the brief”).

**Inventive Resolution Pattern:** Inversion. Instead of paying for finishing the current job, give the resources still unspent a competing job.

Consider a campaign event announcing a forthcoming opportunity for an intelligence assignment elsewhere. The commander knows its ordinary cost and when it becomes available. On a comfortable budget, pressing the current battle remains attractive. On a tight budget, another commitment might put the assignment out of reach. The interesting moment is the last expenditure the commander can afford *without losing the alternative*.

This borrows the mutually exclusive uses of an opportunity from Paths of Glory and the changing value of resources from FTL. An Allied staff might be preparing to meet a coalition commitment; a German staff might want information before committing its remaining reserves. Neither needs knowledge of the opponent’s future actions.

Theatre commander documentation establishes intelligence objectives, event windows and Lua scheduling leads. It does **not** establish that expenditure in battle reduces the particular balance needed for that assignment, or that an advance notice can reliably predict its availability. Those are decisive questions. If the two expenditures draw on unrelated budgets, there is no dilemma.

**Secondary Operational Trade-offs:** Advance notice introduces scheduling and cancellation obligations. The event might crowd out other missions, privilege players who know the schedule, or encourage routine hoarding. A contingent opportunity must remain available on the advertised terms or be clearly withdrawn when circumstances change.

**Ideal Final Result (IFR):** The commander can see what another commitment would cost elsewhere. Existing expenditure and eligibility rules enforce the choice, without an additional reward for ending a battle. If the original limited order changes entry but not continuation, retain only the claim it demonstrates.

## 2. A battlefield that changes without forgetting its geography

**Severity:** Major

**Dimension:** Contradiction Elimination & Inventive Transforms

**Contradiction:** Increasing the variety of situations encountered on a return visit versus preserving the spatial consistency that gives the previous visit meaning.

S20 and C2 object to familiar layouts and openings; S08 values persistent terrain; R5 and R9 want previous gains to matter. Replacing the battlefield on each visit would undermine continuity. Reproducing every previous position would require considerably more state than the documented strategic capture reports provide. These are not the only alternatives.

**Inventive Resolution Pattern:** Preliminary Action. Author a battlefield with two genuinely different problems available from the outset, rather than generating a replacement battlefield later.

Imagine a sector with a compact group of accessible objectives and a geographically separate objective that competes for the same deployment budget. On the first visit the compact group is attractive. On a later visit, surviving fortifications and the available formation mix might make the separate objective the more economical commitment. The location stays recognisable; its relative costs change.

This takes competing places of unequal value from Tannenberg and continuity from Close Combat, without importing a mobile front. The historical justification is uneven local development of a fixed front, not a recurring geographical transformation.

The map tools document terrain, passability, objectives and orientation-specific trench templates. The August update documents local battle-count transitions. Neither establishes that retained works will produce the intended reversal. Compare two histories of the **same** map at similar battle counts. If the same opening wins regardless of earlier construction, this is another map, not a persistent consequence.

**Secondary Operational Trade-offs:** Considerable upfront map and template work; more combinations of direction, retained works and deployment to validate. Poor connectivity could manufacture variety through frustrating orders rather than meaningful choices. A consistently superior objective cluster would waste much of the investment.

**Ideal Final Result (IFR):** Yesterday’s construction changes tomorrow’s attractive commitments through the game’s existing terrain and occupancy rules. No separate campaign memory is needed. This would give earlier decisions consequences without pretending to satisfy R5’s stronger request for retained deployment rights.

## 3. A recognisable opponent that does not repeat a script

**Severity:** Major

**Dimension:** Contradiction Elimination & Inventive Transforms

**Contradiction:** Increasing variation in opponent behaviour versus preserving the player’s ability to understand and anticipate that behaviour.

S09 describes repetitive waves; S15 recalls an exceptional defence; C2 reports behaviour that erodes trust. Different scripted openings might supply novelty without addressing what happens once the familiar battle is underway. Unexplained variation could also reinforce F4’s suspicion of privileged AI.

**Inventive Resolution Pattern:** Dynamics. Give one mission a change of responsibility driven by a publicly observable change in the battlefield, rather than assigning a different personality at the start.

Consider a **relief battle** in which a change of control at an existing objective changes which position the opponent prioritises. The commander who expected to spend everything securing the first objective now has a reason to retain part of the deployment budget for the next phase. In another battle the control change never happens, so holding resources back may have been a mistake.

The inspiration is Verdun’s reversal of initiative, not its timer. Historically, a local success could change the immediate responsibility of the formations involved without moving the strategic frontier. The proposal changes the opposition encountered during an ordinary battle, not the campaign’s definition of victory.

The Field commander atlas documents `CONTROLPOINT_CHANGE`, attack targets, allocations and separate AI managers. It does not prove that priorities can be changed safely during play, that the relevant information is legitimately available to the opponent, or that normal planning will resume. Those limitations determine whether this can become a mission-specific Lua system.

**Secondary Operational Trade-offs:** Repeated changes of control could cause unstable switching, abandoned responsibilities or predictable behaviour that players exploit. Maintaining the ordinary AI event cycle is essential. Failure could make a supposedly more demanding battle easier. A tactical improvement would also say nothing about strategic passivity.

**Ideal Final Result (IFR):** The same opponent, map and initial resources produce different second halves because the player and opponent created different situations. The player can explain why the opponent’s priorities changed and identify a commitment they would reconsider next time. If only the opening looks different, or the opponent becomes easier to manipulate, the proposed battle type has not earned its complexity.
