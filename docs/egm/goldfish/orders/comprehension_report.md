
*2026-12-16T14:27:37.532Z openai/gpt-6.3-astra*

## What this proposes

On a previously contested campaign front, offer the human defender an optional order to retain the first visibly challenged home point continuously until the normal battle clock expires. Offer it only when the player can still choose between two competing commitments but cannot afford both. Losing the named point even briefly breaks the hold, while an unresolved order at an early finish earns no assessment. The initial implementation is a disabled, offline rule tested against synthetic battle reports, not a change to live gameplay or rewards.

## How the existing system works, per this document

Campaign battles can revisit the same battlefield layout, and the game exposes some information about the defending region and previous fighting. The existing tactical system tracks point ownership, score and a battle clock that can pause, resume or expire early. Settlement can transfer ownership independently of what happened during live play, so final ownership cannot establish uninterrupted possession. The existing V2 integration operates at the strategic level and does not currently provide the complete tactical observations needed for this order.

## Findings

### 1. The competing commitment is never concretely identified

**Severity:** Major  
**Affected lines:** 7, 13, 17, 27, 31–33, 84, 92, 96

The document repeatedly describes a scarce allowance, spending at one point rather than another, and two mutually exclusive commitments. It never identifies what the player actually spends or commits, or gives an example of an existing gameplay action that consumes that allowance.

The open questions explicitly acknowledge that affordability and reachability require proof. The separate comprehension gap is that the reader cannot tell what those proofs would concern. The implementation reduces the entire distinction to `choice=true`, and the proposed paired trials assume equal costs without establishing what is being costed. I understand the intended trade-off but cannot picture the actual player decision that would demonstrate it.

### 2. The field identifiers are not connected to one another

**Severity:** Major  
**Affected lines:** 50, 79, 83

The evidence identifies `FAR_20x22_MAP_03.lua`, describes “I normal,” “initially side A,” an Allied control variant and an “actual base,” while the implementation accepts field names derived from `FAR_20x25_MAP_02_000_ALLIED`. The document does not explain what “I normal” denotes or how these differently named identifiers relate to the same battlefield.

The cited evidence may establish that relationship, but the document itself does not explain which identifier represents the battlefield instance, which represents its supporting script, or why the accepted field names cover both defending factions. A fresh reader cannot trace the intended field restriction from the evidence to the implementation.

### 3. The boundary between an ignored contact and a disqualifying challenge is unclear

**Severity:** Major  
**Affected lines:** 18, 27, 53, 84

The feature requires the first unique **visible** qualifying enemy attack and excludes several kinds of activity from issuing an order. The implementation says an “ineligible first challenge” ends consideration, but does not establish which excluded observations count as challenges for that purpose.

For example, if an enemy attack is known to be invisible, then a later attack becomes visible while both homes remain owned and both responses remain available, it is unclear whether the later attack is the first qualifying challenge or whether the opportunity has already been retired. This differs from uncertainty about visibility, which the document explicitly treats conservatively. The distinction determines which histories can produce an offer.

### 4. The required replay reversal has no defined observable meaning

**Severity:** Major  
**Affected lines:** 13, 31–32, 92, 96

The final acceptance criteria require both a visible costly change and a “replay reversal.” Earlier passages describe several different reversals: the opposite point coming under pressure first, the player choosing the other commitment, and continuity and final ownership favouring different outcomes.

These are not equivalent demonstrations. A replay might name the opposite point while the player follows exactly the same decision policy. The document does not establish which change must be observed to satisfy the acceptance criterion, making it difficult to interpret the proposed evidence or understand when the hypothesis has survived testing.

### 5. The shared job guard is an unexplained execution prerequisite

**Severity:** Nit  
**Affected lines:** 90

The implementation instructs the reader to run `tools/check` under the “shared job guard,” but neither defines that project-specific facility nor links to its usage instructions. A reader can identify the check to run but cannot determine how to satisfy the stated execution requirement from this document alone.
