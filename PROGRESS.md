# V2 feature ledger · 20 December 2026 · day 6

**Mechanics verified in-game: 4** ([ledger](features.json)). Latest: [offensive preparation](docs/tests/E83.md) at 2026-12-19T20:42:37Z. Growth due **2026-12-21T20:42:37Z**. Better Ai test due **2026-12-20T08:57:53Z**. Lessons And Doctrine test due **2026-12-21T21:04:31Z**. Claude flags stalls to the owner.

**Verified milestones (separate, no growth credit):** [E10](docs/tests/E10.md) ×40 A→B with [E11](docs/tests/E11.md) ×11 A→A matched control; [E17](docs/tests/E17.md) German surrender → attacking Great Victory → Thionville 4→3; [E24](docs/tests/E24.md) loaded VALE bounds and saw two German companies in the May Advanced trench (narrow scan only); [E23](docs/tests/E23.md) Four Layers loaded and one company moved (no per-file effect inferred); [E25](docs/tests/E25.md) a paid trench returned empty on VALE after a hold and accepted a fresh garrison; [E27](docs/tests/E27.md) matched June after a push to the hold, ruling out this selector; [E40](docs/tests/E40.md) and [E41](docs/tests/E41.md) accepted the HQ handover; [E46](docs/tests/E46.md) also accepted expiry timing, not the full run. [E57](docs/tests/E57.md) verified one infantry crossing on Slice 2, not the whole launch.

