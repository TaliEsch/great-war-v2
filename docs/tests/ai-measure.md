# Better AI · one Soldier trial

Original run: [P121](../../workers/P121-contract.md). Not a player kit. No link, campaign scripts, fixtures, changes to saves outside the guarded game UI, publication or standalone install. No automatic retry. The owner assigned the next guarded slot to the repair check, then back to Deep Front.

## Seal and inspect

On clean reviewed master under heavy: `python3 -B -m tools.finish --TEST ai`. General **V2_TEST ai**, TACTICAL / AI. Record revision, ZIP and member digests. One read-only study input set: the tactical entry, 13 strategies, four shared adapters, seven rule/data pairs, one XML table and one label table. Reject changes by combined digest over sorted member checksums. No stock scripts copied. The flat personality file changes Balanced only. BalancedStrategic still names the original strategic commander.

Use the same Core, Store and Util as the player modules. Keep stock `AI.TGWAI` as delegate. Disable link transport and the vision slider branch in the sealed entry. Register the additional constants file. Keep every multiplier at **1.0**, including Supply. Replace study descriptions with plain TEST labels. Label the exact stock skirmish field by its existing name key, without replacing the map. No bonus or custom difficulty. The offline replay checks activation in the restricted environment with manager doubles. It does not play, save or establish the absence of cheats.

## Evidence

- Check each server window separately for the actual new tactical entry binary open, stock delegate and subsequent `AI/V2_TEST_<role>_<name>.lua` import. `attack` and `defend` follow the mode at activation, not the lobby. Skirmish may switch from initial default data. Tie the final activation to actual profile delivery. A `reload` import identifies a rehydration attempt, not a successful save. Only count a matching post-load window.
- `bastion` = Iron Bastion, `elastic` = Elastic Counterpuncher, `opportunist` = Operational Opportunist, `siege` = Siege Breaker. Require matching entry and strategy IDs, successful protected calls and vision-off parameters. `fault` is negative. Missing, conflicting or merely indexed evidence is unknown. An import cannot establish a purchase, formation, target, line of sight, Supply or survival.
- Preserve deployment, opening, timed contact, counters and result screens for each battle. Later instances can overwrite earlier logs. Count lost companies before reload or teardown, not troop equivalents. Compare with the [quiet deployment](E59.md) and [one push](E66.md) as context only. One sample cannot settle the defence design.
- Check the four gates separately: clean activation without free Supplement, fortification, fair coordinated attack with scouting, and clean save/load with continuing AI. No promotion from this diagnostic. Normal guarded withdrawal and save restoration are mandatory. Keep original evidence private. Retire the staging copy after independent review.

## Offline corrections

**[P123](../../workers/P123-contract.md) supersedes the hold for one French Woods check.** No campaign or save. For this run require paired receipts below in place of the old single-import protocol. The server tactical binary open is still mandatory. Check delegate binary visibility separately. The P121 package and its single-import evidence are historical. Keep the original private input pin; layer the fixes in source control and apply them only to the selected TEST members in memory. A new dry seal is not the played ZIP. Do not alter the separate yield-ground study, clamp skirmish Supply or change campaign AI.

P121 reported 677 invalid wire checks. `InWire` is not an object state. The [perception helper](../../tools/lua/V2_TESTPerception.lua) reads only tracked enemy wire (stock build 17044257, `OffenseManager.lua:1668`). Ignore invalid contacts, friendly wire and tanks. Include the boundary at 200 world units (barbed and razor wire aura radii). This is a proximity estimate, not proof of a debuff. Query `ScoreTrackCapturePoint` in the tactical and defensive readers. Use the commander's `MyControlPoints` alongside `AttackTargets.Targets`, retaining validity, HQ exclusion and ID deduplication instead of enumerating a nonexistent object type. Exercise the sealed helpers and the actual target collector with doubles. No live effect inferred.

### Delivery after P121

For the **corrected seal**, require a callable stock commander and data loader, then all 16 tactical dependencies. A missing delegate is a fault. If a V2 dependency fails, keep the original entry points. Only the tested input gets these overlays. A first receipt now loads its own `_ack` module and must receive `true`. Look for both names in order for `delegate_ok`, `fortify_<name>`, `attack_<name>` or `defend_<name>`, and `reload_<name>` in their own windows. `fallback` and `fault` are negative. A missing pair is not a pass. Never reinterpret the original run using the new protocol.

- Record the persona **after** initialization or rehydration. Check the delivered role, chosen and requested persona, merged fog and vision settings, and all four zero Supplement fields. On failure uninstall, restore original manager methods, clear the claim and disable reactivation for this VM. Failure of cleanup is a fault. This is not evidence of native timer cancellation.
- Fortification needs a non-nil result, doctrine and matching persona. Fall back to the original purchase only before the first spawn attempt. After that, mark a failed call as a fault rather than ordering a second layout. Never charge again for a missing diagnostic after a purchase. Guard deferred, attack-plan and defence-tick timer creation. Rehydration must not invoke fresh initialization.
- The restricted replay injects missing imports, purchase failures, duplicate entry and rehydration failures with manager doubles. None of these exercises the native save system or changes the original E111 result.
