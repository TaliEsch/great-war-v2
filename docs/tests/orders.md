# Keep one open · offline decision and refusal traces · 16 Dec 2026

**Leave off.** No play-test, UI, field detection, AI result, save compatibility or campaign effect. [Frozen draft and static source locators](../designs/orders.md) · [front controls](../designs/campaign-fronts.md) · [replay](../../tools/lua/orders.lua). Independent EGM review is separate from code review.

## Voluntary comparison · before building a live adapter

**Proposed only.** This addresses [Stage 5 Z1, I1 and Z2](../egm/goldfish/orders/zoom_out_report.md), not a change to the frozen review target or permission to run a game. Keep three questions separate: does anyone value the choice, can the rule classify known histories, and can the engine actually supply the facts and show the order? No answer substitutes for another.

Use ordinary play without a V2 order, prompt, reward or altered rules. Only a willing human can supply preference evidence; the owner need not operate anything. An automated worker can document a feasible opportunity, not human preference. Without independent observations, leave preference **unknown**.

1. **Before contact.** Match field, side, difficulty, starting means and visible home labels. Give the ordinary instruction “Play for your usual result” or the voluntary instruction “If you wish, keep the first visibly challenged home point continuously until ordinary time expires. Retaking it won't count. No reward; early finish not assessed.” Never prescribe a response. Compare ordinary then voluntary and the reverse order with fresh participants where available. Record prior exposure; a person who has already heard the rule cannot supply a naïve baseline.
2. **At contact, before knowing outcomes.** Identify the first uniquely challenged, still-owned home **A** and the alternative **B**. Record the visible cue, remaining allowance and both timely, affordable, mutually exclusive uses. Name what could be lost at B and why acting there could help. Log ties, missing visibility, one viable option and unmatched starts as exclusions, not evidence against the idea. Don't replay until a favoured case appears.
3. **Fixed-target contrast.** Keep the named home A and the voluntary instruction fixed. Seek comparable decisions with a visible, time-sensitive reason to spend at B, then a stronger or weaker competing need. Separately record a negative control where B is reachable and affordable but safe, with nothing apparent to gain. That control tests the opportunity screen; never count it as a costly choice. Changing the named home tests symmetry, not a reversal. If the game doesn't present a contrast, record it as missing.
4. **After each decision.** Log protect A / spend elsewhere / neither, actual cost, what became unavailable, later recovery and normal result separately. A witnessed loss can disprove retention; scattered screenshots cannot establish uninterrupted ownership. Gaps and uncertain endings remain unassessed. Never prolong a battle for the test.
5. **After the pair.** Ask “Which version, if either, would you play again? What made the difference?” Preserve dissent, no preference and learning effects. Look for an actual costly departure from ordinary play, a reversal with A fixed attributable to the changed visible need, and a preference explained by the decision rather than the outcome. If responses simply follow A, stock already dominates or players avoid an otherwise desirable early finish, do not invest in activation. Unmatched cases and attention carryover cannot establish an effect. No numerical balance inference.

## Authored histories · classification only

One synthetic 2-home, 1-away setup. A and B start ours. The defender can still spend the same last allowance at either point after first pressure, not both. Both responses are stipulated legal. Each seed is a **fixed pair of authored histories**, not a random draw. Keep initial conditions and first pressure fixed within a pair. Compare a preference for final home count with one for continuous retention, breaking ties by final count. Neither is a prediction of stock victory. The game gets no command or price change.

`O` ours, `N` neutral, `T` theirs; each snapshot lists A then B, from a common `OO` start through ordinary expiry. Last snapshot repeated at expiry. These are requests to the fixture recorder, not displayed results.

| Seed · first pressure | Commit A | Commit B | Prefer count / prefer retention |
|---|---|---|---|
| 301 · A | OT, held | NO → OO, broken | B / A |
| 302 · B | ON → OO, broken | TO, held | A / B |
| 303 · A | OT, held | OO, held | B / B |
| 304 · A | OO, held | TO, broken | A / A |

