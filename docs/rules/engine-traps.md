when: before you touch mod Lua, XML, engine C++, UI, AI, maps or runner guards
paths: mod/**, engine/**, tools/lua/**, tools/runner/**, tools/maps/**

# Engine traps & hard-won invariants (build 17044257)

Active failure modes learned in play and code audits; do not rediscover them.

## Lua runtime, saves & VM boundaries
- Tactical and strategic VMs share no Lua memory; only documented engine reports or the bounded `V2Engine` KV bridge cross VMs (KV RAM is lost on process exit — persist durable state in the save).
- Campaign returns are reloads (`InstanceLog` restores saved state before settlement), and `Libs/SaveLoad.lua` restores functions without upvalues as bytecode: keep saved globals thin, import changing rules at call time, and never build closures/handles in saved state.
- Saved Lua strings longer than 253 bytes crash autosave (`P107d`, `P111b`): split persistent data into short plain rows (`V2/Store.lua` enforces 128 bytes per key/value).
- Never decode mailboxes, restart `Store` or issue omission requests inside loaded `Main` (crashed `P109e`): call stock first, register a one-shot frame handler, and unregister it before reading the mailbox.
- A second game `require` can re-execute a module (`P317a`): observe the exact module tables the entry uses and do not assume singleton init without a guard.
- Never shadow engine libraries, overwrite stock text, consume stock callbacks, or supply duplicate intro text keys (first entry wins and silently hides later corrections).
- Never call `PGServer.Modify_Player_Currency` twice or layer a Lua charge on top of a stock charge; a post-research or post-event notification cannot enforce a fee, and an unacknowledged request is never a receipt.
- `Mod_Log` / plain `print` lines can disappear on settlement or miss captured evidence; verify log visibility in the run output, and never treat silence as a pass or absence of a payment.

## Deep Front, carryover & trenches
- Never gate a field return on battle count (`P233a`, `P318b`): battle count belongs to a border, not the field, and two borders into the same `(region, depth)` can both start at zero.
- Never assume every region has four stars, or key damage/persistence by season, art file, attacker, visit count or map name alone.
- `home` is Allied and `away` is German even when Allied HQ is north; `Get_Is_Human_Attacker` (not Side A) sets the route role, and an opposite-bank attack must never turn a wounded trench or change who may pay to turn it.
- Never stack a full stock fill on top of a partial scripted write, retry an uncertain creation, or revive a wreck; never recreate or recharge surviving works from aggregate counts.
- At runtime never drop, move aside or auto-turn a work to fix bad geometry; never offer oblique trenches for paid turn (reverse footprint/socket order unproven).
- A refused or unreadable site cannot anchor a branch; a new work beside a wreck cannot inherit its connections; a new replacement ID never inherits permission for damage, sale or placement.
- Eligibility at handover never substitutes for rechecking custody at selection and sale; revoke deployment bindings on phase end before stock callbacks fire.
- Stock `Check_Weather` mud effects read the neutral terrain owner’s season, not the company’s (`V2_Ground_Frost.lua` mirrors winter once without touching either army or guessing a month).
- Stock persistence lists omit MGs, mortars, artillery and balloon posts even after a draw; do not infer a stock return from an AI rebuild, and never apply same-field persistence lists to a change of field.
- Never drop trenches because a flag or scar record failed; reserve bridge KV space for the next ticket and never remove another mod’s keys.

## Held Ground, battle scars & maps
- Never spawn `V2_HeldGroundNoBuild` notice/zone objects in play (`P233c` crashed before deployment); use the replicated capture-point mark (`client_held_ground.cpp`) and row 1 objective notice instead.
- Do not infer a server refusal from the orange client grid or a missing preview coordinate (`P238a`, `P241b`): compare snapped site, actual order, works and Supply separately.
- `FadeoutTime=0` on artillery surface FX accumulates craters without bound; cap lifetime/overlap for player builds and never ship scripted `Spell_Belt` craters or `V2_Craters.lua`.
- 160-metre scar cells cannot separate a river bank from a pontoon (`Pimprez`): keep hits in the record, filter drawing off surveyed waterways/bridges, and never move an edge shell hole onto untouched ground.
- An unreadable or oversized impact scan must never age scar history; `ScarBook` ageing must not double-age on save/reload or count the same shared-strip casualties twice.
- Do not substitute a flat donor TED’s auxiliary bytes for steep or wet terrain (`821` layer is not rebaked on an object save); removing a false boundary must never open a path through deep water.

## Battle AI, difficulty & UI
- Never call `TrenchIsValid` as a probe (it can evict); never attach speculative company listeners (registration failure can silence an existing callback).
- `TRIANGLE_TEST` selects a trench level only and gives no firing angle; validate accepted endpoints and facing before spending Supply.
- Reinforcement/purchase calls alone are not companies (`P317a`): match returned IDs against server creation and Supply, and never seize a company already reserved by stock.
- `MainTimer` pauses during any contested control point or HQ attack (`FAR_20x22_MAP_03.lua`) while the daylight label keeps refreshing from the same stopped timer: never infer elapsed game time from wall time or a stalled battle clock.
- A stock paid research upgrade reports success before the tech tree refreshes (`P320a`): bracket with live tree reads. A callback object can recur across same-turn attacks (`P321a`).
- Treat UI widget updates as re-entrant; build optional `DLL MODS` controls under a hidden parent and reveal only after attachment so a build error never blocks stock General buttons (`P239b`).
- On tactical return, campaign AI can overwrite `ModSettings` store before the map relay reports (`P234b`): read matching battle changes before publishing campaign values, and reject abandoned-battle changes on manual load.
- Never trust a menu screenshot as an applied AI setting (`P250a`, `P319a`): verify live server attribute/unit values, and never count shots fired before a toggle or targets that died at 5 HP as proof of a bonus.
- `SpecialUnit` marks guns, aircraft and tanks too — check tracked infantry type for infantry traits.

## Engine add-on & runner guards
- `engine/version.cpp` and `engine/version.def` are frozen; publish `version.dll` last and withdraw first, keep the journal outside run evidence, and never replace a stock file.
- A surviving mod/DLL journal blocks all launches; never copy public master onto a private setup or deploy runners from a moving worktree.
- Copy 1 `game-session` aborts on literal `STOP`, `crash` or `crashed` (case-insensitive) anywhere in phase logs — reserve those words and never write them in casual notes (`P233c`).
- Never put a new checkpoint name in `kept-saves.txt` before capture; match archive manager name and version before continuing a checkpoint (`P241a`), and never rename a player build to load a TEST save.
- A closed window or silent session is not proof zero programs remain; check process drain and never let a late observation cancel an earlier stop or let a restart reset a continuous hot Tctl interval.
