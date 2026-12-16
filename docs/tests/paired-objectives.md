# W4 · Paired objective evidence

15 December 2026 · Linux, CPython 3.14.4 stdlib, `w/W4` at `e9f4f7d`. [Design, assumptions, sources](../designs/paired-objectives.md). **Offline scripted policies, synthetic field, no game balance or AI verdict. Zero real observations; real error unknown.**

## Reproduce

From checkout root, use `/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait 'paired screen'` then the same helper with `claim TICKET --` before each foreground payload (or a bounded batch). Use only an authorised private copy for `src`. Keep stdout private. The new module does not change `python3 -B -m tools.sim` or W1 observation parsing.

```bash
python3 -B -m unittest discover -s tools/sim/tests
python3 -B -m tools.sim.paired --synthetic
python3 -B -m tools.sim.paired --synthetic --supply 39 80  # intentional abstention
# Lead's source check; not run here
python3 -B -m tools.sim.paired --src "$src" --build 17044257 --allied british --trials 300 --seed 271828
```

* 27 offline controls, 0.721 s unittest clock including original 17. New `tools/sim/tests/test_{objectives,paired}.py`: live callback replays, tie bounds, independent mirrored jobs, observation guards, arithmetic, single dispatch/charge/loss, side delays, future draw isolation, matched differences, deterministic repeats, ambiguity veto and CLI. Bad usage exits 2; unsupported data, missing stock, budget, build or out-of-domain options exit 1 `abstain:`; success 0 JSON `uncalibrated_proxy`, options, build and fingerprint, result, elapsed seconds. `--trials` 1…500 (≤24,000 histories), `--seed` 0…2⁶³−1, `--supply` Allied Central 1…10000 each, default 80 80. `--synthetic` = invented W1 asymmetric fixture only. `--src` with `--build` uses unchanged W1 pinned loader (British default, French optional, vs German). Synthetic topology in either mode. No projection import.
* Existing `work` is a symlink; left untouched. Separate ignored local `tools/sim/.w4/` mode 0700 for outputs. External copy operation denied, so **no new XML read**. For the main screen used W1's documented British/German basic coefficients from [its research note](../designs/simulator.md#formation-and-effect-trace) directly in memory, not a new digest, model fit or mock private source. Lead: compare the private CLI result numerically (int vs float JSON representation may differ). Reproduce the exact reference batch without private files as follows, within one claimed foreground job:

```bash
python3 -B - <<'PY'
from hashlib import sha256
import json, time
from tools.sim.data import SEATS, Unit
from tools.sim.paired import screen
u = Unit(75,4,4,3,120,2,.3,10,5,20,20)  # W1 derived baseline, both roles
for opts in ({}, {}, dict(seed=314159), dict(extra=20), dict(crowded=True), dict(order='event')):
    start = time.perf_counter()
    r = screen(dict.fromkeys(SEATS,u), trials=300, supply=dict.fromkeys(SEATS,80),
               **dict({'seed':271828}, **opts))
    print(opts, time.perf_counter()-start, sha256(json.dumps(r,sort_keys=True).encode()).hexdigest()[:16])
    print(r['winner_counts'], r['pair_reversals'], r['winner_reversals'])
    print(r['cases'][5]['contrasts'][0])
PY
```

Each row: **300** common tapes × 2 human seats × 2 pressure × 2 layouts × 2 fixed opponents × 3 policies = **14,400** histories, 2,764,800 zone steps. Seed 271828 unless stated; `seed+i` independent of branch. Time for `screen` excluding JSON; synthetic CLI timer includes parse, not final formatting (2.152 s with subprocess/readback). SHA prefix for sorted JSON `result`. Reversal triples always **control/D1, control/D2, D1/D2**, first pairwise across 48 comparisons, then winner against both alternatives across 16 situations. Not independent tests.

