# Bellicourt 0.4 · ordinary skirmish field check · 16 Dec 2026

**BLOCKED at evidence handoff.** The last verified step here is the 18-file input, not a game phase. No redacted run, frame, clock reading or stop reason received. No W23 launch. Nothing below is an observed play result. Keep the [one-operator rules](../../workers/README.md#L28): lead only, no duplicate start, no diagnostics, 90 s ceiling including startup; stop on Steam/auth failure without retry. Do not extend a run to complete this sheet.

## One short capture for the lead

1. **Identity.** Save a run alias, build, human faction, AI, difficulty, ordinary summer, match minutes and speed. Expect one **V2 | Bellicourt: Three approaches** card, west station text, custom preview. The generic V2 version, flag, loading screen or `::Loaded==` alone cannot identify working field logic. Check deployment against the [ordinary sheet](bellicourt-layers.md#lead--16-december-0554--ordinary-field-sheet); keep the five owners, not just icons. Stop on a wrong field, startup assertion, missing/extra control, unexpected prompt or script error.
2. **Offer.** Stay in pre-battle for the generic layout question (~5 script seconds). Save prompt, response, supply immediately before/after without other buys and actual pieces on the correct bank. Acceptance requests three inward bends, two Basics each; check each join, especially east/south. Decline is not construction failure. No bonus duty expected.
3. **Clock and control.** After battle starts, take two centre-clock readings several game seconds apart, unpaused, no modal or contested point, with visible world motion. A fixed deployment time is normal. If the world advances but the clear battle clock repeatedly freezes or disappears, flag timer/UI failure for investigation; don't diagnose an absent script from that alone. During a contest the clock can legitimately hold. Track one point through an actual, persistent owner change; confirm all five again, then get two decreasing readings once **all** contests clear. Keep the intervening frames. A cancelled contest can also resume the clock.
4. **Movement.** From the southern bend, follow one identifiable company from its bank across the dry strip at the Crossing to **beyond** the far lip. In parallel if feasible, follow a second along the dry northern Station flank across the axis, not back through the village. Compare with an attempted destination **in the cut** between Village and Crossing: record refusal, snap to shore, detour or actual entry; check a nearby clear-bank order works. Crossing via the deck after a detour isn't transit through the bed. Record before/through/settled positions relative to landmarks, not screen coordinates after a pan. None of these establishes arrival: a path line, flag change, disappearing unit, interrupted move or timeout. Keep the lower reach south of the deck separate if not observed.
5. **Reserves and opponent.** For one available reserve note requested lane, cost/cap, acceptance, actual edge appearance, first inboard position and actual arrival separately. Watch the two southern side entries near y −9220 (west M3 Home, east M8 Crossing); after a flip note any change in availability and whether a Home route still works. An icon or disabled purchase doesn't test pathing. Track an identifiable AI unit moving relative to fixed ground, entering from reserve or actively contesting; distinguish a newly spotted static defender. Setup and orders alone aren't battle movement. Fog or a short window means unknown, not idle.

Return only redacted observations with frame offsets, including failures, gaps and last reached phase. Keep private originals with the operator. Record a gate refusal separately from an attempted start.

## Count from owners, not colours or score

North up; coordinates below are **saved anchors**, not measured spawn locations. `SOUTH`/`NORTH` are chosen by command **Y sign**, not by faction name or where the camera faces. Human is Side A in either seat. On the ordinary control:

| Site in transcription order | Initial owner | Saved XY | Runtime name | Expected region suffix / bit index |
|---|---|---|---|---|
| West HQ | Allied (SOUTH) | −8620, −380 | `PLAYER_COMMAND_TRENCH` | Allied_Home / 26 |
| Station | Allied | −280, 8600 | `CAPTURE_POINT_ALLIED_01_000` | Allied_01 / 20 |
| Village | Central | 320, 400 | `CAPTURE_POINT_GERMAN_01_000` | German_01 / 23 |
| Crossing | Central | 0, −9220 | `CAPTURE_POINT_GERMAN_02_000` | German_02 / 24 |
| East HQ | Central (NORTH) | 8180, 420 | `GERMAN_COMMAND_TRNCH` | German_Home / 27 |

One vs two ordinary claims → **Allied 2, Central 3 of 5** with HQ. In human:AI order that is **2:3** as Allies and **3:2** as Central. First Allied Crossing or Village gain alone → **3:2**; Central Station gain alone → **1:4**; a clean reversal restores **2:3**. No majority win. These are reconstructed counts, **not** a read of internal counters. Exclude resets, progress alone, HQ polling, surrender transfers and simultaneous exchanges. Record a real counter separately if visible, with its scope; don't mistake the stock victory score or a point-only display for this tally.

## Recheck a private handoff

[check.py](../../tools/crossing_play/check.py), Python ≥3.12, standard library. Use the W23 directory containing `SHA256SUMS` **and** `V2/`, not the ZIP, installed mod, or a different revision. Under the normal heavy claim:

```sh
python3 -B tools/crossing_play/check.py "$HANDOFF"
python3 -B tools/crossing_play/check.py "$HANDOFF" --seat A < "$PRIVATE_TRANSCRIPTION"
```

First command checks only artifact identity. Second adds a consistency check of **one real sequence** (human `A` Allied or `C` Central). ASCII ≤4096 bytes, one space between fields: `frame event owners` plus ` MM:SS` only for `clear`. Use increasing integer frame numbers and five consecutive `A`/`C` letters in table order. Only transcribe directly established owners; never fill gaps from the expected opening. Sequence:

* `open` before any contest; at least two `clear` live samples before the first change.
* `flip` first completed non-HQ change; `held` later confirmation after progress clears; at least two further `clear` samples. Only include `clear` when unpaused, uncontested and spaced beyond the display tick.

Nonzero means incomplete or review required; keep partial evidence. Zero cannot authenticate frames, prove capture cause, Lua tally, timer rate, or route success. No synthetic transcript. If the clock or ownership isn't readable, report that directly.

## What the ordinary code can corroborate

Private paths below are relative to `V2/Data/` and shipped `ModTools/src/lua/`. **M** = `lua/MapScripts/FAR_20x22_MAP_03.lua`, **D** = `pglua/Design/Misc.lua`. Inspect existing redacted evidence only. Lua logs are normally off; don't enable debug tools. Absence of prints is inconclusive.

### Binding

`XML/V2_Fields.xml:3–19`, `Text/V2.csv:2–3` (UTF-16), `Art/Maps/ServerObjects/V2_BELLICOURT_00_ALLIED_CTRL.sob:39–96,130–187,327–374,625–672,923–970` (start markers, then children, not offset spawners); `…_SHARED.sob:145–2955,3123–3267` (magnets and region declarations); [sector mapping](../../tools/editor/cross_bundle.py#L72).

`luaversions/current/lua/MapScripts/V2_BELLICOURT_00.lua:2–49` overrides the base hook, checks teams, signs, identity and ownership, prunes empty slots, **then** assigns templates. Look for M:345–353 `MapData.TrenchDataNorth is:` through `SouthPlayer` with `TrenchTemplates.V2_BELLICOURT_00_TMP_{NORTH,SOUTH}_000` and `_PLAYER` variants. On this pinned version those four lines together indicate that the custom binding returned, **not** that later callbacks worked. Without logs, the right five owners, distinctive accepted bends and advancing clock together support the identification, not proof of exact hook execution. M:17 is earlier. M:518–572 prints `is in Region:` with `Capturable_Region_…` and first index only (D:901–906), not owner or complete overlap proof. Both saved starts say HUMANPLAYER; verify runtime rather than assigning seats from that tag. Manual p 59: 000 south, 001 north in skirmish, unlike historical mode.

### Tally and clock

D:1074–1116,1768–1795; M:307–340,441–514. `AFTER::Request_Instance_Settings` gives configured seconds, not a tick. Opening `HUMAN PLAYER INFO` / `AI PLAYER INFO` dumps **precede** counting and registration: zeros expected.

M:201–206,241–269 hides the designer list (including instance, Max/Owned) and shows the separate timer; `lua/UI/Tactical_UI.lua:16–29` binds both. M:1902–1920,2036–2067; D:1231–1278,1297–1324,1358–1414,1446–1484: pre-battle initializes display, battle starts `MainTimer`, ~1 s refresh, paused branch needn't update centre text. The printed `GAME_PHASE_TACTICAL_PRE_BATTLE` and `GAME_PHASE_TACTICAL_BATTLE` identify phase entry, not successful callbacks.

M:36–37,2244–2376,2425–2468,2489–2540: enemy `Attacking` can pause; `Captured` clears contest, dumps lookup **before** toggling lost state and updating both counts; holding all five triggers early timeout. Post-change player dumps there are commented out. Don't wait for final score dumps (M:2121–2124); exclude M:2562–2675,2779–2806 special cases.

### Audio

`lua/AI/TGWAI.lua:816–823`, `pglua/Design/AnnouncementManager.lua:131–136,173–178,275–282,348–354,413–426,516–549`. Conditional, deduplicated human advisor reaction on loss by original owner: possible `Announcing bark: EDSYSTEM_POSITIVE_EMOTION_3_…` for gain or `EDSYSTEM_NEGATIVE_EMOTION_5_…` for loss. The cue is generic, can be absent on retake and does not prove the count.

### Layout and AI

M:1897–1899,2025–2030,2729–2746,1621–1624,1735–1756: `HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01` choice 01 accepts, 02 declines. Compare success vs `Unable to construct` at individual centres (`luaversions/current/lua/TrenchTemplates/*PLAYER.lua:2–7`, identical AI requests; x −4780/+4820, y 8420/−1180/−9180 ±800). [Nominal](../../tools/editor/cross_stage.py#L42) 2 each, not proof of six purchases.

M:90–91,454–476 sends stock profile and layout; `TGWAI.lua:678–697,737–768,794–813` may switch to defence. Compare AI `Supply:` and `Supply after purchasing defenses:` against actual costs, reimbursements, `TOTAL TRENCH SPENDING` and each explicit `Supplementing` delta (`pglua/AI/PreBattleManager.lua:233,275,412,523,632–654,725–743`). A single reading or predicted minimum cannot establish whether a grant occurred. `pglua/AI/OffenseManager.lua:96–104,1562–1570` phase and dispatch prints don't prove movement.

## Why compare the two routes?

[Bean, ch XX](https://s3-ap-southeast-2.amazonaws.com/awm-media/collection/RCDIG1069560/document/5519057.PDF), pp 943–944, 974: open cutting to the south, ground over the tunnel at Bellicourt, high Riqueval road crossing. [Field notes and period sheet](../research/quentin.md); the broad playable deck is an abstraction. [Petroglyph manual v1.1](https://hosting.zaonce.net/thegreatwar/modding/TGW-MAP_Editor.pdf), pp 31, 59, 71–73, 80–81, 100, 252, 276–277, 293: spawn bands aren't ordinary flanks; side exits may switch; nearest usable spawn depends on type/player; visible Pit isn't walkable; logging, region indices and capture state vs current owner.

[Reopened field](bellicourt-layers.md#lead--16-dec--ordinary-private-smoke-candidate) and previous Lua checks cannot establish traversal. The [earlier route screen](bellicourt-layers.md#L52) gives equal nearest deck costs (12402 each) but a single shared crossing. Station has an independent northern approach (12568 west / 12986 east). These are graph costs with assumed exits, not elapsed time. Compare order-to-arrival and reserve availability on both routes at matching settings from each seat against AI; note whether a contested deck makes a northern diversion viable. If Village changes hands, watch M7: the earlier model predicts a large east-side detour. Record interruptions separately rather than averaging only arrivals. **Live samples Allied 0 / Central 0; no balance or calibration claim.**
