# W11 · St Quentin, 15 December 2026 · drop the optional duty

> **Historical W11 (15 Dec) dropped objective study.** Pre-W33 tool paths mentioned below (`tools/bourlon*`, `tools/relief_alt`, `tools/landscape`) were consolidated under [tools/maps/](../../tools/maps/README.md); treat as historical evidence, not a runnable CLI guide.

**Keep the field, not this objective.** [Foothold](../designs/relief-alt.md) changes the apparent answer from “send to the missing point” to **“send to Station”** for Central. Under one opposing order that looks like a switch from defence to expansion. It is the *same destination*. Under the other order only the expansion replicates as a winner. Allied has no clean exact-pair winner. No qualifying reversal versus both controls. Recommend **neither D3 nor Foothold** for integration. No finding here about standard victory, real access, players, AI, game balance or historical outcomes. Zero live observations.

## What was compared

Design frozen in `e3a3f3f` before sampling, code `80a0557` before held-out block. No adjustments between blocks. [W8 physics](../designs/relief-screen.md#implementation-notes-after-freeze) as-is: `tools/relief/model.py:10–102`, `tools/sim/battle.py:86–195`. Three separate contested points from 60 s; 3 vs 3 each on identical W8 reference units, same shocks by tick/point/initial role for each plan. Each buys one pair at 120 (9×5 setup + 2×10 = 65 of 65, 11 of 20 stock). Rival always sends to S or always B. Our plans 1/2/3 rank **held first, then unheld**, in SVB order within each group, after the 120 batch. `save` pays 45, sends none, same rival order, no queue without both sending B. No further orders. All paid arrivals at 130 base, 190 slow, or just second B arrival at 190 in deck (seeded priority). No real road capacity assumed.

`tools/relief_alt/screen.py:15–51,61–122` calls W8 `play`, adds withholding via W8 `lane`, checks prefix equality through 120 and scores every path four ways: **end** majority at 270 live (drop proxy only), **both** majority at both 120 and 240, **D3** W8 changing pair, **alt** Foothold. Same physical outcomes, not four independently simulated games. Each seed has **one** common pre-order history per opening/seat; no dispatch sees the rival order, future draws, eligibility at 240, latent strength or queue priority. Conditioning is only on the current owned set, with an analytical clean subset excluding first-timer ties. Failed openings, all-three and ambiguous cases stay in `all`. W8 first/last and intervening timer insertions with fixed S,V,B event order, base timer first. `event` reverses timer priority only, not order decisions. No inference about missing events.

Every paired contrast uses `tools/sim/paired.py:112–138`, `experiment.py:16–47` via binary slots only. Report percentage-point differences ± one paired SE; winner must beat both paid rivals with ≥20 discordances and Wilson 95% interval on exclusive successes excluding ½. Inspection jobs also need ≥20 unambiguous discordances and preference even counting ambiguous outcomes against the leader. Apply same test vs withholding separately. `?` means unresolved, not equal. No pooled seeds across conditions, multiplicity correction or claims beyond Monte Carlo variation. **Predeclared gate**: opposite winning kinds on two clean exact pairs per seat under both hidden rival orders, including superiority to withholding, replication, distinct from both simpler controls and no single rule explaining the wins ([freeze](../designs/relief-alt.md#locked-test-and-retirement-rule)).

## All cases at W5 opening

Baseline, 500 tapes **per row**. Allied S (Station); Central VB (Village, Bridge). W8 case indices retained. Success counts by paid rank; fourth alt count = save. Scope = tapes with 0/1/2/3 winning paid options, descriptive only. Last column alt 2 minus 3.

| i · seat vs rival | End | Both | D3 | Alt + save | Alt scope | Δ23 |
|---|---|---|---|---|---|---:|
| 0 Allied vs S | 238/202/304 | 166/121/171 | 87/89/154 | 209/148/243/110 | 197/116/77/110 | −19.0±2.3 |
| 1 Allied vs B | 202/282/247 | 125/158/169 | 75/71/147 | 164/245/207/99 | 181/121/99/99 | +7.6±2.1 |
| 4 Central vs S | 251/204/305 | 180/129/174 | 77/69/137 | 119/31/30/3 | 327/169/1/3 | +0.2±1.5 |
| 5 Central vs B | 196/307/268 | 123/182/189 | 88/100/165 | 160/224/205/106 | 180/157/57/106 | +3.8±2.2 |

* All-tape alt winners 3/2/1/? in row order, 3/2/1/2 second block, 3/2/1/? held out. D3 always 3, both always unresolved, end 3/2/3/2 baseline. Case 4, 1 vs 3: alt 116:27 exclusive (+17.8±2.3), end 52:106, both 32:26, D3 24:84. **Not** a reversal vs both. Ranks are contingent, not fixed destinations on all tapes. Save can succeed after an opening gain: never confuse preventing home-only credit with ensuring active play. In case 1, for example, 99/500 succeed even withholding. No way to attribute earlier success to a deliberate move in W8.
* First-check counts 0/1/2/3 held = Allied 77/180/189/54, Central 54/189/180/77. Only zero immediately fails alt; D3 already fails on zero or one. 53/500 first-check ties per case (48 second, 50 held out). Exact visible sets include ties: for example Allied S alone 85/500 first block; prefers 1 vs rival S but 2 vs B, the latter unclear in block two. No basis for telling the player which hidden order will follow. No choice of strata by subsequent success.
* Model casualty equivalents: baseline paid means 500.8–562.0 ours, 500.0–556.0 theirs. Case 5 by rank and save, ours 502.1/513.8/554.9/498.6, theirs 500.0/522.8/545.0/476.4, mean own broken 5.29/4.96/5.92/5.98. Own losses 2−3 **−41.16±3.66** overall but **+59.64±6.22** on clean VB. Same money, different exposure. No conversion of these model losses to rewards or historical casualties.

## Exact pairs decide it

No change at 120, exactly two held. Baseline counts, alt 1−3 exclusive and paired difference. Clean totals Allied 168/500, Central 162/500 (second 163/181, held out 171/185). Every supported winner below beats withholding too. Same winner or unresolved in **each** replication.

| i | Held | n | Alt 1/2/3/save | 1:3 only | Δ13 | Winner → destination |
|---|---|---:|---|---|---:|---|
| 0 | SV | 66 | 40/20/45/16 | 5:10 | −7.6±5.8 | ? |
| 0 | SB | 67 | 47/21/52/18 | 2:7 | −7.5±4.4 | ? |
| 0 | VB | 35 | 26/28/25/21 | 3:2 | +2.9±6.5 | ? |
| 1 | SV | 66 | 46/46/43/31 | 9:6 | +4.5±5.9 | ? |
| 1 | SB | 67 | 19/47/49/15 | 4:34 | −44.8±7.5 | ? |
| 1 | VB | 35 | 14/22/27/11 | 3:16 | −37.1±10.9 | ? |
| 4 | SV | 46 | 26/1/1/1 | 25:0 | +54.3±7.4 | 1 → S |
| 4 | SB | 40 | 25/0/0/0 | 25:0 | +62.5±7.8 | 1 → S |
| 4 | VB | 76 | 0/0/25/0 | 0:25 | −32.9±5.4 | 3 → S |
| 5 | SV | 46 | 34/33/25/24 | 10:1 | +19.6±6.7 | ? |
| 5 | SB | 40 | 7/28/34/7 | 0:27 | −67.5±7.5 | ? |
| 5 | VB | 76 | 28/25/56/17 | 11:39 | −36.8±8.3 | 3 → S |

**Why not keep the apparent reversal?** Case 4 SV: holding S beats the missing B for alt, D3 goes the other way (1:29); end and both each 2:7, too thin. Held out, alt 28:0 of 54, end and both 1:8. Case 4 VB: switching to S instead of keeping V wins by 25:0, 28:0, 23:0 of 76, 82, 86 across blocks. But S is Central's **only** away claim. `audit.py:12–70` intersects the rules explaining every supported base winner by seat: Central fixed S and away-first both survive; Allied has no winners to explain. Only Central VB survives *both* rival policies in all blocks. No replicated opposite kind or witness against both controls. No claim that Station always dominates every **pairwise** comparison: case 5 SB strongly disfavors S versus V but 2 vs 3 is just 0:6, 0:7, 0:8 on 40, 41, 45 tapes. Without a winning alternative or observable rival cue this does not rescue the rule.

**Seat vs opening.** Switching human at S:VB does not swap starts. W8 sensitivity SB:V actually moves B. Baseline clean SV/SB/VB denominators become 45/76/40 Allied and 72/35/67 Central. Now Allied alone has a compulsory away claim (V); only supported alt winners are Allied SB → V under both orders, repeated across blocks. These are not independent faction effects or permission to rewire W5.

**Sensitivity.** Alt ambiguous verdicts by paid plan at baseline: case 0 4/4/10, 1 1/4/3, 4 3/3/1, 5 8/7/9 per 500. Case 5 counts become 168/231/214 event-first, 149/219/204 slow, 161/219/202 deck. In deck case 5 plan 3, 149/500 own and 145/500 enemy arrivals delayed. Deck removes case 1's full alt winner. All three sensitivities preserve the same four clean winners of twelve. D3 has 9/12 clean winners (all 3) baseline, 8/12 second, 9/12 held out. End has 0/0/1 respectively; both 0 throughout.

Remove **our B dispatch** on each clean pair, keeping S, V and save on the same tapes. Now 7/12 supported paid alt winners baseline, still zero reversals vs both. SV has no switch at all; in case 5 SB only S and V remain and V wins. This is a restricted menu, not proof that a blocked reserve teleports, nor scoring a real inaccessible field. [W5:63–64](bellicourt-layers.md) M8 may leave a longer alternate; M7 Village priority, M1 Station, alternate exits, blocked or diverted transfers, travel ranges, joint congestion, scripted AI and opening choices are **not** represented. No metres-to-seconds mapping. Unknown route evidence blocks real scoring.

## Reproduce and hand off

Linux CPython 3.14.4 stdlib, `w/W11`, base `38de970`. `work` link left untouched. Real ignored local `tools/relief_alt/.private/` only. From root create with `mkdir -m 700 tools/relief_alt/.private` if absent. For **each** of `main` then `confirm`, separately (substitute ticket and phase):

```bash
h=/home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs
/usr/bin/node "$h" wait 'W11 paired main'
/usr/bin/node "$h" claim TICKET -- nice -n 10 taskset -c 4 bash tools/relief_alt/run.sh main
```

`run.sh:1–21` lists exact payloads incl `python3 -B -m unittest discover -s tools/relief_alt`. 10 controls, 0.323 s: 2,048 independent mask checks across starts/sides, 15 labelled traces, ambiguous interior timer, malformed rows, unchanged W8 contrasts and physical paths, charge, withheld dispatch, prefix isolation under future changes, counts, veto. Main wall 14.418 s; held-out claim `… run.sh confirm` 2.417 s. Each screen = 500 seeds × 8 cases × (3 paid + 1 save) = 16,000 scored histories, **not independent**. 1,500 distinct seeds total. Timing excludes serialization below; prefix SHA256 of sorted JSON `result`.

| .private/*.json | seed | s | hash prefix |
|---|---:|---:|---|
| base | 271828 | 2.204 | `5710b637af438112` |
| repeat | 271828 | 2.259 | `5710b637af438112` |
| slow | 271828 | 2.162 | `476813ba740b1eac` |
| deck | 271828 | 2.277 | `90204e595fc30283` |
| event | 271828 | 2.195 | `ed13b60a0ff47545` |
| second | 314159 | 2.299 | `6583b751e26b43a4` |
| confirm | 161803 | 2.216 | `96d6989bc4d98c33` |

`result.cases[i].groups` → `all`, exact visible (`-` none), `clean`, `clean_SV` etc; `success`, `ambiguous`, `scope`, `winners`, `deltas.first-third.alt` etc with n, SE, exclusive counts, raw/preferred. Case `ledger` for both sides, `no_bridge` for masked clean groups. `audit` checks digests and summarizes actual opening; no private game inputs. `traces.json` SHA256 prefix `9ebbfb3f12c00ff3`.

### Minimum replay contract, not a request to bind

`python3 -B -m tools.relief_alt traces` emits W8 schema 1 (`tools/relief_alt/traces.py:4–32`, `duty.py:8–51`), adds `accessible` preflight and `expect={alt,status,at}`. `alt` 1 complete, 0 known failure, null unresolved/abstain; `at` elapsed seconds, null on refusal. `one-link` and `blink` both finish **SV**, but neutral then recapture of V at 130 destroys the only link in `blink`. `between` requires a timer between two callbacks at 240. `end-first` before that check cannot score. `blocked` → no evaluation. No Lua changes or claim of a working binding.

Lead would need verified three ordinary non-HQ refs/labels, actual tactical opening and team mapping (0 Allied/1 Central here are **model indices**, not W5 human IDs), legal access, complete pre-settlement owners and ordered `[elapsed game seconds, key, value]` callbacks. S/V/B replace owner; 2 only observed neutral, not nil. `check` 1/2 at 120/240 in actual callback order, `end` before gifts, `window` observation cutoff. Follow [W8 replay](../designs/relief-screen.md#replay-contract-schema-1); use event owner before stale getter and stop on terminal verdict. `V2_Field.lua:37–110` scheduling/refresh is not proof of complete observations. Poll alone, unknown owner, unresolved tie order, missing coverage or inaccessible route → abstain; do not invent losses. HUD visibility at decision, exits, callback ordering, calibration, independent review and ordinary score preservation remain unverified. **No private run warranted for this duty.**
