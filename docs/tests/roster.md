# C2 · which trenches share each end?

[P108q](line.md) found an extra connection beyond the eastern Basic. The [first report](carry.md) records only firing trenches. Before rebuilding a whole strip, can the campaign keep **both ends of every communication trench as well**? A lost link to the old command or across the southern cut would change a player's route. Never silently cap a severed branch.

## One guarded field, no rebuild

`python3 -B -m tools.finish --TEST c2` seals General `V2_TEST c2` (TRENCH / LINKS). Gemini only, Step 4 with `Get_Trench_Links`, ordinary depth-1 passthrough. Same fresh May Allied 1916, Verdun 3/4 → Thionville 4/4, Trainee, Engage and single regular French Infantry as [C2](carry.md). Confirm `DF A R32 N0 Age17`. No dig or combat orders. Begin, accept the German surrender offer, check debrief, stars and return. Require a native push to 3/4, no flip, unchanged Verdun. No second battle, manual save or restart. Clean exit and restoration. No health write, order, turn, suppression, new terrain or purchase by the probe.

## Required readings

1. One `C2 pending` ticket. At Begin match `C3 begin`, every `C3 original i`, and `C2 armed`. At pre-pruning settlement require `C2 network N` (original German non-command centres on the strip), `C2 field` and all `C2 work i`. `Links raw` is unvalidated diagnostic input only. Neither a header nor a count proves a complete scan.
2. Each [C2 row](carry.md) ends in `#` followed by a sorted, comma-separated list of `point:neighbourID:theirPoint` triples. Points are 0 and 1. A bare `#` requires two observed free ends. `C` is a communication trench (optional 01–05 suffix); `H` is one of the two named HQs. Match the server's created works, excluding removed objects and connector caps. The NW command can [change hands in a sweep](E62.md). Match both commands by site and local ID, checking the original sides at Begin only. Record counts by type, command contacts, branches, outside-strip peers, health, occupation and every reciprocal endpoint. A contact to an unknown object, asymmetric or changed pair, absent work, unreadable end or incomplete server list fails the control. Do not use centre distance as a substitute.
3. On a consumed tactical return, compare each `C2 return` with settlement and each `C2 network` header and indexed row with Begin, byte for byte. Match `C3 strip i/N` with the original F2 list in `[5280,15520)`, **excluding HQs**. Require the same poses, variants and point lists at settlement; do not infer original allegiance from later ownership. Each packet holds at most 192 rows, 127 bytes each, 16 KiB total including header. Reject rather than trim. Never reuse native handles or restore a company from a saved occupation bit.

Any failed marker, missing index, extra import or absent proof prevents a pass. No conclusion about saves, spurs, actual reconstruction, destroyed works missing from the census or support for a paid turn. This is not a verified mechanic.
