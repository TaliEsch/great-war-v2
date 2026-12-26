-- Thin additive strategic AI entrypoint wrapping unmodified stock `AI.TGWStrategicAI`.
-- Implements Stage 6a (gq-ai-desk-3 Arm C dynamic limits + 4 mandatory safety rails) and
-- Stage 6b (gq-ai-desk-4 Arm N need-based builder, cap <= 2/turn + 3 mandatory safety rails).
-- Zero forked stock files, zero difficulty reads, weather kept stock. Applies to V2-started
-- campaigns; persists validated plain state via `V2/Core` + `V2/Store` in `V2_BestAI_StratState`
-- and binds strictly zero-upvalue globals so Save/Load serializes cleanly by bytecode.

local ok_stock, stock_res = pcall(function()
    return require('AI.TGWStrategicAI')
end)
if ok_stock and (stock_res == nil or stock_res == true) and type(TGWStrategicAI) == 'table' then
    local function try_req(fn)
        local ok, mod = pcall(fn)
        return (ok and type(mod) == 'table') and mod or nil
    end
    local adapter = try_req(function()
        return require('AI.V2_Strategies.V2_AI_Strategic')
    end)
    if adapter then
        local deps = {
            core = try_req(function()
                return require('V2.Core')
            end),
            store = try_req(function()
                return require('V2.Store')
            end),
            util = try_req(function()
                return require('V2.Util')
            end),
            data = try_req(function()
                return require('V2.Mechanics.enemy_commander_strategicData')
            end),
            rule = try_req(function()
                return require('V2.Mechanics.enemy_commander_strategic')
            end),
        }
        adapter.bootstrap(deps, InitializeAI, UpdateAI, TGWStrategicAI)
    end
end

V2_BestAI_StratState = type(V2_BestAI_StratState) == 'table' and V2_BestAI_StratState or { disabled = false }

function V2_BestAI_Strat_Hooks()
    return {
        espionage = V2_BestAI_Strat_ConductEspionage,
        on_cleared = V2_BestAI_Strat_OnAIClearedToStart,
        end_turn = V2_BestAI_Strat_EndTurn,
        convert = V2_BestAI_Strat_ConvertCurrency,
        purchase = V2_BestAI_Strat_Purchase,
        purchase_units = V2_BestAI_Strat_PurchaseUnits,
        plan_attacks = V2_BestAI_Strat_PlanAttacks,
        movement = V2_BestAI_Strat_ConductMovement,
        can_move = V2_BestAI_Strat_CanMoveCorps,
        build_structures = V2_BestAI_Strat_BuildStructures,
    }
end

function V2_BestAI_Strat_AttachWitness(w)
    require('AI.V2_Strategies.V2_AI_Strategic').attach_witness(w)
end

function V2_BestAI_Strat_StoreRoot()
    return require('AI.V2_Strategies.V2_AI_Strategic').store_root(V2_BestAI_StratState)
end

function V2_BestAI_Strat_ConductEspionage(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'espionage',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function V2_BestAI_Strat_OnAIClearedToStart(data, params)
    local ai = (type(params) == 'table' and params.self) or TGWStrategicAI
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'on_cleared',
        V2_BestAI_StratState,
        ai,
        PGGame,
        PGAI,
        data,
        params
    )
end

function V2_BestAI_Strat_EndTurn(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'end_turn',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function V2_BestAI_Strat_ConvertCurrency(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'convert',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function V2_BestAI_Strat_Purchase(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'purchase',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function V2_BestAI_Strat_PurchaseUnits(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'purchase_units',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function V2_BestAI_Strat_PlanAttacks(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'plan_attacks',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function V2_BestAI_Strat_ConductMovement(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'movement',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function V2_BestAI_Strat_CanMoveCorps(self, regions, from_idx, to_idx, move_type, nat_check)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'can_move',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI,
        regions,
        from_idx,
        to_idx,
        move_type,
        nat_check
    )
end

function V2_BestAI_Strat_BuildStructures(self)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'build_structures',
        V2_BestAI_StratState,
        self,
        PGGame,
        PGAI
    )
end

function InitializeAI(player_id, faction_type)
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'init',
        V2_BestAI_StratState,
        TGWStrategicAI,
        PGGame,
        PGAI,
        player_id,
        faction_type,
        V2_BestAI_Strat_Hooks()
    )
end

function UpdateAI()
    return require('AI.V2_Strategies.V2_AI_Strategic').handle(
        'update',
        V2_BestAI_StratState,
        TGWStrategicAI,
        PGGame,
        PGAI,
        V2_BestAI_Strat_Hooks()
    )
end
