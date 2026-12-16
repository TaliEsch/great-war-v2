# The Great War V2 · private integration check 0.5

**Offline build, not game-verified.** One mod, three single-player Skirmish cards. This combines the original Bellicourt field trial with the two stock-map assignments. It is not a replacement for either initial test. No installation or launch without separate clearance. No personal profiles, Steam client, desktop, saves, Workshop, uploads or sharing. A separate Proton prefix alone does not isolate Cloud.

## What to look for

* **V2 | Bellicourt: Three approaches** — new editor field. Allies hold the station in the west; Central Powers hold the village and the southern road across the canal cut. Count **2:3** including HQs. Try the three approaches, check actual reserve exits and compare declining the six-piece layout with accepting it. Painted trees and buildings need not provide cover. Normal skirmish HUD, **no bonus assignment**.
* **V2 | Belleau Wood: A foothold** — stock French Woods. Take one opposing starting point and hold that same point for **60 uninterrupted game seconds**. Losing it resets that point's timer. The row shows the longest current hold; completion stays recorded.
* **V2 | Cambrai: A line in the balance** — stock French Farms. At **180 game seconds** hold at least one original home point and at least your starting number of eligible points. You can recover your original line or compensate for a loss by taking a point. This is one inspection, not a continuous hold.

On the two stock maps, read the upper-left assignment and clock instead of the centre timer. HQs and initially neutral points are excluded. The assignment clock can advance during a pause in the contested battle countdown. No rewards or changes to victory, AI or supply rules. These are interpretations, not restored Historical Battles. No custom Belleau or Bourlon terrain, campaign or multiplayer here.

## Disposable trial only, after both earlier checks

1. Confirm a separately authorised, isolated test environment with no personal data or sync access. Verify stock behaviour and the two earlier private trials separately, then disable and remove the test copies with the game closed. Stop on any uncertainty.
2. Check the archive SHA-256 against the private build record. Extract outside Mods into an empty private folder. Run `sha256sum -c SHA256SUMS` there. Expect this guide, `REVISION.txt` and **21 files** under `V2/`. Reject changes, extras or omissions.
3. Copy only `V2/` to the disposable test user's `Documents/Petroglyph/TheGreatWar/Mods/`. Look for `Mods/V2/TheGreatWar_Mod.xml` beside the JPG and `Data/`. Never merge, nest or use a second V2 folder. Enable only **The Great War V2 0.5** in Mod Manager. The tile shows Bellicourt, 6 pieces and both other studies. Follow reload prompts; find all three added entries by name, not flag position.
4. In short fresh skirmishes against the AI, check each seat at matching settings. After an assignment, return to the menu and select Bellicourt, then try the other assignment. Confirm the preview, start, timer, HUD and layout belong to the selected card on each change. Check again in reverse order. Stop for a missing entry, incorrect count, reused assignment, unexpected prompt, broken controls or script errors. Do not extend a trial just to see an outcome.
5. To remove, disable V2, close the game and move only the disposable `V2/` folder out of Mods. If the manager won't open, close first and remove that same test copy. Recheck stock behaviour and absence of all three entries. Never force a save to load.

## Limits

English only. Discovery, placement, joins, supply, reserve movement, timing and balance are unverified in game. The stock AI may receive extra supply on short layouts. Check the eastern command recess and southern crossing. A surrender can depend on capture notifications. A stock score gap rounded down to 41% may leave 00:00 without a scripted result. “Bonus unavailable” signals an unsupported opening, not a loss. Record the revision, card order, seat, phase and observations, including anything not reached. Keep isolated `Log/Mod_Log_0.txt` and `Log/Mod_Log_Client0.txt` evidence private.
