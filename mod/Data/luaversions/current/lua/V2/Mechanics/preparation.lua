-- Offline only. One choice across both directions; never a regional effect.
---@class V2PlanEdge
---@field source string
---@field dest string

---@class V2PlanTerms: V2PlanEdge
---@field side string
---@field opponent string

---@class V2PlanFacts
---@field role? string
---@field source_owner? string
---@field dest_owner? string
---@field continuous? boolean
---@field cleared? boolean
---@field supply? integer
---@field currency? string
---@field amount? integer
---@field before? integer
---@field after? integer
---@field first? boolean
---@field fee? integer
---@field mode? string
---@field battle? integer
---@field request? string
---@field charged? integer

---@class V2PlanState
---@field phase? string
---@field plan? string
---@field battle? integer
---@field mode? string
---@field supply? integer

---@class V2PlanEvent
---@field kind string
---@field round integer
---@field side? string
---@field id? string
---@field source? string
---@field dest? string
---@field region? string
---@field payload? V2PlanFacts
---@field result? string

---@class V2PlanIntent
---@field kind 'prep_choice'|'prep_discount'
---@field id string
---@field cause string
---@field source string
---@field dest string
---@field side string
---@field role string
---@field round integer
---@field expires integer
---@field currency string
---@field amount? integer
---@field supply? integer
---@field plan? string
---@field battle? integer
---@field mode? string
---@field fee? integer
---@field reduction? integer

---@class V2PlanRule
---@field id string
---@field version integer
---@field events table<string,boolean>
local rule = {
    id = 'preparation',
    version = 1,
    events = {
        round = true,
        ownership = true,
        prep_offer = true,
        prep_payment = true,
        prep_cancel = true,
        prep_attack = true,
        prep_settlement = true,
    },
}

---@param state V2PlanState # candidate plan phase and any pending battle
---@param cfg V2PlanData # plan directions, offer round and costs
---@param round integer # current campaign round
---@param util {integer: fun(n:number?,low:integer,high:integer):boolean} # bounded integer checks supplied by the host
---@return boolean valid # plan, timing and payment fields agree
function rule.valid(state, cfg, round, util)
    if type(state) ~= 'table' then
        return false
    end
    -- Store seeds every new slot with {}, even after the offer window.
    if not next(state) then
        return true
    end
    for k in pairs(state) do
        if k ~= 'phase' and k ~= 'plan' and k ~= 'battle' and k ~= 'mode' and k ~= 'supply' then
            return false
        end
    end
    local phase = state.phase
    local function valid_battle()
        return round == cfg.start + 2
            and cfg.plans[state.plan] ~= nil
            and util.integer(state.battle, 1, 999999)
            and (state.mode == 'manual' or state.mode == 'auto')
    end
    local function valid_window()
        if state.battle ~= nil or state.mode ~= nil then
            return false
        end
        if phase == 'closed' then
            return state.plan == nil
        end
        if not cfg.plans[state.plan] then
            return false
        end
        return (phase == 'paid' and round == cfg.start)
            or (phase == 'waiting' and round == cfg.start + 1)
            or (phase == 'ready' and round == cfg.start + 2)
    end
    local function valid_phase()
        if phase == 'offered' then
            return round == cfg.start
                and cfg.plans[state.plan] ~= nil
                and state.battle == nil
                and state.mode == nil
                and util.integer(state.supply, cfg.floor + cfg.price, cfg.max_supply)
        end
        if state.supply ~= nil then
            return false
        end
        if phase == 'pending' or phase == 'used' then
            return valid_battle()
        end
        return valid_window()
    end
    return valid_phase()
end

