# Douaumont · Two places, one reserve (F1)

* **Author:** OpenChamber · 15 December 2026
* **Status:** F1a approved after [independent review](../egm/goldfish/douaumont/consolidated_review_report.md), including offline integration controls. Not approval to build the field. The Great War V2 is one private, local single-player mod, not a public release.

## Overview

A fort that always demands the first available company is another predictable battle. This proposal asks whether a player who has just secured the ridge might sometimes leave it thin to contest the village. Compare two arrangements on the same field, then repeat. Move **one ordinary occupiable position**, not the flag, and do not add a company to fill it.

Start on 26–27 February 1916. The German side holds the fort; the French still hold Douaumont village to its northwest. Both have a place to defend and another to contest. This would be a standalone single-player skirmish inspired by that situation. No scripted surprise, historical outcome or new victory rule. First find out whether there is enough room for that choice to exist.

## The Problem

The owner reports the same battle repeated with little strategy. New art alone would not demonstrate a new tactical decision. In this game a control point records ownership of ground. An ordinary trench can separately accommodate companies. The field commander can recognise ordinary objectives but is not known to infer a purpose from scenery. A change of flag is not an order to leave a trench. The game can even assign flags at settlement. We need observations before that happens.

The existing French Forts variants change control files **and** movement references. Historical Verdun changes objectives, starting arrangements and pressure over time. Neither isolates the value of the position. An invented field could be worse: both places could count the same company, a relocated trench could cut off access or the AI could ignore it. A new instance could silently load unrelated works. These are reasons to stop, not to give the fort extra benefits.

## Goals

1. Preserve the distinction between owning village ground, owning the fort ground and occupying a nearby position. Show recognizable relief and divided possession without claiming a literal reconstruction.
2. Give each human side a meaningful response to changed **visible** circumstances after contact. Require a repeatable change in where or when to commit, a foregone alternative and a reason to play again. Require evidence that placement, rather than just the new terrain, contributes.
3. Discard infeasible geometry before an editor or game run. Preserve stock costs, support, field allowances, reinforcement eligibility, technology, timing, AI, capture rules and settlement. Keep settings fixed and compare outcomes; do not tune them to match.

## Non-Goals

No walkable interiors, tunnels, stacked surfaces, custom garrison logic, bonus marker, new countdown, simulated water reserve, scripted reinforcement, added firepower, named modern monuments or change of starting force. No campaign insertion, progression, save conversion, multiplayer, native work or distribution. No claim that this is a cancelled developer map. No play on the owner's desktop.

## Open Questions

* Can the official editor and in-game configurator place and retain a **single** stock position in both locations without an extra connection, expense, enforced occupant, movement change elsewhere or new benefit? The first study cannot answer this.
* Can the intended two points, one ordinary starting claim per faction in addition to the two headquarters, work with the stock lists, deployment, victory and AI? The sample has four active ordinary points. Six script references do not promise any arbitrary subset works.
* Can we identify February-appropriate stock settings and load all four seat/role templates without falling back to another map? If not, stop rather than quietly switching years, using a summer scenario or labelling ordinary assets as February evidence.

## Critical User Journeys

1. **Keep the gain or exploit it.** Given the Central side controls the fort, when pressure at the village and a threat to the ridge become visible, then the player can hold back, occupy the position or commit elsewhere. Record what the chosen company can no longer do in time. A position filled for free invalidates the comparison.
2. **Choose what to recover.** Given the French player still holds the village, when the fort flag changes from German to French, then compare securing the ground around the newly taken claim with returning to preserve the village. Do not infer that a nearby trench is empty or reveal hidden occupants. Count the ordinary battle result separately.
3. **Return after a reversal.** Given either side loses one claim during live play, when it calls the next legal reserve, then verify actual access from the remaining exits, the opponent's response and the cost of switching commitments. A redirected order, concealed movement or settlement grant is not a verified recovery.
4. **Return to stock.** Given a fresh session with V2 disabled, when the player opens ordinary skirmish, then existing entries, templates and starting states match the unmodified control. No private test entry should remain.

## Technical Plan (Architecture)

### One field, one difference

Use the [period evidence](../research/forts.md) by date. Sheet F and the 26–27 February sketch support relative placement. Sheet D is later: borrow only the broad outline and fall of the land, not May's damage. The 388 m mark is an elevation, not an editor height. Preserve direction, not scale. Allow room to read both claims. Keep the uneven rise, lower village junction NW, open shoulder SW and descent SE. A schematic apron on a single heightfield is not a playable barracks. Labels identify places. Only what the normal interface reveals may inform a choice. Verify ownership and occupants separately where lawful and observable; otherwise mark them unknown.