301 and 302 trade one final home for preventing a temporary loss. Recovering the point cannot repair the order. 303 is the adverse case for “always answer pressure”: B preserves both without sacrificing the order. 304 is an adverse case for adding the order at all: ordinary defence already dominates. Across these inputs following pressure **always** earns the order. No evidence a player can tell 301, 303 and 304 apart at the decision, or that any of the assumed responses is reachable. The fixture tests the accounting distinction, not decision depth. Require an actual visible difference and a costly reversal on replay; if unavailable, or if accepting an early finish is discouraged, cut the rule rather than pay for it.

## One prefix, different authority to assess

For the same 19→32 setup, trial ID 51, fixed round 18 and raw age 2, replay `start → OO challenge A → OT paused → OO resumed`. No elapsed-time counter. Vary **only** the prior count and ending. `battles=0` is the authored first-visit control; from the game that value could equally mean missing data. Neither state identifies prior outcomes.

| End before transfers | Zero previous reports | One verified prior battle |
|---|---|---|
| Natural expiry, OO | silent | hold A → held A |
| Surrender accepted | silent | hold A → void A |
| Unknown resolution | silent | hold A → void A |

A declined offer is a live observation. A later challenge at B, a duplicate start or a clock pause cannot replace A. During a pause a live neutral or opposing owner at A breaks the order once. If the first contrary ownership arrives only with timeout, there is no ordered live loss: void, not held or broken. Early endings close **before** any awarded transfers, even if stock subsequently runs the timer callback. Every closure is final for that root.

PR #28 regression cases: explicit `continuous=false` closes silently even on surrender, unknown or forced endings. A continuous `timeout` with a complete snapshot, `natural=false` and a running or paused clock withdraws once (`void`). A live clock cannot confirm natural expiry. Four additional Store probes with the rule disabled accept empty and closed saves but reject armed and holding saves.

## Boundary that is still missing

