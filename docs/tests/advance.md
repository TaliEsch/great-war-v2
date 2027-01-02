# C3 · one captured firing trench on the new Thionville field

**Private placement control.** The two sides' firing-trench reports stay on the old depth. Try exactly one empty German Basic behind X on the next field, still facing south. This is not a full restoration. Never play on from this test or mix saves or evidence. Gemini operates under the [owner arrangement](../archive/owner-decisions-2026.md#20-dec--owner-rulings-afternoon). No installation instructions here.

## Setup and first battle

Use General **V2_TEST c3**, ADVANCE / X. Check the exact ZIP, revision, every internal hash and build 17044257. Require the [single depth row](../../maps/meuse/README.md), no opening substitution. The row does **not** check the route, star history or reason for the change. Confirm every one in play.

1. Fresh Allied Trainee 1916. Repeat [C2](carry.md): French Verdun 3/4 → German Thionville 4/4, only that attack (19 → 32), stock fee once. Manual Engage. Require original Allied 1916 field, `DF A R32 N0 Age17`, two armies, `C2 pending` and both command sites. No research. One regular French Infantry in the separate trench north of French HQ, 1,253→1,250, 1/30. Begin at 1×. No further orders.
2. Require the `C3 begin` header, complete indexed `C3 original` rows and matching `C2 armed` ticket. Accept only the German surrender offer ([E62](E62.md)). Check the actual 3/6→6/6 sweep, automatic end and Great Victory. No owner edit. Require `C3 captured` and `C2 field` with **all** indexed `C2 work` rows before pruning. The [Basic behind X](E72.md) must be identical at Begin and settlement, including the same battle-local ID, unnumbered Basic, F2, flags 001, empty, 800/800, logical centre within one unit per axis of (3380,13220) and south facing. No substitute, damaged work or repair.
3. Require `C2 return` byte for byte, a single `C3 requested` with the opening ticket and a positive reading for the one-shot omission of automatic copies. Check 4→3 German with no flip and unchanged 3/4 Verdun. One End Turn, no intervening battle or reload. As in [C1](revisit.md), omission applies to the **next battle**, not a named front. Stop on a different route or missing control.

## Second field, no June Begin

Repeat only the same attack from Verdun in June. Confirm the new instance `V2_THIONVILLE_EXT_SLICE2_ALLIED_1916`, exact terrain, both armies, correct start marker, one actual suppression and zero old recreations. Expect `DF B R32 N1 Age18`, 30:00, 0/30; record both local balances rather than assuming May's. Verify both HQs, four flags and terrain on the client. **No purchases, facing input or Begin.** Quit normally without saving. Require clean independent server and client coverage, removal and restoration.

- Check `C3 source` against both May rows. At stock layout selection before template seeding: `C3 early` must have both HQs at (−7660,−8380) and (4820,10820), four inherent connector ends, no inherited works or obstruction. Inspect every type. No automatic fort construction on this field.
- `C3 attempt` is a single ordinary creation request for the French player, **X unchanged, Y minus 20,800**, original raw angle, not rounded display values. Expect approximately (3380,−7580.008), not the original X sector or a fixed template. Check `C3 reply` (fresh valid reference, no error), `immediate` and `deploy` readbacks. This is an independent field: object IDs need not match May. Both readings must match the new ID and exact position, facing, tier, flags, health and empty occupation, now F1, with **both** supply balances unchanged. Verify the two additional ends on the client and server, not just their count. Distinguish new northern AI orders by time and position.
- Refusal, wrong position, old copies, changed balances, missing or ambiguous receipts, errors, `failed` or `mismatch` block acceptance. Never refund, move, delete or retry. Retain evidence of the failure and stop the measurement. Follow the operator's safety rules throughout.

A clean isolated placement would not establish continuity of a connected network, firing rights, every eligible footprint, damaged/destroyed works, payment for turning, traversal, reversal, another save or restart. No promotion.

## Before staging another advance

On kits built after P108l, require `C3 strip i/n work id` or `C3 strip i/n ruin id` for **every** original German firing centre at 5280 ≤ Y < 15520, in Begin order. Check occupant and damage separately against both indexed reports. A French position taken by the Germans during the battle stays out; a German trench occupied by the French stays in. No soldier crosses with the record. An absent ID anywhere, an extra work or a change in tier, pose or maximum HP makes this first-push comparison inconclusive. Keep both May reports but do not request the June change. Only an explicit dead, empty, ungarrisonable record with zero HP can mark a ruin. No automatic placement from the list.

## First placement · 20 Dec

**P108i: Gemini passed the placement, Claude independently confirmed.** On `b04f206`, May surrender took Thionville from four stars to three. The 96 opening and 96 settlement rows agreed on the empty German Basic at X. June loaded the named second field, suppressed one rebuild and showed four HQ ends with no old works. The French Basic appeared with two new ends, 800/800 HP and the same facing. Supply stayed 1,125/1,050. Normal exit and restoration.

Both strict C3 comparisons logged `mismatch`: requested Y −7580.0078125, read back −7580.015625 immediately and at deployment. The difference is **−1/128 world unit**. Not a byte-exact position pass. The [damage control](damage.md) distinguishes this measured pair from displacement. No claim on damaged works, the rest of the line or a restart.
