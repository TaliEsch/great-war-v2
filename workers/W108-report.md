# Stenay · command gradients (offline)

The fixed south HQ on Stenay d1 (2420, −9180) inherits the north start of `FAR_22X25_MAP_01_1916` exactly by grade: **0.08562837181881545**. The original `site_pad_max_slope` still reads **0.0856, FAIL ≤0.085**. No field, original report or other gate changed.

All 13 dated TEDs, 26 ordinary CTRLs and five V1 CTRLs on their dated terrain: 62 player starts, range **0–0.1559205092376665**. The maximum is `FAR_25X22_MAP_01_1916` north (13, 10810), both sides and V1 Allied. All 203 site positions agree with an independent reader. Neither the 141 capture children nor their offset spawners set the HQ limit.

From the checkout with private inputs and a fresh private 0700 output directory, run separately for each batch:
```bash
umask 077
openchamber-heavy run W108-valley3 -- nice -n 19 python3 -B -m tools.maps.mapformat.command_grade ../gq-ground-detail/input/stock ../production-24/lead/valley3/stenay-d? > ../production-24/W108/valley3.json
openchamber-heavy run W108-roll4 -- nice -n 19 python3 -B -m tools.maps.mapformat.command_grade ../gq-ground-detail/input/stock ../production-24/lead/roll4/*-d? > ../production-24/W108/roll4.json
```

Mean of 49 gradient magnitudes on plane 36, spacing 40, nearest centred sample, no clipping or rounding of grades. All three Stenay and 14 roll4 fields fit. Highest actual flags: Stenay d3 0.06499148, Château-Thierry d3 0.06710398, both under **0.085**. All 17 legacy results reproduced; only Stenay d1 changes verdict. Lead: retain both reports alongside the remaining production gates. No bake or play claim.
