# M1 · Who is giving the orders?

> **Retired after P62/E55.** Superseded by [docs/tests/duty.md](duty.md), [docs/SANITY.md](../SANITY.md) §12 (engine logs before display markers), and [E56](E56.md) (flat `Data/XML/AIDefaultPersonalities.xml` worked; nested `Data/XML/AI/` path was ignored).

**Private TEST. Not a player release or permission to launch.** One fresh Allied Soldier campaign, May 1916, build 17044257. Goal: can V2 enter **both** stock command scripts? Leave the opponent’s decisions alone. This is not a Better AI verification. No difficulty, economy, flagship, victory or Relief changes. No save or reload.

## What to look for

- Use the ordinary Allied opening. Record the initial region, weather, objectives and funds. `M1-S` must be a new, non-modal objective on the strategic screen **before** attacking. It reports a returned stock start with a 1916 campaign number, starting round 18, German local nonhuman commander, Allied human and positive precipitation reading. It does not report a weather effect or an AI turn.
- Order Verdun → Thionville and play manually. No `M1-T` at deployment. Check opposing works and units. `M1-T` belongs **only in live battle**, after the German defender’s deployed-state data and battle flags are present. Check normal orders, activity, advancing time, ceasefire, result and exit. Do not interpret either marker as a new mission to complete.
- Neither marker belongs in the ordinary control. Compare roles and starts, not random sequences. The independent evaluator needs actual markers, not DLLs, private logs, manager status, file hashes or inferred behaviour. Log missing, obscured or mistimed reads separately. No inference from silence. On failure report to Claude before redesign.

## Private build and limitations

- Under heavy from clean master: `python3 -B -m tools.finish --TEST entry`. This seals a single archive in a new private directory. Never deploy directly. Only the approved runner and assigned P worker may launch, under a separately agreed contract with an independent evaluator.
- `Data/XML/AI/AIDefaultPersonalities.xml` is synthesized privately from the matching reference. Change only Balanced and BalancedStrategic Lua filenames. No stock Lua in the kit. `V2_TESTTactical` and `V2_TESTStrategic` each require the original once. [Shared adapter](../../tools/lua/V2_TESTEntry.lua) forwards every initialization, then subscribes one protected frame check on a fresh start only if the frame service already has subscribers. No policy edits, extra manager callbacks, RNG, currencies or clock writes. No cross-VM handoff.
- At most 120,000 frame checks, not seconds. Unregister the probe on receipt attempt, fault, load or timeout. Try one named objective for the human only. A send need not arrive: AI → client routing, localization fallback and display on both screens are **unverified**. A receipt cannot prove setup completeness, exact call counts, equal resources or an unchanged simulation. Stock seeds from time.
- Offline CI checks arguments, results, duplicate calls, exceptions, expiry and rejection on wrong roles or incomplete setup. Private replay loads extracted scripts in the restricted environment with stock entry declarations but substitutes initialization and host calls. This is not an engine execution test. [Independent review](../../workers/W87-report.md) · [controls](../research/ai-study.md).
