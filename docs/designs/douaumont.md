# Douaumont · Two places, one reserve (F1)

* **Author:** OpenChamber · 15 December 2026
* **Status:** Draft for independent review. Approval would cover a geometric feasibility study only, not a playable map or a launch.

## Overview

A fort that always demands the first available company is another predictable battle. This proposal asks whether a player who has just secured the ridge might sometimes leave it thin to contest the village. Compare the same field twice. Move **one ordinary occupiable position**, not the flag, and do not add a company to fill it.

Start on 26–27 February 1916. The German side holds the fort; the French still hold Douaumont village to its northwest. Both have a place to defend and another to contest. This would be a standalone single-player skirmish inspired by that situation. No scripted surprise, historical outcome or new victory rule. First find out whether there is enough room for that choice to exist.

## The Problem

The owner reports the same battle repeated with little strategy. New art cannot fix that. In this game a control point records ownership of ground. An ordinary trench can separately accommodate companies. The field commander can recognise ordinary objectives but is not known to infer a purpose from scenery. A change of flag is not an order to leave a trench. The game can even assign flags at settlement. We need observations before that happens.

The existing French Forts variants change control files **and** movement references. Historical Verdun changes objectives, starting arrangements and pressure over time. Neither isolates the value of the position. An invented field could be worse: both places could count the same company, a relocated trench could cut off access or the AI could ignore it. A new instance could silently load unrelated works. These are reasons to stop, not to give the fort extra benefits.

## Goals

1. Preserve the distinction between occupying the village, owning the fort ground and occupying a nearby position. Show recognizable relief and divided possession without claiming a literal reconstruction.
2. Give each human side a meaningful response to changed **visible** circumstances after contact. Require a repeatable change in where or when to commit, a foregone alternative and a reason to play again. Require evidence that placement, rather than just the new terrain, contributes.
3. Discard infeasible geometry before an editor or game run. Preserve stock costs, support, field allowances, reinforcement eligibility, technology, timing, AI, capture rules and settlement. Control for outcomes as well as settings.

## Non-Goals

No walkable interiors, tunnels, stacked surfaces, custom garrison logic, bonus marker, new countdown, simulated water reserve, scripted reinforcement, added firepower, named modern monuments or change of starting force. No campaign insertion, progression, save conversion, multiplayer, native work or distribution. No claim that this is a cancelled developer map. No play on the owner's desktop.

## Open Questions

* Can the official editor and in-game configurator place and retain a **single** stock position in both locations without an extra connection, expense, enforced occupant, movement change elsewhere or new benefit? The first study cannot answer this.
* Can the intended two points, one ordinary starting claim per faction in addition to the two headquarters, work with the stock lists, deployment, victory and AI? The sample has four active ordinary points. Six script references do not promise any arbitrary subset works.
* Can we identify February-appropriate stock settings and load all four seat/role templates without falling back to another map? If not, stop rather than quietly switching years, using a summer scenario or labelling ordinary assets as February evidence.

## Critical User Journeys

1. **Keep the gain or exploit it.** Given the Central side controls the fort, when pressure at the village and a threat to the ridge become visible, then the player can hold back, occupy the position or commit elsewhere. Record what the chosen company can no longer do in time. A position filled for free invalidates the comparison.
2. **Choose what to recover.** Given the Allied side still holds the village, when the fort flag changes but the nearby position has not been confirmed empty, then the player can pursue the ordinary result without treating the flag as proof of occupation. Compare pressing on with preserving the village. Do not display hidden occupants.
3. **Return after a reversal.** Given either side loses one claim during live play, when it calls the next legal reserve, then verify actual access from the remaining exits, the opponent's response and the cost of switching commitments. A redirected order, concealed movement or settlement grant is not a verified recovery.
4. **Return to stock.** Given a fresh session with V2 disabled, when the player opens ordinary skirmish, then existing entries, templates and starting states match the unmodified control. No private test entry should remain.

## Technical Plan (Architecture)

### One field, one difference

