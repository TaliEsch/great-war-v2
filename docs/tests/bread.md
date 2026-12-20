# Bread for Amiens · can the player decide which reserve to spend?

**Private General V2_TEST bread.** The story is fictional. The player must feed Amiens without losing both the money to hire transport and the supplies to fight. On two separate new Allied Trainee starts in May 1916, check the same mandatory choice and the opposite outcomes. No purchase, target order or End Turn. Use the [matched agreement](../../workers/P113-contract.md), not a saved position.

## What should happen

1. Read the ordinary campaign bulletin and research grant. At the choice, the player must have seen 6,000 Gold, 2,000 national Supply and 1→2 research points. Check Will 580:580 and the ordinary primary and secondary missions. Record their names. The stock draw can differ.
2. Wait for **Bread for Amiens**. Both alternatives and both prices must be legible before any commitment. Hire local carts: **Pay 400 Gold**. Open army stores: **Send 200 Supply**. No blank button, untranslated ID or contradictory result. There is no cost to opening the card.
3. Hire carts in P113. Look for the flour delivery, then **5,600 Gold and 2,000 Supply**. Send army stores in P114. Look for loaves at the station, then **6,000 Gold and 1,800 Supply**. Require one matching result and one settlement, same Will, 2 RP and unchanged missions. No second bill.

## What can settle a choice

Build 17044257 `Instances.xml:8827–8848` and `FAR_STRATEGIC_EVENTS_FACTION_01.lua:298–339,397–409,521–621`: keep the stock instance and call stock Main first. [E102](E102.md) saw the two opening reports and two complete writes. Only the ordered popup and close notifications for the intro and grant can arm the single two-second timer. Require an unchanged human Allied opening when it fires. Missing, reordered or extra reports get no fallback. No replay on load. Two seconds separates the request from the stock grant; it does not prove the save completed. Check actual save receipts.

`ServerCinematic.lua:230–272,450–504` supplies event names; `ServerTGWUtils.lua:172–178` reports a start, not the chosen branch. `Events_Hard_Choice.xml:37–116` supplies the stock pattern. One [native event](../../mod/Data/XML/V2_Bread.xml), no unread queue, no Lua bill. Record `V2 bread` diagnostics if present. Silence is not evidence of a specific callback failure. Match visible choices to server and client evidence, not an assumed button index. No balance, parity, other start, save/reload or full crisis-system claim.
