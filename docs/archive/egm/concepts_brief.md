# When does the battle become predictable?
> Historical brainstorm, before the [owner’s answer](../../../OWNER-DECISIONS.md). The [resolved strategy proposal](../designs/strategy.md) supersedes the staging below: battle variety first, not an aftermath branch.

* **Author:** OpenChamber
* **Date:** 2026-12-15
* **Stage:** Brainstorm synthesis for drafting, not an approval. [Owner direction](../../../OWNER-DECISIONS.md) · [owner checkpoint](questions.md)

## Overview

The first proposal could have made the player fight **more of the battles they already skip**. Paying at capture might change entry, but once earned the same payment belongs to both stopping and continuing. A stock staff choice can be easier to understand without creating any new choice. And there are no two occupied rear regions to swap outside the capitals. Retire that trio as a programme.

**Revised hypothesis:** the returning single-player commander can predict the remainder of a familiar battle too early. Keep the geography and price of war recognisable. Change which commitment looks worthwhile as the situation develops. The ideal result is a player who can point to what upset yesterday's plan, name what they gave up and want another go without a bonus for playing manually. If the battle is already interesting and only its aftermath disappoints, move to the consequence track instead.

## Analysis

[68 accounts](../initial/02-design-strategy.md#second-pass--what-survived-the-patches) are leads, not votes on what the owner wants. S15 still tired of one-star assaults but remembers a defence; S11 likes the crisis created by earlier economy; S23 likes recurring ground; R5 wants actual possession. [03 §§1–6](../../03-code-study.md) finds 16 primary IDs with one verb, 36 of 55 secondary requirements about destruction or research, four possible hard choices per side and eleven general layout pairs. The field commander already reconsiders targets. We don't know the frequency of any particular experience. These findings came **after** the reviews; they change the proposals, not the reports.

### Three ways to vary a familiar situation

| Conflict and idea | What would look different | Price and counterexample |
|---|---|---|
| **Keep the map, change the problem.** Prepare two competing uses for one commitment, rather than replacing terrain on return. Tannenberg's distinct places + Close Combat's continuity. | Compare the Belgian split and linked layouts on the same base terrain. A reserve that can cover two claims on one may need a choice on the other. Later, compare different retained works on the *same* layout at similar wear. | The two versions also change passability and templates. If one just strands the opponent, or the second play always repeats the first, no campaign port. Never exchange layouts on an existing front. |
| **Keep the opponent readable, change its second decision.** Let a setback matter at the next ordinary planning opportunity. Verdun's reversals + XCOM's changing situations. | On one front compare holding everything back for the expected repeat with having to reconsider where the next demand falls. Also compare a change in purpose: taking, then holding, then having two responsibilities. | Existing selection can already move on. A rule that always switches is as exploitable as a rule that never does. Keep the normal manager and budget. A relief scenario that succeeds on a timer alone hasn't established ordinary campaign play. |
| **Don't pay for stopping. Give what's left another job.** Invert the offer using Paths of Glory's mutually exclusive uses and FTL's changing scarcity. | A live competing request, e.g. intelligence, competes for a balance the commander can actually spend elsewhere. A battered sector might instead need reorganisation. Benefit: a reason to leave an attractive operation undone. | Require visible, overlapping windows and the same scarce resource. Strategic bank, local capacity and field allowance aren't interchangeable. Don't advertise future offers, invent promised relief or conflate a fresh request with holding land. |

Historical fit: different responsibilities on static ground, rotation, fatigue and competing coalition demands, not faster conquest or random changes of borders. For the other games, historical sources and what **not** to import, see the [18 comparisons](../initial/02-design-strategy.md#borrow-the-decision-not-the-setting).

### What the seven reports changed

All seven returned, none missing. Numbers refer to the original findings, grouped by decision rather than counted as independent corroboration.

* [Zoom out](goldfish/zoom_out.report.md) 1–6 and [comprehension](goldfish/comprehension.report.md) 1–7,10: test stock access and the first costly change after contact separately from campaign choice. An unprompted encounter comes first. Distinguish order credit, battle verdict, strategic progress and what remains next visit. No new manual-only economic incentive.
* [Inventive catalyst](goldfish/inventive_catalyst.report.md) 1–3 and [design critic](goldfish/design_critic.report.md) 1–6: the three alternatives above. Compare **purpose** on familiar ground against **layout** at fixed purpose. Price calendar time to see the effect, occupied mission turns and lost opportunities, not XML size. A narrow script change can be worth more than a rare easy edit.
* [Codebase details](goldfish/codebase_details.report.md) 1–11 and comprehension 8–9: follow one decision from load through eligibility, offer, action, settlement and return. Unexplained absence isn't exclusion, expiry isn't refusal, a payment pane isn't a ledger. Cross stock/change with low/high pressure; unchanged income can still hide an advantage. A consequence must distinguish two histories.
* [Structural](goldfish/structural.report.md) 1–11, [implementation readiness](goldfish/implementation_readiness.report.md) 1–7, A–D and design critic 7: preserve ID meaning, real recipients and mechanical text; verify both seats, both starts and off-target cases. Prefer current facts over new memory. One pinned configuration at a time, fresh campaigns only. Reject a second controller or shadow save. No combination without new evidence of compatibility, interactions and value. A copied executable doesn't isolate storage.

## Goals vs. Non-Goals

* **Goals:** find the earliest point of predictability, test a visible alternative with a real cost and repeat it after novelty. Keep stock as a possible answer. Preserve normal checks, access to automatic resolution, tech chronology, force limits, Will, stars, income, clock and combat values. Support only what is demonstrated separately for each side.
* **Non-goals:** no faster war by default, hidden subsidies, added daily chores, invented certainty about the opponent, claims of territorial carry-over, or universal overhaul. Private single-player research only. The owner's data-reading authorisation is not launch, publication, native inspection or implementation approval.

## Alternatives Weighed

* **Stock only:** still a possible winner. If 1916 or an existing scenario sustains interest, recommend it. More starting options aren't a remedy if each becomes predictable just as soon.
* **Original three:** reject a paid capture substitution (different burden, ambiguous recapture, surrender and simulation); keep staff wording only as a clarity check if the actual offers are misunderstood; reject the rear swap on the [roster join](../../03-code-study.md#9--which-data-experiments-survive). Do not weaken a capital to rescue it.
* **More maps, units, tech or stories first:** high validation cost for novelty. Prefer one split/linked contrast, a change of responsibility and a genuine fork under scarcity. More content earns priority if distinct stock situations work but are too rare.
* **Permanent tactical line or scripted chain:** needs final possession, identity, safe next deployment, restoration and reconciliation with automatic battles. Test a present-state role change or a single verified follow-up first. No surrogate possession claim.
* **One-star conquest, general AI rewrite, random personalities:** compresses the research window, risks economic collapse or substitutes noise for an understandable response. Investigate theatre vetoes separately. Native work is outside this strategy, not an automatic next step.

## Key Decisions & Staging for Next Steps

1. **Locate the repetition.** Stock 1914/1916, attack/defence, return. Compare the existing historical Verdun phases with normal play as a clue to purpose. Resolve control friction before attributing it to a solved battle. The owner's recollection can redirect this without blocking the draft.
2. **Test space without inventing a battlefield.** Compare the two Belgian variants in single-player skirmish if available. If the layout changes commitments, propose paired data-only bindings on fresh Hazebrouck–Lille fronts, never a global shuffle. [Evidence and limits](../../03-code-study.md#10--follow-up-leads-from-the-brainstorm).
3. **Test responsibility without changing victory.** On one fixed layout compare the ordinary task against an unpaid relief rehearsal: keep a designated owned point until normal settlement, without neglecting the rest. It is an external player intention, not a new engine result. If it works, investigate a standalone mission before campaign integration. If the issue is aftermath, use an existing staff trade instead; stop at the stock pane if it's clear.
4. **Data before Lua.** The first proposed data intervention is the conditional paired binding, or a narrowly scoped description if clarity is the barrier. Test only the justified one. After a reversible data proof, consider one local, existing-cycle decision following repulse, or a separate change to the mix of already eligible secondaries. Never bundle. Other paths include research-driven operations, a change of local role with wear, a verified linked consequence and theatre planning. Each needs its own go/no-go test.
5. **Bound the commitment.** Draft a fully specified first comparison and decision rules; larger systems remain research options, not a licence to build. No game launches in this phase. Claude supplies fresh draft reviews before resolution.
