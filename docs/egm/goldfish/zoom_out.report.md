
*2026-12-15T17:10:31.411Z openai/gpt-6.3-astra*

## 1. The proposed experiments may change the wrong part of the experience

**Severity:** Major  
**Dimension:** Contrarian / YAGNI & Code Minimization

**Challenge/Risk:** The owner's complaint is that after a few battles they have seen it all (BRIEF, opening). The provisional concept translates this into a problem of selecting the next battle. Those are different complaints. S15 remembers an exceptional defence despite finding repeated attacks boring; C1 describes a repeated timing exercise; S09 prefers auto-resolve to another encounter with predictable opposition. A commander could face three genuinely difficult strategic decisions and still dread playing out the resulting battles.

**Alternative / Reuse Opportunity:** The cheapest observation that could reverse the ranking is to ask the owner, about two remembered battles: **“When did you know how the rest of the battle would go? Would you willingly play it again if headquarters gave you a different reason to win?”** Ask what made an exceptional battle exceptional before suggesting answers. If the owner knew the outcome during deployment and would still prefer auto-resolve, investigate battlefield behaviour and layouts before any of the three proposed changes. If they enjoyed executing the battles but resented having to repeat them for negligible progress, investigate consequences first. No mod or new play session is needed to obtain this initial distinction.

## 2. The stock game may already contain the experience sought

**Severity:** Major  
**Dimension:** Contrarian / YAGNI & Code Minimization

**Challenge/Risk:** The 1916 start, directed objectives, adjustable battle timer, starting-resource options and Endless Campaign already address several complaints in the evidence register (02, *The stock game already answers part of the brief*). S11 and S18 report meaningful evolution as the campaign progresses. S12 reports ending before experiencing it. This suggests a possible problem of access to variety rather than absence of variety. The readings do not establish which options the owner has tried.

**Alternative / Reuse Opportunity:** Treat the stock 1916 campaign as a potential answer, not merely a control for the third experiment. Separately establish whether the complaint is about reaching interesting technology or whether the additional technology still leaves the same dominant play. If the later start sustains interest across return visits, recommend it and defer campaign alterations. If it merely postpones boredom by a few battles, a new opening arrangement is particularly unlikely to justify its maintenance cost.

## 3. A completed limited order may provide no new reason to stop

**Severity:** Major  
**Dimension:** Contrarian / YAGNI & Code Minimization

**Challenge/Risk:** In the imagined example (concepts brief, *A decision the player could describe*), suppose the order pays on capturing a point and the player retains that payment whether they stop or continue. Once credited, the reward is common to both choices. Unless it changes a binding resource constraint or another consequence, the additional costs and benefits of pursuing a Great Victory remain the same. The order might change whether the player starts the battle without changing whether they finish it. Worse, an incentive to enter an otherwise unwanted battle could increase exposure to the very repetition being addressed.

**Alternative / Reuse Opportunity:** Ask what the commander actually saves or preserves by stopping after the point, above what an ordinary minor victory already achieves. The stock game already models Will, fatigue, reinforcement costs and ceasefire offers (02, *The stock game already answers part of the brief*). If no incremental reason can be identified, retire the stopping-point claim. A more interesting campaign event would make **undertaking a battle compete with a non-battle commitment**, using existing movement, intelligence or construction opportunities. The cost is establishing that the alternatives genuinely exclude one another in the relevant window; an objective description cannot establish that by itself.

## 4. A different opponent response could yield more variety than a larger content catalogue

**Severity:** Major  
**Dimension:** Contrarian / YAGNI & Code Minimization

**Challenge/Risk:** The AI proposal concentrates on distinct openings. A different opening can still converge on the same predictable remainder. S09, S12, S20 and C2 suggest that what happens after first contact deserves at least equal attention. Conversely, the published AI already supports priority defence, cancellation of opportunistic actions and multiple scouting destinations (01, *Theatre commander*). Apparently passive behaviour is not necessarily missing behaviour.

**Alternative / Reuse Opportunity:** Explore an opponent whose distinguishing feature is **when it revises its plan**, rather than which plan it starts with. A change of control could lead an opponent to contest the loss or preserve its remaining position, making the player's familiar opening less conclusive. The documented battle managers, allocations and `CONTROLPOINT_CHANGE` provide research leads (01, *Field commander*), not proof of safe control.

This is a large Lua investigation with substantial balance and regression costs. It earns priority only if a stock opponent repeatedly fails to reconsider a materially changed situation despite having viable alternatives. If the difference is already present but invisible, investigate feedback instead. If ordinary economic constraints explain the behaviour, changing battle AI is the wrong remedy.

## 5. Persistent consequences need not mean persistent ownership

**Severity:** Major  
**Dimension:** Contrarian / YAGNI & Code Minimization

**Challenge/Risk:** A dispatch acknowledging yesterday's success may make the campaign more readable while leaving tomorrow's possibilities identical. Conversely, recreating the precise occupied front introduces identity, deployment, save and balance problems that the documented interfaces do not resolve (01, *Crossing the boundary and saving*). These are not the only two choices.

**Alternative / Reuse Opportunity:** Explore a campaign in which **repeated fighting changes the kind of operation a sector warrants**. A frequently contested sector might become eligible for a relief or reorganisation assignment instead of another offensive request, while a quiet sector retains different opportunities. This would give an old battlefield a mechanically different future without granting territory or increasing income. The existing local battle-count progression, fatigue, strategic movement and defence objectives are the starting points.

The cost is medium to large: the readings do not establish that the scheduler can reliably obtain the relevant local history when choosing an offer. There is also a risk of encouraging unnecessary battles to unlock preferable assignments. Reject the direction if it requires a parallel campaign history or if the only observable consequence is a different message. It would answer a desire for consequential history, **not** R5's specific desire to retain captured ground.

## 6. A different battle type may be a better investment than another campaign map

**Severity:** Major  
**Dimension:** Contrarian / YAGNI & Code Minimization

**Challenge/Risk:** S20 objects to repeated layouts, but R7 objects to identical tasks. A new battlefield with the same victory problem may provide one unfamiliar evening and then become another solved map. The campaign integration costs remain substantial regardless of how quickly the novelty wears off.

**Alternative / Reuse Opportunity:** Consider a self-contained **relief operation** in which the central question is whether a threatened position can be maintained until relief, rather than whether the entire battlefield can be cleared. This borrows the changing initiative of Verdun and the linked situations of Close Combat without requiring a new campaign economy. The documented Historical Battle example, mission objectives, map scripts and existing terrain tools offer a more bounded research surface than campaign-wide changes (01, *What shipped, and how the loader works*; *Field commander*).

First establish whether an ordinary stock defence already delivers this experience. If it does, the interesting question becomes why the campaign offers too few such situations. If it does not, a distinct scenario is worth investigating before commissioning terrain. Cost is medium to large even with existing geography: objective authority, opponent behaviour, completion conditions and replay value remain unverified. Campaign integration should earn a separate decision. A successful standalone battle would demonstrate an enjoyable alternative, not yet a solution to campaign repetition.
