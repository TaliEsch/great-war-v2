# A different reason to return

* **Author:** OpenChamber
* **Date:** 2026-12-15
* **Stage:** EGM brainstorm input. Not approved. No Goldfish findings yet. Replace the provisional analysis with a synthesis after independent reports; this is not the strategy draft.

## Overview

**Working hypothesis.** A single-player commander tires of returning to the same ground when the best use of the next turn is always the same. Vary what competes for the commander's existing resources, starting with one optional limited order, one staff choice and one alternate reserve deployment, tested separately. Keep a change only if a difference the player can see sometimes makes them choose a different battle, commitment or stopping point without making the campaign easier by default.

This might be the wrong diagnosis. A player who is tired of controlling units in the same way once a battle starts may get no relief from a better reason to start it. A large collection of new orders could become an extra inbox in front of the same fight.

## Analysis · questions the experiments must separate

[Player evidence](../02-design-strategy.md#what-people-actually-said) includes both the player who tried faster conquest and still got bored (S15) and one who enjoys the months of preparation before a crisis (S11). R5 wants captured ground itself to persist; a local task does **not** do that. The 37 accounts do not tell us which player the owner resembles. [Technical evidence](../01-modding-map.md#local-inventory) establishes files and documented interfaces, not that a proposed rule works at runtime. The [comparison survey](../02-design-strategy.md#borrow-the-decision-not-the-setting) gives us ways to test these explanations, not eighteen features to add.

### A decision the player could describe

Imagine the same damaged sector twice. In both cases a small optional assignment credits the capture of a qualifying point before it expires. Nothing in that order changes how a star is lost. The player has a better supplied front elsewhere and cannot commit the same reserves to both.

* **First situation:** the other sector is quiet. This one is close to changing hands and may recover if left alone. The assignment may be incidental; the commander keeps pressing for a Great Victory. If that was already the plan, count **no effect**.
* **Second situation:** another sector now needs those reserves. The player might take the limited result, accept the ordinary costs of ending the fight, and turn their attention elsewhere. They might instead ignore the order entirely. Only count a changed decision if they can explain why the available alternatives changed relative to the same situation **without** the order.
* **Counterexample:** the player touches one easy point, gets paid, then quits every time. That is a new routine, not variety. If one task can be completed accidentally in any battle, it can't give a particular sector a story either.

These are imagined positions, not claims that the event can select a particular point, that a ceasefire will be accepted, that committed forces can redeploy immediately, or that captured ground survives. The player should be able to tell what the order credits, what the campaign still requires and what they are giving up. The game already models partial results, fatigue and terrain history. Test the difference against those, not against a blank map.

### Competing explanations and different experiments

| What might be missing | Smallest discriminating experiment | What would change our direction |
|---|---|---|
| **A reason to stop.** Verdun changes initiative; Battle Brothers makes some contracts worth refusing. | Substitute a limited objective for one compatible optional task. Preserve its slot and expiry. No extra payment channel or new claim on ground. Compare against the old task **and** an ordinary minor victory. | If only the payout matters, or a tactical task penalises auto-resolve without warning, drop it. Try a documented movement or intelligence task instead. |
| **A reason to commit.** Paths of Glory gives one opportunity competing uses; Decisive Campaigns gives those demands a human voice. | Give one real two-way decision a clearer account of who wants what. Use unchanged outcomes, contrasting stockpiles and the original wording as control. Distinguish finding a trade-off from creating one. | If people understand it better but still choose identically, classify it as help text. If neither option ever hurts, look for another trade-off, not more urgent prose. |
| **A different opening.** Unity of Command makes reach matter; Gates of Hell varies what a force can attempt. | Change only the starting locations of two different but eligible rear reserves of the same faction. Compare reachable sectors and the opponent's next opportunity. | If the same route still dominates, or one side gets an uncontested breach, reject the swap. Compare the stock later start before authoring another setup. |
| **An opponent worth reading.** XCOM varies the situation rather than just the numbers. | If decisions before battle vary but the first minutes do not, set the order ideas aside. Compare a familiar deployment with an existing, different map or role. Only later consider two local Lua priorities under identical limits. | If the owner notices no difference until a stat changes, or the alternative leaves the opponent idle, don't expand the AI work. Check map constraints and order feedback instead. |
| **A past that matters.** Close Combat supplies continuity; Battlefield 1 changes who tells the story. | First see whether the existing completion list makes the last result understandable. Later, only if reliable, let a known outcome change which already legal follow-up is offered. | If a new dispatch only repeats yesterday's score, it is flavour. If a save cannot identify the relevant result, never imply continuity. No new persistent journal to rescue it. |

The historical test is whether a staff could reasonably change its aim while the front stayed put. Coalition pressure and limited versus ambitious aims on the [Somme](https://www.nam.ac.uk/explore/battle-somme) provide a reason. They do not justify obliging every campaign to replay the same offensive on schedule. A German theatre request needs its own motive; don't put the same Allied text under a different flag. No real person's invented words.

## Goals vs. Non-Goals

* **In scope:** private single-player campaign decisions on both sides; decisions a player can explain before knowing the result. Use existing information, force limits, missions, text and rewards first. A credible refusal is as useful as accepting. Keep the stock campaign available.
* **Out of scope:** a faster war as the objective, blanket changes to income, Will, stars, timers, research or combat stats, new currencies, forced additional clicks, fictional certainty about enemy actions, save editing, binary injection, multiplayer and release. No mod construction, launch, install changes or experiments during strategy work.
* **Permission boundary:** follow [the terms assessment](../01-modding-map.md#permission-is-narrower-than-capability). No game material in AI tools. A human permissions and isolation decision precedes any future game-facing work. An official editor does not resolve that question by itself.

## Alternatives Weighed · provisional, not owner decisions

* **Do nothing but change the starting conditions through existing menus.** Cheapest and still a live contender. A later start brings more technology and less Will. If that or the existing difficulty options address the problem, prefer a play recommendation over a mod.
* **More locations first.** A better answer if repeated layouts, rather than aims, are the cause. Hold until a comparison shows that changing location changes the decision. Campaign bindings, prior damage, both orientations and AI completion make a map more expensive than a new scenario title suggests.
* **Carry forward the exact ground gained.** Closest to R5's wish. Not a first experiment: a capture count isn't a reliable final position, deployment right or saved front line. It could compound an early advantage. A remembered task cannot be sold as a substitute for held ground.
* **Cut stars or add power to make each battle decisive.** Faster movement changes transfers of Will, access, the time available to research and how often players revisit terrain. It could improve pacing without changing the best move. Keep as a contrast, not part of these trials.
* **Generate a campaign of branching stories.** Stories without consequential choices run out; consequences without reliable state contradict the map. Prefer one branch that survives a reload to a tree of claims the game can't check.

## Key Decisions & Staging for Next Steps

1. **Now: decide what to challenge.** The hypothesis and ranking are proposals. Collect independent brainstorm reports, record missing lenses, reconcile disagreements and seek owner alignment before drafting. No reviewer has signed off.
2. **Later, if separately authorised: establish controls.** Compare the two stock starts, both sides, a return visit and at least one defence. Record why the player picked the sector, what they planned to spend and where they expected to stop. Separate menu settings from content effects.
3. **Data before code.** Test the first three rows separately with XML/CSV only, in that order unless evidence changes the ranking. If a safe, narrow change is unavailable, skip it. Do not combine three weak effects to claim success. Preserve the original objective budget, including how often rewards are actually earned.
4. **Decision before expansion.** Use the [paired comparison plan](../02-design-strategy.md#future-comparison-protocol-not-results). A new choice that always dominates, pays twice, misstates ownership, or relies on a broken opponent fails. If the objection is tactical sameness, change the research priority rather than enlarging the event pool.
5. **Only then consider documented Lua.** Ask first whether a known condition can change the next legal order without saving anything new. Separate a later mission-specific opponent trial from campaign logic. Treat unavailable state as a reason to use the stock behaviour. No native-code fallback.
