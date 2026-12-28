# Legion Sappers Grenade Range Trial (`--TEST sappers`)

**Decision:** Tali, 28 Dec; Late War Skirmish XML-only tech grant approved by lead 28 Dec 08:17 UTC.
Isolated private TEST kit restoring the missing final grenade-range upgrade
(`TranspExplosives_3_Grenade_Range_Bonus_Effect_Generator`, Rifle Grenades, `+450` `MaxRange` on
`Category=Grenade` abilities) on `COMPANY_Infantry_Legion_Elite`. Bavarian Jaegers, Gurkhas, and
Campaign are untouched. Following `P242a` log acceptance, `V2_LegionSappers.xml` alone is included
in `player_front` (never base `ModConfig.xml`, and never TEST-only `V2_TESTSappersTech.xml`).

## Build
On clean reviewed master: `python3 -B -m tools.finish --TEST sappers`.
Five files are sealed:
- manager metadata and tile art (`V2_TEST sappers`)
- `ModConfig.xml` registering only `V2_LegionSappers.xml` and TEST-only `V2_TESTSappersTech.xml`
- `Data/XML/V2_LegionSappers.xml` (the real 1-entry `Modify=""` fix on `COMPANY_Infantry_Legion_Elite`)
- `Data/XML/V2_TESTSappersTech.xml` (TEST-only `AdditionalGameConstantsXMLFiles` generated at build
  time from pinned stock `GameConstants.xml`, keeping Early/Mid War identical to stock and appending
  only `TECH_INFCOM_TranspExplosives_3` to Late War `key=2`; never committed to git or `player_front`)

## Play (Disposable Copy — Skirmish, NO campaign, NO rain, NO real saves)
1. Enable **V2_TEST sappers** alone in Mod Manager and restart once; verify sole Loaded.
2. Start a local Skirmish on stock **`FAR_20x22_MAP_03`** (flat open Hill): **Allies / France**,
   default **Infantry** template (`TEXT_DEFAULT_LOADOUT_ALLIES_1`, which natively includes both
   `CORPS_French_Base` -> `COMPANY_Infantry_French` and `CORPS_North_African_Base` ->
   `COMPANY_Infantry_Legion_Elite`), **Late War**, **Summer (Clear — no rain)**.
3. Reveal a sturdy enemy emplacement (prefer a Concrete MG or Mortar spur so it survives both first
   volleys) continuously using an independent spotter (Allied Observation Balloon raised behind the
   line or forward observer). Place or select an actually drawn reference ring in the same ground
   plane and camera view (e.g., an allied Ammo Dump `2000`-unit dashed aura ring or tank `1200`-unit
   dashed morale ring) to calibrate the radius **along the exact line of advance** (never raw screen
   length irrespective of perspective angle).
4. Order both `COMPANY_Infantry_Legion_Elite` and ordinary `COMPANY_Infantry_French` onto that same
   continuously exposed emplacement over unobstructed flat open ground (no suppression or pathing
   obstacles; stagger slightly if needed so the first volley does not destroy the emplacement before
   the control throws), capturing both when the target is exposed outside grenade range (~2200–2500
   units) and at each company's first anti-structure grenade throw.
5. On a normal run, deactivate **V2_TEST sappers** in Mod Manager, restart once to confirm all mods
   Not Loaded, and exit cleanly (on any STOP/error, never click extra UI — follow guarded shutdown).

## Pass Criteria
- `V2_LegionSappers.xml` and `V2_TESTSappersTech.xml` load with `0` XML or schema errors in
  `Mod_Log_Client0.txt` / `InstanceErrorLog_16000.txt`.
- Evidence shows the same target emplacement continuously exposed before and during both throws,
  surviving through the control company's throw, with neither company delayed by fog, suppression,
  or pathing (no credit if the first volley destroys the target before the control throws or if fog,
  suppression, or pathing delays the nearer company).
- Measured against the actually drawn ground-plane ring in the same view using its radius along the
  line of advance (not raw screen length across perspective, and not trench-infantry reveal):
  - Ordinary `COMPANY_Infantry_French` throws at **`~1350`** (`~1.125×` a `1200` ring / `~0.675×` a
    `2000` ring), proving `TECH_INFCOM_TranspExplosives_3` is active in Late War Skirmish.
  - `COMPANY_Infantry_Legion_Elite` throws at **`~1800`** (`~1.50×` a `1200` ring / `~0.90×` a
    `2000` ring, and **`4:3` (`1.33×`)** the ordinary French throw distance), proving Legion Sappers
    received the `+450` Rifle Grenades upgrade.
- Unupgraded base ranges (`900` vs `1350`) are verified offline in XML only; make no play claim on
  unupgraded values from this run.

## P242a Result (2026-12-28)
- In Copy 2 run `P242a` (exact `7bd1c5ef`, `V2_TEST sappers`, `0` XML/schema errors on load),
  placing `COMPANY_INFANTRY_LEGION_ELITE` alone (`Pop: 1/30`, `75 × UNIT_INF_LEGION_ELITE_00` and
  nothing else spawning) fired `TRANSPEXPLOSIVES_3_GRENADE_RANGE_BONUS_EFFECT has 75 targets` 46 ms
  later (`InstanceLog_16000.txt` `L17755–L18063`, `12:25:00 UTC`), proving the missing Rifle
  Grenades generator now reaches all 75 Legion soldier objects where stock `Company_Objects.xml`
  omits it.
- Throw length itself was not filmed (`P242a` stopped cleanly before throws); the `+450` grenade
  range follows from the unmodified stock effect rule, and `V2_LegionSappers.xml` alone is promoted
  to `player_front` (`V2_TESTSappersTech.xml` stays TEST-only).
