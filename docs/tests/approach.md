# Would the German reserve cut off a push from A to Y?

**Private TEST only · first of at most two forward defence packages.** This is not the daily build or a play authorization. Only the assigned P worker may launch under a separately agreed contract, via the guarded runner. No save or reload. The [unmodified controls](E59.md) and [Belleau melee](E65.md) answer different questions. Do not pool them.

## What runs

From clean master, under heavy, `python3 -B -m tools.finish --TEST approach`. General `V2_TEST approach`, tile **HQ / SHADOW**. The flat personality file selects `AI/V2_TESTApproach.lua` for Balanced only. The wrapper requires `AI.TGWAI` once, keeps the original initialization and observes one stock purchase at a time. No campaign manager edit, map override, TEST victory, cost or difficulty adjustment. Nothing in the archive deploys the company differently. The [same rule](../archive/architecture-2026.md#forward-block) can recommend one forward trench; the wrapper always passes the **original** arguments to the stock allocator. A recommendation ends observation. The private replay doubles engine calls; the game still has to show that this works.

Fresh Allied 1916 Soldier → May Verdun to Thionville, ordinary manual battle. Preserve both HQ guards. Send the French pair together from A down one approach. Record deployment, companies, orders, visibility, actual contact, opposition and other flank. Keep the human orders fixed regardless of the TEST readout. Compare only like-for-like openings and qualifying opportunities. No response to a split, late or single-company advance is not evidence of a deliberate refusal without a receipt.

## Check logs first

Verify full runner closure and engine snapshot. Tie every record to the released run, final client, actual tactical server, instance and live interval, not stale lines. Require the mod XML resolution, wrapper `mode=rb` open, V2 module lookups and an active German commander. A nested stock `require` need not produce a main-script binary open. Look in the server mod log for first resolutions of `AI/V2_TEST_<stage>.lua` after the entry. Each file is inert and requested at most once per VM. These are **stage witnesses**, not event counts or a join by company ID.

- `ready` = hook installed, not a purchase. `delegate_failed`, `load`, `install_failed` exclude this run. Silence is unknown.
- `eligible` or `excluded` for a purchase opening; `paid` requires the matching single regular, currency decrease and one fewer in stock. `unmatched` is a returned singleton without a valid receipt. A nil purchase need not produce a second marker.
- `overlap` or `mismatch` discards the pending match. `interrupted` or any `_fault` ends observation. Do not infer a negative tactical result from these.
- `guard`, `quiet`, `divided`, `breach`, `covered` or `race` = stock retained for that rule reason. `shadow` = a legal recommendation, **not sent**. Timing can change even without changing an order. No inferred rate from first occurrences.

## Identify the order

Check console output and the first two designer rows against the original frames. Both channels from the AI VM are unproven. Never overwrite the stock timer. Example from the replay, **not** a game result:

- `HQ paid #73 -3` / `S2`: company ID, observed currency debit, visible French regulars outside trenches at purchase.
- `HQ shadow #73 -3 A90 R90` / `S2/2 L51 T86 +25`: post-call behaviour target A and reservation R, earlier sightings / all qualifying visible ground contacts now, threatened point L, recommended trench T and estimated whole seconds in hand. `?` is missing, not zero. `stock` gives a reason instead of a recommendation. A `mismatch` is not a decision.

Require the same ID, cross-check creation, order, damage and occupancy where recorded, and distinguish assignment, path and arrival. A different recommendation alone is not proof of improvement. Missing identity, lost events, a required unreadable channel or ambiguous matching stays unproved. Do not proceed to a live diversion without a usable comparison. Only an evaluator may grade original evidence. No promotion for the shadow.
