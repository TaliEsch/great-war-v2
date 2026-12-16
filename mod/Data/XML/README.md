# V2 XML · campaign and skirmish inputs

## Interface
- `ModConfig.xml` here selects `V2_Fields.xml` for the original field prototype only.
- `tools.twwf.package.memory_observer` generates its own registration for `V2_Memory.xml`
  and `V2_Campaigns.xml`. Both private modes inherit the Allied 1916 campaign.
- `package.rebuild_fragment(rev)` reads the three separate cost inputs for offline review:
  `V2_RebuildState.xml`, `V2_Approaches.xml` and `V2_RebuildTooltip.xml`.
- [Design and source audit](../../../docs/designs/front_memory.md). Never install the source tree.

## Invariants
- Daily 0.9 uses `package.front_daily` to add `V2_FrontAge.xml` and `V2_FrontLeaves.xml`.
  Change only the battle-count multiplier and the two dated leaf scripts of one family.
  `Modify` on an Instance is a hypothesis. No new maps, Supply override or observer.
- Never register the rebuild fragment in an observer. No `Modify` in observer inputs.
- Keep one private state, one additive basic price adjustment, and append only to the
  two leaf avatars' generator sets. Do not borrow the rain or holiday states.
- The effect name must agree with Core's mechanic data. Never use a name from a save.

## Side effects
- The battle-age multiplier is global. Use a disposable new campaign; never reuse a save.
  Even unrelated fronts could age faster. Historical 0.8 Supply input excluded.
- XML is inert outside the selected registrations. The observer adds a campaign card;
  its script and UI boundaries are described in the MapScripts and V2 contracts.
- A future effect package would modify both avatars globally while loaded. Test actual
  state gating, repeat pricing and removal independently before any promotion.
- The offline fragment is not a mod. No archive, native activation or gameplay proof.
