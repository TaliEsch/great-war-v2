-- TEST-only strictly passive read-only witness for AI Cheat Settings (`--TEST ai-cheats`).
-- NEVER wires KV, NEVER reads or writes engine bridge globals, and NEVER mutates game state.
-- Logs applied read-back values reported by `ModSettings/AICheatsBridge` and `V2_BestAI_Tactical`.

local M = {}

local function fmt_values(vals)
    local v = type(vals) == 'table' and vals or {}
    return 'gold='
        .. tostring(v.gold_bonus)
        .. ' supply='
        .. tostring(v.supply_bonus)
        .. ' health='
        .. tostring(v.health_bonus)
        .. ' damage='
        .. tostring(v.damage_bonus)
        .. ' vision='
        .. tostring(v.free_vision)
        .. ' tech='
        .. tostring(v.free_tech)
        .. ' limits='
        .. tostring(v.relaxed_limits)
        .. ' fast='
        .. tostring(v.fast_reinforce)
end

local function format_observer_event(ev)
    if type(ev) ~= 'table' or type(ev.kind) ~= 'string' then
        return nil
    end
    if ev.kind == 'strat_init' then
        return '[V2_AICheats] strat_init diff='
            .. tostring(ev.difficulty)
            .. ' base_supply_rate='
            .. tostring(ev.base_supply_rate)
            .. ' base_gold_rate='
            .. tostring(ev.base_gold_rate)
            .. ' strat_supply='
            .. tostring(ev.strat_supply)
            .. ' '
            .. fmt_values(ev.values)
    end
    if ev.kind == 'strat_return' then
        local v = type(ev.values) == 'table' and ev.values or {}
        return '[V2_AICheats] strat_return kv_applied='
            .. tostring(ev.kv_applied)
            .. ' diff='
            .. tostring(ev.difficulty)
            .. ' seq='
            .. tostring(ev.kv_seq)
            .. ' fast='
            .. tostring(v.fast_reinforce)
            .. ' supply='
            .. tostring(v.supply_bonus)
    end
    if ev.kind == 'strat_attr' then
        return string.format(
            '[V2_AICheats] strat_attr attr=%s orig=%.4f applied=%.4f delta=%.4f',
            tostring(ev.attr),
            tonumber(ev.orig) or 0,
            tonumber(ev.applied) or 0,
            tonumber(ev.delta) or 1
        )
    end
    if ev.kind == 'battle_supply' then
        return string.format(
            '[V2_AICheats] battle_supply from_kv=%s before=%s add=%s applied_after=%s delta=%.4f',
            tostring(ev.from_kv == true),
            tostring(ev.before),
            tostring(ev.add),
            tostring(ev.applied_after),
            tonumber(ev.delta) or 1
        )
    end
    if ev.kind == 'gen_act' then
        return '[V2_AICheats] gen_act name=' .. tostring(ev.name) .. ' id=' .. tostring(ev.id)
    end
    if ev.kind == 'tactical_sync' then
        return '[V2_AICheats] tactical_sync from_kv='
            .. tostring(ev.from_kv == true)
            .. ' diff='
            .. tostring(ev.difficulty)
            .. ' seq='
            .. tostring(ev.kv_seq)
    end
    return nil
end

---Create a strictly passive witness logging applied read-back AI Cheat Settings values via `log_fn`.
---@param log_fn (fun(line: string))?
---@return table
function M.create(log_fn)
    local emit = type(log_fn) == 'function' and log_fn or function() end
    return {
        cheat_observer = function(ev)
            local line = format_observer_event(ev)
            if line ~= nil then
                emit(line)
            end
        end,
        on_cheat_flags = function(cheats, dm, aidata)
            local active = type(cheats) == 'table' and cheats.fast_reinforce == true
            local tick = type(dm) == 'table' and dm.DefenseTick or nil
            local pulse = type(aidata) == 'table' and aidata.DefensePulse or nil
            emit(
                '[V2_AICheats] fast_reinforce active='
                    .. tostring(active)
                    .. ' applied_tick='
                    .. tostring(tick)
                    .. ' applied_pulse='
                    .. tostring(pulse)
            )
        end,
        on_burst_spawn = function(extra)
            emit('[V2_AICheats] burst_spawn extra=' .. tostring(extra or 1))
        end,
    }
end

return M