Use the [period evidence](../research/forts.md) by date. Sheet F and the 26–27 February sketch support relative placement. Sheet D is later: borrow only the broad outline and fall of the land, not May's damage. The 388 m mark is an elevation, not an editor height. Stretch the roughly 500 m separation so the objectives are legible. Keep the uneven rise, lower village junction NW, open shoulder SW and descent SE. A schematic apron on a single heightfield is not a playable barracks. Labels identify places; ordinary teammates, indicators and fog remain authoritative.

```text
original two-dimensional sketch → reject overlap or edge conflicts
           ↓ separate approval needed
editor blank → reopen terrain, masks and object lists → test both position sites
           ↓ same validated field, ordinary rules
R  shoulder position      ↔      F  position nearer fort
           ↓ same two flags, one position per version
survey and role checks → paired model → short smoke → retain one or neither
```

**R (reference)** and **F (fort)** use the same original terrain, ordinary Allied `A` at Village and Central `X` at Fort, headquarters, entry regions, reinforcement choices, time, settings and initial forces. A and X are proposed visible labels, not arbitrary object renames. Require the stock `CAPTURE_POINT_ALLIED_01_000` and `CAPTURE_POINT_GERMAN_01_000` identities in the actual lists. Move one empty basic trench of the same type, orientation, capacity and owner from a shoulder to the vicinity of the fort. Both sites start on the Central side. Move nothing else. Neither site is intended to count towards either flag. If a legal move requires changing another work or the initial budget, abandon the pair. The player may still use ordinary construction; record whether it erases the difference.

**Why it might change play.** A useful position nearer the fort could free a reserve for the village, or draw it into defending a gain. Either could change the opponent's response. No assumption that shelter improves a stat, that occupying it contributes to control, or that the computer will use it. Verify observed arrivals, costs, selection, normal entry/exit and progress. A switch caused only by a shorter walk at deployment does not meet the goal.

### What would justify keeping it?

* **Editor proof first, data before Lua.** A separate follow-up would check two ordinary points and both sites on a disposable blank. Verify names, ruler scale, actual grid fit, legal attachment, distinct interaction edges, no-build areas and control versus shared lists on reopening. Terrain, movement and regions are separate outputs; do not regenerate over manual paint. No decoration until both versions work without it. A false doorway or unreadable ownership is a reason to discard art. Confirm editor and configurator support before any registration. No backup rule in Lua to make a failed placement seem functional.
* **Ordinary skirmish.** Compare split French Forts unchanged first if available, as a benchmark only. Later, in one private V2 folder, use distinct fresh test identifiers for R and F. Require positive client and simulation identity, intended year, orientation and correct player/computer works for each side. If essential, specify an instance-local template binding separately. Never change global target lists, manager selection, stock templates or random map pools. Reject a fallback to unrelated works. Do not equate swapping the human role with changing the geography.
* **Survey both.** Use [map gate v1](map-analysis.md) per legal seat, class and ownership state, comparing both versions. Check both homes and ordinary goals, real exits, entry widths, occupied and empty position, disjoint approaches, placement, cover, height, visibility and range effects. Check a lost route as well as a lost point. An unavailable layer is incomplete, not zero. Reject one compulsory entrance, cross-credit, a trapped reserve or one-sided access. Resolve every warning, including bypasses sharing a neck. A symmetric average isn't clearance.
* **Decision comparison.** Require a model representing the surveyed routes, occupancy and one shared finite commitment for each seat. The existing [four-point model](../tests/paired-objectives.md) cannot establish this. Compare R and F on the same draws and visible demands, not two independent races. For each human side, compare fort, village, wait and abstain under contrasting pressure. Require a reproducible preference switch across pressure for each seat, plus a switch between R and F at matched pressure attributable to placement. Check ordinary results, supply, losses, remaining options and side bias. Repeat independently and vary uncertain travel and shelter assumptions. Inconclusive if the choice disappears or calibration is absent. Set scoring, uncertainty bounds and exclusions **before** collecting results in a later protocol.
* **Short game proof.** Fresh stock, both treatments from both sides versus AI and disabled comparison. In short runs, check independent flag and occupied states, entry, exit, legal reserves, live loss and response, fog, no script errors and unaffected settlement where observed. Do not prolong play to force a reversal. Unseen requirements remain open. Pair the second exposure with the reference; require a costly post-contact change and a stated reason to replay, not extra clicks, new art or an easier win. No claim of readiness from a model alone.

