# Can the client see a skirmish deployment?

**P237a · agreed test, no result yet.** A held flag is meant to block trench work across its sector. A server refusal alone can leave the player aiming at apparently valid ground. Before changing the preview, find out whether the client part of the add-on sees the interface at all.

## What the player should see

Use one unmodified offline skirmish against the computer. Keep the main menu and the Mod Manager list with nothing active or pending. Cancel without changes. Record the side and field, reach deployment, and show an infantry selection or an open unit card. If the card is only available during army selection, keep that pair and report it separately from deployment. Leave without placing the company or starting the battle. Show the return to the menu and exit normally.

No campaign, save, mod archive, activation restart, second attempt or other game alongside. Stop on a warning, error, unexpected exit or failed guard. Do not dismiss the warning. The tester records times and pictures, not a judgment on the add-on.

## What the screens cannot prove

A working menu could mean the game ignored the add-on. Match the client and server logs to the same session as the pictures. Check these separately:

- **Inventory.** The [Copy 2 guard](../../tools/runner/README.md) checks the ordinary eight server files plus the two client specifications. The server stays in observation mode with one inert map row. No battlefield changes, persistent store or additional modules. Check the agreed bundle before play and the return to stock afterwards.
- **Client.** The host reports `log_only=1`, two hooks and `armed=1`. Only the bridge reports enabled and armed with two hooks. Held Ground and battle scars each report disabled and zero hooks.
- **Callbacks.** Follow the client’s `bridge_attach` records through `bridge_detach` in the same process. Match the VM numbers in order. Expect `mode=client_tgwv2 tgwv2=0 blacklist=1` and zero calls at detach. The absent store is intentional. A server callback or an armed header does not count.
- **Failures.** Look for skipped attaches, failed Lua calls, activity by a disabled module, an unexpected process or output, a map substitution, and errors in either game log. Record missing evidence rather than inferring it from an exit code.

This is not evidence for a grid colour, a refused order, a settings change or campaign persistence. Leave the mechanic count alone.
