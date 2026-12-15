
*2026-12-15T17:11:08.737Z openai/gpt-6.3-astra*

# Cost and architecture — Brainstorm

The provisional ranking prices the size of a change more accurately than the cost of finding out whether it works. A small XML edit can require hours of campaign play to evaluate and still tell us very little about why the fourth battle feels like the first. I would give greater priority to changes that produce a different decision repeatedly, without requiring another mission slot or another campaign restart.

## 1. A limited order may reward entering a battle without changing when to leave it

**Severity:** Major  
**Dimension:** Cost, Quota & Token Economics

**Risk Description:** The example in *A decision the player could describe* assumes that securing a limited objective can make stopping attractive. But suppose the reward becomes secure upon capture and remains secure whether the player stops or continues. At that point, both alternatives include the same reward. Unless receiving it changes a binding resource constraint, the cost and benefit of pressing onward are still those of the stock game.

This is a conjecture about the proposed incentive, not a finding about how `CaptureObjectTactical` actually settles. The distinction matters because the stock game already makes minor victories consequential (*The stock game already answers part of the brief*). We could spend a scarce assignment on something that changes which battle the commander starts but never changes how they fight or finish it.

**Mitigation Requirement:** Separate the decision to enter from the decision to continue. Establish when credit becomes secure, what can still be lost, and which alternative use of resources remains available at that moment. If the order changes entry but not stopping, retain it only on the merits of that narrower result. If neither changes, do not expand the content pool.

A bolder alternative is a **relief operation**: the meaningful choice is whether to commit further resources here while an existing obligation elsewhere remains achievable. Its value comes from a real scheduling conflict rather than an additional payment. The cost is establishing that both opportunities are legal, visible and genuinely competing within the available turns. Evidence that the commander cannot redirect any relevant commitment within that window would rule it out.

## 2. The scarce campaign resource is mission time, not the number of event definitions

**Severity:** Major  
**Dimension:** Cost, Quota & Token Economics

**Risk Description:** *Theatre commander* documents one primary and up to two secondary missions. An event can contain up to two objectives and up to two rewards per faction per choice. These are documented limits, not estimates of how much content the engine can store. The readings do not establish that every hard choice consumes a secondary slot.

Replacing a mission preserves its nominal slot but not necessarily how long it occupies that slot. A quickly completed assignment might allow more offers and rewards; a rarely achievable one might obstruct more interesting work. The scheduler's actual refill behaviour is unknown. Expiry, priority, unread presentation and recorded completion are distinct concerns.

This also limits the value of a large campaign event library. Ten additional eligible stories are of little use if the player encounters the same two long-lived assignments throughout the period when those stories matter.

**Mitigation Requirement:** Budget secondary missions in **occupied slot-turns**, alongside offers, completions and payments. Establish whether early completion frees capacity immediately, next turn or only at another scheduling opportunity. Compare the number and kind of stock opportunities displaced, including those that would have appeared after the substituted task.

A more ambitious direction is **competing theatre demands within one existing offer**, rather than two concurrent assignments. One decision could redirect an existing opportunity toward preparing a threatened sector or supporting an offensive. It would offer variety without reserving both secondary slots. The cost is proving that the alternatives actually exclude each other and that their consequences fit the available choice and reward interfaces. Two attractive descriptions of the same allocation would not qualify.

## 3. The three proposed pilots have very different returns on the player's time

**Severity:** Major  
**Dimension:** Cost, Quota & Token Economics

**Risk Description:** The owner describes boredom after a few battles. S15 and R7 describe repeated tasks, while S20 also identifies repeated openings. The reserve swap principally changes the beginning of a campaign. The staff rewrite changes information rather than the underlying allocation. Neither necessarily produces a new problem on the fourth visit to a sector.

The comparison protocol is substantial even before testing combinations. Under its proposed three paired opportunities per side per start, a feature eligible everywhere needs 12 pairs. Two such features plus a reserve variant confined to one start would amount to 30 pairs, or 60 observations, if all were eligible. That is illustrative arithmetic, not a requirement for 60 separate campaigns. Finding suitable situations, reaching them again and checking both outcomes may dominate the cost of the edits.

**Mitigation Requirement:** Give each candidate an explicit useful lifetime: once per start, occasionally per campaign, or repeatedly per battlefield. Count time to first changed decision and whether it recurs after the surprise has worn off. Use a small disqualifying comparison before committing to the full pilot. Do not count reading time or extra manual battles as added depth.

I would move the reserve swap down unless the owner frequently restarts or the changed deployment continues to create distinct choices after the opening. Conversely, if the same tactical routine persists across visibly different stock starts and strategic pressures, that is sufficient reason to investigate tactical alternatives earlier, even if their engineering effort is greater.

## 4. A reactive opponent is affordable only if it does not multiply the battle's existing work

**Severity:** Major  
**Dimension:** Cost, Quota & Token Economics

**Risk Description:** *Field commander* documents default offensive order updates every two seconds, offensive planning every fifteen seconds and defensive checks every five seconds. That corresponds to roughly 30, four and twelve opportunities per simulated minute respectively, for each applicable cycle. These are documented defaults, not measured processor loads or evidence that every manager runs simultaneously.