```text
paper spacing + fixed French Forts template inspection → cheap rejection
                ↓ separate authorisation for each following step
fixed-field proxy if possible, otherwise blank editor measurement → reopen
                ↓ only if legal fit and safe test environment
minimal live probe → scarce choice? → surveyed map gate + calibration
                ↓ only with adequate observations
paired model → repeated human comparison → retain one layout or neither
```

**R (reference)** and **F (fort)** use the same original terrain, ordinary Allied `A` at Village and Central `X` at Fort, headquarters, entry regions, reinforcement choices, time, settings and initial forces. A and X are proposed visible labels, not arbitrary object renames. Require the stock `CAPTURE_POINT_ALLIED_01_000` and `CAPTURE_POINT_GERMAN_01_000` identities in the actual lists. Move one empty basic trench of the same type, orientation, capacity and owner from a shoulder to the vicinity of the fort. Both sites start on the Central side. Move nothing else. Neither site is intended to count towards either flag. If a legal move requires changing another work or the initial budget, abandon the pair. The player may still use ordinary construction; record whether it erases the difference.

A **seat** is the human faction. With France human, check the Allied player and Central computer templates (starting works); with Germany human, check the Central player and Allied computer templates. These are four **roles**, not necessarily four distinct files. Repeat both assignments in each arrangement. A seat change must not rotate the ground. Verify actual names, transforms and paid works, not just file references.

**Why it might change play.** A useful position nearer the fort could free a reserve for the village, or draw it into defending a gain. Either could change the opponent's response. No assumption that shelter improves a stat, that occupying it contributes to control, or that the computer will use it. Verify observed arrivals, costs, selection, normal entry/exit and progress. A switch caused only by a shorter walk at deployment does not meet the goal.

### What would justify keeping it?

**1 · Reuse before authoring.** Inspect the split French Forts (SM09) package, not a comparison with its other variant. The latter changes movement too. With separate approval, prefer a private comparison on one fixed existing field if the same legal empty trench can be relocated in isolation. Require the same owners, controls, neighbours, orientation, charges and accessible routes elsewhere. Count any changed automatic connections. If feasible, use it to test the decision before buying new terrain. It would be a proxy for placement, not February geography. If the file only contains transforms, record unresolved constraints rather than declaring the move legal.

**2 · Editor only, later.** For unknown physical bounds request just measurement on a disposable blank. Reopen the control and shared lists, terrain, regions and movement. Check ruler, grid, no-build cells, attachment, footprint, interactions and charges at each site. Distinguish what the editor accepts from what the game lets a player do. Keep manual paint; don't regenerate over it. No decoration, new score or Lua rescue. A one-time fit doesn't justify a new map. W3's [blank creation took 98.86 s](../tests/editor.md), already longer than the 90 s lead run limit. Split the work into independently reopenable steps within the guard or defer. Expect at least two placements, two reopens and four roles per layout before repeated play; this is not a one-evening art change.

**3 · Minimum live observations, later.** With separate authority and genuinely isolated storage, start with stock split SM09 if accessible. Require a fresh unmodified session, then separate private identifiers for the two trials. Check both client and simulation identity, period, works, access and independent flag and occupation changes. Test legal reserve arrival, exit, fog and response after loss. Confirm no script errors or settlement grants mistaken for captures. Check stock again with V2 disabled. No global template, pool, AI or targeting edit. If needed, propose an instance-local binding separately. A fallback to unrelated works invalidates the test. A short smoke can establish loading, not tactical value. Never extend a run to force a reversal.

Before commissioning terrain or a new model, find a real decision after contact on the cheapest viable proxy. At the first visible competing demands, record current claims, clock, costs, reserves and feasible destinations. Show two uses of the **same** available commitment and why one excludes the other in time. Check substitutes, ordinary construction, delay and doing both. Do not withhold an affordable company to manufacture a dilemma. Repeat with contrasting visible demands from each seat. No such opportunity observed means no expansion until the gap is understood.

**4 · Survey after observation.** Use [map gate v1](map-analysis.md) per legal seat, class and ownership state, comparing both versions. Check both homes and ordinary goals, real exits, entry widths, occupied and empty position, disjoint approaches, placement, cover, height, visibility and range effects. Check a lost route as well as a lost point. An unavailable layer is incomplete, not zero. Reject one compulsory entrance, cross-credit, a trapped reserve or one-sided access. Resolve every warning, including bypasses sharing a neck. A symmetric average isn't clearance.

**5 · Paired comparison, later.** The existing [four-point model](../tests/paired-objectives.md) lacks these sites. A later model needs surveyed paths, observed supply and occupation, visible information, alternatives and held-out calibration. Before measuring outcomes, freeze the observation window, a delayed decision time, pressures, legal actions, exclusions, ordinary-result scoring, uncertainty and side-bias limits. Use the same draws in R and F under matched visible demand, plus an independent repeat and sensitivity to uncertain travel and shelter effects.

