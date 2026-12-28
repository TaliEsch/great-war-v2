# Trench Shock Raider Melee Trial (`--TEST trench-shock`)

**Decision:** Tali, 28 Dec. Isolated private TEST kit setting `TrenchMoraleDamagePerSecond` from `0`
to `1` (`network="server"`) on `COMPANY_Infantry_British_Raider` alone while leaving
`TrenchDamagePerSecond` untouched at stock `8` (no extra kills). Gurkhas (`COMPANY_Infantry_Indian_Raider`),
Bavarian Jaegers, and all other companies remain untouched for clean A/B comparison before any
broader raider rollout. Not included in `player_front` or base `ModConfig.xml`.

## Build
On clean reviewed master: `python3 -B -m tools.finish --TEST trench-shock`.
Only four files are sealed: manager metadata, tile art, `ModConfig.xml` registering
`V2_TrenchShock.xml` alone, and `Data/XML/V2_TrenchShock.xml`.

## Play (Disposable Copy — Skirmish, NO real saves)
1. Enable **V2_TEST trench-shock** alone in Mod Manager and restart once; verify sole Loaded.
2. Run a local Skirmish A/B duel: send one `COMPANY_Infantry_British_Raider` into a trench held by
   a single enemy infantry company (e.g., German regular or Grenadier, stock morale DPS `0`) with no
   artillery or flanking fire; record both companies' health and morale bars at equal elapsed times.
3. Repeat with a stock control raider/grenadier matchup (sides reversed) so only the British Raider
   carries the `1` morale-shock rate.
4. On a normal run, deactivate **V2_TEST trench-shock** in Mod Manager, restart once to confirm all
   mods Not Loaded, and exit cleanly (on any STOP/error, never click extra UI — follow guarded
   shutdown).

## Pass Criteria
- `V2_TrenchShock.xml` loads cleanly with `0` XML or schema errors in `Mod_Log_Client0.txt` /
  `InstanceErrorLog_16000.txt`.
- The defender fighting `COMPANY_Infantry_British_Raider` loses morale noticeably faster at equal
  elapsed time and casualty count than in the stock control duel, **without** routing instantaneously
  and **without** taking extra physical kills (`TrenchDamagePerSecond` stays `8`).
- Reject (do not promote) if the rate is silently ignored or causes instant rout.