| Inputs / one change | Seconds | SHA prefix | Pair reversals | Winner switches |
|---|---:|---|---|---|
| W1 reference | 2.272 | `95f1916a1dc17732` | 9 / 2 / 11 | 6 / 2 / 9 |
| Identical repeat | 2.080 | `95f1916a1dc17732` | 9 / 2 / 11 | 6 / 2 / 9 |
| Independent `--seed 314159` | 2.402 | `850b9a2772be3479` | 6 / 1 / 12 | 5 / 0 / 10 |
| `--extra 20` seconds | 2.705 | `7a60524dac52a48a` | 11 / 2 / 14 | 3 / 2 / 6 |
| `--crowded` | 2.282 | `750582f0a767bc8f` | 10 / 3 / 15 | 7 / 2 / 11 |
| `--order event` | 2.323 | `85eb5da398bdd852` | 9 / 2 / 11 | 6 / 2 / 9 |
| Invented `--synthetic` | 2.109 | `8a18daca56266db6` | 3 / 2 / 7 | 3 / 2 / 6 |

## Where the commitment changes

`result.cases` is in product order (Allied then Central; spread then concentrated; even then offset; rival H then X). Zero-based **5 and 13**: concentrated pressure, even delays, rival spends on X. Each human side has the same coefficients, delays and role-relative tapes here; identical outcomes are not two independent confirmations. H and J start ours, X and Y theirs. Success %, draw % at 240 s and mean model losses per policy. Loss ratio = mean ours / mean theirs, not an engine casualty count. Every case below costs 60 each (8 setup × 5 plus 2 live × 10).

| Spend | Majority | Draw | D1 | D2 | Lost us / them | Ratio | D2 intact / offset / short / displaced |
|---|---:|---:|---:|---:|---|---:|---|
| H at 5 | 48.0 | 52.0 | 54.3 | 100 | 390.90 / 411.35 | .950 | 296 / 4 / 0 / 0 |
| X at 5 | 23.0 | 51.7 | 79.0 | 75.0 | 459.67 / 441.04 | 1.042 | 0 / 225 / 75 / 0 |
| Respond at 35 | 24.7 | 46.0 | 54.3 | 69.7 | 461.26 / 387.49 | 1.190 | 133 / 76 / 91 / 0 |

* **H minus X**: majority +25.0 pp (SE 2.59; 77 H-only vs 2 X-only); D1 −24.7 pp (2.49; 0 vs 74); D2 +25.0 pp (2.50; 75 vs 0). D1 Wilson 95%: H 48.7–59.9%, X 74.0–83.2%. H saves 68.78 own losses (SE 2.80), keeps 0.987 more home but 0.483 fewer away points at end. D2 reaches a ceiling even though 65% of H runs lose a home before inspection. Don't treat the ceiling as desirable balance.
* Wait sends 296 to H, 4 to X (counts of **orders**, not units). H beats wait by 23.3 pp control and 30.3 pp D2; X beats wait by 24.7 pp D1. The H−X sign pattern survives independent seed (+27/−24/+23 pp), slower arrivals (+8.7/−24.3/+8.3), crowded exposure (+16.7/−24/+13), event-first (+25/−24.7/+25.3) and both invented orientations. These examples are descriptive selections **after** the fixed grid, not preselected validations.
* First tape (271828, `policies.*.first_tape`): H order arrives 15, gain Y 45, bank 105, lose Y 165; D2 intact. X arrives 15, lose H 20, gain X 30, gain Y 45, bank 90, lose Y 165; D2 offset. Both draw. Wait sees H gone at 35, reaches H 45, gains Y 45, banks 105, loses Y 165; D2 short. All three bank in this example; the paired frequencies, not that example, establish the model switch.

**Dominance and exceptions.** Clear winner counts H / X / wait / unclear: control 9/6/0/1, D1 0/13/0/3, D2 12/4/0/0. Wait wins some individual contrasts (2 control, 1 D1, 2 D2), never beats both. Changing only pressure switches the clear winner in 6/0/4 of eight matched settings for control/D1/D2 respectively; changing only layout in 1/0/0; only fixed opponent in 6/0/4. Reused draws and symmetric seats mean these counts describe the grid, not generalisation. In cases 4/12 (rival H instead) **all three** favour X; H−X is −24/−21.7/−24.7 pp. Case 7, offset instead of even, D1 difference −5 pp on only 15 discordances: abstain. In spread/even vs X (1/9), H−X control −6 pp (16/34 exclusive), D2 +12.7 (57/19); second seed −4/+14 but control unclear. Both baseline control→D2 winner switches disappear on rerun. D1→D2 differences are more repeatable than D2→ordinary.