- [Rule](../../mod/Data/luaversions/current/lua/V2/Mechanics/orders.lua) and [data](../../mod/Data/luaversions/current/lua/V2/Mechanics/ordersData.lua) are unregistered. Only a private harness copy opts in. `Hooks.start` uses dummy tokens. No native `orders_*` subscription exists. `Core.dispatch` routes synthetic facts; only this fixture's local Core records `orders_row`. Never install that recorder as a host operation.
- `verified` is a prerequisite, **not** a computed fact. Even an identified defender, raw age and nonzero previous count cannot prove 32→19 instead of 20→19. No tactical origin bridge demonstrated. The `_ALLIED` name describes control orientation, not the human. `xml/Instances.xml:13146–13152` describes an asymmetric layout in a comment; do not assign from that comment. 2+2, 2+1 and both mirrors are contract stress cases, not claims these arrangements occur on this field. Missing labels, HUD, ownership, reachability, visibility or a competing option mean stock only.
- For callback and presentation requirements see [technical plan](../designs/orders.md#technical-plan). The normalized stream is a trust boundary. One actual start only; drop proved exact echoes, convert inconsistent starts, stale reversals, incomplete or simultaneous events and missing evidence to `orders_gap` **at the current round**. Core would drop an off-round event before the reducer could invalidate continuity. A matching ID alone cannot authenticate an echo. On any load retire even a well-formed restored slot with a gap before any other event. If continuity cannot be certified, never start. No retrospective replay from strategic reports. Clear a stale row on silent retirement, disablement or HUD failure.
- Nothing here establishes calibration, balance, path costs or an AI comparison. No four-goal geometry for this decision or campaign observations to fit the shared `tools.twwf.sim` model; no substitute simulator or speculative thousands of battles. No evidence for inclusion in the 22 Dec trial. Keep existing skirmish controls separate.

### Identification traps for a future binding

Static cross-check for [comprehension findings 2 and 3](../egm/goldfish/orders/comprehension_report.md), not an edit to the frozen proposal. Source locations relative to private `ModTools/src`:

1. **Ordered edge.** [The front table](../designs/campaign-fronts.md#a-matched-pair-for-the-first-persistence-check) selects `FAR_MAP_I_NORMAL_SIDE_A` for Verdun (19) owned by the Allies and Thionville (32) owned by Central. “I” is the map family; “normal” distinguishes it from the reversed listing. With ownership unchanged, either attack direction can use this orientation. Direction determines defender, not the `_ALLIED` suffix. A different edge, 19–20, initially matches too.
2. **Wrapper versus control instance.** `xml/Instances.xml:14294–14300,14318–14324`: normal A **and reversed A** inherit `FAR_20x25_MAP_02_000_ALLIED`. Instance rows 13148–13172, 13200–13227 name the shared map script `FAR_20x22_MAP_03.lua` and the base, `_1916` and `_1918` terrain variants. A script name is not the map name. Even an exact control instance cannot certify the wrapper or the ordered edge.
3. **Lossy lookup.** `lua/lua/MapScripts/FAR_20x22_MAP_03.lua:625–638,900–926` reads the engine name, looks up a terrain name and later collapses aged variants. `lua/pglua/Design/InstanceInfo.lua:161–170,308–320` compares strings exactly; normal and reversed A/B share a terrain key, and its lookup keys use uppercase `X`. The replay instead supplies XML spelling with lowercase `x`. No actual spelling, age, direction or wrapper has been verified in play. Never build `verified=true` from the normalized terrain string. If only that name is available, leave the order off.
4. **Contact is not visibility.** The stock callback at `FAR_20x22_MAP_03.lua:2229–2275` describes capture state and team, not what the human saw. In the fixture, no `challenge` keeps the watch armed on an otherwise valid unchanged observation. A named challenge with `visible=false` or missing visibility retires it. These two encodings give different answers on the next visible challenge. Neither the fixture nor these stock lines decide how to encode a known hidden contact. Do not use a hidden event to change the visible offer; require identical visible histories to give identical offers, or keep the feature disabled. Unknown observation coverage is a separate continuity failure.

## Running the regression

Run `tools/check` under a heavy claim with the [shared environment](../../ARCHITECTURE.md#check-environment). It runs the orders fixture once in its own Lua 5.1 process, after preparation. A failing assertion stops the gate. Neither the replay nor the gate registers the mechanic in the daily.

## Original measurements · PR #28 revision

Use a private ignored physical `work/` mode 0700. Substitute the ticket returned by `wait`. At that revision the replay ran separately, before inclusion in `tools/check`.

```sh
H=/home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs
/usr/bin/node "$H" wait 'W30 early outcome and load checks'
/usr/bin/node "$H" claim TICKET -- taskset -c 0 nice -n 15 bash -ec 'umask 077; export OPENBLAS_NUM_THREADS=1 TWWF_CHECK_ENV=/home/tali/Tali/AI/GreatWar/twwf-extended/work/checks; { "$TWWF_CHECK_ENV/usr/bin/lua5.1" -v; time "$TWWF_CHECK_ENV/usr/bin/lua5.1" tools/lua/orders.lua; time tools/check; } >work/w30.log 2>&1'
```

Lua 5.1.5: 196 fresh roots, 1,424 dispatches, 54 explicit refusal cases, 4 enabled Store restores followed by gaps, 16 malformed restores rejected, 16 seed branches (4 × 2 choices × 2 priors), 0.061 s wall. Counts overlap. Includes the default-off control, three field names, role and owner checks, both splits, sides and targets, paused switches, duplicates, missing clocks and objects, wrong IDs, withdrawal, forced timeout, gaps and round change. Asserts row identity, destination audience, ordering, terminal count, no active region and no slot errors. `tools/check`: 18 Lua files, 64 unit and 4 guard tests plus existing shared replays, 6.140 s wall. Private output `work/w30.log`. Timing is one local run, not in-game performance.