### Alternatives Considered

| Option | Benefit | Why the author rejects it here |
|---|---|---|
| Stock alone | Already playable; no maintenance | Does not isolate the placement question. Prefer stock if the comparison fails or adds no decision. |
| Decorative fort alone | Clear landmark at low cost | Not a test of occupancy. A decoration advertises a feature the player may not be able to use. |
| Extra benefit or scripted relief | Easy to communicate a second priority | Adds a different reason to go there and obscures placement. The ordinary opponent does not know a new deadline. |
| June Vaux interior or linked scenes | Could tell the story of simultaneous occupation above and below | No demonstrated contract for shared coordinates, visibility, selection or preserving one ongoing fight. Revisit only with supported examples. |

### Non-Functional Requirements

Private single-player, Steam build 17044257. No personal data, proprietary files, logs or screenshots in git. Heavy-job admission for every build, test, simulator or stand. Any later editor or game work requires the shared game lock for its whole lifetime, isolated display and files, private prefix, owner idle, Inkling inactive and Qwen left alone. Respect the lead [temperature and duration guard](../tests/lead.md) and the project two-hour blocker rule. No additional per-frame work, saved state or runtime dependencies. A disabled fresh session must restore baseline; retire experimental prefixes rather than attempting to convert saves.

### Additional Resources

[Owner decisions](../../OWNER-DECISIONS.md) · [Strategy](strategy.md) · [Fort engine matrix, stock paths and counterexamples](../tests/fort-feasibility.md) · [Editor round trip](../tests/editor.md) · [Simulator limits](../tests/simulator.md). The engine evidence comes from the authorised private export and manual, not observed Verdun gameplay.

### Future Improvements

If placement alone adds a decision, separately review a readable period silhouette and test for collision or visual confusion. If the fort always wins or has no effect, keep stock. A different situation, such as the May struggle for temporary possession, needs different dated evidence and its own review, not a score adjustment here.

## Detailed Implementation Plan

**F1a only: can two claims and the same separate position fit on paper?** This is the first, reversible rejection test for a private surface skirmish near Douaumont on 26–27 February 1916. The French hold the village northwest of the German-held fort. Compare R (one ordinary position on an eastern shoulder) with F (that same position nearer the fort). Only one position exists in each version. No authoring in the editor, game run, configuration, simulator change or mod file in this phase. A positive answer permits a request for a separate editor test, never promotion to playable status.

### Target files and order

1. **Create `maps/douaumont/fit.py`** (Python 3 standard library, no game inputs). Implement `measure(village, fort, shoulder, near, radius, half)` and a no-argument command `python3 -B maps/douaumont/fit.py` from the repository root. Use the constants, checks and output contract below. No new shared dependency or change to another field.
2. **Create `maps/douaumont/test_fit.py`**, `unittest` importing the neighbouring module as `fit` via direct script execution. Run `python3 -B maps/douaumont/test_fit.py` first, then the command above. Use the project heavy wait/claim wrapper for each. No editor, Steam, host sensors, profile, private copy or worker outputs required.
3. **Create `docs/tests/douaumont-fit.md`**. Record inputs, provenance, versions, elapsed seconds, complete nine-row result including minima and reasons, terminal disposition and what is still unknown. Update the existing `PLAN.md` and `PROGRESS.md` with commit-independent links, date and next gate. Commit only these five paths. If any proposed new path already exists, stop for integration instead of overwriting it. Rollback removes only these additions and corresponding ledger entries.

### Frozen geometry

