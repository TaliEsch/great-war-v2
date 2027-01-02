# The whole front · P324a · 2 January 2027

Can a player start a new campaign with all 248 custom fields installed and use the strategic map? This does not ask whether every battlefield opens.

## Before play

The private [0.32 build](../FRONT.md) used `f78d0416`, with the 22 repairs and without the later village work. It used the existing tactical AI, not the experimental commander. No test scripts were added.

- **Package.** Archive SHA-256 `3eb4cb68181983b948b1a66bd12531ded9a415bf2c52d18c36db0c6fc8138e85`. The archive has 2,625 members. For each campaign field, check six map files and four starting trench templates. Compare the binary control and shared objects with their signed text sources. All 496 campaign objects and four skirmish objects matched. The two skirmishes are not campaign fields.
- **Selection.** The map table `ab30c22c` covers 105 regions. The 248 custom fields and 13 original approaches make 261 battlefields. Each original approach has three dated entries. Both armies get the same region, depth and date range, with opposite starting banks. That gives 574 rows, not 574 fields. Check the banks against the surveyed headquarters, not a single direction for the whole front.
- **Campaign logic.** Endure reported no violations in 20 simulated campaigns on `f78d0416`: 2,580 turns, 780 captures and 267 save and load cycles. The short [repeatable exercise](../../tools/lua/campaign_soak.lua) runs with `lua5.1 tools/lua/front.lua --soak`. It uses a simulated engine. It cannot show that the real game opened a file or that an old save is safe to use.

## In play

**Prep confirmed a responsive start.** Only The Great War V2 was Loaded. A fresh Central Powers campaign on Soldier opened in May 1916. After dismissing the opening events, the player could select two friendly front regions. The name, location, stars, strength and corps changed without advancing the turn.

- **Rethel** showed Bergnicourt, two filled stars, 600/750 and three corps.
- **Stenay** showed Chassogne, three filled stars and one hollow, 400/900 and one corps. “Jul 1916?” was the estimate for recovering a star. The campaign clock still said May. The panel stayed open in the next picture.

The runner confirmed all 13 required opens, including the map table. The loader reported 31 of 31 modules on a fresh campaign. This was not a count of individual battlefields loaded in play. The player quit to the menu and exited directly. The runner reported no manual save **after** the game closed (exit code 6). None was requested. Prep confirmed withdrawal and restoration of the original files.

**Evidence.** Prep checked the 41 run files and 109 engine files. In P324a, compare frames 08, 09a (`d41a766b`), 09b (`0fe5b11f`) and 09c. Check runner `4e357898` and loader `bac81054`, lines 29–30. No battle, save, reload, scenery or AI result follows from the start. After the village changes, repeat the package checks offline, not this campaign start.
