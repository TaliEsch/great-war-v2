# The Great War V2 0.12 · Relief in place

**Private campaign prototype.** English, single player. Not the skirmish trial. No strategic reward, score bonus or change to victory conditions. The only assignment is a change of guard at the Allied command trench. Only the designated P worker may launch it. No multiplayer, existing saves, manual installation or distribution.

## The order

Fresh Allied campaign, 1916, Soldier. In May, attack Thionville from Verdun and choose to play the battle. The assignment is optional: you can keep a reserve for the attack instead. The normal objectives and battle clock still count. This order is for the opening attack only. A later return, a different front or a reloaded battle is outside this test.

1. Find the Allied command trench under the HQ star. Deploy **one** regular French infantry company in it and keep another just outside. Start the battle with only the first company inside. The order refers to that company as **1st** even if you bought another unit earlier. It may not be the first card in the roster.
2. On the relief countdown, send the second into the same trench. Wait until both are in and the assignment tells you to send the first out. Do not empty the post. The deadline does **not** restart on arrival.
3. Move the original company clear. Keep the replacement alone inside and both companies fit for duty for five one-second observations. If a check finds the original back inside during the hold, the order fails. Breaking, surrendering or withdrawing troops cannot complete it either. Finish by the 90th game second. The assignment reports its own result, not the outcome of the battle. Missing or unreadable reports are not success.

## Reading the order

Read the seconds on the **Relief** line. Identify the garrison before sending in the reserve. All the regular infantry cards can show the same strength. A [unit banner can cover part of the line](tests/E36.md), and a red mark beside the opening instruction is not a failed assignment.

The default tactical binding for **assign group 1** is Ctrl+1. Plain 1 recalls it. Shift+1 adds to the current selection instead, so you could pull **both** companies out. These are defaults (`InputTranslatorConfigurations.xml`, build 17044257), not proof of selection. Look for a visible group number on just the original and a single selected company before sending it out.

Even a fight over a **different control point** can stop the battle clock while the order counts down. Don’t wait for 23:30 on the battle clock.

- **bring 2nd to HQ** — leave the original company in place. An order marker is not an arrival.
- **send 1st out** — both companies have been counted together. Select the original company, not the new arrival. Do not rely on the order of the two cards: [the highlight changed sides](tests/E36.md) without another click. The trench the reserve just left is one possible destination.
- **hold 1/5** through **hold 4/5** — keep the replacement inside and the original clear. Don't swap them back. The fifth successful check shows **Relief complete**, not a separate 5/5 message. The original company only needs to clear HQ and stay fit. It can still be moving when the order completes. A first check with only three seconds left is too late.

`Relief failed` means a check failed or the deadline expired. Leaving both companies inside for the whole countdown is not a handover. `Relief unavailable` means the assignment could not start or be tracked. There is no retry in the same battle. Neither message means you lost the battle.

## Basis and limits

The two places under the HQ flag are real constraints in this campaign battle. [E21](tests/E21.md) saw both slots filled. [E22](tests/E22.md) saw both companies leave and the HQ contested. The order asks a different question: can one company leave **without giving up the post**? The [rule](../mod/Data/luaversions/current/lua/V2/Mechanics/relief.lua) checks once a second. It cannot see a gap between checks. Ninety seconds and five checks are game rules, not historical timings. This is not a reconstruction of a particular relief or of the [siege at Vaux](research/forts.md).

## Guarded test only

Lead command on clean master under a heavy claim: `python3 -B -m tools.daily --relief`. `--install` additionally checks a new uninitialized scratch prefix only. Do not launch there. Check the tagged revision, archive digest and SHA256SUMS in private scratch space. Expect 13 members under V2: nine Lua files, two XML registrations, manager metadata and the tile. No replacement maps, economy, date, active observer, TEST tools or skirmish cards.

Require an agreed contract, evidence preflight and explicit lead release before the P worker uses `../real-game-run --mod <sealed.zip> [minutes]`. Require General **The Great War V2 0.12** alone Loaded, with the Relief in place tile. Follow all runner and stop rules. For the [guarded opening](../workers/P50-contract.md), require retained activation: first client already alone Loaded. Do not change activation or restart. Stop for unfamiliar prompts, Steam authentication, mismatched content or script errors. Never adjust other mods. Exit normally without saving and confirm cleanup.
