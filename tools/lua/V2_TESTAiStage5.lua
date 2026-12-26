-- TEST-only Stage 5 Design-C Trench Siting witness (Skirmish E1/E2 check).
-- Emits paired require/_ack receipts (V2_TEST5_*) verifying zero free-Supply supplements,
-- 0-Supply cost on refused Request_Create_Structure (E1), exact XY/facing placement with
-- zero silent snaps (E2, <= 1u XY delta and <= 1 deg facing delta), >= 90% legal-spot
-- acceptance, and >= 4 comm trenches. Fail-closed on unreadable coordinates/facing/currency.
local M = {}

local function emit_ack(emit, seen, tag)
    if seen[tag] then
        return true
    end
    local ok, res = pcall(emit, 'AI.V2_TEST5_' .. tag)
    if ok and res == true then
        seen[tag] = true
        return true
    end
    return false
end

local function angle_delta(a, b)
    local d = math.abs((a - b) % 360)
    return d > 180 and (360 - d) or d
end

local function is_snapped(ev)
    if
        type(ev.created_x) ~= 'number'
        or type(ev.created_y) ~= 'number'
        or type(ev.created_facing) ~= 'number'
    then
        return true
    end
    if math.abs(ev.created_x - (ev.req_x or 0)) > 1.0 or math.abs(ev.created_y - (ev.req_y or 0)) > 1.0 then
        return true
    end
    if type(ev.req_facing) == 'number' and angle_delta(ev.created_facing, ev.req_facing) > 1.0 then
        return true
    end
    return false
end

local function record_refusal(emit, seen, ev)
    local ok_cost = type(ev.before_supply) == 'number'
        and type(ev.after_supply) == 'number'
        and ev.before_supply == ev.after_supply
    emit_ack(emit, seen, ok_cost and 'siting_e1_zero_cost' or 'siting_e1_cost_fault')
end

local function record_accept(emit, seen, counters, ev)
    counters.accepted = counters.accepted + 1
    if is_snapped(ev) then
        counters.snapped = counters.snapped + 1
        emit_ack(emit, seen, 'siting_snap_fault')
    end
end

local function emit_done_receipts(emit, seen, counters, stats)
    emit_ack(emit, seen, 'siting_done')
    if counters.snapped == 0 and counters.accepted >= 1 then
        emit_ack(emit, seen, 'siting_e2_no_snap_ok')
    end
    if counters.legal_attempts >= 1 and (counters.accepted / counters.legal_attempts) >= 0.90 then
        emit_ack(emit, seen, 'siting_accept_90_ok')
    end
    local comm_n = type(stats) == 'table' and type(stats.by_cat) == 'table' and (stats.by_cat.COMM or 0) or 0
    if comm_n >= 4 then
        emit_ack(emit, seen, 'siting_comm_ok')
    end
end

---Create a TEST-only witness for the Stage 5 Design-C pre-battle trench siting check.
---@param emit fun(name: string): any
---@return table
function M.create(emit)
    local seen = {}
    local counters = { accepted = 0, legal_attempts = 0, snapped = 0 }
    return {
        on_siting_start = function(supplements_zero)
            emit_ack(emit, seen, 'siting_init')
            emit_ack(emit, seen, supplements_zero == true and 'siting_no_sup_ok' or 'siting_sup_fault')
        end,
        on_structure_attempt = function(ev)
            if type(ev) ~= 'table' then
                return
            end
            if ev.is_e1_probe ~= true then
                counters.legal_attempts = counters.legal_attempts + 1
            end
            if ev.accepted == true then
                record_accept(emit, seen, counters, ev)
            else
                record_refusal(emit, seen, ev)
            end
        end,
        on_siting_done = function(stats)
            emit_done_receipts(emit, seen, counters, stats)
        end,
    }
end

return M
