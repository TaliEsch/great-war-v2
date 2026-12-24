# The two campaign fields · 24 December

Use the detailed ground checked in the editor on 23 December. Leave the played files in `network` and `flank` alone: June’s decision check uses the old Bezonvaux. This change needs neither a new bake nor a game run.

## Inputs and repeat

1. Private G3b land export (SHA-256 `d823895c8995ddc51f794d6630a248934dbf1c327b419b0d9c5c7b8443bc2636`). Match only the six exact basenames in each `land.json` under the export's `Data/Art/`. Copy the layers, **not** scripts or registrations, into private `work/land-bezonvaux` and `work/land-ornes`. Check the TED and shared CPD byte for byte against the corresponding `gq-land-fix` candidate. Reject duplicate names, missing files and digest differences.
2. In a clean checkout of this revision with the pinned game source, run the existing campaign packer under the heavy scheduler. Each field must pass `advance.baked` against the actual editor layers, claims, obstacles and both sets of trench sites. The two outputs must coexist without overwriting a name.

```python
from tools.twwf import package

files = {}
for spec in [('bezonvaux', 'land-bezonvaux', 'land', 'salient'),
             ('ornes', 'land-ornes', 'land', 'advance')]:
    package._southern_field('HEAD', files, spec)
```

## Do the trenches we fought in still fit?

Repeat with private loader logs. Read the numbered rows following the last `Field begin C2:` in P218b (June, Bezonvaux) and P216a (May, Ornes), and `C2 load C2:` in P135d (Ornes). Take exactly the announced row count. Include commands. For each A, B, C or H row:

- Round X and Y to nearest unit. Use `tools.maps.fort_grid.endpoints` with mode `grid`, the recorded angle, and the checked radii from `dimensions()` (C 480, others 960). Project 101 equally spaced points including both ends with `mapformat.zones.cell`. Deduplicate by cell within each roster. Compare all nine bytes of `Passability.primary` on the new and played shared CPD. Require bytes at indices 1 and 2 clear on the sampled line.
- Also compare those two bytes throughout the bounding box in the `extent` helper in `Frontier.lua`, extended by two units in each direction. Include both corner cells and all cells between. This checks for **new** obstructions, not an entirely empty box around a diagonal trench.

All 40 Bezonvaux rows (1,878 sampled cells), six P216a rows (269) and six P135d rows (294) matched on the line. No change in the two obstruction bytes across 24,189, 2,562 and 2,900 box cells respectively. Bezonvaux had 197 box cells differing at index 3, outside the sampled lines. This is offline evidence, not proof of native placement, AI routes or the appearance in play.