**Implications.** D1: retain the 60 s prototype for a field with an independently threatened home; compare against *any gain* on live histories before crediting the duration. Do not lower it or pay for it: only X clearly wins D1 here, with no pressure-driven D1 winner reversal. D2: test a genuine opportunity to offset a loss while another home is still held; reject quiet or automatic-success scenarios as evidence. Require observed home pressure and a viable exchange by 180 s in both orientations before promoting. Don't claim a distinct improvement over ordinary control from the two fragile switches.

## Clock and calibration audit

* [11 invented callbacks](../../tools/sim/tests/ownership.json), **not** observation rows. Lead can replay each case fresh per job and team in the style of `tools/lua/replay.lua:63–109,142–199`. Map H/J to home/extra, X/Y to a/b, N to neutral, Q to HQ outside the point list. Supply both homes in both jobs. At tactical start freeze `initial`; advance by differences in game seconds, set getter and send `Captured` for each `[time,ref,owner]` in order (`us` Side A, `them` B, `neutral` neither). End default 240; `early` sends resolve at `end` before any grants. Timer-first `expect`, or `event_first` where specified (apply changes/end before draining callbacks at exactly that time). Compare the **job status** and completion instant, not Python control or internal counters to HUD text. Verify further grants cannot change frozen text. No Lua run claimed here.
* `blink`: 59.75 then 59.875 s fail separately despite an immediate neutral loss/recovery; `two-clocks`: only Y banks at 76. `loss-on-timer` flips **both** jobs with callback priority. `quiet` succeeds D2 but is expressly unchallenged. Reference grid flags 15 D1 and 8 D2 outcomes as tie-sensitive; D2 branches intact/offset/short/displaced 3590/6614/2350/1846 timer-first vs 3594/6610/2348/1848 event-first. No rank change here. Five-second discretisation cannot generate those sub-second fixtures or identify missing capture signals. See [design:22–25](../designs/paired-objectives.md#research-and-interpretation).
* **No fit performed.** [W1 protocol:59–76](simulator.md#lead-minimal-live-checks-and-exact-input-contract) is unchanged and binding. `tools/sim/calibration.py:14–70,72–155`, `tests/test_sim.py:194–248`, `tests/test_objectives.py`: independent arithmetic sentinels, not simulator labels. Arbitrary probabilities give class error .5, Brier .52 and Central Will MAE 2. A hand-labelled 10–75 s interval with end 120, threshold 60 vs deliberately wrong constant predictions gives both class errors 1 and longest MAE 35 s. Tested invalid/hidden arrivals and timeline, rejected fit short, blank/synthetic/proxy, missing coverage, repeated evidence/ID across families, split leakage, holdout isolation and flat-grid insufficiency. Dummy digest and mocks only inside tests. Unique labels do **not** prove independence or visibility; never convert an unknown interval to `[]` or an unseen arrival to `none`.
* Minimum future diagnostic: W1 blank schema 1, `private-live-ui`, exact roster/build/digest, unique evidence and new independent starts. Lock settings, split and exclusions **before** outcomes. Two reciprocal pairs fit + two separate reciprocal pairs test = **8 AR starts**, both directions in each, matched base corps 1–2, default normal, no modifiers, clips, transfer, depot, drain, HQ or simultaneous Will effects. Record actual supplies, fatigue, both Will before/after and actual attacker class, not predicted outcome. Plus ≥1 (prefer 2 opposite) independent held-out continuously observed fresh-basic-point live windows with known initial state, pressure, arrivals on grid and all live ownership transitions. No reloads, grants or hidden states. Keep exclusions and private evidence. If unobservable, abstain. Predeclared W1 120 s/40 s if feasible, **not** a W4 fit. Lead payload:

```bash
python3 -B -m tools.sim calibrate --src "$src" --build 17044257 --allied french --seed 271828 --trials 500 work/observations.json
```

Exit 1 on blank/invalid, 3 insufficient, 0 diagnostic only. Compare unscaled vs fit-only scale on held-out AR class error, [Brier](https://doi.org/10.1175/1520-0493%281950%29078%3C0001%3AVOFEIT%3E2.0.CO%3B2) and faction Will MAE, matched pair means and SE; short control/hold errors and duration MAE separately. No scale transfer to tactics. Even these inputs cannot validate four-point coupling, paths, AI or job preference. Separately require fully visible home/away sets, pressure, orders, arrivals, costs, timed changes, deadline and live end in each orientation for W4 checks. No actual eligible records ([integration:15](integration-01.md)); neither real error nor calibration precision can be estimated.

## After the first gain · 16 Dec 00:01 GMT

**No evidence the minute itself creates a different decision.** Under the [precommitted extension](../designs/paired-objectives.md#lead-extension--what-changes-after-the-first-gain) (`dcd0c58`), an ordinary gain prefers X in 15/16 base opening situations, the minute in 13/16. Remaining cases unclear. Across both blocks and all sensitivities there are **zero** opposite clear preferences between gain and D1 in the same opening pair. Four of 48 base contrasts differ only by loss of a preference. Compare 12 opposite preferences between gain and end majority, nine between D1 and majority. Don't ascribe that difference to holding.

`tools/sim/foothold.py` then holds the order until the first qualifying ownership change. Base: 1,930 eligible of 4,800 situation×tape rows (94–145 per cell); 2,870 identical fallbacks excluded. 1,321 eligible rows already lack at least one home point, including all 32 simultaneous double gains. The other 609 have both home points. These are **not** independent observations: seeds repeat across cases and XML rosters give identical ranks. All eligible branches have a gain. No D1 winner in any base pair, even though control prefers switching in seven cells and going home in four (five unclear); D2 prefers home in five (11 unclear). D1 completion ranges from 88.7% to 100%: little room to distinguish policies. Withheld seeds: 1,788 eligible, 86.9–100%, again no clear pair. Crowding and event-first keep the base response counts. +20 delay: 2,140 eligible, 81.0–100%, only eight clear D1 pairs, all switch over back when facing order X. **No stable pair**, let alone reversal. The veto is deliberately conservative: uncertainty isn't equality.

Example: Allied, concentrated, even, facing X, 97/300 eligible (79 already missing a home). Rates rounded, conditional on the same eligible histories, not engine wins. Losses are model means (own/other), not game reports.

| response | end majority | D1 | D2 | losses |
|---|---:|---:|---:|---:|
| back | 1% | 97% | 97% | 349/320 |
| switch | 6% | 95% | 82% | 456/380 |
| home | 44% | 89% | 90% | 435/402 |

Reproduce with `python3 -B -m unittest discover -s tools/sim/tests` (30 tests, including same opening, fallback identity, cut-point prefix and no future draws), then `python3 -B -m tools.sim.foothold --src work/game/ModTools/src --build 17044257 --allied british`, repeat `french`. One core, ~24 s, <40 MiB peak per roster, 144,000 histories each including controls and fallbacks. Private `work/foothold-l14cgmet/` British/French JSON SHA-256 respectively `ba2e2eddb507e084d60d7952e32d33bafc96dd9f5692e2315db4071d19e450f1`, `8ec1d5119587265bec2c636497f2719f02d816dba342d9eec19945d5488df3da`. Per-cell rates, Wilson intervals, losses, ratios, paired differences and adverse checks there. Model still locks groups to independent points; no shared route, disengagement, new attack or observed time-to-recapture. Do not adjust the minute, claim a new decision or treat the proxy as field validation. Next useful evidence: compare actual approach and response delays, renewed pressure and home exposure on a candidate field. D1 stays a private test condition only.
