
*2026-12-15T17:12:07.422Z openai/gpt-6.3-astra*

# Observability and diagnosis — independent brainstorm

The smallest useful unit of evidence is a **decision opportunity**, not a completed event, a battle or a turn. A tester needs to distinguish whether the proposed difference existed, whether the player could see it in time, whether it affected their decision and whether the game applied the intended consequence.

The documented interfaces establish some of these distinctions, but not all. In particular, a missing offer, an uncompleted objective and an unchanged campaign balance each admit several explanations. The following requirements concern evidence a future human tester could collect during authorised, isolated play. They do not assume additional instrumentation or access to internal game state.

## 1. A visible mod is not evidence that the proposed change loaded

**Severity:** Blocker  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The modding map, “What shipped, and how the loader works”, distinguishes discovery, replacement priority, additional XML and modification of derived objects. A visible manager entry could coexist with an ineffective replacement. A new event title could display while the original objective still applies. Conversely, a mechanical change could work while its explanatory text fails.

Nothing in the documented inventory establishes that the specific candidate objects are independently replaceable or active in both campaigns.

**Mitigation Requirement:**  
Require a visible positive control for the precise property being tested, independently of the mod's title.

- For an order, distinguish the displayed criterion from the action that actually earns credit.
- For a staff choice, establish that the intended wording appears with the original options and corresponding results.
- For a deployment, establish the actual starting locations, formation types and available destinations before the first move.

Compare against a fresh stock start and a fresh start with the variant disabled. A separate, successful text change establishes that text can load, not that an objective modification loaded.

If no observation can distinguish the proposed property from stock behaviour, classify the experiment as **unverified**, not ineffective. Prefer a candidate with a directly observable difference.

## 2. An absent assignment cannot reliably be classified as ineligible

**Severity:** Blocker  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The modding map, “Theatre commander”, separates event definition from offering. Faction tables, research conditions, turn windows, priority, active status, occupied mission slots and presentation queues can all affect whether an event appears. Some gates apply only to particular categories.

The future comparison protocol asks for paired opportunities “where eligible”. That denominator is not necessarily observable. A tester could exclude every unsuccessful presentation as an ineligible case and inadvertently make an unreliable feature look reliable.

**Mitigation Requirement:**  
Distinguish three kinds of evidence:

- **Known exclusion:** A documented condition that applies to this particular assignment is visibly unsatisfied.
- **Observed opportunity:** The intended assignment actually appears and remains actionable.
- **Unexplained absence:** No assignment appears despite the visible conditions looking suitable.

For a substitution, first establish an example in which the original assignment appears. Compare its replacement under closely matched campaign conditions, including competing assignments and the turn of presentation. Where feasible, contrast one visibly satisfied condition with one visibly unsatisfied condition.

The original appearing while the replacement does not narrows the investigation; it does not prove a loader failure. The readings establish no complete player-visible account of scheduler rejection. If reliable presentation cannot be established, defer the assignment and favour a more predictable decision surface.

## 3. Expiry is not refusal, and completion is not acceptance

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The concept brief, “A decision the player could describe”, treats declining an assignment as potentially valuable evidence. The modding map documents separate unread-queue, completion-tracking and duration properties, and notes that a timed-out objective need not display a failure pane.

An expired order might have been deliberately ignored, overlooked, presented too late or rendered impractical by another event. A completed order might have been fulfilled incidentally. Neither result establishes player intent.

**Mitigation Requirement:**  
For each observed offer, establish the earliest point at which the player noticed it, whether they understood its deadline and whether a feasible alternative still existed. Ask what they intended to do before the result is known.

Distinguish deliberate refusal, pursuit, incidental completion, unnoticed presentation and loss of opportunity after presentation. Keep an explicit unknown category.

A player who knowingly rejects the assignment to preserve resources supplies evidence of a choice. A player who discovers it on the completion screen supplies evidence about presentation or incidental credit. Do not combine the two in a refusal or engagement rate.

If most opportunities are discovered after commitment, improve timing or visibility before changing rewards or adding event variety.

## 4. One reward pane is not evidence of exactly one reward

**Severity:** Blocker  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The modding map, “Theatre commander” and “Crossing the boundary and saving”, documents generic and outcome-specific completion signals, faction-wide reward possibilities and separate new-game and reload paths. These are possible sources of duplication in future scripted work, not observed defects.

The design strategy also establishes that ordinary minor victories already affect Will. A battle result and an assignment can therefore contribute to the same visible campaign change. An apparent double payment could be legitimate, while a genuine duplicate could be obscured by other spending.

**Mitigation Requirement:**  
Require an attributable before-and-after comparison of the affected resource, with the ordinary battle result and any other visible transactions accounted for separately. Prefer a candidate whose reward is distinguishable from the ordinary result.

The minimum useful contrasts are:

- The qualifying action versus a comparable non-qualifying action.
- A single qualifying action versus repeated qualification within the same assignment.
- A completed assignment before and after repeated reloads, without undertaking another qualifying action.
- The intended recipient versus any other recipient whose outcome is actually visible.

Separate duplicate presentation from duplicate economic effect. A repeated pane with no second payment is a different defect from one pane accompanied by twice the intended payment.

The documented purchase signal is not a general ledger. If simultaneous changes prevent attribution, or the other faction's balance is hidden, report that limitation rather than claiming exact-once or correct-recipient behaviour. An economically consequential candidate that cannot be checked sufficiently should not advance on the strength of its result text.

## 5. A changed outcome is weaker evidence than a changed decision

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The concept brief's two situations differ in the pressure on another sector. That pressure alone may explain the decision to stop. Comparing a quiet front without an order against a threatened front with an order would therefore favour the hypothesis even if the order contributed nothing.

Likewise, a shorter fight could result from an unexpectedly weak opponent, ordinary fatigue, a rejected or accepted ceasefire, or simply learning the map. S15 and S20 make tactical repetition a credible alternative explanation.

**Mitigation Requirement:**  
Require both comparisons: the presence versus absence of the proposed change under similar pressure, and different levels of pressure with the proposed change held constant.

Before commitment, ask the player to identify their preferred action, the best alternative and what would make them switch. Record the first actual departure from that plan and the information available at that moment.

For stopping decisions, distinguish wanting to stop, attempting to stop and actually ending the battle. For commitments, distinguish a resource the player intended to conserve from one they could demonstrably use elsewhere.

The strongest small-scale evidence is a player changing a specific action under one recognisable condition but retaining the stock action under another. A different result without an identifiable change in action does not establish additional depth.

## 6. Unchanged rewards can conceal an easier campaign

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
“Where the first three can fail” already recognises that reward frequency matters. There is a further distinction between an assignment that rewards a costly diversion and one that reimburses something the player would have done anyway.

Two assignment variants could pay the same total amount over matched turns while differing substantially in the effort, risk or opportunity sacrificed to obtain it. A reserve exchange could similarly grant earlier access to an important sector without changing a single starting total.

**Mitigation Requirement:**  
Alongside earned rewards, require the tester to identify the additional commitment associated with obtaining them: a diverted formation, expenditure, forgone operation, delay or other visible sacrifice. Treat estimates as player judgements, not measured internal costs.

Compare rewarded actions with the stock plan recorded before the engagement. Separately account for accidental completions, failed attempts and manual versus automatic resolution.

For deployments, compare what each formation can actually do on its earliest available turn, not just where it starts. Distinguish strategic supply, regional capacity and battle budget as the modding map requires.

If an assignment consistently pays for the stock plan, or a deployment consistently removes a constraint without creating another credible one, classify it as an advantage rather than variety. This remains true even if aggregate rewards or roster totals match.

## 7. A changed campaign decision may leave the source of boredom untouched

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
S09, S15, S20, R7 and C1 describe repetition or frustration within battles. S11 instead values the preparation and crisis leading into them. The concept brief acknowledges this distinction, but its proposed success test could still accept a change that redirects the player into another instance of the same unwanted experience.

A commander might choose a different sector while executing the same opening, making the same subsequent commitments and wishing to auto-resolve immediately.

**Mitigation Requirement:**  
Require separate observations at campaign selection, initial deployment, the first consequential adjustment during battle and the next return to that sector. At each point, ask which visible development made the previous plan unsuitable.

Capture whether the player wanted to fight manually and whether that preference changed after experiencing the battle. Do not treat increased manual play as inherently desirable; a reward unavailable through auto-resolve could compel rather than attract it.

If the campaign decision changes but the first meaningful battlefield adjustment never does, bring tactical experiments forward. If different stock maps or roles already produce the desired experience, investigate access to those situations before expanding campaign events.

## 8. A more interesting opponent needs a recognisable response, not just a different result

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The modding map, “Why ‘passive’ needs a trace” and “Battle AI”, documents strategic priority changes, cancellations, economic constraints and separate tactical managers. The readings do not establish a complete view of AI intent, available funds, perception or rejected plans. F4 and S20 offer apparently conflicting impressions of the opponent.

A scripted change might look unpredictable because it stopped functioning. An apparent response to the player might instead be a fixed sequence that happened to coincide with the player's action.

**Mitigation Requirement:**  
Explore a bolder alternative: an opponent whose **observable response to a changed situation** makes the player reconsider a familiar plan. This addresses repeated battlefield solutions more directly than changing why the player selected the battle.

The discriminating comparison is not merely two different openings. Establish whether the opponent reacts differently when a relevant, observable situation changes, and whether it continues to act sensibly when that situation does not arise. Compare repeated stock behaviour first, then matched variants with unchanged resource limits and role.

