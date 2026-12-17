# Which battlefield is this? · 16 December · static audit and campaign evidence

Current [Deep Front pilot](deep-front.md): same-size slices, not a fixed build line. The stock layout below is a control.

## A matched pair for the first persistence check

Start with **Verdun → Thionville**, not a random skirmish. Use **Verdun → Metz** as a separate unvisited comparison if still available. These are distinct edges but have the **same pinned layout family and orientation**. A return to the same terrain is therefore not evidence that the game remembered a battle. Conversely, different aged terrain need not mean the edge changed. The 1916 start also gives the two destinations different forces: neither balance nor combat results are matched controls.

Private build 17044257. References below relative to `ModTools/src`. Join `xml/Objects/Strategic/Strategic_Regions.xml` by `StrategicRegionComponent/RegionId`, then each `Fronts/Entry/RegionId` back to its reciprocal entry. Join both to `xml/Strategic/Regions_1916.xml` by `Region/@Id`, not row order.

- `Strategic_Regions.xml:1525–1575,1643–1668,2801–2817`: 19 has marker **0** and `FAR_MAP_I_NORMAL_SIDE_A` for owner Faction1, B for Faction2. Both 20 and 32 have marker **1** and B for Faction1, A for Faction2. The two ends therefore agree on A initially (`Regions_1916.xml:211,239,420`). Changing attack direction is not changing ownership. 19–33 and 19–85 instead name `I_V1`; exclude. **20–32** is a genuine neighbour pair but initially friendly and never a V2 pilot edge.
- `xml/Instances.xml:14294–14300,13148–13238`: the I normal wrappers inherit `FAR_20x25_MAP_02_000_ALLIED` / `_GERMAN`, distinct control files, common terrain and script. Look for the base or age variant (`_1916`, `_1918`); record which was actually selected, not the calendar as proxy. `lua/pglua/Design/InstanceInfo.lua:161–170` and `lua/lua/MapScripts/FAR_20x22_MAP_03.lua:900–926` resolve back to the same template family. See [age and battle counts](../03-code-study.md#3--where-a-front-comes-from).
- `lua/lua/TrenchTemplates/INSTANCE_TRENCH_LIST.lua:91–99`: count only `ObjectType` fields in the listed eight `FAR_20x25_MAP_02_TMP_{NORTH,SOUTH}_*` files, not the fort or V1 files. All eight include basic and communication trenches (including numbered variants); only the three northern AI templates list a reserve bunker, once each. No advanced firing trenches in these templates. These are **possible inputs**, not placed objects, losses or emitted spellings. Do not require an advanced section or a bunker to make the pilot observable.
- `lua/pglua/Libs/InstanceServer/ServerTGWUtils.lua:266–286` exposes defender ID, age and prior battle count in tactical play. Missing defender and age can be −1; zero count can also mean unknown. There's no matching attacker getter here. `FAR_20x22_MAP_03.lua:579–612,1927–1950` reads a template value even though player preplacement is suppressed when count >0. A template choice is not a restored object. `lua/pglua/Utils/GameSignals.lua:1142–1236` exposes the ordered names on strategic return, not a reliable join key for a tactical VM. Do not share globals between them.

**Record, don't infer.** For each authorized disposable run, pair the pre-battle map frame (turn, ordered locations, sides) with deployment landmarks, visible works on both visits, battle result, post-battle ownership, and any permitted sanitized V2 reports. Compare an unchanged save branch advancing without a new battle to a reload of that same branch; independently compare a fresh campaign. If 19→32 qualifies, expect a candidate for **32**, not 20. A return report to 19 instead marks **19**; a later regional effect there could also affect 20→19. Do not use that as a clean control. Both an ownership signal and skipped round veto the relevant candidate. No effect calls in the observer. No proof without visible game behaviour and an independent check.

## Authored fields: where a front binding would need evidence

Proposals, not registrations. Neither fresh start places the [Belleau](../research/belleau-design.md) sector Meaux–Château-Thierry (91–16) or [Bellicourt](../research/quentin.md) sector Péronne–Guise (40–42) on opposing sides. Both are unpinned; the first starts Allied, the second Central. Don't move the front to force a test. Arras–Péronne (41–40) starts contested but an exact [Bourlon](../research/bourlon2.md) location is not established by that fact. Source: `Strategic_Regions.xml:1223–1265,3579–3615,3684–3721,3787–3805,6671–6698`; `Regions.xml:153,403,418,433,705`; `Regions_1916.xml:179,524,547,563,912`.

The 0.6 ZIP has only `_ALLIED_CTRL` for each field. Its two `FillTrenchDataByInstance` implementations explicitly reject campaign play. Do **not** copy a control file under another name, remove the guard, or append the maps globally to `RegionFrontInstanceList` (`xml/GameConstants.xml:633–702`). Require verified reciprocal ownership, marker mapping, paired exports, stock lifecycle and revisit semantics, fallback for unsupported ages and a region-specific registration path first. The sample campaign starting-region list alone does not demonstrate that path. Keep the skirmishes separate until then.

## Confirming a manual engagement

The stock tutorial (`lua/lua/UI/AdvisorManager_UI_Data_Volume_5.lua:2446–2457,2512–2546,2572–2583`) links the selected origin to an enabled neighbouring target, then `UI_StrategicScene_PendingAttack` to the manual `Combat_Button`. Its particular tutorial branch disables manual play; it is not a campaign input binding. In the actual receipt campaign **P8 J04d** shows the translated command **Engage Battle** alongside Cancel and Auto-Resolve. The header reads *Verdun » Metz*, even though the map click appeared to be under Thionville's label. J04i had no such panel. Neither frame proves battle entry.

[P9](../../workers/P9.md) uses the name in the region information panel to identify target terrain before ordering, then the pending header as the final route check. Separate the preview's estimated Supply cost and outcome from actual settlement. Establish tactical entry from loading and deployment, play from a moving clock and action, and return from the result and campaign map. Compare with [P8's empty advance](../tests/startup.md#p8-campaign-control--not-daily-evidence). Even a correctly named receipt on the next turn would show directional recall only, not terrain restoration, a successful reload or a working region effect.

### P9 · pending attack confirmed on the receipt build

Lead review of `../play-evidence/P9/`, not the daily. K04b/d2 showed **Units to Move** with the aircraft tile selected. Even after clearing unit selection, the terrain gesture in K04h–i left a green arrow without the pending panel. Do not interpret the arrow as confirmation. The successful route used **region labels**:

1. K04l: the target panel names German Thionville, four stars.
2. K04m: left-select the Verdun name. Check the French region panel, not an individual unit selection. It shows 600 and 900 in the two local fields.
3. K04n: right-click the Thionville name. **Battlefield Deployment** identifies **Verdun » Thionville**, Allies attacking, Central Powers defending, 1,500 available Supply and attack cost 100. Choose **Engage Battle** on the matching panel. The Minor Victory estimate belongs to auto-resolution, not the manual result.

This is one successful preview, not a claim that terrain clicks always fail. Use fresh labels and the full pending header rather than copied coordinates.

### P9 · manual battle and campaign return

The named engagement went beyond the preview. Lead checked these private receipt-build frames:

- **K05c, K05h, K05i:** deployment at Thionville, three French infantry markers and the Begin Battle confirmation.
- **K06p, K07b:** the Cease Fire confirmation explicitly retains the current results, followed by the May 1916 Thionville ceasefire screen.
- **K07e:** Battle for Thionville, Minor Loss. The casualty rows list infantry. Neither these rows nor the score establish a destroyed trench or bunker.
- **K07l, 16:19:21 UTC:** back on the campaign map, **Minor Loss, Verdun » Thionville**. Gold Reserves Spent −15, Global Supply Spent −100, National Will −1 Allies / +1 Central Powers. The four Thionville stars are unchanged. The manual result was **not** the auto-resolution estimate.

The campaign result confirms the direction, return and reported cost. It is stock feedback, **not** a V2 field report. Only a separate next-round message naming the relevant front can establish receipt of a qualifying loss report in this kit. Even that would not show a price effect, repeated-visit behaviour or survival across a saved-game reload.

### P9 · first advance after the battle

Lead checked the corresponding campaign frames in `../play-evidence/P9/` (private master **receipt** build `d3a7334`, not a daily):

- **K07n:** May, Allied/Central Will 579:581, Gold 5,985 and global Supply 1,900. The 100 Supply is the reported cost in K07l, not an additional debit.
- **K08a–c:** after one End Turn, *Enemy Spy!* at Lille, June *New Turn* (+1,500 Gold), then *Spies Everywhere*. These are stock notices, not the V2 receipt.
- **K08d:** June map, Will 574:581, Gold 7,485 and global Supply 1,900. Verdun still has the Allied flag; Thionville and Metz have German flags. This is endpoint ownership, not an audit of intermediate signals.

No V2 report was observed. [P8](../tests/startup.md#p8-campaign-control--not-daily-evidence) and P9 both reached June, but only P9 committed this attack. Silence cannot distinguish nonqualifying damage, missing delivery, a rejected event or a failed dialog. Do not repeat this threshold-only experiment. Separate positive evidence of report acquisition from next-turn recall before testing a consequence on a revisit. Neither stock settlement nor an unchanged flag is V2 persistence.
