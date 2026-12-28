# The Great War V2 · private preview 0.3

**Looking for the 22 December checkpoint?** Use the [General 0.13 play card](docs/OWNER-TRIAL.md) with the separately supplied private kit.

**Archived prototype, not a daily build or trial.** These are proposed assignments on stock terrain. They are not the two custom fields in the [daily](docs/DAILY.md). No launch authorized.

## What's in this build

One local mod, two optional **Skirmish** assignments. They use the game's own late-war landscapes, not new maps or restored Historical Battles. Use a fresh match with the AI. Both seats are intended to work. Select late-war forces where offered; the descriptions suggest a date, not a forced roster.

* **V2 | Belleau Wood: A foothold** — French Woods, June 1918 theme. Try the Allies. Take a point the opponent started with and keep that same point for **60 uninterrupted game seconds**. The bonus row shows your longest current hold. Losing one point resets only its own count. Once complete, the bonus stays complete.
* **V2 | Cambrai: A line in the balance** — French Farms, November 1917 theme. Try the Central Powers. At **180 game seconds after battle starts**, hold at least one original home point and at least as many eligible points as you started with. With two home points, recovering both or keeping one and taking an opposing point works. Two opposing points alone do not. The row gives time left, home count and total. This is one inspection, not a continuous hold.

HQs and points neutral at battle start don't count. The bonus uses its **own** game timer. It may advance while a contested point stops the normal battle countdown. Follow the bonus row, not wall time. Ending early can leave the assignment incomplete or unassessed. There is no reward or change to normal victory, supply or AI rules. A bonus is **not** a win.

## Identification only

The archived `tools.package` preview has its own Skirmish card, version 0.3. It pairs Belleau Wood with **Cambrai**, not Bellicourt. A separate assignment row sits beside the point count and battle clock in the upper left; the centre clock is hidden. Read the bonus message, not the colour. Cambrai shares a marker location with stock maps.

Never install, remove or edit game files manually. Only a dispatched play-test worker with an agreed contract and explicit release can run a sealed build through `../real-game-run --mod`. The guard stages and removes the mod and restores saves. There is no such release for this prototype. Do not select a substitute build.

## Campaign saves in later previews

A change to the mod name or version can disable **Load** for an older campaign. The game offers a mismatch override. Leave it off: a campaign that loads may still lose progress. See the [current campaign notes](docs/FRONT.md).

## Known limits

* Discovery, field selection, HUD fit, timer behaviour at exact ties, actual starts, AI pressure and balance remain unverified in game. English only, including fallback columns. No saved-game, campaign, multiplayer or other-mod compatibility claim.
* A stock end-of-battle script can reach 00:00 without sending a result when the tracked score difference is 41% after rounding down (for example, 241 vs 159). V2 preserves this behaviour. Whether the game closes the match another way is unknown. If the clock stops without a result, record both scores if visible and end the isolated test; don’t assume a win or a draw.
* “Bonus unavailable” means the starting ownership or teams did not meet the rule. Cambrai requires at least two home and one opposing point. Do not treat this as a loss or continue the test as if the bonus were working.
* Stop on a wrong card, script error, unexpected prompt or missing controls. Never override a save/mod mismatch. Report the revision, phase and observed problem privately. The operator must verify closure, removal and restoration before any further run.
