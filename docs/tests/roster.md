# C2 · which trenches share each end?

[P108q](line.md) found an extra connection beyond the eastern Basic. The [first report](carry.md) records only firing trenches. Before rebuilding a whole strip, can the campaign keep **both ends of every communication trench as well**? A lost link to the old command or across the southern cut would change a player's route. Never silently cap a severed branch.

## One guarded field, no rebuild

`python3 -B -m tools.finish --TEST c2` seals General `V2_TEST c2` (TRENCH / LINKS). Gemini only, Step 4 with `Get_Trench_Links`, ordinary **Thionville Depth 0** passthrough (internal leaf 1). Same fresh May Allied 1916, Verdun 3/4 → Thionville 4/4, Trainee, Engage and single regular French Infantry as [C2](carry.md). Confirm `DF A R32 N0 Age17`. No dig or combat orders. Begin, accept the German surrender offer, check debrief, stars and return. Require a native push to 3/4, no flip, unchanged Verdun. No second battle, manual save or restart. Clean exit and restoration. No health write, order, turn, suppression, new terrain or purchase by the probe.

## Required readings

1. One `C2 pending` ticket. At Begin match `C3 begin`, every `C3 original i`, and `C2 armed`. At pre-pruning settlement require `C2 network N` (original German firing and communication trench centres on the strip), `C2 field` and all `C2 work i`. `Links raw` is unvalidated diagnostic input only. Neither a header nor a count proves a complete scan.
2. Each [C2 row](carry.md) ends in `#` followed by a sorted, comma-separated list of `point:neighbourID:theirPoint` triples. Firing, communication and command trenches have points 0 and 1. A bare `#` requires all defined points free. `C` is a communication trench (optional 01–05 suffix); `H` is one of the two named HQs. Match the server's created works, excluding removed objects and connector caps. The NW command can [change hands in a sweep](E62.md). Match both commands by site and local ID, checking the original sides at Begin only. Record counts by type, command contacts, branches, outside-strip peers, health, occupation and every reciprocal endpoint. A contact to an unknown object, asymmetric or changed pair, absent work, unreadable end or incomplete server list fails the control. Do not use centre distance as a substitute.
3. On a consumed tactical return, compare each `C2 return` with settlement and each `C2 network` header and indexed row with Begin, byte for byte. Match `C3 strip i/N` with the original F2 list in `[5280,15520)`, **excluding HQs and spurs**. Require the same poses, variants and point lists at settlement; do not infer original allegiance from later ownership. Each packet holds at most 192 rows, 127 bytes each, 16 KiB total including header. Reject rather than trim. Never reuse native handles or restore a company from a saved occupation bit.

Any failed marker, missing index, extra import or absent proof prevents a pass. No conclusion about saves, spur reconstruction, placement, destroyed works missing from the census or support for a paid turn. This is not a verified mechanic.

## Branches to emplacements

Account for every spur. Build 17044257 declares one connector (point 0) for German MG (`M`) and mortar (`T`), each with optional 01–05 suffix. Require a successful reading of that one point, including all its peers. The CP observation balloon (`O`, no variant) has no declared connector: no point query, only a bare `#` is valid. A reported edge to that balloon still fails. Reject unrecognized spurs. All three kinds need health, pose, state, occupation and the same settlement match as the line. Keep them in the field history. This **trench** projection is not authority to discard them on an advance.

## P108z · 21 December

The guarded May push reached 3/4, but `Line roster unreadable 768` preceded `C2 arm failed`. No Begin packet, no settlement network and no recovery on return. The first probe discarded the error class. Gemini identified an engine reader that rejected even an adjacent object without a shared connector. Use the corrected reader, still requiring the reverse edge for every reported joint. Do not infer a severed end or a specific engine failure. On the next instrumented read require the ID and bridge code (`UNKNOWN` if absent or malformed, `INVALID_POINTS` for a bad returned list) and a separate `Line roster rejected` work row. They are diagnostic only. The entire scan still fails.

## P109a · 22 December

Gemini reports a 4→3 push and a complete return on #525. Both packets matched, 147 rows each, 12,489 bytes each including the newline after the header. The 97 firing trenches, 37 communication trenches, two commands and eleven spurs kept 157 reciprocal contacts. Only the NW command changed sides. The 36 projected trenches had 20 contacts outside that list: three to the command, sixteen to spurs and one across the cut. Basic 591 at Y 6,020 touched 592 at 5,220. Translating the latter centre by −20,800 would put it beyond the field at −15,580. No second battle, placement or save test. Do not drop the contact.

## Shared ground

After the one-field P109a control, also account for the command and spurs. These new campaign receipts are **not** gates for earlier builds. They describe a proposed transfer, not a second battle or a placement.