---@param state V2PlanState # private copy of plan phase and any pending battle
---@param e V2PlanEvent # choice, payment, attack or campaign update
---@param cfg V2PlanData # plan directions, offer round and costs
---@return V2PlanState next_state # next phase for the single decision window
---@return V2PlanIntent[] intents # candidate choice or discount, never a debit
function rule.step(state, e, cfg)
    local phase, kind, r = state.phase, e.kind, e.round
    local function close()
        return { phase = 'closed' }, {}
    end
    if phase == 'closed' or r < cfg.start then
        return state, {}
    end
    local id = state.plan or e.id
    local plan, facts = cfg.plans[id], e.payload
    local function matched_payload()
        return plan
            and e.id == id
            and e.side == plan.side
            and e.source == plan.source
            and e.dest == plan.dest
            and type(facts) == 'table'
            and facts.role == 'attacker'
            and facts.source_owner == plan.side
            and facts.dest_owner == plan.opponent
            and facts.continuous == true
            and facts
    end
    local function affordable(supply)
        return type(supply) == 'number'
            and supply >= cfg.floor + cfg.price
            and supply <= cfg.max_supply
            and supply == math.floor(supply)
    end
    local function advance()
        if r == cfg.start then
            return state, {}
        end
        if (phase == 'paid' and r == cfg.start + 1) or (phase == 'waiting' and r == cfg.start + 2) then
            if matched_payload() then
                return { phase = phase == 'paid' and 'waiting' or 'ready', plan = id }, {}
            end
        end
        return close()
    end
    local function ownership()
        -- Even a same-round recapture cannot restore the window.
        for _, edge in pairs(cfg.plans) do
            if e.region == edge.source or e.region == edge.dest then
                return close()
            end
        end
        return state, {}
    end
    local function offer()
        if kind ~= 'prep_offer' or r ~= cfg.start then
            return state, {}
        end
        local p = matched_payload()
        if not p or p.cleared ~= true or not affordable(p.supply) then
            return state, {}
        end
        return { phase = 'offered', plan = id, supply = p.supply }, {
            {
                kind = 'prep_choice',
                cause = 'reserve_supply',
                id = id,
                source = plan.source,
                dest = plan.dest,
                side = plan.side,
                role = p.role,
                round = r,
                expires = r + 1,
                currency = 'Supply',
                amount = -cfg.price,
                supply = p.supply,
            },
        }
    end
    local function cancelled()
        return kind == 'prep_cancel'
            and e.id == id
            and e.side == plan.side
            and e.source == plan.source
            and e.dest == plan.dest
            and phase ~= 'pending'
            and phase ~= 'used'
    end
    local function payment()
        -- One offer only: even an uncorrelated receipt exhausts the attempt.
        if r ~= cfg.start then
            return close()
        end
        local p = matched_payload()
        if
            not p
            or e.result ~= 'paid'
            or p.currency ~= 'Supply'
            or p.amount ~= -cfg.price
            or p.before ~= state.supply
            or p.after ~= state.supply - cfg.price
        then
            return close()
        end
        return { phase = 'paid', plan = id }, {}
    end
    local function unrelated()
        -- Only the exact mirror and the Verdun → Metz control are known
        -- unrelated. An ambiguous order must not preserve a second chance.
        if
            (e.source == plan.dest and e.dest == plan.source)
            or (e.source == cfg.control.source and e.dest == cfg.control.dest)
        then
            return true
        end
        return false
    end
    local function attack()
        if phase ~= 'ready' or r ~= cfg.start + 2 then
            return close()
        end
        local p = matched_payload()
        if
            not p
            or p.first ~= true
            or p.fee ~= cfg.fee
            or (p.mode ~= 'manual' and p.mode ~= 'auto')
            or type(p.battle) ~= 'number'
            or not (p.battle >= 1 and p.battle <= 999999 and p.battle == math.floor(p.battle))
        then
            return close()
        end
        return { phase = 'pending', plan = id, battle = p.battle, mode = p.mode }, {
            {
                kind = 'prep_discount',
                cause = 'paid_supply',
                id = id .. '_' .. p.battle,
                plan = id,
                round = r,
                expires = r + 1,
                side = plan.side,
                source = plan.source,
                dest = plan.dest,
                role = p.role,
                battle = p.battle,
                mode = p.mode,
                currency = 'Supply',
                fee = cfg.fee,
                reduction = cfg.reduction,
            },
        }
    end
    local function settle()
        if r ~= cfg.start + 2 then
            return close()
        end
        local p = matched_payload()
        if
            not p
            or e.result ~= 'applied'
            or p.request ~= id .. '_' .. state.battle
            or p.battle ~= state.battle
            or p.mode ~= state.mode
            or p.currency ~= 'Supply'
            or p.fee ~= cfg.fee
            or p.charged ~= cfg.fee - cfg.reduction
        then
            return close()
        end
        return { phase = 'used', plan = id, battle = state.battle, mode = state.mode }, {}
    end
    local function resolve()
        if kind == 'prep_payment' and phase == 'offered' then
            return payment()
        end
        if kind == 'prep_attack' and phase ~= 'pending' and phase ~= 'used' then
            if unrelated() then
                return state, {}
            end
            return attack()
        end
        if kind == 'prep_settlement' and phase == 'pending' then
            return settle()
        end
        return state, {}
    end
    if kind == 'round' then
        return advance()
    end
    if kind == 'ownership' then
        return ownership()
    end
    if not phase then
        return offer()
    end
    if cancelled() then
        return close()
    end
    return resolve()
end

return rule
