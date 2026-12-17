# Deep Front · offline forecast, not a load witness

From the checkout root in a heavy claim, against the private `work/game/ModTools/src/xml` copy. Forecast each visit **before** reading the deployment ID. No game, archive, profile, save or cache involved.

```sh
python3 -B -m tools.maps.selector 19 32 allied 1916-05 0 --multiplier 40
python3 -B -m tools.maps.selector 19 32 allied 1916-06 1 --multiplier 40
```

**Private run, 16 Dec 2026, build 17044257.** Python 3.14.4, `time` wall clock 0.084 s and 0.083 s respectively (one process per visit, including parsing). Both resolved `FAR_MAP_I_NORMAL_SIDE_A`, markers 0→1, family `FAR_20x25_MAP_02_000_ALLIED`. CLI summary; each suffix below appends to that family:

| Verdun → Thionville | Age only | Native ×11 | TEST 0.9 ×40 |
|---|---|---|---|
| May 1916, N0, assumed age 17 | 17 → `_1916` | 17 → `_1916` | 17 → `_1916` |
| June 1916, N1, assumed age 18 | 18 → `_1916` | 29 → `_1916` | 58 → `_1918` |

## Inputs and assumptions

- `origin target owner YYYY-MM prior`: owner of attacking origin (`allied` = Faction1, `central` = Faction2), defender opposite, number of **previous** battles on this front. No legality, turn history or ownership inference. Python: `variant.forecast(xml_path, variant.Visit(19, 32, 'allied', date(1916, 6, 1), 1), 40)` from `tools.maps`; `xml_path` accepts a string or `Path`. Both visit and strategic start must be the first day of a month. Rows list candidates in `families` order.
- Assume an uninterrupted front aged in months since the strategic epoch (Dec 1914), not since entering the May scenario. For newer/reset fronts supply `--age N` (0 through elapsed months); without a reading treat the result as conditional. `--multiplier` adds a comparison, not an edit or proof of active settings. `GameConstants.xml:194–196,2863–2901`: age + prior × factor, smallest inclusive cap 11/36/999999 → effective 1914/1915/1917 (month/day zero). Use the latest alternate start ≤ that tuple, otherwise the base; never interpolate from suffixes. Unsupported dates/counts, missing buckets, broken references and inconsistent reverse edges are errors.
- Stock schema: names case-insensitive, empty `Variant` aliases to campaign bases, direct date leaves; matching `_ALLIED`/`_GERMAN` map pairs. See `Instances.xml:8826–8836,9016–9019,13146–13169,13200–13232,14294–14300` and `Objects/Strategic/Strategic_Regions.xml:1559–1570,1663–1665,2812–2814`. Reverse 32→19 Central and Allied 19→20 (Metz) also forecast this family. The ID alone cannot identify the route.

## Coverage and limits

- Private XML: 30 of 550 directed entries named; 520 unnamed. For the latter, list both orientations of all 11 adjacent pairs (`GameConstants.xml:633–702`), **not** draws or probabilities. `python3 -B -m tools.maps.selector 1 22 allied 1916-06 1 --age 17` demonstrates ambiguity. Only with independent family information append e.g. `--family FAR_20x22_MAP_04_000_ALLIED` (or an alias); a dated leaf is not a valid input. See [scope](../research/front-memory.md#scope-check--why-an-allied-leaf-is-not-a-region-id).
- Synthetic only: `python3 -B -m unittest tools.maps.tests.test_variant` under a heavy claim. Covers both visits, 11/12/36/37, date equality, observed age, swapped owners, shared families, unordered XML, pooled/undated cases and malformed data. No balance or gameplay claim.
- Compare [both deployments](deep-front.md#score-only-the-selector) in **one campaign**: same pending header, owners, R32, independent N/age, raw ID and entry tag, no intervening battle. Only the probe predicts a switch. Missing/conflicting evidence is inconclusive; selection would not prove terrain movement, retained works or regional scope of a global scalar. `tools.twwf.package.front_stock` separately pins the specific stock probe inputs; this predictor is not an archive validator.

## What a repeat after a push would rule out

Build 17044257, [P37](../../workers/P37.md). For the same 19→32 attack and the same owners, a June reading of N1/Age18 gives the same input `18 + 1 × multiplier` at three stars as at four. A fixed threshold, another year or more dated leaves cannot send that one value to two different fields. An actual change to age, count or family would instead break the comparison. [E10](E10.md) already shows the danger of making the threshold easier: a loss advanced the date. [E25](E25.md) shows why staying on the same field can still be useful.

**Nearest native alternative if the inputs collide:** one persistent battlefield per contested approach, not one per star. Let real capture open the next approach. For example, Thionville (32) and Merzig (60) both start German and are already neighbours (`Strategic/Regions_1916.xml:420–428,781–785`; `Objects/Strategic/Strategic_Regions.xml:2825–2848,5519–5529`). If Thionville actually becomes Allied and Merzig stays German, 32→60 could use a distinct reciprocal field binding like [the isolated edge](../../workers/W75-report.md). No change to geography, star values or campaign orders. Do not infer a legal order, German withdrawal, selection or preserved works across that new edge. This does **not** give a per-star slide; it is a proposal, not a substitute or another pilot.

[Static limits](../research/front-memory.md#what-an-alternate-would-have-to-move): the editor bakes the playable rectangle and construction areas. Tactical Lua reads bounds after selection; relocating individual objects cannot move the rectangle. [W77](../../workers/W77-report.md) found no supported pre-load choice by settled depth. Neither test settles storage outside the window, reversal or what an engine extension could do. Keep such work outside the current mod.
