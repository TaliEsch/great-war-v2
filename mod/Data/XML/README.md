# V2 XML · campaign and skirmish inputs
## Interface
- `V2_GroundEffects.xml`: single-player campaign only. Preserve both armies’ Home and 01–03 captures. Replace the server list once per painted stock leaf and fixed approach; new campaign fields inherit the same ten entries. No change to the original map layers or skirmish kits.
- `V2_Reverse.xml` + `../Text/V2_Reverse.tsv`: unregistered tactical choice for either nation. Use the stock Faction 01 fallback for both sides; the headings “Face the enemy: 1 Supply” and “Keep facing our lines: free” quote both prices above generic CHOOSE buttons. Turn/Keep and matching Continue only. The paid confirmation tells players to wait before orders or battle. No XML charge, reward or campaign binding.
- Private [Turn at X](../../../docs/tests/breach.md): only the Breach TEST archive binds `V2_Breach.xml` to the Bezonvaux skirmish stem. Reuse `V2_Parapet.xml` for order and restoration cards with separate callbacks and isolated `../Text/V2_Breach.tsv` captions. No XML reward, campaign or player registration.
- Private [M3b](../../../docs/tests/old-line.md): derive `V2_Ornes.xml` from the campaign registration in `V2_Advance.xml` for only Allied region 32 depth 3 using `V2_FrontC`. Keep the Bezonvaux registration. No default route or replacements.
- Private upkeep: `V2_Quartermaster.xml` replaces only the Allied 1916 MapScript with [Upkeep](../../../docs/tests/longwy.md). The TEST archive also binds the Longwy leaf. `V2_Upkeep.xml` supplies one display-only pattern. Assembly copies it for eight names and matches each description to its text key. No choices, rewards, unread queue, regional, tech or strategic AI files. Captions: `../Text/V2_Upkeep.tsv`.
- Private N1: `V2_Works.xml` binds Allied 1916. `V2_Commission.xml` puts a paid site before Depot I without replacing the region list. Use base prices 600 and 200 to test a 400 Gold site and a free opening in 1916. Require both the quote and the debit. Register the site with `package._depot_access` on both build lists and both Storage I unlocks. Use `../Text/V2_Commission.tsv` alone. Never combine with `V2_Bakers.xml` or `V2_DepotSite.xml`.
- `V2_Bakers.xml` keeps the Allied 1916 ID. `V2_Bread.xml` pairs the May choice with two automatic June receipts. The stores variant replaces the carts reward list, never appends. Allied only, no unread delivery.
- `V2_Railheads.xml` + `../Text/V2_Railheads.tsv`: [Volunteers TEST](../../../docs/tests/railheads.md). Redirect the first reinforcement of each side via a corps variant. Keep the second at home, the price and count unchanged.
- `V2_Sidings.xml` + `../Text/V2_Sidings.tsv`: [Ration Sidings](../../../docs/tests/sidings.md) TEST only. Each Canteen tier contributes the same 100 local pipeline. Describe it on the first unlock and all three offers. No price, unlock, depot or national stock changes.
- `V2_Siege.xml` + `../Text/V2_Siege.tsv`: [Siege Trains](../../../docs/tests/siege.md), TEST only. Allied and Central siege artillery carry 120 Combat Supply per corps. No terrain, national stock, price or movement change.
- `V2_Trials.xml` + `../Text/V2_Trials.tsv`: [Field Trials](../../../docs/tests/trials.md) TEST only. Replace the 1914 opening secondary kill missions wherever offered. Two regular companies of the designated nationality earn one research point for their own side. Collect by acknowledging the report after settlement. Keep expiry and scheduling native.
- `V2_Turn.xml` + `../Text/V2_Turn.tsv`: [About Face](../../../docs/tests/turn.md), TEST only. Offer a Basic facing south instead of higher tiers on Basic 03. The shared Basic tooltip explains the choice. Only Basic 03 costs one instead of two in this TEST. The stock voter still quotes and bills the order. `V2_Parapet.xml` sends choice and Continue separately. Pair only with `../Text/V2_Drill.tsv` in the [rehearsal](../../../docs/tests/drill.md). Name each order and price in its title; the game may show only CHOOSE on the button. No XML effects.
- `V2_Intel.xml` + `../Text/V2_Intel.tsv`: [One Intelligence Section](../../../docs/tests/intel.md), TEST only. Set one new mission per turn on Intelligence Warfare I and two on Regional Espionage I. Keep Agent Housing consistent with the Safe House objective. Quote the measured 300 Gold for Army Intel. Leave flags, risks and mission prices intact. No separate player, region or AI overrides.
- `V2_Transport.xml` sets three Care Package fares and movement flags; `V2_Reserve.xml` + `../Text/V2_Reserve.tsv` describe buying at the next stop before arrival, not at departure. [Reserve TEST](../../../docs/tests/reserve.md) only. Leave the III offer, canteen discounts, morale, costs to research and movement rules outside that purchase alone.
- `V2_Rain.xml` + `../Text/V2_Rain.tsv`: [General TEST only](../../../docs/tests/rain.md). Add Airfield I to Rainy Season’s blocked structures for both sides. Keep stock timing, other effects, upgrades and prices. No campaign replacement.
- `V2_Bombers.xml`: additive `Modify=""` spread overrides (`VolleySpreadRandomOffset 900`, `VolleySpreadRandomDice 3`) on `Bomber_Anti_Structure_Attack_Ability` and `German_Bomber_Anti_Structure_Attack_Ability` (British Handley Page, French Caudron G.4, German Gotha G.IV), registered by `player_front` and `--TEST bombers` (never in base `ModConfig.xml`). Damage, cost, fuel, and AA stay unchanged.
- `V2_HeldGround.xml` + `../Text/V2_HeldGround.tsv`: Held Ground Pre-Battle marker objects (`V2_HeldGround_BaseMarker`, invisible 2200u rollout blocker `V2_HeldGround_NoBuild_Zone`, and selectable 4-infantry tooltip marker `V2_HeldGround_SpawnNotice`), registered by `player_front` and `march.py` (never in base `ModConfig.xml`). Spawned during Pre-Battle around carried flags and removed before battle/capture/native caching.
- `V2_Crossing.xml` and `../Text/V2_Crossing.tsv` name one default-off skirmish, not another campaign leaf. Only the private [route seal](../../../docs/tests/route.md) binds the four-claim entry, layouts and TEST reader. `V2_Flank.xml` and `../Text/V2_Flank.tsv` do the same for [Ornes](../../../docs/tests/flank.md) with the six campaign map layers, never a campaign binding.
- `ModConfig.xml` selects only the original `V2_Fields.xml`. [V2_Advance.xml](V2_Advance.xml) declares a separate [campaign leaf](../../../maps/meuse/README.md). No stock override. Require all dated assets and the matching tactical entry before registering it.
- `tools.twwf.package.memory_observer` generates its own registration for `V2_Memory.xml`
  and `V2_Campaigns.xml`. Both private modes inherit the Allied 1916 campaign.
