# The Great War V2 0.13 · Relief and two skirmishes

Private candidate for English single-player tests. Choose **one** of the following starts. No multiplayer, existing saves, manual installation or distribution. Exit without saving.

## Campaign · can you spare a reserve?

Start a **new Allied campaign, 1916, Soldier**. In May, attack Thionville from Verdun and play the battle. The optional Relief order changes neither score nor victory conditions. You can keep the reserve for your advance and let the order expire.

1. Put one regular French infantry company in the roofed command trench under the HQ star. Leave the second slot open. Deploy another in the separate trench immediately north. Guard the approaches to A and B if you can.
2. Start with **only the original company inside HQ**. Pause, select that company alone and assign group 1 (default **Ctrl+1**). Check for the red 1. Select the reserve, send it into HQ and resume.
3. Wait for **send 1st out**. Pause. Press **1** to recall the original alone. Check the mark and selection, not the roster order. Send it into the trench the reserve just left. Resume.
4. Leave the replacement alone in HQ and keep both units fit. Five consecutive one-second checks after the original clears the post complete the change of guard. Finish within 90 game seconds. The deadline doesn't restart when the second company arrives.

Watch the **Relief** line: a fight over a point may stop the battle clock while the order continues. Failure or expiry ends the assignment, not the battle. Unavailable means it couldn't start or be tracked. No retry in that battle. No promise for later battles or a reload.

## Skirmish · find the front

Choose by name. Try Central Powers, Early War, Summer, Soldier, Infantry, 20:00. Accept the optional layout once. Locate your own command flag and trenches before deploying. The minimap can be turned halfway around from the preview. Directions below follow the preview.

- **V2 | Bellicourt: Three approaches** — Central east with Village and Crossing, Allies west with Station. Three flags against two including HQs. No playable tunnel. The southern route hasn't been proved passable.
- **V2 | Setup only: Belleau** — Central north, Allies south. Two points plus a command each. Green paint gives no forest cover.

## Internal access only

Lead: `python3 -B -m tools.daily --integrated --install` on clean master under a heavy claim. This checks a new uninitialized private prefix. Do not launch there. Check the exact tag, revision, ZIP digest and all 43 hashes (`INSTALL.md`, `REVISION.txt` and 41 files under `V2/`). No TEST controls or economic changes.

This guide is not launch permission. Only a dispatched P worker after evaluator agreement, evidence preflight and explicit lead release may use `../real-game-run --mod <sealed.zip> 30`. Require **The Great War V2**, General **0.13**, alone Loaded. Follow the assigned activation and guard rules. Stop on a mismatch, unexpected prompt, Steam authentication or script error. Never touch another mod, Steam settings or profile files. Confirm normal exit, removal and restoration separately.
