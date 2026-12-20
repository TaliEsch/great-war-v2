
*2026-12-15T17:11:49.232Z openai/gpt-6.3-astra*

# Structural Goldfish — BRAINSTORM

The greatest maintenance risk is building a growing catalogue of campaign exceptions to compensate for repetition that may originate inside battles. A small XML change is not necessarily a small feature. Its maintenance cost depends on how many other systems must continue to agree with its meaning.

## 1. An existing event ID carries an existing meaning

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** The proposed limited order preserves an existing event ID while changing what constitutes success. The modding map’s *Theatre commander* section distinguishes XML definitions from Lua scheduling, completion signals, faction tables and presentation. The strategy’s *Where the first three can fail* already recognises possible dependencies on the original objective.

The less obvious risk is a substitution that works perfectly in isolation but leaves another part of the campaign interpreting completion as evidence of the original achievement. A subsequent dispatch might make sense syntactically while becoming false. Future maintainers would need to rediscover that dependency whenever they changed the order.

**Maintainability Requirement:** Preserve an existing ID only where its meaning outside the modified objective remains valid. Separate what the player accomplished from what the campaign subsequently infers. If the original achievement has dependent consumers that cannot remain correct, abandon the substitution. Evidence that the event is self-contained would remove this objection.

## 2. Faction symmetry can conceal different rules

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** The modding map’s *Theatre commander* describes shared and faction-specific event tables, faction-specific rewards and an option to reward all factions. *What shipped, and how the loader works* establishes that modifying a parent does not automatically change its variants.

Consequently, two apparently equivalent assignments could diverge without either visibly breaking. One faction might receive the revised objective while retaining an inappropriate reward, eligibility condition or result. Copying entire event definitions to give each side a distinctive voice would multiply opportunities for drift.

**Maintainability Requirement:** Separate historical motivation from mechanical eligibility and reward ownership. Require an explanation for every intended difference between sides. Compare actual offers, completion conditions, recipients and resource changes separately for each side and start; a shared title or successful Allied playthrough proves little. Prefer genuinely independent faction assignments over a misleading promise of symmetry.

## 3. Staff prose can become a second rules manual

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** The proposed staff choice is presented as a modest writing change. However, the modding map’s *Theatre commander* says the system derives reward text, while *Field commander* identifies separate text IDs, CSV files, language fallback and UI limitations.

If authored prose repeats amounts, signs, deadlines or resource terminology, a future balance adjustment can leave the explanation wrong in every language. The issue is especially serious where the strategic bank, regional supply cap and battle budget are distinct.

**Maintainability Requirement:** Let the stock mechanical display communicate verified quantities wherever possible. Reserve authored prose for motive and opportunity cost. Treat each choice and its result as one translation unit for review, including fallback behaviour. If the existing pane cannot communicate the trade-off without duplicating changing rules, classify the work as a larger interface problem rather than a cheap writing experiment.

## 4. An alternate deployment can quietly become a campaign fork

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** The modding map’s *Theatre commander* distinguishes shared geography from start-specific region data, calendars, research, fatigue, campaign mappings and AI expectations. The proposed reserve exchange changes only one start, but its practical effect depends on all those surrounding conditions.

A successful opening could encourage maintaining parallel variants for every date and faction. Each later correction to the underlying campaign would then require deciding which alternate histories inherit it. Equal force totals would not reveal a missed correction.

**Maintainability Requirement:** Keep alternate deployment independent of campaign identity, progression and shared geography. Do not promise equivalent variants for every start. Verify that the untouched start remains untouched, alongside checking the changed start from both seats. If genuinely selectable alternatives require maintaining complete campaign copies, reconsider whether opening variety justifies that cost.

## 5. The decision test risks selecting the wrong work

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** The concept’s *A decision the player could describe* and the strategy’s *Future comparison protocol* emphasise battle selection, commitment and stopping. S20, C1, C2 and R7 also describe repetitive or frustrating play after the battle begins.

A player might choose a different sector every turn yet execute essentially the same battle. Conversely, a more interesting opponent might change the player’s decisions repeatedly without changing their initial commitment or eventual stopping point. The present emphasis could reward an expanding campaign-event catalogue while undervaluing a smaller change with greater replay value.

**Maintainability Requirement:** Separate campaign variety from tactical variety as independent reasons to retain work. Compare whether a familiar battle requires a different response, not merely whether the player selected it for a different reason. If tactical repetition persists across stock starts, roles and existing layouts, move tactical investigation ahead of additional campaign content.

## 6. Remembered consequences can create a second campaign history

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** The modding map’s *Crossing the boundary and saving* distinguishes saved objectives, completion signals, aggregate tactical reports and persistence interfaces of uncertain ownership. None establishes a reliable chronology of individual battlefield positions.

