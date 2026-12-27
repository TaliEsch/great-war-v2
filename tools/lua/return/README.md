# Private campaign adapters

## Interface
- These scripts bind player observations to the reviewed engine bridge.
- `V2_Return.lua` wraps the German 1916 campaign. Load the stock script first.
- Run stock Main before arming one named callback for the next frame.
- Check the instance, load status and registration before taking the ticket.
- Use `V2.Settlement` for mailbox transfer and the saved record.

- `V2_FirstField.lua` loads the stock map. Read both armies after ten timer callbacks. Each refusal identifies the phase. Omit unreadable works symmetrically, never a command. Count gun companies outside the line.
- Select the packaged north and south templates for custom sites in `depthData`. A fixed approach with `site.parent` uses the original lookup, like a stock opening.
- Stock still selects the side, orders the AI and decides whether to pre-place.
- Read both sides again at Begin and before caching. No sale, placement or terrain edits.

- The private `V2_Return.xml` changes only the German campaign MapScript. The [player build](../../../docs/FRONT.md) uses `V2_March.xml` instead.

- The [march](../../../docs/tests/march.md) can bind `V2_MarchLaunch` to either 1916 campaign. Match the actual strategic instance; only the old single request follows that campaign’s army. `V2_ReturnRoute` clears stale scopes before startup and again on the safe frame. Request only after verified commitment. Cancel on error.
- `V2_ApproachOrders` loads March once on fixed native approaches, then gives the map script its own two-name lookup. Translate only the fifteen known aliases. Use the bare parent for `_1914`, then the matching dated parent. Require a substitution receipt before restoring works on any alias. Never modify the shared import. Stock still chooses templates and supplies the fort.
- `V2_MarchOrders` wraps `V2_FirstField`, including the original two dated names and, in the player campaign, the undated Map 02 opening. On a substituted appearance require the exact family, army, region and depth before first fill. Survey checks the actual age and name before restoration. Route depth, custom templates and deployment headings come from `depthData`; stock keeps its title and fort hook. Require the actual mapped leaf and attacking side. SideA stays human even on defence. Use the stock attack flag for the route and the heading. Keep the human first for reserve trenches and orders. Count is diagnostic on standing requests. The campaign year comes from the strategic binding, not the terrain suffix. Install before stock registers its callback. On ordinary native deployments show only the custom heading, with no orders or change to the stock goal. Held limits take priority. For custom destinations, name the verified field in row 1 before showing orders in row 2 (leaving stock headings alone when no Held Ground limit is active; when a held flag is active, row 1 holds the limit while row 2 stays untouched for the stock objective or holds a live March offer, clearing row 2 if that March offer closes first). Hide a shown group on close or failed opening; leave the independent field recording armed. Always forward the stock answer once with its return values.
- Row 1 uses a text ID for accented field names. Select the role from the human attack flag and the site from the verified region and depth. The integrated package supplies both readings. Plain headings, orders and held limits still go straight to the widget.
- `V2_MarchRules(link)` builds a fresh rule table and runtime without binding engine functions in the save. Each campaign frame and each opening survey checks all 31 pure modules, then logs the count or names before any new request or deployment. A ticket is not a placement receipt.
- On a confirmed return to a stock opening or fixed `site.parent` approach, consume the previous pair at `FillTrenchDataByInstance`, after command setup but before the first fort and AI work. Never retry a write. When a standing record cannot be used before creation, wait for a completed stock fill. Check once for a missing human line before default placement. Other visits still open at timer ten. On a late standing return, [restore readable parts](../../../OWNER-DECISIONS.md#active-rules): preview every site and skip blocked works. Keep the survey even if the fallback cannot locate the field.
- Before a first write, fall back to stock. From the first attempted creation, never reseed recorded line types. Retain the original side and variant, place only the four zero-cost turret types from the eight stock fort tables. Restore `SpawnPlayerAssetsCount` even on stock errors. Resume audits only after objective setup.
- Pass Turn through unchanged. Neither campaign entry logs camera hints or selects a work for the player.
- The optional entry returns a read-only check: did this Battle arm pre-cache? No records, handles or result changes are exposed.
- `front.lua` exercises [test_march](../test_march.lua): both entries, gameplay ports, failed logging and reentrant phase loss. Deployment itself is a double here.

## Invariants
- Only March Launch passes the strategic `Get_Region_State` reader to Standing. On a return or reload, keep a held flag only at the same depth and under the same defender. An unreadable region loses its flags, not its works. Older hosts without the reader retain packet checks.
- Only four byte-pinned adapters may name the bridge in 0.14. The 0.13 control and the ordinary source payload still forbid it.
- Each script gets its own sandbox contract. No generic engine alias or fallback. `game_data.check_adapters` checks imports and reads at the final MapScripts paths.
- Missing or out-of-order steps skip the observation, not the stock callback.
- Do not hold engine bindings or function closures in the campaign save.

## Side effects
- Only a separately sealed private build may register these entries. In 0.14 the opening field loads stock through HQ Relief, never twice. No TEST scripts.
- The campaign consumes a return once. `V2_TEST_June` imports the two older pairs on manual June load only. Arm standing rules after saving the new ticket and book. Keep the index and region packets until the next campaign refresh.
- A rejected load must not stage an earlier field. No star edits. The old German observation kit has no orders.
- `V2_FirstField.lua` also forwards thin Held Ground lifecycle hooks (peek `df.in`, open early at objective setup only when a `df.hg.<region>.*` packet exists, pre-battle tick, phase change, and pre-cache close) to the controller supplied by `V2_MarchOrders`; standalone pilot kits pass no controller and do not import `V2_HeldGround`.
- Only the March entry has preview, placement, exact health, sale, one-Supply, and Held Ground runtime ports (`Register_Object_Signal` for CP capture and terminal `PlayerSurrendered`/`PlayerLost` player-state events, a pass-through `MainObjectiveTimerComplete` decision observer that freezes once before stock scoring and always invokes stock once, read-only `Get_Timer_Remaining_Time(MapData.MainTimer)`, CP ownership/attribute/state/owner setters, company move/garrison orders, battle tick timers, safe Pre-Battle HUD limit notice via the existing `Misc.ListBoxText_Set_Text` / `Misc.ListBoxText_Set_Hidden` rows 1–2 contract (writing the Held limit onto row 1 while leaving row 2 untouched for the stock objective on held-only battles, keeping row 1 and clearing row 2 to `''` if a live March offer closes first, and hiding at Begin), `Clear_Work_Veto_Circles` and `Add_Work_Veto_Circle` after restoration (including deferred Relief), shared `V2Engine.Remove_Structure` for illegal new works, read-only `host.editable(x, y)` permission query for paid turns, and `V2_HeldGround.attach`; zero `PGServer.Create_Object`). Stop permission before stock changes phase, including nested signals. Closing the order host must not close the survey.
- Offline replays cannot prove save compatibility, field identity or a hold.
