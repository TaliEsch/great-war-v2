-- Offline only. One choice across both directions; never a regional effect.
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
        return round == cfg.start + 2
            and cfg.plans[state.plan] ~= nil
            and util.integer(state.battle, 1, 999999)
            and (state.mode == 'manual' or state.mode == 'auto')
    end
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

function rule.step(state, e, cfg)
    local phase, kind, r = state.phase, e.kind, e.round
    local function close()
        return { phase = 'closed' }, {}
    end
    if phase == 'closed' or r < cfg.start then
        return state, {}
    end
    local id = state.plan or e.id
    local plan, p = cfg.plans[id], e.payload
    local function matches()
        return plan
            and e.id == id
            and e.side == plan.side
            and e.source == plan.source
            and e.dest == plan.dest
            and type(p) == 'table'
            and p.role == 'attacker'
            and p.source_owner == plan.side
            and p.dest_owner == plan.opponent
            and p.continuous == true
    end
    local function affordable(supply)
        return type(supply) == 'number'
            and supply >= cfg.floor + cfg.price
            and supply <= cfg.max_supply
            and supply == math.floor(supply)
    end
    if kind == 'round' then
        if r == cfg.start then
            return state, {}
        end
        if (phase == 'paid' and r == cfg.start + 1) or (phase == 'waiting' and r == cfg.start + 2) then
            if matches() then
                return { phase = phase == 'paid' and 'waiting' or 'ready', plan = id }, {}
            end
        end
        return close()
    end
    if kind == 'ownership' then
        -- Even a same-round recapture cannot restore the window.
        for _, edge in pairs(cfg.plans) do
            if e.region == edge.source or e.region == edge.dest then
                return close()
            end
        end
        return state, {}
    end
    if not phase then
        if
            kind ~= 'prep_offer'
            or r ~= cfg.start
            or not matches()
            or p.cleared ~= true
            or not affordable(p.supply)
        then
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
    if
        kind == 'prep_cancel'
        and e.id == id
        and e.side == plan.side
        and e.source == plan.source
        and e.dest == plan.dest
        and phase ~= 'pending'
        and phase ~= 'used'
    then
        return close()
    end
    if kind == 'prep_payment' and phase == 'offered' then
        -- One offer only: even an uncorrelated receipt exhausts the attempt.
        if
            r ~= cfg.start
            or not matches()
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
    if kind == 'prep_attack' and phase ~= 'pending' and phase ~= 'used' then
        -- Only the exact mirror and the Verdun → Metz control are known
        -- unrelated. An ambiguous order must not preserve a second chance.
        if
            (e.source == plan.dest and e.dest == plan.source)
            or (e.source == cfg.control.source and e.dest == cfg.control.dest)
        then
            return state, {}
        end
        if
            phase ~= 'ready'
            or r ~= cfg.start + 2
            or not matches()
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
    if kind == 'prep_settlement' and phase == 'pending' then
        if
            r ~= cfg.start + 2
            or not matches()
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
    return state, {}
end

return rule
