# W25 · October ballot → November relief · 16 Dec 2026

**Offline only.** No launch, installed adapter, save, displayed pane, observed player response, verified reward or claim of balance parity. [Design, references, prices and adapter gaps](../designs/crises.md). The ordinary observer neither loads the module nor implements `event` operations.

## Reproduction

Run at the repository root in a private physical clone, heavy claim, `taskset -c 0 nice -n 15`, `umask 077`, `OPENBLAS_NUM_THREADS=1`. No private files needed for the first two commands. The gate now also invokes the standalone crises fixture after front memory. `tools/check` uses the [standard environment](../../ARCHITECTURE.md); here Lua 5.1.5, luacheck 1.2.0, Pylint 4.0.5. The standalone fixture uses only Lua 5.1 and repository files, including the design Markdown. The last command additionally reads private build 17044257 `pglua/Utils/Sandbox.lua` and `lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua` below the argument (trailing slash required).

```sh
tools/check
work/checks/usr/bin/lua5.1 tools/lua/crises.lua
work/checks/usr/bin/lua5.1 tools/lua/crises.lua work/src/lua/
```

Private record `/tmp/opencode/w25.BY4L0zL2/revision/work/review.log` (ephemeral). One timed run: gate 6.407 s (48 Python unit tests, four smoke-guard tests, 14 Lua files linted, both Lua replays); standalone 0.040 s, 152 synthetic store initializations; private 0.038 s, 156 including four extra collision cases. Counts overlap, not independent campaigns. A separate Python 3.14 ElementTree read of the Markdown XML checked two player-choice objects, no ordinary rewards, Allied currency recipients and 20 distinct IDs matched one-to-one with nonempty TSV rows. This is syntax/structure, not engine schema validation.

## What the fixture exercises

* Shared harness, sandbox globals in private mode, real `Hooks.start`/Store, Core dispatch and a recording operation on a fresh local Core. Feed the proposed facts **after** the absent adapter boundary. Both starts advance to September; both Central controls produce no candidate. Shift dates away from stock rounds, remove September, skip either advance, replay rounds, change side, change region ownership, omit or corrupt dates/balances, test both floors and gain cap. Seven corrupt early dates close the chain through valid September and October callbacks. Directly accepting an offer leaves the original table unchanged, even without Core copying it. No saved balances or region effects.
* Reload pending, armed, started and terminal plain state; reject five corrupt states. Test missing/wrong ID, side, type, start and round, no receipt, no completion, duplicate and early/late signals, refusal, unknown, deferral, expiry and failure. A synchronous synthetic success waits for the start receipt; false and unknown close even with that buffered signal. Absent, 0, 1, 2 and −1 indices all project identically. Even an injected `choice=1` cannot turn failure into success. These aren't tests of host serialization or signal order.
* `payload.national_will` is synthetic. Relief accepts 1 and 994, not missing, negative, zero, fractional, boolean, string, 995, 999 or above cap. The ballot requires no Will. Rechecking an independent copy at 994 permits admission; 994 → 993, 995 or absent cancels, even when still affordable. No native getter or cached signal is assumed.
* Simulated admission refuses unknown clearance, tutorial, AI, unread, stored, delayed, competing mission/choice and changed snapshots. A busy November loses the offer entirely. Private `PoolViableEvents` with initial Allied/shared flags, fixed regional roll 0.9, starts 1/18, rounds 23/24, active objective counts 0/2: eight snapshots, zero history candidates, three choices in each; secondary pool nonempty at 0, empty at 2. **Eligibility isn't delivery**; actual prior draws and research change these sets. Treating every eligible choice as a scheduled modal could starve both dates. No known safe post-stock slot yet.

## Decision check

Read signed amounts from the proposed native XML, apply them **only in the fixture**, then supply fresh balances after a successful start/completion. Compare October branches at identical Supply {700, 800, 899, 900, 2,000} × Resources {1,100, 2,000}, November Will 994, no other changes. Parcels reach exactly 999. At 995 even the 2,000/2,000 pair loses both follow-ups. Six of ten pairs differ in November eligibility: spending 200 Supply at 700–899 loses the option; spending 100 Resources preserves it. At ≥900 both retain it. Counterexample: at 2,000/1,100 with another 100 Resources spent before November, **only** the depot route qualifies. Thus balances cannot identify the button. At 700 Supply only the +100 return keeps ≥500 after a further 100 commitment. At 2,000 either can; parcels trade 300 relative Supply for five more Will. No automatic November cost. No-card baseline: neither price, no follow-up.

Lead-only next check: establish a safe stock-first slot and plain-state restore before enabling anything. Compare no card vs both buttons, both dates, saved vs uninterrupted, each start and side, Soldier then harder. Capture options before input, receipt, specific callback, pre/post currencies and Will with unrelated transactions separated. Check cap, normal conversion opportunities, any objective credit, busy months and missing UI headers. Stop on an unexplained delta, repeated bill, lost mission, stuck modal, bad reload or one route consistently dominating. Keep disabled if delivery, affordability or overlap cannot be established.