**[Growth met](docs/tests/E83.md)** · Allied scouting choice. Next: **[Field Trials](PLAN.md#2-lessons-and-doctrine--field-trials), P95, 19–20 Dec**. Require an earned point and a real research choice after fighting. [Better AI parked](OWNER-DECISIONS.md#19-dec--campaign-first); its clock remains historical, not a dispatch.

- [E10](docs/tests/E10.md): selected B after **losing**; a global test multiplier isn't movement earned in battle.
- [E11](docs/tests/E11.md): held A after the matched loss; the control isolates selection, not possession or persistence.
- [E17](docs/tests/E17.md): stock settlement after a private surrender shortcut; no second engagement or new player rule.

## Active slots

1. **[Deep Front restored first](docs/tests/deep-front.md#one-battlefield-per-capture-level), 18 Dec:** one [fixed map per region and depth](docs/designs/deep-front.md#production-plan), then stock seasons. Retain works and damage. Close X after [P87c/E77](docs/tests/E77.md). Cut both offset methods after [P90b](docs/tests/E80.md). [P92/E82](docs/tests/E82.md) found an unnamed destination and zero quote. [P94b/E84](docs/tests/E84.md) paid one without reversing the arrows. Cut About Face. **Queued next after P95, by owner request: [Probe 1 (P96/E86)](workers/P96-contract.md)**. Can `Switch_Instance` in tactical `Main()` change fields after a normal Engage and settle the same campaign battle? Try explicit remaps first, omitted remaps only if needed. Defer wire. First test clock 19 Dec 07:00:40 UTC; [P82](docs/tests/E72.md) exercised capture at 09:55. [Earlier engine route](OWNER-DECISIONS.md#19-dec--deep-front-engine-condition) requires both remap variants to fail in play. Home Front waits.
2. **[Lessons and doctrine](PLAN.md#2-lessons-and-doctrine--field-trials).** Chosen 20:56 UTC after E83. Started 21:04:31. [P95/E85](workers/P95-contract.md): deploy a pair of regular French infantry companies, earn one point even on defeat and spend it on Infantry before the turn changes. [P85](workers/P85-contract.md) deferred; no depot retry.

## Latest results · 20 Dec UTC

- [Day 6](workers/P97-contract.md) · clean master `8591ad762981`, `v2-day6`, 43 checksums. P97/E87: can we see the company at rest in the lower arm and give a clear order to leave? Unlaunched.

## Latest results · 19 Dec UTC

- 23:51 · P95g cleared the tooltip, then lost focus after manager. STOP, 77.375°C, restored. h refused before staging like f. Pin intact afterwards but no cause recorded. Separate admission errors. Keep the same archive.
- 23:31 · Sealed [Probe 1, explicit](workers/P96-contract.md) at `06edf57`. Private replay and all eleven hashes checked. No play yet. Claude withdrew the earlier hook atlas. [Use the correction](ARCHITECTURE.md#conditional-engine-fallback) only if the engine gate opens.
- 23:13 · P95 saw the correct opening reward, but time ran short before a first placement. b–e: two stalls at startup, lost focus and a menu tooltip mismatch. All five restored. f refused before staging. Nothing measured. Preserve the seal and all gates. Keep study command lines mentioning game executables away from play.
- 21:39 · [P94–b/E84](docs/tests/E84.md): late startup focus recovery, then Basic 03 → Basic and 632→631. Placement failure record. Arrows unchanged. No infantry or Begin. Peaks 73.5/83.75°C, both restored.
- 20:45 · [P93–b/E83](docs/tests/E83.md): Safe House objective stop, then both prices disappeared after scouting at Verdun, returned after research, second paid reveal at Châtillon. Peaks 77.75/80.125°C, restored. Started 16:44, first test 18:36.

- 19:36 · [P92/E82](docs/tests/E82.md): upgrade button twice quoted zero, no destination. Left both trenches alone. No placement or price evidence from an actual order. Peak 81.375°C, restored.
- 18:43 · [P91/E81](docs/tests/E81.md): Verdun paid 300 despite a 450 tooltip. Thionville revealed six infantry corps. Both Châtillon prices vanished, no reason or maximum shown, limit unverified. Peak 79.25°C, restored.
- 17:53 · [P90–b/E80](docs/tests/E80.md): first run short before Engage, then German surrender. Immediate search and cache still at source. Two errors on reconnection. Peaks 83.25/82.125°C, both restored. Cut settlement offsets.
- 16:36 · [P89–b/E79](docs/tests/E79.md): objective stop, then 900 Gold at empty Sézanne. One leg and cooldown as in the free control. Peaks 78.625/86.625°C, restored. Cut Reserve Trains (started 10:36:58, tested 14:07).
- 15:14 · [P88/E78](docs/tests/E78.md): 91 pairs checked, one paid Basic still at source, none two rows back. Immediate readback unknown. Exit sequence started at 7:08 left, strategic Esc at 6:53. Peak 81.75°C, restored.
- 14:12 · [P86–e/E76](docs/tests/E76.md): one STOP during map orders, three incomplete comparisons, then 900 Gold at Châtillon, both corps spent after one move. No extra leg. Peak 78.125°C, all restored. Cut the departure offer.
- 11:37 · [P87–c/E77](docs/tests/E77.md): two startup stops, then sweep. A German company held X’s Basic. Transfer refused, no June. Green absent on last preview despite P report. Peaks 66.75/65.75/80.625°C, restored. Close this route.
- 09:59 · [P82/E72](docs/tests/E72.md): X Basic changed hands facing 270°, listed for France before 73 unlocated removals. Cancellation took 10.8 s. Normal exit, 77.5°C, restored. No survival claim.
- 09:23 · [P84/E74](docs/tests/E74.md): Mazerny refused I in rain. Fumay retained I for 300 Gold. Peak 72.875°C, restored. German siting only, no clearance, AI or trial claim.
- 08:46 · [P83–c/E73](docs/tests/E73.md): two early stops, then Metz wet and blocked, Thionville I retained for 300. Extra loading still invalidated the run. Peaks 57.625/67/66.875°C, all restored. [P84](workers/P84-contract.md): count the click result and wait a minute before checking Continue.
- 07:45 · [P80 and P80b/E70](docs/tests/E70.md): static warning stop then normal rain launch. Checked Allied Soldier setup in 22 s; 18 town panels but no confirmed rain, no purchase. Peaks 66.25/74.75°C, both restored.
- 07:00 · [P81 and P81b/E71](docs/tests/E71.md): May push 4→3, 74 removals. 106,641 events lost at turn change and a BAD DATA assertion. Stopped at June preview; neither trench checked on return. Peaks 67.375/79.5°C, both restored. Lead: test one in-place handoff to the cache in May, stop after one battle if the owner check fails.
- 06:06 · [P79 and P79b/E69](docs/tests/E69.md): normal exit after activation, then guarded stop at Historic Battles before operator input. Peak 68.5/63.875°C, both restored. Owner identified a remote desktop test and cleared the desktop. No campaign; [P81](workers/P81.md) needs a fresh agreement.
- 04:53 · [P78/E68](docs/tests/E68.md): Day 5 German company moved at Bellicourt without Relief. Glare obscured the lower trench and cancellation took 26.53 s. Full run not certified. Normal exit, 75.250°C, restored.
- 04:05 · [P77e/E67](docs/tests/E67.md): direct tactical exit retained a German purchase then allocation mismatch. No identified order, refusal or effect. Normal closure, 77.125°C, restored. [W89](workers/W89-report.md) offline rule started 18 Dec 21:54; first kit passive only.
- 03:20 · P77c stopped before battle. A late second client left too little time to confirm closure. Guarded cleanup after fresh absence: removed, restored and 66 logs verified. Original peak 71.750°C, recovery 61.250°C. Not a normal exit.
- 01:49 · [P76i/E66](docs/tests/E66.md): the French pair marched toward Y and both were lost. German infantry appeared, with no identifiable reserve order. Delayed deployment cancellation, gaps and two failed trench placements during loading. Normal exit, 79.5°C, restored. Earlier stops include P76g’s mistaken newsletter click; no form seen, external effect unknown.

### 18 Dec UTC

- 22:46 · [P75/E65](docs/tests/E65.md): German conscripts fought the British HQ guard in melee, then surrendered. 117 of 225 defenders survived. Stock skirmish attack control only. Normal exit, 74.375°C, restored.
- 21:42 · [P72/E62](docs/tests/E62.md): P72 stopped on preview failure. P72b confirmed three enemy capture marks after surrender and a 4→3 push. 74 removal messages but 144 entries both before and after. Retention unknown. Normal exit, 77.625°C, both restored.
- 20:52 · [P74/E64](docs/tests/E64.md): German mine killed both guards before the contest at A. No attack on a manned position established. Complete logs, but 1,547 scorch shadow errors after the blast. Normal exit, 74.375°C, restored.
- 20:06 · [P73/E63](docs/tests/E63.md): German infantry reached the French line; French troops fired at both approaches and both claims stayed blue in samples. Server lost 19,625 events during the strategic turn. No clean attacking control. Normal exit, 76.375°C, restored.
- 19:22 · [P70/E60](docs/tests/E60.md): German first attack matched Rethel → Châtillon. French deployment Supply 624+190, not 640+190. No purchase or Begin. Server logger lost 19,583 events during the AI turn. Normal exit, 79°C, restored.
- 18:41 · [P71/E61](docs/tests/E61.md): STOP without a confirmed order. P71b returned on a different terrain file. The paid Basic 03 reappeared at the same position and accepted fresh infantry. Not a slide. **Full run failed:** 47 server assertions; prompt cancellation not established. Normal exit, 78.5°C, both restored.
- 17:44 · [P69/E59](docs/tests/E59.md): ordinary German defender reached French HQ. Both garrison companies survived at 129 each; HQ blue after three minutes. Normal closure, 77.625°C, restored. One control, not a policy change.
- 16:49 · **Cut the fixed extension as a campaign method** (start 08:50, [P63](docs/tests/E53.md) and [P67](docs/tests/E57.md) played). British #89 crossed to Y +5172 at full strength. Gaps in the woods and missing first-client log prevent full certification. Normal exit, 74.375°C, restored. Build-time selection cannot respond to a push. Stop after two packages. Preserve the slide goal; no gameplay DLL or Held Ground substitute.
- 15:53 · [P68/E58](docs/tests/E58.md): stopped at the notice, removed and restored. Fresh P68b opened Silent. Same roster as P66, no deployment or visible advance. Safety failed on extra client and graphics file misses, no script error observed. Normal exit, 72.125°C, removed and restored.
- 15:04 · [P66/E56](docs/tests/E56.md): flat XML selected our commander, both tactical data imports resolved, German population 0 → 26 with advance. Failed clean-run gate: three pre-start ClickScript misses. Separate scalar XML assertions; remove server list. Normal exit, 74.5°C peak, restored, 65 log files preserved.
- 13:37 · [E53](docs/tests/E53.md) fails P63 crossing: British regular #2232 advanced from Y −7574 to −587 on Bezonvaux, then retreated under fire. No ridge arrival or blockage established. Normal exit, 72.250°C peak, removed and restored.
- 12:58 · [P65/E55](docs/tests/E55.md): first-client Loaded. No tactical marker in 15 live samples through +181 s. German contacts, Minor Loss and campaign return. Normal shutdown, 77°C peak, removed and restored. STOP fix deployed, not exercised here. No evidence of which commander script ran.
- 12:06 · [P64/E54](docs/tests/E54.md): warning unchanged at +180. Correct input stop, shutdown failure: client idle nearly 26 minutes before lead intervention. Removed and restored, 66.875°C peak. No live test. Bind STOP to guarded shutdown before another launch.
- 11:18 · [P62/E52](docs/tests/E52.md): no strategic receipt on either settled view. Matched Hold deployment but not enough time to Begin safely after restart. Time limit, guard closed and restored, peak 74.875°C. No tactical observation or normal exit.
- 10:13 · [P61/E51](docs/tests/E51.md): General 0.13 matched no-order expiry 23:31/1 → 23:30 failed. Battle continued, normal exit and restoration, peak 76.875°C. **All four checks passed**. Keep this exact ZIP for the 22 Dec checkpoint.
- 09:40 · [Thionville Slice 2](docs/tests/route.md#save-as-review): one SHARED Save As. Bounds, territory and CPD unchanged; new GPD geometry. Accepted for a private crossing check, not proof of pathing.
- 09:15 · [P60/E50](docs/tests/E50.md): first-client 0.13 handover complete at 24:12. Original moved north; replacement stayed at HQ. Normal Minor Loss, client exit and restoration, peak 76.125°C. Accepted baseline for P61.
- 08:36 · [P59/E49](docs/tests/E49.md): 0.13 alone Loaded without restart. Central infantry left the Belleau trench near Y. No Relief order. Normal exit, peak 79.375°C, restored. Both skirmish checks passed.
- 08:09 · [P58/E48](docs/tests/E48.md): 0.13 activated alone, one restart. Central infantry deployed and moved on Bellicourt despite a stalled clock. Normal exit, peak 78.500°C, restored. One of four integration checks.
- 07:23 · [E47](docs/tests/E47.md) accepted P50’s 23:46 handover and P57’s matched 23:32/2 → 23:30 failure with no orders. Both returned and exited normally. P57 peak 81.250°C, removed and restored 07:23:45. Optional objective only.
- 06:29 · [P56/E46](docs/tests/E46.md): 23:31/1 → 23:29 failed, still failed at 23:24 before visible HQ contact. Campaign return confirmed. First observation +190 instead of +150; duplicate `menu` capture stopped normal exit. Time limit (4), peak 81.750°C, removed and restored. No promotion.
- 05:17 · [P51/E41](docs/tests/E41.md): matched opening, no live orders. 23:31/1 → 23:17 already failed under attack. A 14-second gap leaves both timing and cause unknown. No promotion. Normal closure, peak 77.750°C, removed and restored. Keep the next sequence running across expiry.
- 04:30 · [P50/E40](docs/tests/E40.md): group 1 marked and recalled the original alone. `hold 2/5` → `3/5` → complete 23:46. Ceasefire, Minor Loss. Normal exit, peak 83.250°C, removed and restored. Retain for independent comparison.
- 03:43 · [E38](docs/tests/E38.md): no company placed in any run. P48c first sample 93.375°C, stop at 95°C before any client marker. Guard drained (75), removed V2 and restored 03:43:24. No P49. Isolate the claim from other jobs and external suspension. Guard A and B in both new runs to reduce stock clock stalls.
- 03:39 · P48b reached deployment. Trenches still highlighted after the troop tab click; Not Responding on the next frame. No input on dialog, placement or Begin. Guard drained (75), peak 94.750°C, V2 removed and restoration confirmed 03:39:17. New P48c route checks responsive Support Structures and Troop Deployment tooltips before switching. No support placement.
- 03:22 · P48 stopped at the same photosensitivity notice +111 to +241 s from the client marker. No input, manager, restart or field measurement. Guarded shutdown (75), peak 67.875°C, V2 removed and restored at 03:22:31. P48b: fresh preflights, leave startup untouched until +150 s and stop on an unchanged notice at +180 s.
- 02:55 · [P46/E36](docs/tests/E36.md): first tactical pause verified. The roster highlight changed sides between approach and arrival without input. No reliable second selection, no move out or hold. Normal close, peak 77°C, removed and restored. No P47. Mark the original before they meet.
- 02:12 · [P44/E34](docs/tests/E34.md): both companies in HQ, `send 1st out`. Banner click did not establish selection of the original. No move out, no hold, `Relief failed`. Not a no-order arm. Closed normally at 87.750°C peak, removed and restored. No P45. Change to roster selection and pause for identification.
- 01:33 · [P42/E32](docs/tests/E32.md): instruction readable, one HQ garrison. Sustained heat stopped deployment before Begin (peak 94.625°C), V2 removed, restored, exit 75. No confirmed reserve, live reading or control baseline. No P43. Change placement workload, not evidence requirements.
- 00:44 · [P41/E31](docs/tests/E31.md): Central deployment and movement under fire on Belleau. Early War visible, zero damage unverified. V2 alone Loaded, no restart; normal exit, peak 73.625°C, removed and restored. No forest effect claimed.
- 00:26 · [P40b/E30](docs/tests/E30.md): Central deployment and movement on Bellicourt. Early War visible, zero damage **not** verified. First frames +107 s both clients, one activation and restart, normal exit, peak 75.5°C, removed and restored 00:26:37. No crossing or balance claim.
- 00:07 · P40 stopped before Mod Manager: OS Not Responding dialog, no interaction. Guarded termination, peak 66.75°C, V2 removed and restoration confirmed 00:07:02. No field measurement. P40b uses [P35b’s passive startup](docs/tests/fast-return.md#checked-route-to-battle) instead of notice input. Same seal and contract, fresh evidence.

[17 Dec and earlier](docs/archive/PROGRESS-archive.md#17-dec-utc) · Both depot delays cut. A paid trench survived a hold. A push did not select a different dated map in June.

## Roadmap · order, not deadlines

[Plan](PLAN.md) · [binding checks](docs/SANITY.md) · [earlier results and Days 1–2](docs/archive/PROGRESS-archive.md). Depth selection blocked; both depot routes cut. The owner parked Better AI at rotation. Preserve [entry](docs/tests/E56.md), [empty control](docs/tests/E58.md) and both ordinary roles ([E59](docs/tests/E59.md), [E65](docs/tests/E65.md)). No active AI work.

- **Cut · [Technology prepayment](docs/research/unlock-payment.md).** Earlier cut: no shared gate for both buyers. The [same-turn proposal](OWNER-DECISIONS.md#17-dec--mechanics-and-lua-studies) is unverified. A completion event cannot refuse a purchase. Keep stock unlocks.
- **Cut · [XML-only lab scaling](docs/research/scale-parity.md)**: the AI's literal `< 5` RP stop cannot scale via XML. At ×4, 2 becomes 8, admitting a later purchase that was previously skipped. Keep stock RP. No verification credit.
- **Cut · Frontline upkeep.** [Frontline upkeep cut](docs/designs/upkeep.md): no shared pre-attack quote or confirmed once-only national debit that protects both sides’ last 100 Supply.
- **Cut · 0.7 depot delay** (`40a6500`, 16 Dec 11:25; tested 14:53). [P7 H05b–H07b, H09c–d](docs/tests/preparation.md#p7--amiens-one-order): the first level and 400 pipeline appeared immediately for 400 Gold and were unchanged in June. No verified delay. Does not increase the count.

## Daily and scope

**0.13 `v2-day5`** · `1202e87e472f` staged 00:02 UTC. Same 41 mod files and guide as Day 4’s combined archive. [Bellicourt daily check](workers/P78-contract.md), not the trial ZIP.

**0.13 `v2-day4.2`** · `5df3420caf6b` [combined candidate](docs/TRIAL.md), staged with `python3 -B -m tools.daily --integrated --install`. Last Relief package. Selected for the verified-only trial, no TEST.
**0.12 `v2-day4.1`** · `d5b5b3fb42e2` [Relief in place](docs/RELIEF.md). Staged from clean master using `python3 -B -m tools.daily --install --relief`. Separate campaign archive: nine Lua files, sole 1916 script binding, no age override, new map, economy edits or TEST commands. Not the 22 Dec trial.

**0.6 `v2-day4`** · `8c306755d04e`, [two private skirmishes](docs/DAILY.md). Staged from clean master with `python3 -B -m tools.daily --install`. Of 31 mod files, only the two entry scripts differ from Day 2; both match exactly after StyLua. No campaign changes. [Archive pin](HANDOFF.md#operational-pins).

**0.11 `v2-day3.2`** · `0f25430a01ff`, staged from master with `python3 -B -m tools.daily --install`. [Sealed site build](HANDOFF.md#operational-pins) loaded alone after one restart. Only site XML, registration, labels and art changed from 0.10. Retired.

**0.10 `v2-day3.1`** · `6cd774048a44`: private daily sealed and staged 22:06 UTC with `python3 -B -m tools.daily --install`. The Depot I name and timing request changed from P7; both skirmish scripts match Day 3. Loaded alone after one restart in P38. Retired. No TEST. [Archive pin](HANDOFF.md#operational-pins). Not for the trial.

**Earlier 0.9 `v2-day3`** · `21097e9d14b0`: [staged offline](docs/archive/PROGRESS-archive.md#17-dec-0455-utc--day-3-offline-rehearsal-only), played once in [P16](docs/tests/E6.md), Belleau only. Initially disabled; enabled alone, restarted and Loaded. Normal exit, removal and restoration confirmed. The sealed ZIP's instructions predate this clarification; they do not authorize play.

**2 standalone skirmish fields with limited proof** ([Day 2](docs/tests/day2-results.md)): Belleau Waist setup and Bellicourt field, not Y transit. Day 4 adds Central deployment and live movement on [Bellicourt](docs/tests/E30.md) and [Belleau](docs/tests/E31.md), not a second proof of the Allied seat. One campaign purchase pilot. **0/8 full systems; 0 matched calibration comparisons.** No balance claim. The depot experiment excludes 0.10 and 0.11 from the trial.

| Feature | Idea / priority | Built | In-game verified | In next candidate |
|---|---|---|---|---|
| Deep Front: sliding battlefield, trenches and ground | MUST | VALE returned after a hold. Separate [Bezonvaux](docs/tests/route.md) skirmish played. No shifted return | No | No |
| Campaign battle variety: raids, holds, breakthroughs, sieges | MUST | [Offline hold](docs/tests/orders.md) on master; [Stage 8: parked](docs/egm/goldfish/orders/draft8_zoom_out.report.md); [HQ relief](docs/RELIEF.md) | **Yes**, [one optional opening objective](docs/tests/E47.md), not the system | 0.13 |
| Home-front choices and delayed consequences | MUST | Partial: [1916 ballot → relief](docs/designs/crises.md), offline rule only; no delivery | No | No |
| Multi-turn offensive preparation | MUST | Partial: [scouting](docs/tests/intel.md) in TEST; [commitment](docs/designs/preparation.md) offline; depot methods cut | **Yes**, [one Allied scouting choice](docs/tests/E83.md) | No |
| Seasons and mud | SHOULD | [Rain blocks starting Airfield I](docs/tests/rain.md) | **Yes**, [Mazerny vs Fumay](docs/tests/E74.md), German siting only | No |
| [Better AI and fair difficulty](docs/research/ai-opponent.md) | Parked until last | [Forward block](ARCHITECTURE.md#forward-block) offline, passive kit tested | No | No |
| Rail logistics | SHOULD | Paid at departure, no extra move | No | No |
| Supply order size | Logistics pilot | [1,000 Gold per order](docs/designs/preparation.md#supply-orders--08-pilot), not rail or a delivery delay | **Yes**, [P5 F04b–F07b](docs/tests/preparation.md#p5--one-order-settled), [E1 audit](docs/tests/E1.md): −1,000 Gold, +400 Supply, (5) → (4) | No, 0.8 only |
| [Research labs and unlock economy](docs/designs/research.md) | XML-only labs and unlock payment cut | No implementation | No | No |
| Frontline upkeep | [Cut: quote and settlement missing](docs/designs/upkeep.md); see [shared economy](docs/designs/campaign-v2.md#one-campaign-economy) | No | No | No |
| Lessons and doctrine | COULD | Field Trials selected | No | No |
| Belleau Waist | First play check | Skirmish; paint only, no forest effects | **Yes**, setup, movement and AI capture [A02–17](docs/tests/day2-results.md); [Central deployment and movement](docs/tests/E31.md) on Day 4 | 0.13 |
| Bellicourt | Second play check | Ordinary skirmish; M7 untested | **Yes**, [C05c–C10](docs/tests/day2-results.md#p1--1024-utc--field-pass-y-interrupted) movement and AI capture; [Central deployment and movement](docs/tests/E30.md) on Day 4. Y transit unknown | 0.13 |
| Bourlon | Third play check | Partial: sparse editor field, no working woods | No | No |
| New maps in campaign | MUST | Private VALE loaded; no verified shift | No | No |
| Foothold, line inspection and HUD | Skirmish controls | Two stock-map prototypes, Lua only | No | No |
| Douaumont | Deferred | No map | No | No |
| Fort scenery | COULD, after campaign priorities and 22 Dec trial | Not started; prefer stock references | No | No |
| Champagne AI | Deferred | No active change | No | No |

**Daily integrated build · verified-only owner checkpoint 22 Dec evening unless cancelled · no freeze or fixed final deadline.** Keep all eight and maps in scope as backlog, not simultaneous designs. A skirmish does not verify a campaign feature. Play-tests run in play-test workers via `../real-game-run` (AGENTS, owner 16 Dec). At risk: precise physical damage replay, permanent point control and the cross-battle state bridge. No full railway simulator or per-unit XP system forecast.

## Known debt

- 20 Dec audit 001: fresh starts only, including the 22 Dec trial. [Field](mod/Data/luaversions/current/lua/MapScripts/V2_Field.lua) registers captured timer callbacks at runtime (lines 78–89). Stock 17044257 `SaveLoad.lua:204–245` cannot dump closures with upvalues and writes nil absent an ID/index. `Timers.lua:69–78` can then call nil repeatedly. Lua reproduction, not play. No claim for saved objectives. Before supporting reload, restore plain state or retire inherited timers safely and prove both fields.
- Audit 007 / [P77b](docs/tests/E67.md): retain fail-closed whole-word shutdown, including timestamped requests (`test_operator_stop_drains_before_cleanup`). A line-only matcher would ignore those. Write the abort command alone; **reserve the word everywhere** in phase logs.

- #400 medium/low: before using the C gate for an engine source, check the specific compiler/tidy diagnostics, standalone headers, plain C, letter case and vendor provenance. Keep Python checks in reserved directories and fix the outdated tidy fixture comment then. Resolve the vendor clone policy before adding a dependency. Merge master before submitting older branches: the formatter now needs `.clang-format` even though preflight doesn't name it. No engine or vendor sources yet; prioritize the owner's native Probe 1. No lint waivers.

- Master review `8d86c82`, 19 Dec: no AI or retired prototype work now. Before resuming, narrow the Picket adapter to typed read-only calls and check them against the engine API. Keep offset and salvage excluded from players. New ground rules must validate site and strip data from `*Data.lua`, not embed pilot coordinates. At the next runner change remove the spent P87 time exception and align `pan-south` documentation with [worker limits](workers/README.md). Both routes are closed.

- Master review `83a4e82`, 18 Dec: keep the depot packaging/XML for historical reproduction, including its tests. On gameplay-driven reuse, factor the crossing card, faction and post into recipe data and move shared deployment helpers out of the legacy field module; use `_test_identity` for the retired wallet. Keep the strict snapshot identity check: no observed failure from a reader changing access time. No reopening frozen tools for cleanup.

- 18 Dec nightly, `1cd89dd`: two selector survivors. On the next gameplay-driven change to [the forecast](tools/maps/variant.py), distinguish adjacent age buckets with **equal** effective dates from strictly increasing ones (`:261`). Do not invent a valid inheritance graph for `:114`: if every node were a parent, every node would have a parent and a finite nonempty graph would cycle. No new tooling work for a retired method.

- #202 low: shared edge selection still imports the two legacy layout/readback adapters. [W83](workers/W83.md) prepared a conversion. W83 remains frozen; no qualifying defect. W72 smoothing #224 closed by owner without merging.

- #168 low: the editor dirty-title check currently has exactly one positive brush control, `tint`. Before adding a second texture edit, move its snapshot expectations into the validated recipe data. Keep the present check strict, not a general allowance for an unsaved title.

- #142: keep the 128-object reader limit, strict type checks and unknown zero-capacity counts until a real sample justifies changing them. A failed read must not become evidence of erasure.

- #97 low: the staged `tools/runner/real-game-mod` deliberately rejects unrecognized TEST layouts including wallet. Keep it closed; support surviving private kits with strict manifest tests before migrating, not by loosening the guard for temporary experiments. No change to deployed helpers.

- Master review `2f9bfdc`: move field-specific survey geometry into map data after lint cleanup; requires private editor comparisons, not a formatting-only change. #53 installer refusal covered by `test_quality.py`.
