# The Great War V2 · Bellicourt · private field check 0.4

**Not game-verified. No installation or launch until separately cleared.** This is an internal, single-player Skirmish check for the new editor field. Never use a personal Steam client, Documents folder, saves, Workshop or desktop. A separate prefix alone does not isolate Cloud. No account changes, upload or redistribution.

## One field, three approaches

Look for **V2 | Bellicourt: Three approaches**. This is a new landscape inspired by 29 September 1918, not a restored historical mission. A higher road goes through the village, the northern approach reaches the station, and in the south a narrow road crosses the open canal cut. The tunnel below the village isn't playable. Keep a reserve for a different approach if the crossing stalls.

* The **Allies** start in the west with the station. Count **2 of 5** including headquarters.
* The **Central Powers** start in the east with the village and southern crossing. Count **3 of 5** including headquarters.
* The suggested layout offers three pairs of basic trenches, one per approach. Decline to place your own. Normal skirmish scoring applies. No bonus duties, historical script, AI replacement, campaign changes or stock-map studies. English only. Sparse first-pass terrain: painted buildings and trees do **not** promise cover.

## Authorized disposable test only

1. Establish the unmodified game baseline on a separately authorized, isolated test system, then close the game. Confirm no path, identity or sync service can access personal data. Stop if unsure.
2. Check the archive SHA-256 against the build record. Extract into an empty private staging folder, not Mods. From there `sha256sum -c SHA256SUMS` should verify this guide, `REVISION.txt` and 18 files under `V2/`. Reject extras, changes or missing files.
3. Copy **only** the entire `V2/` folder into the disposable test user's `Documents/Petroglyph/TheGreatWar/Mods/`. The mod descriptor must be `Mods/V2/TheGreatWar_Mod.xml`, beside the JPG and `Data/`. Do not merge, nest, install the source `mod/` or use with another V2. In the isolated Mod Manager enable only **The Great War V2 0.4**, tile **Bellicourt / 6 pieces / Single field**. Follow reload prompts. No multiplayer, saved games or other mods.
4. Check for **one** added Skirmish card, its text and preview. Select by name, not flag position. Run short separate checks from each side against the AI, same settings. Record the side, available supply, actual placement and cost, both commands, point count, timer and reinforcement exits. Confirm the crossing is usable but the cut on either side is not. Check that capturing a point changes the count and that ordinary deployment remains available after a loss. Stop at an unexpected prompt, script error, wrong field or missing control. No prolonged play required; record anything not reached as unverified.
5. To remove, disable V2 in the disposable Mod Manager, close the game and move **only** that test `V2/` folder out of Mods. If the manager cannot open, close first and remove that same test copy. Recheck the unmodified baseline. Never resolve a save mismatch by forcing a load.

## What to report

Keep the revision and isolated logs private (`Log/Mod_Log_0.txt`, `Log/Mod_Log_Client0.txt` if present). The editor reopened the ground and a Lua harness exercised the two seats, not actual game placement, timing, balance or AI movement. Watch the eastern command recess, lateral starts, southern joins and the stock AI's minimum supply adjustment. Six requests need not mean six purchases. A surrender transfer may depend on capture notifications; a stock score gap rounded down to 41% can leave the clock at zero without a scripted result. Record what appears, not an assumed win. No game clearance, balance sign-off or compatibility guarantee accompanies this build.