A condition that considers every company against every possible objective on every order update grows with both armies and map complexity. A condition attached to every capture or morale change has a different problem: many notifications may arrive together. Neither the peak notification rate nor spare simulation time is established. Replacing an event cycle also risks disabling ordinary AI behaviour altogether.

The player evidence gives a reason to accept some engineering cost here. S09, S12 and C2 suggest that repeatedly defeating a familiar routine may be the problem even when the campaign has supplied a good reason to fight.

**Mitigation Requirement:** Consider a **defence that changes its priorities after a contested point changes hands**. The commander would have to discover whether the opponent continues contesting that point or preserves its remaining position. This could change the middle of repeated battles rather than merely their opening.

Budget the experiment for one local policy decision at an existing planning opportunity, using information legitimately available to the opponent. No new continuous battlefield sweep, faster order cycle or accumulating history of individual units. Preserve ordinary manager activity and allocations. Compare busy periods, idle time, decision delays and frame time against the same stock battle, not just average performance over a quiet opening.

If the available policy controls cannot express a meaningful response without displacing standard behaviour, the idea is too expensive on that surface. If a bounded change produces recognisably different battles without extra resources, it deserves higher priority than a larger orders library.

## 5. Persistent consequences need a reliable fact more than they need storage

**Severity:** Blocker for exact territorial carry-over  
**Dimension:** Cost, Quota & Token Economics

**Risk Description:** R5 and R9 ask for gains that matter on the next visit. *Crossing the boundary and saving* documents tactical reports containing type, source, destination and count, not necessarily the identity or final ownership of a particular position. It also distinguishes engine-managed saves from an understood save format. The available JSON interfaces have no established safe capacity, ownership or restoration contract in these readings.

The expensive failure is not running out of bytes. It is maintaining a second account of the battlefield that disagrees with the game after recapture, withdrawal, a change of attacker, auto-resolution or reload. A small record can still be wrong in every subsequent battle.

**Mitigation Requirement:** Treat reliable final ownership and a supported way to apply it to the next deployment as separate prerequisites. Neither a capture notification nor successful storage satisfies both. Do not budget a custom campaign history until both are established.

A bolder but cheaper form of continuity is a **battlefield that changes its operational role with repeated fighting**. For example, an extensively contested sector might offer a relief or consolidation problem instead of another identical clearance assignment. The documented local battle count and existing terrain progression make this worth investigating without maintaining a parallel history. It could make the player reconsider returning precisely because they have fought there before.

The cost is verifying the meaning and availability of the count, distinguishing unavailable data from a genuinely fresh sector, and proving that the resulting role fits the current owner and circumstances. It would not fulfil R5's request for retained ground. If repeated fighting changes only the wording, reject it as a persistence feature.

## 6. A new battle type may buy more variety per map than another location

**Severity:** Major  
**Dimension:** Cost, Quota & Token Economics

**Risk Description:** *Field commander* identifies terrain, objects, passability, deployment, control points and orientation-specific trench templates as coupled work. A new campaign location also inherits existing damage and AI obligations. The cost is not proportional to the number of terrain files.

Even a modest illustrative matrix of two orientations, two player roles and three battlefield stages gives twelve combinations where all apply, before weather, reload or different opponent policies. That is a planning estimate, not a documented minimum. Some combinations may be impossible; others may need substantially more coverage.

S20 and C2 support investigating geography, but R7 and S15 suggest that moving the same clearance task elsewhere may have short-lived value.

**Mitigation Requirement:** Investigate a **different battle problem on familiar ground** before committing to a collection of locations. A candidate is a relief or holding action where preserving the ability to continue matters more to the player than clearing every point. Unlike a secondary order attached to a normal assault, a genuinely different battle type would need the opponent, objective feedback and settlement rules to recognise the different purpose.

The documented mission triggers, objectives and AI managers justify exploring that possibility. They do not establish that an alternative battle result can be reconciled with campaign victory, Will and auto-resolve. That boundary is the main cost. If it cannot be crossed safely, retain the distinction between a standalone scenario and a campaign feature.

If changing the task leaves play unchanged but a different stock layout reliably changes commitments, reverse the priority and invest in geography. Require a new layout to demonstrate a distinct decision before paying for its full campaign integration.

## 7. Individually successful changes can still exhaust the campaign's balance budget together

**Severity:** Major  
**Dimension:** Cost, Quota & Token Economics

**Risk Description:** *Key Decisions & Staging* correctly separates the initial trials. It does not follow that successful trials are safe to combine. A reserve relocation can make a limited order easier to complete; a better-understood staff allocation can make the same relocation more valuable. Each may appear neutral against stock while together they establish a reliable opening advantage.

Three independently switchable changes give eight configurations including stock. Adding three more gives 64. Those are counts of possible configurations, not a recommendation to play every combination. The loader's documented precedence and XML modification rules add another source of uncertainty: two changes can alter one another before the campaign even begins.

**Mitigation Requirement:** Give each proposed feature a short account of which scarce resources, eligibility conditions and campaign objects it shares with other features. Require paired interaction checks where those overlap, particularly reserve access, task completion and reward timing. Avoid supporting arbitrary combinations by default.

For a private single-player project, one coherent, tested configuration is worth more than a menu of independently selectable systems whose interactions cannot be afforded. Expand that commitment only when the combined version produces decisions the individual versions do not, without concentrating rewards or weakening the opponent.
