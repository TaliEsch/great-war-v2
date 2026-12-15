# The Great War V2 · private preview 0.3

**Offline prototype. Not cleared for installation or play.** Neither entry has reached a game menu in an isolated test. Steam Cloud isolation is unresolved. Do not launch it against a personal account, disable Cloud, change a profile or use a real save to try it. The procedure below is for a later, separately authorised disposable single-player test only. Nothing to publish or subscribe to.

## What's in this build

One local mod, two optional **Skirmish** assignments. They use the game's own late-war landscapes, not new maps or restored Historical Battles. Use a fresh match with the AI. Both seats are intended to work. Select late-war forces where offered; the descriptions suggest a date, not a forced roster.

* **V2 | Belleau Wood: A foothold** — French Woods, June 1918 theme. Try the Allies. Take a point the opponent started with and keep that same point for **60 uninterrupted game seconds**. The bonus row shows your longest current hold. Losing one point resets only its own count. Once complete, the bonus stays complete.
* **V2 | Cambrai: A line in the balance** — French Farms, November 1917 theme. Try the Central Powers. At **180 game seconds after battle starts**, hold at least one original home point and at least as many eligible points as you started with. With two home points, recovering both or keeping one and taking an opposing point works. Two opposing points alone do not. The row gives time left, home count and total. This is one inspection, not a continuous hold.

HQs and points neutral at battle start don't count. The bonus uses its **own** game timer. It may advance while a contested point stops the normal battle countdown. Follow the bonus row, not wall time. Ending early can leave the assignment incomplete or unassessed. There is no reward or change to normal victory, supply or AI rules. A bonus is **not** a win.

## Local layout and activation (after clearance only)

1. Start from an authorised, disposable test environment with an independent profile, Documents folder, game copy and storage. A copied game folder or a new Proton prefix alone does **not** isolate Documents, Steam identity, Cloud or Workshop. Stop if any identity or path may lead back to personal data. Establish an unmodified baseline, then close the game.
2. Extract the private archive into an empty staging directory, **not** the game, Workshop or Mods folder. Check its SHA-256 against the build record. From the extracted directory, `sha256sum -c SHA256SUMS` verifies the guide, revision and eight mod files. Reject any missing, changed or extra files. In a source checkout `mod/` is the corresponding payload.
3. With the test game closed, copy only `V2/` (or the contents of `mod/` into a new `V2/`) under the **test user's Windows Documents** folder. Keep spelling and case. The result should be:

   ```text
   Documents/Petroglyph/TheGreatWar/Mods/V2/
       TheGreatWar_Mod.xml
       TheGreatWar_Mod.jpg
       Data/
           XML/ModConfig.xml
           XML/V2_Fields.xml
           Text/V2.csv
           luaversions/current/lua/MapScripts/
               V2_Field.lua
               V2_BELLEAU.lua
               V2_CAMBRAI.lua
   ```

   No `V2/mod/`, `V2/V2/`, archive or guide inside the mod. Do not merge with an older copy. Duplicate name/version pairs can hide one another. Use one local copy and no other active mods.
4. In the isolated test game's **Mod Manager**, look for **The Great War V2**, version 0.3. Enable only this mod and follow any reload prompt. Look for both `V2 |` entries under single-player Skirmish, not Campaign or Historical Battles. The ordinary fields should remain. Select by name, not flag position: Cambrai shares a marker location with stock maps. Check the assignment, standard control count (including HQ) and clock in the upper left. The normal centre clock is hidden. The group can flash with the battle clock; read the bonus text, not the colour. Stop at a missing entry, missing text, broken controls, wrong field or script error. Don't use multiplayer or load a save.

## Known issues and rollback

* Discovery, field selection, HUD fit, timer behaviour at exact ties, actual starts, AI pressure and balance remain unverified in game. English only, including fallback columns. No saved-game, campaign, multiplayer or other-mod compatibility claim.
* A stock end-of-battle script can reach 00:00 without sending a result when the tracked score difference is 41% after rounding down (for example, 241 vs 159). V2 preserves this behaviour. Whether the game closes the match another way is unknown. If the clock stops without a result, record both scores if visible and end the isolated test; don’t assume a win or a draw.
* “Bonus unavailable” means the starting ownership or teams did not meet the rule. Cambrai requires at least two home and one opposing point. Do not treat this as a loss or continue the test as if the bonus were working.
* For a failure, note the build revision, entry, seat, phase, text and time. Check only the isolated copy's `Log/Mod_Log_0.txt` and `Log/Mod_Log_Client0.txt` if present. Keep evidence private. No Bellicourt, Douaumont, Champagne changes or editor outputs belong in this package.
* Disable The Great War V2 in the test Mod Manager, close the game and move **only the test `V2/` folder** out of Mods. If the manager cannot open, close the game first and remove that same disposable copy. Recheck the clean baseline and absence of both entries before reusing the test environment. Never override a save/mod mismatch.

Layout references: [official mod structure](https://modding.playthegreatwar.com/mod-structure), [XML registration](https://modding.playthegreatwar.com/xml/modifying-existing-xml), [editor manual](https://hosting.zaonce.net/thegreatwar/modding/TGW-MAP_Editor.pdf) (“MyNewMap”). These document the intended route, not a verified installation.
