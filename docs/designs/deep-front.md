# Deep Front · Thionville pilot · 17 December

[Owner correction](../../OWNER-DECISIONS.md#17-dec--same-size-slices-and-captured-trenches) supersedes the shallow opening and [fixed-map suggestion](../../workers/W61-report.md). Use equal playable width and depth on every visit, no terrain rescaling. A smaller opening means fewer commitments, not less ground. Think of an attack from the left:

- Before: **[ A | B | C ]**. A and C are the opposing buildable ends; B separates them.
- Attack pushes: **[ C | D | E ]**. C alone, about 30–40%, remains. Leave the captured trenches facing the wrong way, in their actual condition. The player adapts them to fight from them. The loser starts on E, entirely beyond the old field.
- Defence pushes back instead: **[ Y | Z | A ]**. The defender takes A; Y and Z lie behind the old attacker. A subsequent reversal must recover the corresponding earlier window, not just increment a visit counter.

## Native progress and durable ground

[Use stock settlement](../../OWNER-DECISIONS.md#17-dec--grade-depth-and-persistent-ground), not our own grade thresholds. A result without a native push holds the current slice, including the unchanged four stars after [E11](../tests/E11.md). The number of slices is the region's native number of capture levels; the last level falls by the normal capture rules. Neither counting battles nor inventing a star loss from a score is acceptable.

Preserve both sides' trenches and other works, shell craters, wire and destroyed buildings in durable campaign state for **each region and depth**. Keep shared ground consistent: when 1 → 2 → 1, recover depth 1's original trenches and craters outside the shared strip and the latest actual changes inside it. Verify that loop and a campaign save/reload, with an unrelated front and fresh campaign as controls. No external save edits, VM globals as storage, aggregate loss reconstruction or duplicate repairs. This is core scope, not polish.

## First playable pair

For a private geometry and persistence TEST only, dig a distinct non-template trench on our own ground, then look for it **in the enemy start** after a scheduled change of windows. Do not credit a scheduled move as a reaction to the result. Separately require a native push, a non-push hold and reversal for the mechanic. Use one terrain, two offset rectangles and the same coordinates on both visits. Translate starting points, construction regions, reinforcement routes, passability, markers and AI objectives together. No repeated rear, invisible wall, fixed bounds with a different flag, or preplaced facsimile. No fallback unless a precise native limitation is demonstrated and recorded. [Standing approval](../../ARCHITECTURE.md#conditional-engine-fallback) is for the end of the project, not this experiment.

Require actual bounds, at least two shared landmarks, correct buildable sides, a paid May trench with distinctive type, facing and position, final occupancy, condition and ownership. Inspect on return **before** construction and again at deployment and in use. No inferred survival from [templates or forts](../research/front-memory.md#a-rebuilt-trench-can-look-like-a-survivor). Distinguish a work surviving from transfer and usable defensive cover. New ground must support actual reinforcements, purchases, objectives and AI play. Match both player roles, compensation for the displaced defender and a signed, edge-specific result before generalising. [Control](campaign-fronts.md): leave Metz untouched. No count-as-win, forced settlement or charge for a restored work.