- The alternative `--relief` package generates `V2_Handover.xml` and its own ModConfig.
  Bind `MapScripts/V2_Handover.lua` on the Allied 1916 branch of `FAR_20x25_MAP_02_000_ALLIED` only.
  Never register the full `V2_FrontLeaves.xml`, any GameConstants or a strategic entry with it.
- `package.rebuild_fragment(rev)` reads the three separate cost inputs for offline review: `V2_RebuildState.xml`, `V2_Approaches.xml` and `V2_RebuildTooltip.xml`.
- [Design and source audit](../../../docs/designs/front_memory.md). Never install the source tree.
## Invariants
- Archive 0.11 registered only `V2_DepotSite.xml` beside the fields. Inherit stock Depot I,
  including icons, category, unlock and base price. Request zero level, cap, theft protection
  and build time; link to stock I. Both descriptions warn against upgrading.
- Append the site to both strategic build lists. Replace only Storage and Preservation I’s
  two faction unlock records, each with site then stock I. No discount or starting region edit.
- Keep the 0.10 `V2_Depot.xml` name and two-turn request separate and unregistered.
- The skirmish daily uses only the two field registrations from the pinned kits. Exclude
  both depots, the historical 0.9 battle-age scalar and its dated leaves.
- Never register the rebuild fragment in an observer. No `Modify` in observer inputs.
- Keep one private state, one additive basic price adjustment, and append only to the two leaf avatars' generator sets. Do not borrow the rain or holiday states.
- The effect name must agree with Core's mechanic data. Never use a name from a save.
## Side effects
- The site is shared, not restricted to Amiens. Use a disposable new campaign. Unlock order does not prove what appears first in an empty region or what it costs.
- XML is inert outside the selected registrations. The observer adds a campaign card; its script and UI boundaries are described in the MapScripts and V2 contracts.
- A future effect package would modify both avatars globally while loaded. Test actual
  state gating, repeat pricing and removal independently before any promotion.
- The offline fragment is not a mod. No archive, native activation or gameplay proof.