Require evidence of continued activity, a credible player adjustment and a viable battle conclusion. Distinguish tactical responsiveness from strategic willingness to initiate a battle.

**Cost and decision:** High. Mission behaviour, ordinary AI activity, map constraints and campaign consequences all require separate checks. The documented managers make this a plausible investigation, not proof of an adaptive opponent. If visible behaviour cannot distinguish responsiveness from randomness or malfunction, favour a bounded scenario with understandable pressures over an opaque general AI overhaul.

## 9. A remembered consequence must distinguish two different histories

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
R5 and R9 want earlier successes to affect later battles. The modding map documents persistent terrain, battle-count-driven transitions and tactical reports containing type, direction and count. It does not establish unique point identity, final possession or a transferable deployment entitlement.

A dispatch that accurately describes the current situation can look like memory without having retained anything. A changed battlefield may reflect the ordinary number of previous battles rather than what happened in them.

**Mitigation Requirement:**  
Explore a linked operation in which the outcome of an earlier assignment changes **which subsequent commitment is available**, rather than merely changing the account of yesterday's fight. This could make repeated visits consequential while preserving the existing territorial rules.

Require two histories that end in comparable visible campaign conditions but differ in the relevant prior result. For example, contrast completion with expiry while keeping region ownership and local battle count comparable. Establish whether the next available decision differs as predicted, survives reload and remains confined to the correct campaign.

A different test is necessary for literal territorial persistence: capture followed by loss must be distinguishable from capture retained at battle end, and the distinction must predict a corresponding difference on return. Neither a completion count nor a changed landscape is sufficient.

**Cost and decision:** Medium to high for a bounded follow-up; substantially higher for carried ground. If only current conditions can be verified, describe the feature as a conditional response to the present. If past outcomes cannot be distinguished reliably, abandon claims of memory. Do not substitute a convincing narrative for evidence of persistence.

## 10. A different battle type could be more diagnostic than another campaign assignment

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The evidence register contains complaints about repeated objectives, layouts, openings and tactical execution. These are different defects. Changing all four together would make it difficult to learn whether the improvement came from geography, the objective, the opponent or novelty.

The modding map, “Field commander”, establishes editor and mission surfaces but also identifies dependencies between map bindings, deployment, passability, trench templates and AI orientation. It does not establish that a novel battle outcome can be integrated safely into campaign scoring.

**Mitigation Requirement:**  
Explore a distinct battle purpose, such as relief or preservation of a threatened position, in which success is recognisable without repeating the ordinary full-clear routine. This could address the complaint that every engagement asks the same thing even when the campaign context differs.

First distinguish the effect of changing the purpose on familiar ground from the effect of changing the ground while retaining the familiar purpose. Ask the player what they would do differently before the engagement, then whether the actual encounter demanded that difference.

For a new layout, require evidence that both sides can participate, the encounter reaches a meaningful conclusion and a return visit remains coherent. For a new battle purpose, separately establish whether the campaign recognises the result or merely displays a scenario-specific success.

**Cost and decision:** High for a new campaign-bound mission or map, lower for comparing existing situations. If purpose changes play on familiar ground, investigate mission variety before terrain production. If geography alone changes play, prioritise suitable existing layouts and orientations. If neither changes the player's routine, investigate opponent behaviour and order feedback instead.

## 11. A campaign event system can generate variety without generating meaningful uncertainty

**Severity:** Major  
**Dimension:** Observability & Operational SRE Debuggability

**Operational Risk:**  
The comparison survey draws on FTL, Battle Brothers, Paths of Glory and Decisive Campaigns. Their shared attraction is not simply receiving different events. It is having familiar options become attractive or unattractive for understandable reasons.

A larger conditional event pool could increase the number of distinct offers while repeatedly rewarding the same optimal allocation. Conversely, a sensible recurring offer might appear repetitive because the player cannot see why it returned.

**Mitigation Requirement:**  
Explore a more ambitious campaign structure in which the same competing demands recur under visibly different conditions and one commitment forecloses another genuine opportunity. The player should be able to recognise what changed and anticipate the consequence of choosing either demand without knowing the eventual result.

Require evidence of three distinctions:

- Different offers arising from different relevant conditions, rather than merely different titles.
- A changed preference when the underlying scarcity changes, rather than when a reward becomes larger.
- A visible opportunity forgone by the choice, rather than an implied consequence that cannot be checked.

Compare the same decision under materially different resource conditions before increasing the number of branches. If the apparent opportunity cost cannot be observed, retain only the immediate, verifiable consequences.

**Cost and decision:** Medium for a bounded conditional choice using existing outcomes; high if choices affect subsequent scheduling or require persistent exclusions. The documented event system supports investigation of the former. Reliable mutual exclusion, scheduling and restoration remain questions for the latter. If the same option dominates across contrasting conditions, redesign the competing demands before generating more content.
