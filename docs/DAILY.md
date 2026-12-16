# The Great War V2 0.6 · private daily

**Unverified. Internal test only, not the owner trial.** English single-player skirmishes. No campaign changes, bonus objectives, stock-map variants, replacement AI or multiplayer. Do not publish or share. These are original interpretations, not reconstructions of historical missions.

## Private installation and removal

Lead build command (clean checkout with pinned private kits, under a heavy claim): `python3 -B -m tools.daily --install`. Omit `--install` for ZIP only. The flag checks the newly sealed ZIP again and performs the file installation below in a new `work/private/daily-*/` compatibility root. It does not initialize Proton, contact Steam, enable the mod or launch the game. Never reuse a previously populated prefix. Check that Documents still contains the same files after initialization before starting the client.

1. Use only the approved private game copy and a fresh disposable test prefix, Steam offline, via the lead's isolated operator under `editor-lock --game`. Never use the real Steam installation, personal folders, Workshop or saves. Stop on any Steam/auth error or unexpected prompt.
2. Check the ZIP digest against the private build record. Extract to an empty private staging directory, not Mods. Run `sha256sum -c SHA256SUMS` there. Expect `INSTALL.md`, `REVISION.txt` and 31 files under `V2/` in the list. Reject changes or extras.
3. With the game closed, copy only `V2/` to the test user's `Documents/Petroglyph/TheGreatWar/Mods/`. Expect `Mods/V2/TheGreatWar_Mod.xml` beside the JPG and `Data/`. Never overlay a previous V2, install `mod/` or combine the solo kits. Enable only **The Great War V2 0.6** (Belleau and Bellicourt on one tile). Follow reload prompts. Stop on script errors, missing cards or wrong previews.
4. Disable V2, close the game and remove only that disposable copy. If the manager fails, close first. Recheck the unmodified baseline; never force a saved game to load.

## What to observe, not assume

Select by name, not flag. Keep runs short. Record actual timer, side, supply, optional placements, AI movement, reserve arrivals and the point count before and after capture. Compare opposite seats at the same settings. Keep frames and logs private. A request is not a placement. The clock reaching zero does not prove a win.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover. Check whether arrivals leave the southern reserve band and can skirt the corners.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. Check the crossing, eastern recess and reinforcement exits. No playable tunnel or guaranteed cover from paint.
