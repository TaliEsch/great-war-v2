# M1 · which commander opened? · private only

[P66 contract](../../workers/P66-contract.md). One offline Belleau skirmish, never campaign, save, daily, publication or manual install. Under heavy, clean reviewed master only: `python3 -B -m tools.finish --TEST duty`. Admit only the exact tag, hash and `V2_TEST duty` alone Loaded. **Not** `entry` or `silent`.

The personality edit failed in P62. Instead use the same user Lua path rule as the working map script. The private packer reads the pinned build 17044257 `ModTools/src/lua/lua/AI/TGWAI.lua`, retains every byte, then appends one `require('AI.V2_TESTDuty')`. The target has only a comment. Do not import the entry from itself. No manager edits, additional XML, company data, engine library shadowing or strategic change. Only this local TEST archive contains the game script; never distribute or commit it.

`SampleMods/CampaignMod/Data/XML/ModConfig.xml:5–21,338–342` describes same-name preference and the user Lua directory. Its empty `AdditionalAIScripts` list describes additional server scripts, not which player might own an AI callback. Do not combine these routes. The `pglua` probes in the engine logs do not establish overrides or a safe way to replace framework libraries.

The two records serve different purposes. `Init/Setup.lua:207–226` and `Utils/Sandbox.lua:355–373,423–437` under `lua/pglua/` distinguish a main file (`loadfile`) from a user module (`ReadTextFile`). In the server battle window check:

1. A `Mod_Log` alternate resolution to the mod's tactical `AI/TGWAI.lua`, then `InstanceLog` binary open (`Internal_Open_File`, `mode=rb`) of that **mod path**, not `Data/Scripts` stock. A mode `r` attempt is not a receipt.
2. Separate alternate resolution of `AI/V2_TESTDuty.lua`. Only the final line of that entry requests this file. Do not require an `rb` for a user module. Check both instance error logs. A lookup alone does not prove the module completed.
3. [F/S/L](wallet.md), deployment and normal live play. Use the unchanged [E19](E19.md) field and wallet. The first German roster can vary. Do not infer spending from population, or AI origin from movement.

Do not pool old log sessions, seats, activation or restart windows. Hash-check the entire private capture. Report file and line references, not raw messages. Only after independent confirmation consider a separate empty tactical entry on this exact path. No AI behaviour or campaign claim here.
