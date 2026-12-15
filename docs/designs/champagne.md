# Champagne · A second demand (D4)

* **Author:** OpenChamber · 15 December 2026
* **Status:** Draft for independent review. No change to the shipped AI yet.

## Overview

The weakest part of this idea is scale: the average change is **four game seconds** on a response that may never come. If it only changes a stopwatch, leave it out of V2. Test it because the developers left an unusually specific unfinished idea and we can isolate it in one historical mission. Do not enable two extra opponents' actions to make the difference conspicuous.

In a separate single-player version of Second Champagne, the human Central player has to decide whether to commit another available air mission now or keep the option for the next demand. A new French response, when permitted, tends to come earlier for the game's shorter balloon and superiority tasks, later for the longer harassment task. Everything else uses the original rules. What matters is whether the player can change that second commitment after seeing the situation, not how often the computer wins.

## The Problem

[Developer plan D4](../04-dev-plans.md) is a comment about splitting one response, not a released feature. The [stock replay and research](../tests/lead.md#d4--champagne-dispatch-reconstruction-stock-only) found three listeners. Only the general one is enabled by the historical sequence, at phase three. One unused listener accepts anything and the other accepts two categories. All three have independent chances and cooldowns. Switching them all on could add actions for the same input.

The current event can retain readiness across a phase change or a cooldown. A response apparently following the last visible event might be from an earlier one. It requests a mission after a random 31–46 seconds; creation and arrival are different facts. In this scenario the French side even receives 900,000 additional supply. It is not a model of an ordinary opponent under campaign scarcity. The 1915 contest for observation is the historical theme, not a claim that this timing is authentic.

## Goals

* Give these mission types different consequences without adding requests, another controller or extra information. One chance check path, one shared 180-second cooldown and at most one request per successful evaluation. No forced response.
* Demonstrate a case where the better **second** commitment changes under the same visible pressure, and one where waiting still makes sense. Check whether that actually differs from stock. Treat the result as a hypothesis until tested with the real interface.
* Keep the original mission selectable and all other game modes untouched. Offer the variant only if the game can distinguish it safely.

## Non-Goals

No change to the campaign, skirmish AI, terrain, initial forces, historical waves, economy, aircraft properties, outcome rules or technology. No new rewards, timers on screen, forecast of hidden launches, progression edits or claims of restored developer code. Only fresh private single-player sessions; no resume support or multiplayer.

## Open Questions

* Can two human options overlap at this stage with enough resources and available wings? Two listed wings do not prove that. If not, the design loses its proposed decision.
* Does the game accept an extra historical entry with a unique identity and run both user scripts before AI setup? Can a fresh profile distinguish its results from the original? Failure rules out packaging; no replacement of the original as a shortcut.
* Will the timing survive action failures, travel and the pace of human decisions? The existing private launcher cannot reach the menu. No balance or gameplay claim while that remains true.

## Critical User Journeys

1. **Choose the study.** Given the local mod alone, when opening Historical Battles, then find both the original and “V2 | Champagne: A second demand”. Choosing the original still starts its usual mission with no V2 AI activity. The new description names the two tendencies and warns that a reply may not come.
2. **Spend or wait.** Given a later phase with an actual second option available, when the player starts a short task, then an early visible reply might make them reconsider that option. After a longer task they may instead commit before seeing a reply. Capture the opportunity and resource forgone. Doing the same thing every time fails the variety test even if the times differ.
3. **No double response.** Given a launch before phase three or while the event is cooling down, when a reply eventually becomes eligible, then the original timing still applies to the retained signal. A second input cannot buy a second concurrent response. A player should not be told which hidden condition held.
4. **Exit safely.** Given a fresh private run, when quitting and playing the original or disabling V2 and restarting, then the original card, score and opponent are unaffected. Any unexplained shared progress blocks the feature.

## Technical Plan (Architecture)

```text
new historical card → derived instance → local map script → stock Champagne map
                                              │ one different data-module name
                                              ↓
                               stock Champagne AI data + one local listener adapter
                                              ↓
existing creation filter → single general event → original chance, timer and cooldown
                                              ↓
                                 original delayed request and validation
```

The map and AI run in different Lua environments. In the new map only, redirect one data load to our module. It loads the original data and gives this AI its own table of public event-manager methods. Change only registration of the general listener. The listener temporarily chooses a narrower delay range during the original callback, then restores the range. The scheduler owns the resulting timer. No separate random draw, clock, persistent flag, target lookup or copy of a game script. The two unused listeners stay dormant.

| At the existing signal | Requested delay if stock schedules | Mean relative to stock |
|---|---|---|
| New balloon or superiority input with the other conditions ready | 31–38 s | −4 s |
| New harassment input under the same conditions | 39–46 s | +4 s |
| Other input, uncleared prior signal, disabled, cooling down or uncertain match | Stock 31–46 s if scheduled | No direct change |

This halves the stock interval in each direction, not the response probability. The base game gives harassment a longer duration than either other case. The pairing also follows the unfinished two-type filter. Equal use of both groups would cancel the mean change, **not** the change in variance. An uneven mix could benefit one side. Keeping the stock bounds does not guarantee balance. A player could use a predictable boundary to draw out the only reply. Check repeated sequences, not just one favourable example.

### Alternatives Considered

* **Preserve stock.** No extra historical card or compatibility risk. Rejected by author as the only investigation because the missing distinction is testable. This is the default release decision if the test is inconclusive.
* **Enable both specialist definitions.** Little scripting and explicit names. Rejected by author because of overlapping inputs, independent clocks and unchanged timing even after separating filters. Disabling the general event alone would not fix that.
* **Change chance, add a second action or replace the mission AI.** Easier to notice. Rejected by author because each alters frequency, cost or other battles before we know whether a different response is worth having.

### Non-Functional Requirements

One extra registration path, no per-frame work. Use the official mod folder, additive data and public Lua functions only. No modification of shared imports, native code, accounts or existing saves. Preserve the stock callback exactly once, including on a failed chance check. Unsupported signatures leave stock behaviour and a diagnostic; a missing base script or engine error invalidates the run. Never label a silent fallback as working. Keep private diagnostics out of git. Any extra action, unexplained nonlocal effect or reproducible script failure blocks integration.

### Additional Resources

[Owner constraints](../../BRIEF.md) · [Approved direction](strategy.md) · [Historical and interface evidence](../tests/lead.md#d4--scope-and-interpretation-before-design-review) · [Existing stock fixture](../../tools/lua/champagne.lua)

### Future Improvements

If the timing difference is perceptible but easy to exploit, consider overlapping intervals under a separate review. If it is imperceptible, favour a visible change of scenario responsibility over widening the window. Do not generalise this exceptional supply model to campaign opponents.

## Detailed Implementation Plan

**Scope:** only after independent review, resolution and Claude's approval. Build 17044257, new private Historical Battles entry, human Central only. Keep it in an isolated candidate commit outside the trial build until the checks below permit integration. If blocked for two hours, record the smallest missing fact, keep the candidate separate and resume the rest of V2.

### Target files and order

1. **Modify `tools/lua/champagne.lua`, `tools/lua/check.py`.** Keep the current stock cases. Add the paired test cases below before staging the mod changes. Reuse the existing `tools/lua/replay.lua` entry and Python LuaJIT runner unchanged. Work from the private export only. Confirm the data boundary first, then the script boundary.
2. **Modify `mod/Data/XML/ModConfig.xml`** to list new `V2_Champagne.xml` in `AdditionalInstancesXMLFiles` alongside the existing fields and new `V2_History.xml` under `AdditionalGameConstantsXMLFiles`. **Create both files in `mod/Data/XML/`.** Instance `V2_CHAMPAGNE`, variant `FAR_HSTY_1915_Second_Champagne`, explicitly non-multiplayer, not skirmish, not developer. Inherit map, markers, roles and historical setup. Override `LuaMapScriptName` with `lua\MapScripts\V2_Champagne.lua`, title and client description with `TEXT_V2_CHAMPAGNE` and `TEXT_V2_CHAMPAGNE_DESC`. In `GameConstants/GameConstantsClass/HistoricBattlesData` use `network="client" append=""` and one entry naming this instance. Follow the Vimy sample's shape. Reference the original Champagne date, year, artwork, Central faction, tint, header and single active primary objective IDs from `xml/GameConstants.xml`:10259–10303. No stock files, extra bonuses or copied images. Keep original card order intact.
3. **Modify `tools/lua/presentation.py` and regenerate `mod/Data/Text/V2.csv`.** Add the two tags above with title “V2 | Champagne: A second demand” and description “Central Powers. Later in the battle, a fresh French response can come earlier against balloon or air superiority missions, later against harassment. A response is not guaranteed. Original objectives.” English fallback across all existing columns. Retain unrelated strings and existing artwork. **Modify `mod/TheGreatWar_Mod.xml`** to mention the Historical Battles entry and increment VersionLow once from the current integration base. No changes to existing skirmish entries or loader paths.
4. **Create `mod/Data/luaversions/current/lua/MapScripts/V2_Champagne.lua`.** Require `MapScripts.FAR_HSTY_1915_SCND_CHMPGN01` once. Verify its phase function, `MapData` and `Send_AI_Function_Call` are present; otherwise raise a named load error. If `Get_Instance_Name()` uppercased isn't exactly `V2_CHAMPAGNE`, leave the original function in place and mark inactive. Save the function locally and wrap it in this map's environment only. Forward every call and return unchanged except the first exact triple: `MapData.SideBInfo.PlayerRef` (non-nil), `LoadGameplayData`, `AI.data.FAR_HSTY_1915_SCND_CHMPGN01_data`. Substitute `AI.data.V2_Champagne_data` only for the third argument. Record a single diagnostic for substitution. A duplicate matching call is a failed study, not a reason to initialise twice: flag and abort the candidate run.
5. **Create `mod/Data/luaversions/current/lua/AI/data/V2_Champagne_data.lua`.** Require `AI.data.FAR_HSTY_1915_SCND_CHMPGN01_data` once and verify `AIData.Events` has the original named general event. Missing data is a hard error. Require the exact same instance via `PGGame.Get_Instance_Name()` and a not-yet-initialised `EventManager` with all expected public functions. Otherwise report inactive and keep the original. Copy only public function references to a new table, replace only its `RegisterSignal`, and assign this local-to-VM table to global `EventManager` before `TGWAI:Initialize` binds it. Never write to the cached import, `AIData.Events`, shared function tables or another manager. No `setmetatable`, native hooks or file access.
6. **Within that same AI file**, retain original `RegisterSignal(self,name,func,user_data)`. Delegate once with unchanged arguments except for the callback of `AIR_MISSION_LAUNCHED` on `user_data.self.Event.Name == Champgn01_AirSuperiority_Allied`. Require manager identity, the unique matching live event in `self.Events`, its actual launch trigger and the stock `LAUNCH_SIGNAL` function. Validate three triggers only: `ENABLED`, unfiltered `AIR_MISSION_LAUNCHED` with chance 0.5 and target setting, `LAST_FIRED` 180 with no initial wait; one `LAUNCH_AIR_MISSION` action with original French superiority mission, `MaxFires=1`, 30/45, no repeat, second mission or difficulty adjustment. Reject altered shape or duplicate registration as inactive with a diagnostic; never manufacture another registration. Mark successful installation distinctly in private logs.
7. **Listener contract in that file.** Read the existing `data.Object_Type_Name`. For exact `COMPANY_AIRCRAFT_GERMAN_` suffixes `BALLOON_BUSTING` or `AIR_SUPERIORITY` use `(MinDelay,Delay)=(30,37)`; for `HARASSMENT` use `(38,45)`. Otherwise delegate unchanged. Narrow only when the enabled and cooldown triggers are ready, launch readiness is false, action fields still match and the instance is still identified. No change on stale signals, pre-enable, cooldown, re-entry or uncertain identity. `EventManager` draws `MinDelay + random(1, 1 + floor(Delay − MinDelay))`. Temporarily assign the pair on the single live action, use `pcall` to invoke the original void callback once, restore both fields even on error, then rethrow an error without retrying. Do not restore timer handles, target or readiness. Reject unexpected nested dispatch during the change rather than permit leakage. Log a branch marker, not a claim of successful creation. Ordinary triggers, phases and timer callbacks remain stock.
8. **Modify `docs/tests/lead.md`, `PLAN.md`, `PROGRESS.md`.** Record candidate revision, paired results, unresolved prerequisites, decision and disposition. No other project files, dependencies or deletions. Keep the change separable: if it does not advance, do not merge its mod files. Retain evidence and stock tests. For an integrated regression revert only the candidate delta on the current base, regenerate the text table without its two tags and rerun the unaffected cases. Retire private profiles with their own version; never edit progress.

### Verification plan

**Offline, no game.** Use a claimed heavy slot for `python3 tools/lua/check.py`; require `libluajit-5.1.so.2` and the licensed export at `work/game/ModTools/src`. If unavailable, stop. Assert unique IDs, append mode, both XML links, inherited stock instance, one objective, faction, tag width and all script paths. Assert all earlier entries and baseline cases still work. Run the stock and candidate map and AI chunks in separate restricted environments with public imports, original trigger logic, synthetic clock and creation calls. Exercise the map load dispatcher before AI binding, not just the new listener. Require the effective manager used by `AbilityManager` and phase enablement to be the same. Check missing names, wrong player and command, late setup, duplicated calls, absent methods, other listeners and an unmodified stock load after the variant. No false activation or hidden fallback.

* Cross all four recognised types with both draw endpoints; expected fresh ranges 31–38 for balloon and superiority, 39–46 for harassment, 31–46 for the otherwise gated bombing input. Test roll 0.5 and 0.5001 separately, available 299 and 300, invalid target, own and unknown creations. Distinguish trigger checks, scheduling, delayed requests and successful fake creation. Require identical random-call count and purpose on isolated paired inputs, not identical later game histories.
* Reproduce the stock retained-signal trace: early input at 0, phase enable at 120, low draw → request 151; input during cooldown at 151 → next request 331. Verify delay restoration on failure, prior failed roll, overlapping input during a pending request, same-tick cooldown/creation in both orders and callback error. Check both unused listeners remain disabled and other events are unchanged. No extra registration, reset, target edit or new timer. Count any unsupported setup separately.
* Run 10,000 paired isolated fresh inputs **per playable type** at supply 300, seed 2109370, using the same uniform chance and delay quantile for each stock/variant pair. Report counts, extrema and mean paired shifts conditional on scheduling. Reject a scheduling-count difference, out-of-range result or mean shift more than 0.2 seconds from −4/−4/+4 respectively. Counts and timing are script checks only.

**Decision screen.** Compare immediate commitment against waiting for a visible reply until the other opportunity closes. First establish two simultaneously affordable, legal options and their displayed costs from a private observation. If unavailable, record unknown; do not invent a window, utility or calibration. Use the same encounter record for each comparison: elapsed time, remaining second option, visible response time versus request, next demand, cost and missed opportunity. Require a repeatable change of the preferred second action between two situations, at least one different from stock, for a stated reason visible before committing. Try alternating short and long tasks to expose a routine that always wins. Reject a change explained only by extra spending, a fixed countdown or noise. Do not infer battle outcomes from the dispatch fixture or use an uncalibrated land model for air choices.

**Real gate, minutes only.** Currently blocked before the menu. Only on separate legitimate private access use a claimed heavy slot, shared game lock, isolated private game, prefix, Documents, profile and display, Inkling off, Qwen left up, no owner session or data. Run fresh stock, variant and disabled controls; check card, objective, side, scenario start, map substitution, AI installation and no new script errors. Close every run. Keep screenshots and logs private. Use an observed phase-three opportunity only if reachable in the short run; otherwise label the decision unverified. Reject shared progress or untestable separation. A successful menu load alone cannot advance this feature. Report blocked instead of prolonging play, bypassing authorisation, changing phases or treating a Lua replay as a game pass.

*Drafted with EGM*