Compare contesting fort **ground**, contesting village ground, **using the occupiable position**, waiting until the fixed later decision then choosing a legal destination, and keeping the reserve unused throughout the window. Include affordable substitutes or combinations. The analyst may decline to rank actions; that is not a player action. Test each proposed keeper separately:

* On **that layout itself**, for **each** seat, the preferred feasible use must change when visible pressure changes. Name the real alternative sacrificed in each case.
* At matched pressure, show for each seat how relocation changes a worthwhile response or its cost and reverses a preference. Check observed use or a visible response to use. In the model, remove just the candidate site's occupancy contribution, keeping its geometry and the other site's absence fixed. If the difference persists solely because the old site vanished, do not credit the new one. Do not alter game rules for this diagnostic.
* Compare supply, remaining options, losses, ordinary results and side bias. Reject repeatable one-sided drift beyond the frozen limits even if list prices match. Reject an always-best move, an ignored site, a decision that reliably vanishes on replay or no meaningful gain over stock. Missing, uncalibrated, contradictory or sensitivity-dependent evidence is **inconclusive**, not rejection. Neither outcome promotes the field.

**6 · Human replay.** Separate from smoke. On each human side the same player against the same AI settings plays R, F, F, R in fresh cases. Pair first R with first F and second F with second R within that seat. Repeat the stock benchmark independently. Record what visible event after contact changed the plan, the actual commitment, what it precluded and willingness to replay without extra rewards. Require a costly change on repeat attributable to the retained site and a reason to prefer its dilemma over ordinary French Forts, not merely a different answer, new art or easier win. Record unmatched pressure, missed events or an unavailable benchmark as missing evidence. Missing data cannot excuse a demonstrated safety or balance failure.

### Alternatives Considered

| Option | Potential benefit | Why the author rejects it here |
|---|---|---|
| Stock alone | Existing content; no extra maintenance | Does not isolate the placement question. Prefer stock if the comparison fails or adds no decision. |
| Relocate on fixed SM09 | Cheapest controlled comparison if supported | Prefer as the first proxy. Not a substitute for the dated geography; reject as a control if extra changes are required. |
| Decorative fort alone | Could aid orientation | Not a test of occupancy. A decoration advertises a feature the player may not be able to use. |
| Extra benefit or scripted relief | Could signal a second priority | Adds a different reason to go there and obscures placement. The ordinary opponent does not know a new deadline. |
| June Vaux interior or linked scenes | Could tell the story of simultaneous occupation above and below | No demonstrated contract for shared coordinates, visibility, selection or preserving one ongoing fight. Revisit only with supported examples. |

### Non-Functional Requirements

Private single-player, Steam build 17044257. No personal data, proprietary files, logs or screenshots in git. Heavy-job admission for every build, test, simulator or stand. Any later editor or game work requires the shared game lock for its whole lifetime, isolated display and files, private prefix, owner idle, the local Inkling service (`llama.service`) stopped and the independent Qwen service left alone. Respect the lead [temperature and duration guard](../tests/lead.md) and the project two-hour blocker rule. No additional per-frame work, saved state or runtime dependencies. A disabled fresh session must restore baseline; retire experimental prefixes rather than attempting to convert saves. Never use the owner’s Steam client for a profile probe. A private prefix does not isolate remote storage. No real game smoke without a separately authorised safe route.

### Additional Resources

[Owner decisions](../../OWNER-DECISIONS.md) · [Strategy](../archive/designs/strategy.md) · [Fort engine matrix, stock paths and counterexamples](../tests/fort-feasibility.md) · [Editor round trip](../tests/editor.md) · [Simulator limits](../tests/simulator.md). The engine evidence comes from the authorised private export and manual, not observed Verdun gameplay.

### Future Improvements

If placement alone adds a decision, separately review a readable period silhouette and test for collision or visual confusion. If the fort always wins or has no effect, keep stock. A different situation, such as the May struggle for temporary possession, needs different dated evidence and its own review, not a score adjustment here.

## Detailed Implementation Plan

**F1a: record the answer, not a new program.** One frozen sketch, two claims, one proposed ordinary trench at either R (shoulder) or F (near fort). No editor, map, instance, runtime script or simulator changes. The separate integration checks below can reject assumptions; they cannot establish playability.

### Target files and order

