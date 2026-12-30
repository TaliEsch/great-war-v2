# Which battlefield lies ahead of Verdun? · P264, 29–30 December

Can the player tell which ground an army would fight on **before** ordering an attack? The [defence of Signal](signal.md) showed a name at deployment. By then it was too late to choose another destination.

## Two starts, one campaign

The lead put the tester’s name one word late in the P264a start order. The launcher rejected it before the game opened. Tester1 stopped, the seat drained and Gemini restored the original files. Replaying that order offline reproduced the refusal. Moving the tester’s name into fourth place fixed it. The same check still rejected a duplicate order and honoured a later stop.

P264b used a fresh order, the same Tester1 and the same `f2332cf4` package. Only V2 was loaded (original 07). The player chose the Allies, May 1916 and Elite, without customising the difficulty (19–22). Numbers refer to the private P264b originals.

## Before the first order

**May, 30–39.** New Research Grants raised the research balance from one to two. Hiring carts for Amiens cost 400 Gold, leaving 5,600. Neither event touched the 2,000 national Supply. That is the balance to compare before and after the two selections, not a deployment allowance.

**The alternatives.** At full strength [Longwy](../FRONT.md) puts the French below the brook at Beuveille. A loss there moves the fighting to La Caure. At three stars [Metz](vionville.md) leads into the valley at Vionville. The relevant stars belong to the destination, not to Verdun.

**Longwy, 40–42.** Tester1 selected the German region with the primary button. The two-star panel read **Beuveille** between the stars and morale. Supply stayed at 2,000. Moving the pointer over Metz did not change the selection. Picture 42 still showed Longwy, as it should.

**Metz, 43–45.** Selecting Metz replaced Longwy and cleared Beuveille, but **Vionville never appeared**. There was a clipped date beside the three filled stars, just before the morale penalty. Both Metz and friendly Verdun were at **3/4**. The bottoms of the letters in `Jun 1916?` were missing on both panels, beside negative morale at Metz and positive morale at Verdun. The server’s region 19 record confirms the stars in 45, correcting the initial 2/3 reading. The balance was still 2,000. The player preferred Longwy on the information available: it was the only destination that named the ground.

These are separate defects. In `f2332cf4` a fresh recovery forecast wins the entire label, even when the field reply arrives. A taller label alone cannot reveal Vionville. Conversely, seeing part of a month on the screen does not prove which month a star would actually return.

## A separate attack decision

**Checkpoint, 46–53.** The manual save appeared above the earlier autosave. Separately, the runner confirmed registration of `P264-PREVIEW` against this package after the session (line 2282).

**Verdun to Metz, 57–64.** The resumed map still showed 2,000 national Supply. The player ordered an attack from Verdun. The panel quoted 100 for the attack, 900 from the corps and up to 600 more for the battle. At deployment the two counters showed 1,125 and 375, together 1,500. That is a tactical allowance, not evidence that the campaign deducted exactly 100.

The heading now read **Attacking Metz: Vionville**. The player finally saw the name, but only after committing. The battle loaded the Flavigny approach at three stars, depth two. No firing trench was bought and the player did not begin the battle. Pictures 65–73 show the return and exit.

## What counted

**Gemini’s independent decision:** the comparison failed. A correct name at Longwy and a correct heading after committing to Metz cannot stand in for two names before the choice. The separate checkpoint, order and arrival at Flavigny passed. Neither a paid trench nor recovery in June was tested.

**Run record.** One client started. The original loader records for server 420 and client 372 each show one attachment to `f2332cf4`, build 17044257. Both matched the package and armed. The server reported 172 entries and nine hooks, the client four hooks. The older checker still returned 1: it rejected the 16-line client record as malformed and expected six server hooks. Gemini kept both failures and read the originals separately. The session ended with status zero, no Lua errors and no programs left. Both copies returned to stock.
