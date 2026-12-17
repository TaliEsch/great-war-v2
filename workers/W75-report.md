# W75 · scheduled northward TEST only

- `tools.maps.mapformat.edge.layers(src)` returns `Data/XML/V2_TESTEdgeInstances.xml` and `Data/XML/V2_TESTEdgeRegions.xml`. Register basenames under `AdditionalInstancesXMLFiles` / `AdditionalGameObjectXMLFiles`, **not** the shared leaf overrides. Scalar separate, global.
- `V2_THIONVILLE_ALLIED_1916` = A / **VALE** → `V2_THIONVILLE_ALLIED_1918` = B / **RIDGE**, northward on one TED. Stock 1915/1917 starts, undated assets and markers. No victory input or result inferred.
- `SampleMods/CampaignMod/Data/XML/ModConfig.xml:85–121,127–167` documents list `overwrite=""` and object `Modify=""`. Replace whole Fronts on 19 and 32 only; incompatible with competing list edits. Native processing of these lists and asymmetric pair unverified.
- Under heavy: `TWWF_SKIRMISH_SAMPLE=work/game work/checks/bin/python3 -B -m unittest tools.maps.tests.test_edge` (omit variable for synthetic only). Compare complete lists except 19→32 F1 and 32→19 F2; Metz and other ownership unchanged. Read back dates separately from stock pair validation.
- Check actual edge, R32, raw names, both windows, placement and pre-build survival in play. Fresh IDs lack stock `InstanceInfo` mappings: require the TEST ground adapter, not default templates. No game/editor run.
