# The Great War V2

> **Pre-release — Not Released Yet (v0.32 in development)**
>
> This repository is an active work in progress. There is **no public release, Steam Workshop listing, or finished player download yet**. Features, installer steps, and saved-game compatibility can change before launch.

**The Great War V2** is an open-source single-player overhaul for *The Great War: Western Front* focused on campaign continuity, historical terrain, and a stronger, fairer Enemy Commander.

---

## What Is Included Today (v0.32)

- **Deep Front (105 regions, 261 fixed battlefields):** Campaign battles advance across linked historical Western Front fields (derived from IGN, OpenStreetMap, Digitaal Vlaanderen / NGI / KBR, Copernicus DEM, LGL-BW, Geobasis NRW, and LVermGeoRP surveys). Trenches carry between connected battles and can be kept or turned during deployment. *(Requires the native add-on for deeper-field loading and persistence.)*
- **Held Ground:** Flags captured during a fight remain yours on repeat battles in that region, with a 4-infantry-company deployment limit and no trench editing inside the held flag's protected area.
- **Enemy Commander AI (Tactical & Strategic):** Replaces the stock AI entry points with an additive tactical and strategic commander (scouting, fire support, combined-arms assaults, defensive siting, dynamic force limits, regional building, and valid campaign research lists). Difficulty presets control bonuses rather than how well the AI plays.
- **Campaign Orders & Rules:**
  - **1916 and 1914 campaigns** (Allied and Central Powers seats; **start a new campaign**).
  - **Star Recovery Forecast:** Region panels display the battlefield name and earliest month a lost star can return (localised in the game's 9 languages).
  - **Bread for Amiens** (Allied 1916 dilemma), **Relief in Place** (optional opening battle assignment at Thionville), **Scouting / Agent Housing**, **Rain** (blocks new Airfield I placement in rain), **Volunteers**, and **Field Trials**.
  - **Tactical & Unit Fixes:** Bomber anti-structure scatter balance, Legion Sappers grenade-range parity, tank/turret armour-support and unit-omission fixes, and winter fog / painted-cover ground rules.
- **In-Game Mod Settings (`Options → MODS`):**
  - **AI Cheats:** Independently adjust AI Gold income, Supply, unit health, unit damage, fog vision, free tech grants, build limits, and reinforcement speed (defaulting to stock difficulty presets or Off).
  - **Colour Look & Battlefield Remains** *(requires the native add-on)*: Switch between **Neutral daylight** and **Warm** lighting looks (both with enhanced anisotropic filtering, ambient occlusion, and shadows), and toggle keeping bodies, shell holes, and tank wrecks until the battle ends.
- **Optional Presentation Media:** Archival WWI photographs (Public Domain and CC BY-SA 3.0 DE) for loading screens and Turn-1 briefings, plus CC BY 4.0 orchestral music. No AI-made media.
- **Two Custom Single-Player Skirmishes:** **Bellicourt** (three approaches) and **Belleau** *(open-ground setup layout; forest cover is not yet implemented)*.

---

## Current Limitations

- **Not yet released:** No public Steam Workshop page or release archive is published yet. The native add-on installer and release activation mode are still being finalised.
- **Single-player only:** No multiplayer support.
- **New campaigns only:** Do not continue an unmodded or older-version save after updating V2; leave the game's mod-mismatch override checkbox off.
- **English UI:** Most menus, settings, tooltips, and campaign notices are currently in English (only the campaign region star-recovery labels are translated into all 9 game languages so far).

---

## Installation & Removal

See **[INSTALL.md](INSTALL.md)** for full pre-release installation notes, Linux / Steam Deck Proton setup, game-update behaviour, and complete removal instructions.

---

## Mod Compatibility & Conflicts

### Hard Conflicts (Do Not Combine)

Great War V2 cannot be combined with mods that own the same files or hooks:

- **Other `version.dll` proxies or injectors** in the game folder (such as ReShade installed as `version.dll`, Special K, or another DLL loader). `TGWV2-Setup` refuses to overwrite a foreign `version.dll`.
- **UI framework mods** that replace `SetupEmptyUI.lua`.
- **AI overhaul mods** that replace `AIDefaultPersonalities.xml`.
- **Campaign script overhauls** that replace the strategic victory scripts (`LuaVictoryConditionsScriptName`) or stock campaign battlefield scripts (`LuaMapScriptName`).

### Load-Order Sensitive (Soft Conflicts)

Some V2 XML files use `overwrite=""` lists, so placing V2 after another mod touching the same list will replace that earlier mod's entries:

- **Music mods** (`V2_Music.xml`, when presentation media are bundled).
- **Loading-screen hint mods** (`V2_LoadingScreens.xml`, when presentation media are bundled).
- **Unit firing-arc, corps-spawn, or ground-effect mods** (`V2_TankArmorSupport.xml`, `V2_UnitOmissions.xml`, `V2_Railheads.xml`, `V2_GroundEffects.xml`).

### Over the Top (Steam Workshop 2993435986)

Great War V2 includes positive-only runtime detection for Over the Top unit traits and uses additive `<SFXMap append="">` audio entries where supported. However, full co-load compatibility across both load orders has **not yet been verified in-game**; treat co-loading as experimental until live testing is complete.

---

## Licences & Credits

- **Source code & original data:** [Mozilla Public License 2.0](LICENSE) (MPL-2.0). See [NOTICE.md](NOTICE.md) for scope (*The Great War: Western Front* and all base-game files belong to their respective owners and are not distributed here).
- **Photos, music, map data, and shaders:** Full attributions and licences are listed in **[CREDITS.md](CREDITS.md)** and **[engine/graphics/THIRD_PARTY_NOTICES.md](engine/graphics/THIRD_PARTY_NOTICES.md)**. Every player mod archive ships with copies of `LICENSE`, `NOTICE.md`, `CREDITS.md`, and `THIRD_PARTY_NOTICES.md`.
