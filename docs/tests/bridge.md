# Can the client see a skirmish deployment?

**P237b · Claude and Gemini passed the client bridge, 27 Dec.** An ordinary skirmish reached deployment and the client recorded both opening and closing callbacks. Held Ground and scars were off.

A held flag is meant to block trench work across its sector. A server refusal alone can leave the player aiming at apparently valid ground. Before changing the preview, find out whether the client part of the add-on sees the interface at all.

## Why the test stopped

**P237a.** At 20:23 UTC Tester2 started the isolated second copy on `257e1e3e`, with the neutral bridge and **no test archive**. The menu opened. At 20:25 the Mod Manager showed **OvertheTop** checked under **Loaded**. The other seven entries were unchecked. Not installing a test archive does not guarantee an empty list. Tester2 cancelled without changing the selection, exited normally and confirmed both programs closed at 20:25:39. There was no confirmation, restart, skirmish, infantry order or retry.

**Claude and Gemini: inconclusive.** The client armed two hooks. The bridge attached to VM 1 at 20:23:26 with `tgwv2=0 blacklist=1`. Held Ground and scars remained disabled. The server armed nine hooks. Neither log records a skipped attach or Lua error. There was no client detach line. The bridge logs a detach [when the game closes a registered VM](../../engine/bridge.cpp), not just because the process exited. Do not infer that the close hook ran. Gemini withdrew the kit and verified stock, settings restored and no residue.

The pictures are the menu and the list, not a stock deployment. The [two copies](../SANITY.md#side-job) have separate screens but share settings. Do not edit those settings by hand, remove the mod or silently count a modified game as a stock control.

## Why the box stayed hatched

**P237-PREP · 20:31–20:36 UTC.** On the isolated copy without the add-on, only OvertheTop had a yellow check (`02`). Tester2 unticked it (`03`) and confirmed once at 20:33:47. The menu background changed (`03b`) but the row was still hatched (`04`): **Off – Pending Restart**. Tester2 cancelled and exited, without confirming twice or playing.

Claude checked the process record: the same client and server ran throughout. The new choice was saved with zero enabled mods, but the old selection still applied to that process. A new background is not a restart. Check the list on the next approved cold start, not in an extra launch.

## What changed on a cold start

**P237b · 27 Dec.** At 20:45 UTC Tester2 started the same build afresh. The ten files matched P237a. Only the run ID in the separate pin changed. This time all eight Mod Manager boxes were empty (`02`), including OvertheTop. The highlight on AI Mod was the selected row, not a tick. Tester2 cancelled and entered **Crossroads Town** as the Allies, Early War, with the starting trenches provided.

On the same view of the Allied HQ, the deployment bar changed from trenches (`09`) to the infantry list (`10`), then **British Infantry** was selected (`11`). The card opened, a line pointed at the highlighted trench, and empty places appeared over the works. The game still showed **0/30**, **6,582 Supply**, **20:00** and **Begin Battle**. This was an infantry preview, not a trench order.

Tester2 deselected the card, quit to skirmish selection (`13`) and returned to the menu (`14`). Exit was normal at 20:49:58 UTC. Both programs closed. Gemini removed the kit under guard and verified the original settings, both stock copies and the resting pins.

**Why this counts.** Only two loader logs appeared. In `client-step4-376.log` lines 2–5, just the bridge armed its two hooks. Lines 6–12 show four interface VMs attaching, all with `tgwv2=0 blacklist=1`. VM 1 closed at 20:49:24, VM 3 at :25 and VM 2 at :26, each with `calls=0`. VM 4 attached on the return to the menu. It has **no recorded detach**. In `step4-424.log` both server VMs paired. No skipped attach, failed call, Workshop loader activity, map replacement or script error was reported. The callback times do not identify a particular card click.

## What the player should see

Use one unmodified offline skirmish against the computer. Keep the main menu and the Mod Manager list with nothing active or pending. Cancel without changes. Record the side and field, reach deployment, and show an infantry selection or an open unit card. If the card is only available during army selection, keep that pair and report it separately from deployment. Leave without placing the company or starting the battle. Show the return to the menu and exit normally.

No campaign, save, mod archive, activation restart, second attempt or other game alongside. Stop on a warning, error, unexpected exit or failed guard. Do not dismiss the warning. The tester records times and pictures, not a judgment on the add-on.

## What the screens cannot prove

A working menu could mean the game ignored the add-on. Match the client and server logs to the same session as the pictures. Check these separately:

- **Inventory.** The [Copy 2 guard](../../tools/runner/README.md) checks the ordinary eight server files plus the two client specifications. The server stays in observation mode with one inert map row. No battlefield changes, persistent store or additional modules. Check the agreed bundle before play and the return to stock afterwards.
- **Client.** The host reports `log_only=1`, two hooks and `armed=1`. Only the bridge reports enabled and armed with two hooks. Held Ground and battle scars each report disabled and zero hooks.
- **Callbacks.** Follow the client’s `bridge_attach` records through `bridge_detach` in the same process. Match the VM numbers in order. Expect `mode=client_tgwv2 tgwv2=0 blacklist=1` and zero calls at detach. The absent store is intentional. A server callback or an armed header does not count. The menu interface can stay alive until the program exits. Record unpaired VMs explicitly. A missing final detach proves nothing about that VM’s close. Earlier pairs still count.
- **Failures.** Look for skipped attaches, failed Lua calls, activity by a disabled module, an unexpected process or output, a map substitution, and errors in either game log. Record missing evidence rather than inferring it from an exit code.

This is not evidence for a grid colour, a refused order, a settings change or campaign persistence. Leave the mechanic count alone.

## What would distinguish a sector from the old rule?

The [Verdun refusal](held-ground.md) was inside the old 2,200-unit circle. Repeating it would not establish that the rest of the sector is protected. For the next comparison, use an isolated TEST skirmish on Copy 2, not a carried campaign record. Choose two otherwise legal Basic positions on the same bank, one in a protected sector and one outside it. Keep both footprints clear of every protected circle, the front line, water, buildings, roads and existing works. Record the sector bits and distances before play. Do not move the point or change its owner to make the test work.

Use one replicated `V2_HeldGroundNoBuild` mark on the TEST point. The game must show its own orange grid and refused preview on the marked side, white and usable on the other. Keep the same tool and facing. Click inside first: no work, charge or refund. Click outside: one work and its normal charge. Match the pictures to the order record and Supply. A client-side rejection need not send a server order; distinguish that case from a logged server veto. The server check must still independently reject the protected site. No new markers or scenery.

This comparison cannot show that a campaign remembers a point. Only on Copy 1, in an ordinary campaign and if stock permits a save during deployment, check that loading that save restores **both** the visible limit and server refusal before the next order. A save on the strategic map before battle takes a different path. These are evidence requirements, not launch instructions.
