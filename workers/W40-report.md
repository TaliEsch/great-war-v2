# W40 · w/W40 · 16 Dec 2026 · offline only
- No in-game proof from W40. [Forecasts, commands and private XML references](../docs/tests/selector.md), build 17044257.
- `tools.twwf.variant.forecast` + `python3 -B -m tools.selector 19 32 allied 1916-06 1 --multiplier 40`; both README contracts updated.
- May N0 age17 all `_1916`; June N1 age18 age-only 18 and stock 29 `_1916`, probe 58 `_1918`. Assumes continuous age from Dec 1914.
- Python 3.14.4, ~0.08 s per private CLI visit. `python3 -B -m unittest tools.twwf.tests.test_variant` exercises eight synthetic tests.
- 520/550 directed entries lack assignments. Return candidates, not RNG guesses; never supply a dated leaf as the forecast.
- Overlap: `tools.daily.front_stock` pins the probe's family, caps and scalar; no changes to validator, packaging, TEST flag or check.
- Next: lead compares both deployments, header, R32, N, age, raw IDs and entry tags in one campaign. Metz shares this family; no movement or persistence claim.