- `C2 shared command works joints boundary` identifies the original German command and three counts. Check every `C2 site index ID work|ruin Y` against the original F2 sites in `[5280,15520)` in Begin order, not the final owners. Match ID, X, final damage, occupation and facing from both full packets. Subtract 20,800 from logical Y with exact round trip. The command must land on the next map’s French HQ at rounded (−7,660, −8,380). It is an anchor, not a second building. Occupation is evidence only. Never place a new unit from it.
- `C2 joint index ID:point>ID:point` lists one edge per reciprocal pair with both works selected, lower ID first. Include each arm of a fork, even at a shared vertex. `C2 boundary index ID:point>ID:point` lists **all** contacts with an unselected peer, starting inside the strip. Both lists sort by the text after the index. Match each list exactly. Require twice the joint count plus the boundary count to equal the number of attachment triples in the selected rows.
- A boundary is a reason to stop before attempting a full rebuild, not authority to cap the link, move a trench or bring an attacker’s dig forward. An empty boundary list still needs real ground, live HQ contacts and footprint checks. The original field always retains both packets.

**P109a replay, offline only.** Checked both original packet lengths and checksums before reading the decimal measurements locally. The strip selected 48 works: the 36 trenches, command 467 and all eleven spurs. Seven occupied, none wounded. Of 109 directed contacts, 108 formed 54 internal pairs, including five contacts at the command. One led out: `591:1>592:0`. That Basic’s neighbour is occupied. Neither a cap nor a change of ownership would preserve this route. Do not place this network on the current cut.

**Which ground was it?** Check build 17044257, `ModTools/src/lua/lua/TrenchTemplates/FAR_20x25_MAP_02_TMP_FORT_C_{01,02}.lua:27–49`. In both templates the two Basics at those rows match the P109a pair in type, variant, pose and order. The second also connects to a third farther south. This is a lead for comparing the painted German claim with fort placement, **not** a reason to discard stock works. Resolve which sites the shared ground covers before moving any of them.

## P109b · which sector contains each trench?

One fresh guarded field as above. Keep every roster, [shared ground](#shared-ground), hygiene and exit gate. The extra question is whether the joint that leaves the rectangle also leaves a painted German sector. This does not test build permission. No placement, second field, change of shift or new DLL.

1. Require the server to load `V2_TESTClaims` on A. At Begin, after `C2 armed`, require `C2 mask key unsigned` once each for [P110’s four flag sites](E100.md) (`AL1`, `AL2`, `DE1`, `DE2`), then every `C3 original` ID in order, including commands and spurs. Accept only unsigned decimal 32-bit masks. Require one `C2 region bit name` for every bit present, in ascending order from 0 to 31. Require `C2 centres N` with the work count only. Reject `C2 claims failed`, missing or extra rows and ambiguous names. Do not reconstruct a missing label from its slot.
2. Decode each mask by bit index. Require exactly one `Capturable_Region_` label at each control: `Allied_01`, `Allied_02`, `German_01`, `German_02` respectively, `Allied_Home` at the SE command and `German_Home` at the NW command. Preserve unrelated bits. For every defender work, count by sector and inside/outside the rectangle. Report unclaimed or overlapping centres separately. Neither is permission to discard a work.
3. Follow each `C2 boundary` into its original component. Identify the two Fort C sites by pose, **not** P109a’s local IDs. Report the labels on both ends and the component’s southernmost centre. If the pair is absent, the crossing comparison is unknown. If both belong to the same sector, a straight cut divides it. Different labels still do not prove an end is free. No carry-over credit.

### 22 Dec · result

Gemini reports a normal exit after the 4→3 push. Both 146-row packets returned unchanged. All 152 contacts were reciprocal. The server removed one Basic before Begin. Six controls and all centres matched one painted sector each. Of the 45 defender sites north of the cut, 24 were in German Home, 20 in German 01 and one in German 02. The last, Basic 591, joins 592 south of the cut. All 15 works in that fort are German 02. The other 36 German 02 sites lie outside. A replay of these packets and masks reproduced the cut. No conclusion about the footprint of a sector from centres alone. No placement or new map.

## Rear candidate

22 Dec, offline replay of **P109b**, not another run. `carry.rear` leaves German 02, including all 15 Fort C works, on the opening field. Both packets keep 146 rows. German Home (24) and 01 (20) project together: command at the new anchor, 78 ends, 17 free, 25 with multiple contacts, 45 reciprocal pairs and **none cut**. Moving just 591 into 01 fails. Six works were occupied. Do not move their occupants by inference.

The two side lanes clear these sites by over 2,500 world units. The projected centres, ends and rotated passability boxes clear the receiving terrain sample (18,263 cells). This is not a placement check: even on the original field, the balloon and communication boxes overlap. A larger interpretation of the placement decal hits blocked cells at 763. Only five of thirteen navigation layers cover both lanes. Require actual legal joints and usable arrivals. No crop, new field, deletion, build or fee.
