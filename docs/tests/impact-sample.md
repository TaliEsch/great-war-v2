# Where did the barrage land?

A player returning to this stretch of front should find the churned ground where the shells fell, not a dark disc under the aiming cursor. Before the campaign records any marks, test whether a one-second server sample sees individual explosions in the first place.

## Private trial

`python3 -B -m tools.finish --TEST impacts` from a clean checkout, with the checked build 17044257 study inputs. This is not the [material comparison](scars-look-stock.md). The six-file TEST kit changes just the skirmish map script on `FAR_30x22_MAP_01_1918`. It calls the normal map handler and samples only during battle. Use the neutral server host in log-only mode. No ground, effects, damage, cover, save or player settings changes. No campaign attachment.

On River and Fields, Late War, identify a British Heavy **Precision Barrage** on legal dry ground. Record the card, aim, cost, firing interval and scene. Prefer a second burst after the first has cleared. Use different ground if available. Distinguish opening, hostile and overlapping fire. Do not assign ambiguous explosions. Compare space only when observed aim centres are at least 3,200 map units apart. Otherwise compare time windows, or report just one.

## Read the sample

- Match the battle map and clock with the bound server log's PID, VM and UTC. `IMPACT` probes the log with `ready`. Only `start` at tick zero confirms that the timer started. A `stop` line gives the reason, requirement and observation. Expect one `tick` or `gap` per timer call, not necessarily per wall second. A missing stream or unexplained gap is not a zero.
- `first`, `move`, `replaced` and `absent` carry Lua-local object ID, type, XY and history. `absent` means first later **complete** sample without it. Report first/last observed ticks and count. A single observation establishes no positive dwell. Treat histories spanning gaps or the end as uncertain. The end line counts live entries at the last valid tick, not at the end of a gap. A zero `last_valid` means no complete sample. An abrupt exit may leave no end line.
- Separate the targeting spell from the individual `ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT` centres. Report unique observed histories, distinct positions and offsets from attributable aims. The unmodified scanner's `ground` counter includes moved centres rounded to map units. It is **not** a shell count. Airbursts, smoke and unknown types are not ground HE.
- A sample over 128 objects or with an unreadable row does not replace either live set. Ten consecutive gaps or 1,200 ticks stop sampling. After 512 change lines, `cap_reached` and the dropped count mark incomplete histories.

Only an independent, authorized combat-generation log can supply a comparison count by type and time. Never equate a Lua ID to a network ID without a verified bridge. This does not prove coverage, Z, physical contact, damage, persistence or a visible scar.