Even a modest follow-up can accumulate exceptions for expiry, withdrawal, repeated captures, changed ownership, reload and different resolution modes. Once authored stories depend on those exceptions, removing an unreliable state assumption becomes increasingly expensive.

**Maintainability Requirement:** Separate current facts from historical claims. A consequence should remain intelligible from authoritative game state wherever possible. Do not reconstruct a parallel campaign history from notifications. Require reliable identity, ordering and reload behaviour before allowing one event to establish facts another event consumes. Otherwise retain only the immediate result.

## 7. Independent experiments may not remain independently removable

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** *What shipped, and how the loader works* describes path shadowing, additional XML loading and uncertain composition of modifications to the same object. The provisional brief proposes separate experiments, but their eventual combination is a different maintenance problem.

For example, an order substitution and a staff-choice revision might later depend on the same scheduling script or shared text. Each could work alone while one silently supersedes the other. Combining them into one inseparable overhaul would make future diagnosis and removal harder.

**Maintainability Requirement:** Preserve independent removal as a condition of adoption, not just initial experimentation. Identify shared objects and scripts before combining successful ideas. Where two changes must own the same behaviour, choose which one owns it rather than preserving competing versions. A visible mod title is not evidence that both changes remain active.

# Bolder directions worth exploring

These are alternative explanations for blandness, not additions to the proposed first three experiments.

## 8. An opponent that changes its mind during the battle

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** S09, S12 and C2 suggest that repeated behaviour, not simply insufficient strength, can make the opponent predictable. Rather than selecting between two different opening plans, explore an opponent whose priorities change when the visible battlefield changes. The player would have to reconsider an established plan during a familiar engagement.

The modding map’s *Field commander* documents tactical managers, policy controls and mission triggers. It does not establish that priorities can safely change during play. The cost is high because a competing decision cycle could interfere with existing managers, standard events and faction-specific behaviour.

**Maintainability Requirement:** Keep tactical adaptation independent of strategic AI, income and campaign storytelling. Prefer a bounded change in an existing decision process over a second AI controller. Advance this direction if meaningful changes in battlefield conditions produce observable, coherent responses without breaking ordinary behaviour. Abandon it if it requires reproducing the stock manager lifecycle.

## 9. A campaign driven by simultaneous pressures rather than authored chains

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** The comparison survey’s Victoria 3, Paths of Glory and FTL examples suggest a more ambitious alternative to isolated staff choices: let competing needs arise from the current campaign rather than a predetermined sequence of episodes. The same request could be sensible in one campaign and unaffordable in another. This could produce S11’s appreciated crises without writing a separate story for every possible outcome.

The cost is maintaining eligibility across starts, sides, research conditions and the existing mission budget. A bespoke exception for every combination would eventually be more expensive than authored stories.

**Maintainability Requirement:** Keep the source of pressure separate from the wording used to explain it. Limit dependencies to conditions the game can establish reliably and the player can understand. Do not introduce a parallel economy, political simulation or mandatory event queue. Prefer this direction over a larger authored pool if a small number of recurring demands produces genuinely different decisions across campaigns.

## 10. New battle types before new geographical coverage

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** R7 and S20 suggest that repeating the same task may matter more than repeating the same scenery. Explore substantially different engagements on familiar ground, such as a relief operation or a battle centred on preserving an existing position rather than clearing every objective. This could change what constitutes a worthwhile action throughout the battle.

The modding map’s *Field commander* and *What other people have tried* support investigation of missions, maps and campaign bindings, not a verified ability to replace campaign battle outcomes. The cost could become very high if every battle type needs bespoke terrain, orientation, AI behaviour, strategic settlement and return-visit handling.

**Maintainability Requirement:** Separate the tactical purpose of an engagement from its geographical identity and campaign settlement. Establish whether the new battle type is enjoyable as a self-contained experience before making the campaign depend on it. If it works only through extensive individual map exceptions, retain it as a distinct scenario rather than promising campaign-wide coverage.

## 11. Persistent local consequences without a second front line

**Severity:** Major  
**Dimension:** Long-Term Tech Debt & Maintainability

**Tech Debt Description:** S08 values persistent terrain, while R5 and R9 want previous success to change the next engagement. A bolder intermediate direction is to make a repeatedly contested sector offer a different kind of battle because of its accumulated condition. Returning would change the local problem, not merely the dispatch describing it.

The modding map’s *Crossing the boundary and saving* establishes that battlefield stages already depend on local battle count. Whether that information can safely influence mission selection is unknown. The cost is maintaining agreement between battlefield identity, retained terrain, mission suitability and what the player is told.

**Maintainability Requirement:** Use an existing, authoritative local condition rather than inventing an independent history of possession. Never equate battle count with success or ownership. Require the effect to survive reload and changes of attacking side without contradicting the map. If reliable local conditions cannot be established, drop the consequence rather than supplementing it with speculative history.
