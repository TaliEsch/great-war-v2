# Private campaign adapters

## Interface
- These scripts bind player observations to the reviewed engine bridge.
- `V2_Return.lua` wraps the German 1916 campaign. Load the stock script first.
- Run stock Main before arming one named callback for the next frame.
- Check the instance, load status and registration before taking the ticket.
- Use `V2.Settlement` for mailbox transfer and the saved record.

- `V2_FirstField.lua` loads the stock map. Read both armies after ten timer callbacks. Each refusal identifies the phase. Omit unreadable works symmetrically, never a command. Count gun companies outside the line.
- Select the packaged north and south templates for Ornes and Bezonvaux. Other names call the original lookup.
- Stock still selects the side, orders the AI and decides whether to pre-place.
- Read both sides again at Begin and before caching. No sale, placement or terrain edits.

- The private `V2_Return.xml` changes only the German campaign MapScript. No change to ordinary registration.

## Invariants
- Neither the ordinary source payload nor an ordinary ZIP may name the bridge.
- Each script gets its own sandbox contract. No generic engine alias or fallback.
- `game_data.check_adapters` checks imports and reads at the final MapScripts paths.
- Missing or out-of-order steps skip the observation, not the stock callback.
- Do not hold engine bindings or function closures in the campaign save.

## Side effects
- Only a separately sealed private build may register these entries.
- The campaign callback consumes its own receipt and mailbox keys once.
- A rejected load must not stage an earlier field. No orders or star edits.
- Offline replays cannot prove save compatibility, field identity or a hold.
