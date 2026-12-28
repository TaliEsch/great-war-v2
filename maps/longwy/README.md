# Longwy · the Beuveille crossings and the climb to Praucourt

**Paper layout, region 85.** Verdun is the Allied approach in 1914: French south, German north, +Y at 30°. Both fields are new. Use `FAR_20X25_MAP_02_1916` for style and frame, not the friendly Thionville edge (06) or a stock predecessor. Feed [D0](longwy-d0.json) then [D1](longwy-d1.json) to the [field recipe](../production.md#inputs) with the continuous survey and private masks; D1 needs D0's finished parent.

For [road landmarks](../production.md#farms-and-road-landmarks), pass `--places maps/longwy/d0-places.json` or `--places maps/longwy/d1-places.json` with the stock and bounds inputs. These are search origins only. Check the resulting village silhouettes from both approaches; do not move roads, clear woods or alter captured ground to force a group.

## Ground and approaches

D0 offers a choice between crossing the brook above Beuveille to take the west road and following the higher ground under Guémont. The Crusnes valley opens off the southwest edge; the play area contains its side valleys, not a deep river barrier. D1 takes the fight uphill towards Boismont. The [La Caure hollow](../crest-saves.md) has no farm buildings between the lines, but the saddle beside Grand Bois offers a drier approach to the road below Praucourt. Keep the steep face of Bois de la Tirmont above the eastern objective.

| Field | HQs south → north (m); separation (units) | Estimated build cells S/N; ratio | Mean build heights S/N (m) |
|---|---|---|---|
| D0 | 280.23 → 309.19; 22,909 | 176,340 / 171,665; 1.027 | 284.7 / 309.1 |
| D1 | 309.19 → 320.65; 24,475 | 170,822 / 169,309; 1.009 | 321.1 / 344.9 |

Horizontal distances in game units, rounded. Each flag needs **5,000 from both HQs**. Tree distances are from the site's cell to the nearest kept tree cell, including open trees.

| Field | Flag | South HQ | North HQ | Trees |
|---|---|---:|---:|---:|
| D0 | A | 11,455 | 16,814 | 13,654 |
| D0 | B | 7,845 | 20,163 | 4,384 |
| D0 | X | 18,545 | 7,096 | 5,407 |
| D0 | Y | 16,904 | 9,464 | 5,295 |
| D1 | A | 7,712 | 18,967 | 2,487 |
| D1 | B | 7,813 | 20,232 | 1,073 |
| D1 | X | 17,523 | 8,645 | 5,402 |
| D1 | Y | 19,034 | 15,646 | 2,585 |

## Survey recipe

- © IGN, Licence Ouverte 2.0: Carte de l'État-major 1820–1866 (`95f6082e70a5`) and RGE ALTI (`7055d792a914`), survey 12 continuous Lambert 93 sheet. Region facts row 85 and surveys 12 D0 / 2 D1 (`a2a94535d787` / `6990c5259330`) fix the footprint. Full relief and sheet coverage. © OpenStreetMap contributors, ODbL, exclusion screen (`6f53de098a47`), both windows covered. No modern highway, turbines, memorials or Latiremont blocks. Ignore the scan seam and green boundary ribbons.
- Sample the 1,398×745 grid once at 4 m pitch with `layout_io.compute_en_grids` (centre +4,800) and bilinear interpolation. Playable relief 232.76–359.75 / 283.16–397.30 m. Estimate both depths with `110 + 2.4 × (metres − 263.92)`: minimum 35.21, **outer rim 232.12 m / 33.68**, above dry floor 16. Recheck after capture with one production datum; do not clip either valley.
- Corrected opening woods (`5c5186742180`), south-first `wood_em` masks `a55bb6b14840` / `7bb4a97dc04e`. Match all 278 common rows, append D1 from row 278, then 560 empty north rows. Run `copse.select` once and discard padding. Do not add trees back to the blue-green meadows. Before reserves, dense/open shares are 6.89/0.64% and 7.34/2.33%.
- On the joined grid exclude both reserve rings, fronts ±280, HQ/flag/arrival radii 2,040/1,080/1,000, roads and streams (half width rounded up plus five cells, one extra cell for raster rounding) and all `firing_banks` ±46 columns × ±22 rows inclusive. Cut only after clearing. No Pit; Brush contexts assigned at production. Keep Guémont and Favel as flank cover, the divided Grand Bois and Tirmont ridge as screens, not isolated dots.

| Field | Period → dense + open (%) | Middle ±5,000 (%) | Largest dense stand |
|---|---|---|---:|
| D0 | 11.49 → 3.83 + 0.24 | 6.51 → 4.41 + 0.06 | 8.65 ha |
| D1 | 21.64 → 5.27 + 1.59 | 12.54 → 4.03 + 1.25 | 11.61 ha |

## Eleven paper checks

1. **Capture.** Shift 560 rows / 22,400 units. Copy `[591:807]` to `[31:247]`; all four paper mask planes match. German (−4300,11620) becomes French (−4300,−10780) on the same 309.19 m saddle. Copy finished layers later.
2. **Join.** Continuous relief, maximum estimated grades 0.1294 and 0.0918 in the four rows around the two cuts. Check for a finished step again after grading.
3. **Period.** Follow the village streets and hillside woods on the dated sheet. Use the road forks by Beuveille and Doncourt and the La Caure and Praucourt lanes, not the modern road grid.
4. **Continuity.** At 6880 → −15520 the three survey roads R01/02/03 cross at x −9514/4894.3/−2362.2 (widths 320/240/120). The staff sheet also shows R12 to Praucourt at 2036.7 (240). At 15520 → −6880 R01/02/12/13/14/19/20 continue. Ten road traces intersect the strip, identical bends, surfaces and widths in both directions. No paper turn ≥50°.
5. **Ends.** R23 stops at Saint-Quentin hermitage (1480,4740). Other arms join roads or leave the frame; R04 exits west just before the far cut. No fades.
6. **Junctions.** Beuveille: R01 takes R05/09 and R02; R06 crosses R05, R10 branches off R09, R11 off R07. Doncourt: R03/04 link R01 to R02; R07/08/12 fan out at the village and R09 connects both eastern arms. R13 rejoins R12 and feeds R14 to R19. Keep R19/20/21 off R02. R17/18 connect the farm to R01. At Praucourt R01/15/16 meet; R15 takes R12/22/23 and crosses the eastern lanes. R22 meets R20; R25/26 run out east.
7. **Wear.** Leave banks, ruts, shell wear, paint and minimaps to the common production pass, not the height estimate.
8. **Access.** Four arrivals each on continuous 1,120 side / 1,040 back reserves (trench gaps 80/40). Side exits ahead of flags, ≥800 behind fronts; gap 5,760. Both commands in Home, flags in numbered sectors. D1 west arrival 1,444 from water, east rear 2,585. All arrivals and sites connected at 11 and 5 cells; each site has opposed approaches to midfield. A dry 11-cell lane skirts Guémont near x 8480 on D0; D1 can go round the eastern head of the meadow and west below Tirmont between HQs. Minimum HQ tree distance 2,048. Verify finished forest floor, routes and meshes later.
9. **Works.** Eight horizontal Basic sites on the connector grid; both halves clear of wet banks and trees, maximum estimated bank grade 0.095. Carry only whole eligible firing/communication trenches and HQs; leave cut works on their own field. No wire or emplacements. Actual fits still due.
10. **Overlay.** Compared both road and water overlays against the projected staff sheet and the two deployments against the regional overview. Private ground sheets show reserves, capture, banks, paired paths and dry detours.
11. **Water.** Both 80-wide open channels cross the first cut at x −2428.8 (ditch) and −872.5 (brook). Their wet heads lie **inside** the strip; neither continues to the far cut. Both traces match, including bends and sources. West meadow only grazes the D0 outer collar. Keep crossings shallow and check painted banks after production.
