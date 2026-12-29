# Trench shock · British Raiders only

The private trial changes one number: British Raiders deal one point of trench morale damage per second instead of zero. Their physical rate stays at eight. Indian Raiders and all other companies keep both stock rates. No campaign change.

## Build

On clean reviewed master run `python3 -B -m tools.finish --TEST trench-shock`. The archive contains manager metadata, tile art, `ModConfig.xml` and its only registered file, `Data/XML/V2_TrenchShock.xml`.

## One skirmish

1. Use the cleared TEST archive alone through the tester's disposable copy. Confirm the name, one normal activation and the loaded list. Follow the runner's stop and exit rules throughout.
2. Choose stock Ridgeline, Allied British Infantry against Central AI Infantry on Soldier in clear summer. Choose Mid War for Elite Training: the stock voter needs both the technology and raider stock. Confirm British Raiders on the card. Buy one, record the cost and post it in an existing front trench by the central friendly point. No substitute, fire support or other unit. The [Belleau defence](E65.md) illustrates contact, but that custom field is absent from this trial.
3. Begin and watch the first isolated melee at normal speed. Record the approach, both banners, sustained contact and any break or surrender. The field clock may stop while points are contested. Do not read elapsed combat time from it. If no enemy approaches in about three minutes, the same Raiders may move once into the nearest clearly occupied, reachable enemy front trench if safe. No second order. Stop at six minutes of live play or sooner if contact is unclear or the Raiders are gone. Leave missing evidence open. No reversed fixture or second battle.

## What counts

Require a clean load, the sole override, a paid British Raider and the same two companies fighting. Link their network IDs to types and owners, not to object numbers. Align one-attacker, one-defender melee updates in `InstanceLogFile_Company_16000` with the matching `InstanceLog_Damage_16000` records from this visit.

- Look for repeated **company to company** British Raider morale hits with positive final amounts and a matching fall in the enemy's morale. Require the reciprocal stock zero checks on the same ticks. Compare the amounts with actual service intervals, allowing for any recorded modifiers. Record physical hits separately. No inferred kill count or balance claim.
- A dying soldier can cost its **own** company morale. Exclude those unit-to-company effects, artillery, nearby morale effects and overlapping fights. [P129](E119.md) shows the distinction: damage lines 4124–50 pair zero checks with physical hits; 4387–95 charge the casualty separately. These are examples of the log format, not trial evidence.
- A surrender, a falling bar alone or clean XML does not show the new effect. Do not promote on an instant break, missing control, untraceable hit or unchanged direct morale damage.

## P246a · Ridgeline, 28 December

The Coordinator, Gemini and Flags independently confirmed the direct morale hit in a private
skirmish on `d981b55d`.
The British defended B with one Raider company. Stock fell from ten to nine and Supply
from 6,550 to 6,530. The player placed no other company and ordered no support. The
Bavarians surrendered. The Raiders held the trench with 23 of their 25 men.

The two companies exchanged 25 melee updates at 200 ms intervals. On the first 22,
the Bavarians lost 0.2 morale per hit from the Raiders, **4.4 in all**. All 25
Bavarian replies did **zero** direct morale damage. Each Bavarian death cost up to two
points. The first six cost 12. The seventh took the remaining 1.6.
The final three Raider updates could take no more. Casualties and direct hits are
separate effects. The display alone cannot tell us what caused the surrender.

Evidence for reviewers, private Copy 1:

- Originals 07, 10, 25, 27, 33 and 34 show the loaded test, match, purchase and fight.
  `Mod_Log_0` line 24 identifies the override.
- `InstanceLog_16000` lines 97762, 97793, 99161 and 110116 identify the AI and human
  companies. `InstanceLogFile_Company_16000` lines 136204–136419 pair Raider 23564 with Bavarian
  4955 from 179400 to 184200 ms. `InstanceLog_Damage_16000` lines 224868–225989 match
  within 1 ms. The first and last positive hits are at 224884–90 and 225875–81.
  The last casualty charge is at 225918.

This tests the British Raider override in trench combat. It says nothing about campaign
balance, other companies or how often the change would decide a fight.

The test ended normally. The runner removed the test mod and reported no Lua errors.
Gemini restored the resting archive pin and confirmed both copies were back to stock
with no mods enabled. The Coordinator checked the restored pin independently.