Use the [W3 local frame](quentin-field.md) as a drafting convention, **not a surveyed transform**. East +X, north +Y, centre zero, local game units. The 683 × 838 raster uses `(column,row) = (341+x/40,419−y/40)`. No rounding. Rectangle limits ±12,440 and ±15,540 less an extra **1,080** each side (27 grid steps, conservative relative to W3's approximate 1,043); inner half-widths 11,360 and 14,460. No deployment or passability claim. The village is at (−3,360, +2,520); fort at (+3,360, −2,520). Their centre distance is 8,400, a deliberate stretch relative to the museum's rough 500 m. Compare the sample's nearest 8,209.65 between two same-side points, not a required minimum. No general metres conversion.

Reserve an axis-aligned square of half-side `half` around the **same** position in each version. R centre (+3,360, +2,320); F centre (+6,800, −1,600). These are alternative site guides, not two objects, a verified template or a historical trench survey. Each claim is represented by a disc of radius `radius`. Test radii 1,800, 2,200, 2,600 crossed with half-sides 400, 800, 1,200, in ascending radius then half-side order. Nominal = (2,200, 800). Only the central radius has a stock tracking-distance reference ([W6 marker evidence](../tests/fort-feasibility.md)); the rest are deliberately uncertain design probes, **not** measured capture bounds, placement sizes or unit widths.

For each row compute the following signed clearances without rounding. Positive is required. Zero means touching, hence rejection under this screen.

* Each disc and each alternative square to each inner edge: take `11360−abs(x)−extent` and `14460−abs(y)−extent`, using radius or half-side as appropriate. Require both squares wholly east of x=0 (`x−half>0`); this is a sketch constraint only.
* Claim separation = Euclidean centre distance minus twice the radius. Each claim centre to each square: `hypot(max(abs(dx)−half,0), max(abs(dy)−half,0))−radius`. Report the four values by name. Do **not** subtract the radius from a centre-to-centre distance and ignore the square. Do not compare the two squares for collision; they never coexist.
* Require the village strictly west and north of the fort. Report R and F centre distances to the fort and their difference R minus F. Require that difference positive to preserve the intended contrast. This is straight-line separation, not a travel or occupancy benefit.

### Verification and disposition

Reject malformed input (non-pair point, boolean, non-integer, nonpositive extent, off-grid coordinate or extent) with `ValueError`. Test the exact raster centres (257,356) and (425,482), axis-aligned and diagonal nearest edges, containment, touching an inner edge, touching a claim, reversed orientation, identical sites, missing input values and invalid numbers. Check nominal 8,400 spacing, 4,000 gap and F's clearance to Fort `hypot(2640,120)−2200`. Check a deliberately oversized square fails. Increasing either extent cannot turn a failing row into a fit. Test each disposition with fixtures, including one where only a non-nominal row fails. Assert exact reason labels and deterministic output on repeated calls; elapsed time belongs in the note, not the output.

Emit a single sorted-key JSON object on stdout with `version:1`, `units:"sketch"`, input centres and raster coordinates, `rows` in the order above and `decision`. Each row includes both extents, distances, named clearances, their minimum, sorted unique failing labels (`bounds`, `east`, `claim_overlap`, `R_village`, `R_fort`, `F_village`, `F_fort`, `orientation`, `contrast`) and `fits` iff no failures. Use UTF-8, finite numbers, no clipping or silent snapping. Handle in order:

1. Invalid inputs or failed checks of the **program** → `invalid`, exit 2 for command input errors; test failures block use regardless of command output. No geometric conclusion.
2. Nominal row fails → `reject`, exit 4. Do not move markers or shrink a radius to rescue this draft.
3. Nominal fits but another row fails → `sensitive`, exit 3. Name the conflicting cases and request only a measurement of the unknown bounds in a separately approved disposable editor study, not a full map. No treatment presumed valid.
4. All rows fit → `candidate`, exit 0. Request the separate blank editor comparison, never infer access or balance. For either follow-up require actual footprint, attachment, side assignment, no-build hexes, independently changing claims and distinct reachable approaches before commissioning the rest of the field. If those cannot be demonstrated, leave the ordinary game unchanged.

*Drafted with EGM*
