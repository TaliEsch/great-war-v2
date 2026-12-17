# V2 XML · campaign and skirmish inputs

## Interface
- `ModConfig.xml` here selects `V2_Fields.xml` for the original field prototype only.
- `tools.twwf.package.memory_observer` generates its own registration for `V2_Memory.xml`
  and `V2_Campaigns.xml`. Both private modes inherit the Allied 1916 campaign.
- `package.rebuild_fragment(rev)` reads the three separate cost inputs for offline review:
  `V2_RebuildState.xml`, `V2_Approaches.xml` and `V2_RebuildTooltip.xml`.
- [Design and source audit](../../../docs/designs/front_memory.md). Never install the source tree.

## Invariants
- Daily 0.10 registers `V2_Depot.xml` beside the two fields. Modify only the derived
  Supply Depot I name and `TurnsToBuild` (2). No price, upgrade, Supply order or clock edit.
- Keep the historical 0.9 battle-age and dated leaf inputs out of this daily.
- Never register the rebuild fragment in an observer. No `Modify` in observer inputs.
- Keep one private state, one additive basic price adjustment, and append only to the
  two leaf avatars' generator sets. Do not borrow the rain or holiday states.
- The effect name must agree with Core's mechanic data. Never use a name from a save.

## Side effects
- The tier definition is shared, not restricted to Amiens. Use a disposable new campaign.
  The tooltip is a request, not evidence of a delayed regional supply cap.
- XML is inert outside the selected registrations. The observer adds a campaign card;
  its script and UI boundaries are described in the MapScripts and V2 contracts.
- A future effect package would modify both avatars globally while loaded. Test actual
  state gating, repeat pricing and removal independently before any promotion.
- The offline fragment is not a mod. No archive, native activation or gameplay proof.