1. Lead only, from the repository root. Before writing anything, require `docs/tests/douaumont-fit.md` and `tools/lua/fort.lua` absent (including symlinks), no pending edits to `tools/lua/replay.lua`, `PLAN.md` or `PROGRESS.md`, and the approved design. Stop on conflict; do not overwrite worker output. Create only those two files, modify only those three, apart from ignored scratch/evidence under `work/`. Revert just this study's commits for rollback. No game material in git.
2. Use Python 3 standard library for a short reproducible calculation in the evidence note. For this project every test or simulation needs a scheduler ticket. Run `/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait "F1a"`, then the same helper with `claim TICKET -- EXECUTABLE ARGS` for a foreground payload; a serial batch stays inside its claim. Measure elapsed wall seconds with a monotonic timer around each payload including interpreter startup, excluding admission and queueing. Record versions, exact inputs, calculations and all results or the failed stage. No generic command, file format or public measurement API.
3. Under the owner's additional validation request, inspect one fixed SM09 template; use `tools/lua/fort.lua` from `tools/lua/replay.lua` to exercise stock list registration, ownership and reversal from both seats, including a malformed event stream as a negative control. Use the existing analyser on the real private sample and incomplete site sketches, and the existing paired simulator as a negative control for placement. Require the authorised 17044257 export, standard harness dependencies and separate private outputs. Missing evidence blocks that claim; it does not change the arithmetic. Record the game smoke separately as blocked unless a supported, isolated route exists. Link disposition and next gate in both ledgers.

### Frozen geometry

Use the [W3 local frame](quentin-field.md) as a drafting convention, **not a surveyed transform**. East +X, north +Y, centre zero, local game units. The 683 × 838 raster uses `(column,row) = (341+x/40,419−y/40)`. No rounding. Rectangle limits ±12,440 and ±15,540 less an extra **1,080** each side (27 grid steps, conservative relative to W3's approximate 1,043); inner half-widths 11,360 and 14,460. No deployment or passability claim. The village is at (−3,360, +2,520); fort at (+3,360, −2,520). Their centre distance is 8,400, chosen for legibility, not a conversion of the museum’s rough 500 m. Compare the nearest same-side pair A/B in `SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects/PUB_20x25_MAP_01_00_ALLIED_CTRL.sob`, 8,209.65 local units, not a required minimum. No general metres conversion.

Reserve an axis-aligned square of half-side `half` around each candidate site for the one trench. R centre (+3,360, +2,320); F centre (+6,800, −1,600). These are alternative site guides, not two objects, a verified template or a historical trench survey. Each claim is represented by a disc of radius `radius`. Test radii 1,800, 2,200, 2,600 crossed with half-sides 400, 800, 1,200, in ascending radius then half-side order. Nominal = (2,200, 800). Only the central radius has a stock tracking-distance reference ([W6 marker evidence](../tests/fort-feasibility.md)); the rest are deliberately uncertain design probes, **not** measured capture bounds, placement sizes or unit widths.

For each row compute the following signed clearances without rounding. Positive is required. Zero means touching, hence rejection under this screen.

* Each disc and each alternative square to each inner edge: take `11360−abs(x)−extent` and `14460−abs(y)−extent`, using radius or half-side as appropriate. Require both squares wholly east of x=0 (`x−half>0`); this is a sketch constraint only.
* Claim separation = Euclidean centre distance minus twice the radius. Each claim centre to each square: `hypot(max(abs(dx)−half,0), max(abs(dy)−half,0))−radius`. Report the four values by name. Do **not** subtract the radius from a centre-to-centre distance and ignore the square. Do not compare the two squares for collision; they never coexist.
* Require the village strictly west and north of the fort. Report R and F centre distances to the fort and their difference R minus F. Require that difference positive to preserve the intended contrast. This is straight-line separation, not a travel or occupancy benefit.

### Verification and disposition

The physical minimum uses **13 margins only**: X and Y for each of four shapes, claim separation and the four square-to-disc clearances. East, orientation and contrast are separate gates. Report centre pixels, distances and contrast once, then radius, half-side, separation, smallest edge margin, four named square clearances, physical minimum and every failure per row. Classify before rounding.

Check the four pixel centres `(257,356)`, `(425,482)`, `(425,361)`, `(511,459)`, nominal gap 4,000 and F-to-fort `hypot(2640,120)−2200`. Independently, at half-side 1,200 the vertical offset 920 is inside the square: nearest distance is 3,440−1,200 = 2,240. Only radius 2,600 exceeds that. At half-side 800 even the horizontal remainder exceeds 2,600. The other constraints should stay positive at maximum extents. Expect eight fits and one F-to-fort conflict of −360. Check all nine unique rows in order, one nominal, integer grid multiples, monotonicity and agreement with these bounds.

1. Wrong inputs, calculation failure or failed cross-check → record `invalid`, stage and reason only; stop without geometry verdict.
2. Nominal fails → `reject`. Do not move a marker or shrink a radius to rescue it.
3. Nominal fits but another row fails → `sensitive`. Request only a separately approved measurement of limiting bounds.
4. All fit → `candidate`. Request a separate blank comparison.

Neither positive disposition authorises a map. Before proceeding beyond a proxy require actual footprint, attachment, side assignment, no-build boundaries, independently changing claims and distinct reachable approaches. Keep stock if these cannot be established.

*Drafted with EGM*
