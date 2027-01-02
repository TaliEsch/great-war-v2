-- Tactical runtime for Held Ground (persistent flag carry-over).
-- Receives all engine capabilities via host ports injected by the reviewed adapter;
-- zero direct engine globals or forbidden tokens so mod/ stays strictly player_only-clean.
-- Symmetric for both F1 (Allied) and F2 (German), human and AI alike.
local runtime = { module = 'V2_HeldGround' }

local FACTION_SIDE = { Faction1 = 'F1', Faction2 = 'F2' }

---@param host table
---@param player any
---@return 'F1'|'F2'?
local function player_side(host, player)
    if not player then
        return nil
    end
    local ok, faction = pcall(host.game.Get_Player_Faction, player)
    if not ok or type(faction) ~= 'string' then
        return nil
    end
    return FACTION_SIDE[faction]
end

---@param host table
---@return table
local function side_map(host)
    local info = host.sides_info and host.sides_info() or {}
    local out = { by_side = {}, by_team = {}, controls = info.controls or {}, env_player = info.env_player }
    for _, entry in ipairs({ info.side_a, info.side_b }) do
        if type(entry) == 'table' and entry.PlayerRef then
            local side = player_side(host, entry.PlayerRef)
            if side then
                out.by_side[side] = entry
                if entry.TeamRef ~= nil then
                    out.by_team[entry.TeamRef] = side
                end
            end
        end
    end
    out.side_a = info.side_a
    out.side_b = info.side_b
    return out
end

---@param host table
---@param sm table
---@param obj any
---@return 'F1'|'F2'?
local function cp_owner_side(host, sm, obj)
    if not obj or type(host.game.Get_Capture_Point_Owning_Team) ~= 'function' then
        return nil
    end
    local ok, team = pcall(host.game.Get_Capture_Point_Owning_Team, obj)
    if not ok or team == nil then
        return nil
    end
    return sm.by_team[team]
end

---@param host table
---@param hg table
---@param x number
---@param y number
---@return table<string, boolean>
local function regions_at(host, hg, x, y)
    local game = host.game
    if
        type(game.Get_Terrain_Region_Bits_At_Location) ~= 'function'
        or type(game.Get_Terrain_Region_Name) ~= 'function'
    then
        return {}
    end
    local ok, mask = pcall(game.Get_Terrain_Region_Bits_At_Location, x, y)
    if not ok or type(mask) ~= 'number' then
        return {}
    end
    return hg.decode_regions(mask, game.Get_Terrain_Region_Name)
end

---@param host table
---@param obj any
---@return number?, number?
local function object_xy(host, obj)
    local game = host.game
    if not obj or type(game.Get_Object_X) ~= 'function' or type(game.Get_Object_Y) ~= 'function' then
        return nil, nil
    end
    local okx, x = pcall(game.Get_Object_X, obj)
    local oky, y = pcall(game.Get_Object_Y, obj)
    if okx and oky and type(x) == 'number' and type(y) == 'number' then
        return x, y
    end
    return nil, nil
end

---@param host table
---@param text string
local function log_line(host, text)
    if host.link and type(host.link.Log) == 'function' then
        pcall(host.link.Log, 'INFO', text)
    end
end

---@param data table
---@param side 'F1'|'F2'
---@return string?
local function side_hq_name(data, side)
    for name, owner_side in pairs(data.hq_objects) do
        if owner_side == side then
            return name
        end
    end
    return nil
end

---@param env table
---@param host table
---@param sm table
---@param field table
---@return table, table
local function read_snapshot(env, host, sm, field)
    local hg, data = env.held_ground, env.held_groundData
    local hq_owners, cp_owners = {}, {}
    for hq_name in pairs(data.hq_objects) do
        local ref = host.game.Get_Object_By_Name(hq_name)
        local owner = cp_owner_side(host, sm, ref)
        if owner then
            hq_owners[hq_name] = owner
        end
    end
    for _, cp_name in ipairs(data.cp_order) do
        local ref = host.game.Get_Object_By_Name(cp_name)
        local owner = cp_owner_side(host, sm, ref)
        if owner then
            cp_owners[cp_name] = owner
        end
    end
    -- Stock AI surrender (FAR_20x22_MAP_03.lua:2783-2810) transfers all CPs and HQs to the victor,
    -- which evaluate_end detects through hq_owners -> hq_fell. Human Cease Fire also sets the
    -- PlayerSurrendered object state (TRT_SURRENDER_HUMAN_CEASE_FIRED), so keep surrender = false.
    local snap = {
        region = field.region,
        depth = field.depth,
        instance = field.instance,
        previous = field.previous,
        hq_owners = hq_owners,
        cp_owners = cp_owners,
        surrender = false,
    }
    return snap, hg.evaluate_end(snap, data)
end

---@param eval table?
---@return integer
local function eval_carried_count(eval)
    if type(eval) ~= 'table' or eval.hq_fell or type(eval.carried) ~= 'table' then
        return 0
    end
    local count = 0
    for _ in pairs(eval.carried) do
        count = count + 1
    end
    return count
end

---@param env table
---@param field table
---@param ticket string
---@param eval table
---@param reloaded boolean?
---@return string?
local function encode_eval_packet(env, field, ticket, eval, reloaded)
    local hg, data = env.held_ground, env.held_groundData
    if
        eval.reason == 'invalid_snapshot'
        or eval.reason == 'invalid_field'
        or eval.reason == 'invalid_previous'
    then
        return nil
    end
    local ok, pkt = pcall(hg.encode_packet, ticket, {
        region = field.region,
        depth = field.depth,
        instance = field.instance,
        previous = field.previous,
        holder = field.holder or field.defender,
        hq_fell = eval.hq_fell,
        flags = eval.carried,
        reloaded = reloaded == true,
    }, data)
    if not ok or type(pkt) ~= 'string' or #pkt == 0 then
        return nil
    end
    return pkt
end

---@param env table
---@param host table
---@param field table
---@param eval table
local function emit_record_logs(env, host, field, eval)
    local hg, data = env.held_ground, env.held_groundData
    if eval.hq_fell then
        log_line(host, hg.log_record(field.region, field.depth, 'NONE', 'NONE', true))
        return
    end
    for _, cp_name in ipairs(data.cp_order) do
        local owner = eval.carried[cp_name]
        if owner then
            log_line(host, hg.log_record(field.region, field.depth, cp_name, owner, false))
        end
    end
end

---@param host table
---@return number?
local function remaining_seconds(host)
    if type(host.remaining_time) ~= 'function' then
        return nil
    end
    local ok, rem = pcall(host.remaining_time)
    if ok and type(rem) == 'number' then
        return rem
    end
    return nil
end

---@param env table
---@param host table
---@param sm table
---@param field table
---@param ticket string
---@param emit_logs boolean
---@param reloaded boolean?
---@return string?, table?
local function write_end_packet(env, host, sm, field, ticket, emit_logs, reloaded)
    if type(ticket) ~= 'string' or #ticket == 0 then
        return nil, nil
    end
    local data = env.held_groundData
    local _, eval = read_snapshot(env, host, sm, field)
    local pkt = encode_eval_packet(env, field, ticket, eval, reloaded)
    if not pkt then
        return nil, eval
    end
    local ok_kv, written, kv_err = pcall(host.link.KV_Set, data.kv_prefix .. '.end', pkt)
    if not ok_kv or written ~= true or kv_err ~= nil then
        return nil, eval
    end
    if emit_logs then
        emit_record_logs(env, host, field, eval)
    end
    return pkt, eval
end

---@param host table
---@param key any
---@param entry table
---@return string?
local function resolve_slot_name(host, key, entry)
    if type(entry.name) == 'string' then
        return entry.name
    end
    if type(key) == 'string' then
        return key
    end
    if type(host.game.Get_Object_Name) == 'function' then
        local ok, name = pcall(host.game.Get_Object_Name, entry.obj_ref)
        if ok and type(name) == 'string' then
            return name
        end
    end
    return nil
end

---@param host table
---@param sm table
---@param data table
---@param key any
---@param entry any
---@return table?
local function cp_slot_entry(host, sm, data, key, entry)
    if type(entry) ~= 'table' or not entry.obj_ref then
        return nil
    end
    local name = resolve_slot_name(host, key, entry)
    if not name then
        return nil
    end
    local meta = data.control_points[name]
    local default_side = meta and meta.default_side or data.hq_objects[name]
    local def = default_side and sm.by_side[default_side] or nil
    if not def then
        return nil
    end
    local ok, live_team = pcall(host.game.Get_Capture_Point_Owning_Team, entry.obj_ref)
    if not ok or live_team == nil then
        return nil
    end
    return { name = name, entry = entry, default_team = def.TeamRef, live_team = live_team }
end

---@param env table
---@param host table
---@param sm table
local function reconcile_map_data(env, host, sm)
    local hg, data = env.held_ground, env.held_groundData
    if not sm.side_a or not sm.side_b then
        return
    end
    local slots = {}
    for _, ctrl in ipairs(sm.controls) do
        if type(ctrl) == 'table' then
            for _, list in ipairs({ ctrl.CommandTrenchIds, ctrl.ControlPointsIds }) do
                if type(list) == 'table' then
                    for key, entry in pairs(list) do
                        local slot = cp_slot_entry(host, sm, data, key, entry)
                        if slot then
                            slots[#slots + 1] = slot
                        end
                    end
                end
            end
        end
    end
    local rec = hg.reconcile_cp_counts(slots, sm.side_a.TeamRef, sm.side_b.TeamRef)
    if type(sm.side_a.CPoints) == 'table' then
        sm.side_a.CPoints.CPointsOwned = rec.side_a_owned
    end
    if type(sm.side_b.CPoints) == 'table' then
        sm.side_b.CPoints.CPointsOwned = rec.side_b_owned
    end
    for _, s in ipairs(slots) do
        s.entry.lost = rec.lost_by_name[s.name] == true
    end
end

---@param env table
---@param host table
---@param sm table
---@param field table
---@param carried table<string, 'F1'|'F2'>
local function restore_carried_cps(env, host, sm, field, carried)
    local hg, data = env.held_ground, env.held_groundData
    local srv = host.server
    for _, cp_name in ipairs(data.cp_order) do
        local owner = carried[cp_name]
        local side_info = owner and sm.by_side[owner] or nil
        local cp_ref = owner and host.game.Get_Object_By_Name(cp_name) or nil
        if owner and side_info and side_info.PlayerRef and cp_ref then
            local zeroed = false
            if type(srv.Set_Object_Attribute) == 'function' then
                zeroed = pcall(srv.Set_Object_Attribute, cp_ref, 'ScorePointValue', 0)
            end
            pcall(srv.Set_Capture_Point_Owning_Team, cp_ref, side_info.PlayerRef)
            log_line(host, hg.log_restore(field.region, field.depth, cp_name, owner, zeroed))
        end
    end
    reconcile_map_data(env, host, sm)
end

---@param env table
---@param host table
---@param cp_name string
local function restore_one_cp_score(env, host, cp_name)
    local set_attr = host.server and host.server.Set_Object_Attribute
    if type(set_attr) ~= 'function' then
        return
    end
    local cp_ref = host.game.Get_Object_By_Name(cp_name)
    if cp_ref then
        pcall(set_attr, cp_ref, 'ScorePointValue', env.held_groundData.cp_score_value)
    end
end

---@param env table
---@param host table
---@param carried table<string, 'F1'|'F2'>
local function restore_cp_scores(env, host, carried)
    for _, cp_name in ipairs(env.held_groundData.cp_order) do
        if carried[cp_name] then
            restore_one_cp_score(env, host, cp_name)
        end
    end
end

---@param env table
---@param host table
---@param lock_state table
---@param on_magnet fun(mag: any)?
---@return table[]
local function scan_carried_magnets(env, host, lock_state, on_magnet)
    local hg, data, game = env.held_ground, env.held_groundData, host.game
    local locked = {}
    if type(game.Collect_Objects_By_Type) ~= 'function' or type(game.Create_ObjectSet) ~= 'function' then
        return locked
    end
    local set = game.Create_ObjectSet()
    pcall(game.Collect_Objects_By_Type, set, 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT')
    for mag in game.ObjectSet_Values(set) do
        local x, y = object_xy(host, mag)
        if x and y then
            local regs = regions_at(host, hg, x, y)
            local should_lock, cp_name = hg.is_magnet_locked(regs, lock_state, data)
            if should_lock and cp_name then
                local oid = game.Get_Object_ID(mag)
                lock_state.slots[cp_name].magnets = lock_state.slots[cp_name].magnets + 1
                locked[#locked + 1] = { id = oid, cp_name = cp_name, x = x, y = y, unlocked = false }
                if on_magnet then
                    on_magnet(mag)
                end
            end
        end
    end
    return locked
end

---@param env table
---@param host table
---@param sm table
---@param lock_state table
---@return table[]
local function lock_spawn_magnets(env, host, sm, lock_state)
    local hg, data, srv = env.held_ground, env.held_groundData, host.server
    local locked = scan_carried_magnets(env, host, lock_state, function(mag)
        if type(srv.Remove_Object_State) == 'function' then
            pcall(srv.Remove_Object_State, mag, 'ReinforcementSpawnMagnet')
        end
        if sm.env_player and type(host.set_owner) == 'function' then
            pcall(host.set_owner, mag, sm.env_player)
        end
    end)
    for _, cp_name in ipairs(data.cp_order) do
        local slot = lock_state.slots[cp_name]
        if slot then
            log_line(host, hg.log_spawn_lock(cp_name, slot.magnets, lock_state.duration_s))
        end
    end
    return locked
end

---@param host table
---@param sm table
---@param cp_name string
---@return any
local function live_cp_player(host, sm, cp_name)
    local cp_ref = host.game.Get_Object_By_Name(cp_name)
    local live_side = cp_owner_side(host, sm, cp_ref)
    local info = live_side and sm.by_side[live_side] or nil
    return info and info.PlayerRef or sm.env_player
end

---@param env table
---@param host table
---@param sm table
---@param magnets table[]
---@param events table[]
local function unlock_magnets(env, host, sm, magnets, events)
    local hg, game, srv = env.held_ground, host.game, host.server
    local by_cp = {}
    for _, ev in ipairs(events) do
        by_cp[ev.cp_name] = ev
        log_line(host, hg.log_spawn_unlock(ev.cp_name, ev.reason, ev.elapsed))
    end
    for _, rec in ipairs(magnets) do
        if not rec.unlocked and by_cp[rec.cp_name] then
            local mag = rec.id and type(game.Get_Object_By_ID) == 'function' and game.Get_Object_By_ID(rec.id)
                or nil
            if mag then
                if type(srv.Add_Object_State) == 'function' then
                    pcall(srv.Add_Object_State, mag, 'ReinforcementSpawnMagnet')
                end
                local owner_player = live_cp_player(host, sm, rec.cp_name)
                if owner_player and type(host.set_owner) == 'function' then
                    pcall(host.set_owner, mag, owner_player)
                end
            end
            rec.unlocked = true
        end
    end
end

---@param game table
---@param obj any
---@param own_player any
---@param enemy_player any
---@return boolean
local function trench_has_room(game, obj, own_player, enemy_player)
    if type(game.Is_Object_In_State) == 'function' then
        local ok_g, can_garrison = pcall(game.Is_Object_In_State, obj, 'CanGarrison')
        if not ok_g or can_garrison ~= true then
            return false
        end
    end
    local ok_occ, occ = pcall(game.Get_Trench_Occupation, obj, own_player)
    local ok_cap, cap = pcall(game.Get_Trench_Max_Occupation, obj)
    if not ok_occ or not ok_cap or type(occ) ~= 'number' or type(cap) ~= 'number' or cap <= 0 or occ >= cap then
        return false
    end
    if enemy_player then
        local ok_e, eocc = pcall(game.Get_Trench_Occupation, obj, enemy_player)
        if not ok_e or type(eocc) ~= 'number' or eocc > 0 then
            return false
        end
    end
    return true
end

---@param host table
---@param obj any
---@param state table
---@param env table
---@param hx number?
---@param hy number?
---@return number?
local function rear_trench_dist2(host, obj, state, env, hx, hy)
    local tx, ty = object_xy(host, obj)
    if not tx or not ty then
        return nil
    end
    local regs = regions_at(host, env.held_ground, tx, ty)
    if env.held_ground.in_held_area(tx, ty, regs, state.cp_positions, state.carried, env.held_groundData) then
        return nil
    end
    if hx and hy then
        return (tx - hx) * (tx - hx) + (ty - hy) * (ty - hy)
    end
    return 0
end

---@param host table
---@param state table
---@param env table
---@param own_player any
---@param enemy_player any
---@param hx number?
---@param hy number?
---@return any
local function scan_rear_trenches(host, state, env, own_player, enemy_player, hx, hy)
    local game = host.game
    local set = game.Create_ObjectSet()
    pcall(game.Collect_Objects_By_Classification, set, 'Building')
    local best, best_d2 = nil, nil
    for obj in game.ObjectSet_Values(set) do
        if
            game.Get_Object_Owner_Player(obj) == own_player
            and trench_has_room(game, obj, own_player, enemy_player)
        then
            local d2 = rear_trench_dist2(host, obj, state, env, hx, hy)
            if d2 ~= nil and (best_d2 == nil or d2 < best_d2) then
                best, best_d2 = obj, d2
            end
        end
    end
    return best
end

---@param host table
---@param sm table
---@param state table
---@param env table
---@param side 'F1'|'F2'
---@return any
local function find_rear_trench(host, sm, state, env, side)
    local game = host.game
    local side_info = sm.by_side[side]
    local hq_name = side_hq_name(env.held_groundData, side)
    local hq_ref = hq_name and game.Get_Object_By_Name(hq_name) or nil
    if
        not side_info
        or not side_info.PlayerRef
        or type(game.Get_Trench_Occupation) ~= 'function'
        or type(game.Get_Trench_Max_Occupation) ~= 'function'
    then
        return hq_ref
    end
    local enemy_info = sm.by_side[side == 'F1' and 'F2' or 'F1']
    local hx, hy = object_xy(host, hq_ref)
    return scan_rear_trenches(
        host,
        state,
        env,
        side_info.PlayerRef,
        enemy_info and enemy_info.PlayerRef or nil,
        hx,
        hy
    ) or hq_ref
end

---@param ok boolean
---@param ret any
---@return 'errored'|'rejected'|'requested'
local function classify_order_call(ok, ret)
    if not ok then
        return 'errored'
    end
    if ret == false then
        return 'rejected'
    end
    -- Stock order calls return nil (unknown); never claim delivery from the call.
    return 'requested'
end

---@param host table
---@param player any
---@param hq_ref any
---@param comp any
---@return 'no_target'|'rejected'|'errored'|'requested'
local function move_tank_near_hq(host, player, hq_ref, comp)
    local game, srv = host.game, host.server
    local hx, hy = object_xy(host, hq_ref)
    if not hx or not hy then
        return 'no_target'
    end
    if type(srv.Order_Company_With_Target_Position) ~= 'function' then
        return 'rejected'
    end
    local rx, ry = hx, hy
    if type(game.Get_Nearest_Passable_Point) == 'function' then
        local ok_call, ok_pt, px, py = pcall(game.Get_Nearest_Passable_Point, player, 'VehicleNormal', hx, hy)
        if ok_call and ok_pt and type(px) == 'number' and type(py) == 'number' then
            rx, ry = px, py
        end
    end
    local ok, ret = pcall(srv.Order_Company_With_Target_Position, comp, 'MoveToLocation', rx, ry)
    return classify_order_call(ok, ret)
end

---@param host table
---@param sm table
---@param state table
---@param env table
---@param side 'F1'|'F2'
---@param comp any
---@return 'no_target'|'rejected'|'errored'|'requested'
local function garrison_rear_trench(host, sm, state, env, side, comp)
    local srv = host.server
    local trench = find_rear_trench(host, sm, state, env, side)
    if not trench then
        return 'no_target'
    end
    if type(srv.Order_Company_Garrison_Trench) ~= 'function' then
        return 'rejected'
    end
    local ok, ret = pcall(srv.Order_Company_Garrison_Trench, comp, trench)
    return classify_order_call(ok, ret)
end

---@param host table
---@param sm table
---@param state table
---@param env table
---@param rel table
---@param comp any
---@param last_status string?
---@return 'no_target'|'rejected'|'errored'|'requested'|nil
local function relocate_company(host, sm, state, env, rel, comp, last_status)
    local hg, game = env.held_ground, host.game
    local side_info = sm.by_side[rel.side]
    if not comp or not side_info or not side_info.PlayerRef then
        return nil
    end
    local hq_name = side_hq_name(env.held_groundData, rel.side)
    local status
    if rel.reason == 'tank' or rel.is_tank == true then
        status = move_tank_near_hq(
            host,
            side_info.PlayerRef,
            hq_name and game.Get_Object_By_Name(hq_name) or nil,
            comp
        )
    else
        status = garrison_rear_trench(host, sm, state, env, rel.side, comp)
    end
    if last_status ~= status then
        log_line(host, hg.log_cap_relocate(rel.id, rel.unit_type, rel.reason, rel.kept, rel.cap, status))
    end
    return status
end

---@param env table
---@param unit_type string
---@return boolean
local function company_is_tank(env, unit_type)
    return env.held_ground.is_tank_type(unit_type, env.held_groundData)
end

-- 10 s gives an infantry company (~200 u/s) time to walk clear of a ~2200 u carried region
-- without spamming repeat move orders every 1 Hz Pre-Battle tick; log on status changes.
local RELOCATE_COOLDOWN_TICKS = 10

---@param state table
---@param plan table
---@param host table
---@param sm table
---@param env table
---@param refs table
local function apply_relocations(state, plan, host, sm, env, refs)
    local active_rel = {}
    for _, rel in ipairs(plan.relocate) do
        local key = tostring(rel.id)
        active_rel[key] = true
        local last = state.relocated[key]
        if last == nil or (state.pre_ticks - last) >= RELOCATE_COOLDOWN_TICKS then
            state.relocated[key] = state.pre_ticks
            local status = relocate_company(host, sm, state, env, rel, refs[rel.id], state.logged_relocate[key])
            if status ~= nil then
                state.logged_relocate[key] = status
            end
        end
    end
    for key in pairs(state.relocated) do
        if not active_rel[key] then
            state.relocated[key] = nil
            state.logged_relocate[key] = nil
        end
    end
end

---@param host table
---@param state table
---@param tag string
---@param err any
local function log_fault_once(host, state, tag, err)
    if state.faults[tag] then
        return
    end
    state.faults[tag] = true
    log_line(host, 'HG fault ' .. tag .. ': ' .. tostring(err):sub(1, 140))
end

-- A single caption cannot tell the player which of two flags has filled.
-- Only count companies where ownership is known, never on the enemy flag.
local function single_human_flag(host, sm, carried)
    if type(host.human) ~= 'function' then
        return nil
    end
    local found
    for cp, side in pairs(carried) do
        local info = sm.by_side[side]
        if not info or not info.PlayerRef then
            return nil
        end
        local ok, human = pcall(host.human, info.PlayerRef)
        if not ok or type(human) ~= 'boolean' then
            return nil
        end
        if human then
            if found then
                return nil
            end
            found = cp
        end
    end
    return found
end

---@param env table
---@param host table
---@param state table
---@param full boolean?
local function show_held_notice(env, host, state, full)
    if state.faults.notice or type(host.show_notice) ~= 'function' then
        return
    end
    local text = env.held_ground.notice_text(state.carried, env.held_groundData, full)
    if not text or state.notice_text == text then
        return
    end
    local ok, shown = pcall(host.show_notice, text, full)
    if not ok or shown ~= true then
        log_fault_once(host, state, 'notice', ok and 'notice not shown' or tostring(shown))
        return
    end
    state.notice_text = text
    state.notice_shown = true
    log_line(host, env.held_ground.log_notice(text))
end

---@param env table
---@param host table
---@param sm table
---@param state table
local function run_forward_audit(env, host, sm, state)
    local hg, data, game = env.held_ground, env.held_groundData, host.game
    local set = game.Create_ObjectSet()
    pcall(game.Collect_Objects_By_Classification, set, 'Company')
    local list, refs = {}, {}
    for obj in game.ObjectSet_Values(set) do
        local owner = game.Get_Object_Owner_Player(obj)
        local side = player_side(host, owner)
        local oid = side and game.Get_Object_ID(obj) or nil
        local x, y
        if oid then
            x, y = object_xy(host, obj)
        end
        if side and oid and x and y then
            local key = tostring(oid)
            if not state.seq[key] then
                state.next_seq = state.next_seq + 1
                state.seq[key] = state.next_seq
            end
            local unit_type = tostring(game.Get_Object_Type_Name(obj) or 'COMPANY')
            list[#list + 1] = {
                id = oid,
                side = side,
                unit_type = unit_type,
                is_tank = company_is_tank(env, unit_type),
                x = x,
                y = y,
                regions = regions_at(host, hg, x, y),
                order_seq = state.seq[key],
            }
            refs[oid] = obj
        end
    end
    local plan = hg.plan_forward_relocations(list, state.carried, data, state.cp_positions)
    state.by_flag = plan.by_flag
    apply_relocations(state, plan, host, sm, env, refs)
end

---@param env table
---@param host table
---@param sm table
---@param state table
local function audit_forward_cap(env, host, sm, state)
    local game = host.game
    if
        state.auditing
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Objects_By_Classification) ~= 'function'
    then
        return
    end
    state.auditing = true
    local ok, err = pcall(run_forward_audit, env, host, sm, state)
    state.auditing = false
    if not ok then
        log_fault_once(host, state, 'audit', err)
    end
    if state.notice_shown and state.notice_flag then
        local count = ok and state.by_flag[state.notice_flag]
        show_held_notice(env, host, state, count and count.kept == 4 and count.remaining == 0)
    end
end

---@param env table
---@param host table
---@param sm table
---@param state table
local function push_ai_context(env, host, sm, state)
    local send = host.server and host.server.Send_AI_Function_Call
    if
        env.held_groundData.ai_context_enabled ~= true
        or type(send) ~= 'function'
        or type(host.human) ~= 'function'
    then
        return
    end
    local ai_side, ai_player = nil, nil
    for _, side in ipairs({ 'F1', 'F2' }) do
        local info = sm.by_side[side]
        if info and info.PlayerRef and host.human(info.PlayerRef) == false then
            ai_side, ai_player = side, info.PlayerRef
            break
        end
    end
    if not ai_side or not ai_player then
        return
    end
    local ctx = env.held_ground.ai_context(
        state.carried,
        state.lock,
        state.by_flag,
        ai_side,
        env.held_groundData,
        state.cp_positions
    )
    pcall(send, ai_player, 'V2_SetHeldGroundContext', ctx)
end

---@param env table
---@param host table
---@param state table
local function collect_cp_positions(env, host, state)
    local data = env.held_groundData
    local out = {}
    for _, cp_name in ipairs(data.cp_order) do
        if state.carried[cp_name] then
            local ref = host.game.Get_Object_By_Name(cp_name)
            local x, y = object_xy(host, ref)
            if x and y then
                out[cp_name] = { x = x, y = y }
            end
        end
    end
    state.cp_positions = out
end

-- 48u (~1 trench cell) preserves in-place Basic->Advanced upgrades whose object ID changes.
local UPGRADE_SITE_TOL_SQ = 48 * 48

---@param host table
---@return boolean, table<any, boolean>?, {x:number, y:number}[]?, string?
local function collect_building_baseline(host)
    local game = host.game
    if
        type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Objects_By_Classification) ~= 'function'
        or type(game.ObjectSet_Values) ~= 'function'
        or type(game.Get_Object_ID) ~= 'function'
    then
        return false, nil, nil, 'missing census api'
    end
    local ok_s, set = pcall(game.Create_ObjectSet)
    if not ok_s or not set then
        return false, nil, nil, 'create objectset failed'
    end
    local ok_c, res_c = pcall(game.Collect_Objects_By_Classification, set, 'Building')
    if not ok_c or res_c == false then
        return false, nil, nil, ok_c and 'collect returned false' or tostring(res_c)
    end
    local captured, sites, skipped = {}, {}, false
    local ok_loop, err_loop = pcall(function()
        for obj in game.ObjectSet_Values(set) do
            local ok_id, oid = pcall(game.Get_Object_ID, obj)
            local x, y = object_xy(host, obj)
            if not ok_id or oid == nil or not x or not y then
                skipped = true
                return
            end
            captured[oid] = true
            sites[#sites + 1] = { x = x, y = y }
        end
    end)
    if not ok_loop then
        return false, nil, nil, tostring(err_loop)
    end
    if skipped then
        return false, nil, nil, 'incomplete building baseline'
    end
    return true, captured, sites, nil
end

---@param x number
---@param y number
---@param sites {x:number, y:number}[]
---@return boolean
local function near_initial_site(x, y, sites)
    for _, site in ipairs(sites) do
        local dx, dy = x - site.x, y - site.y
        if dx * dx + dy * dy <= UPGRADE_SITE_TOL_SQ then
            return true
        end
    end
    return false
end

---@param state table
---@return boolean
local function removal_allowed(state)
    return state.nobuild_armed and state.baseline_ready and not state.removal_disabled
end

---@param host table
---@param state table
---@return boolean
local function snapshot_initial_works(host, state)
    local ok, captured, sites, why = collect_building_baseline(host)
    if not ok or not captured or not sites then
        state.baseline_ready = false
        state.removal_disabled = true
        log_fault_once(host, state, 'baseline', why or 'incomplete census')
        return false
    end
    for oid in pairs(captured) do
        state.initial_works[oid] = true
    end
    for _, site in ipairs(sites) do
        state.initial_sites[#state.initial_sites + 1] = site
    end
    if not state.removal_disabled then
        state.baseline_ready = true
    end
    return state.baseline_ready
end

---@param host table
---@param state table
local function hide_held_notice(host, state)
    if not state.notice_shown then
        return
    end
    state.notice_shown = false
    state.notice_text = nil
    if type(host.hide_notice) ~= 'function' then
        return
    end
    local ok, err = pcall(host.hide_notice)
    if not ok then
        log_fault_once(host, state, 'notice_hide', err)
    end
end

-- Native validation also sees scripted trench creation. Never register before the
-- restoration receipt, and keep the spawn timer independent of the work embargo.
---@param host table
---@param state table
local function clear_veto(host, state)
    local ok, cleared = pcall(host.clear_work_veto)
    if not ok or cleared ~= true then
        log_fault_once(host, state, 'veto_clear', 'no confirmation')
        return false
    end
    state.veto_pending = false
    return true
end

---@param host table
---@param state table
local function release_veto(host, state)
    if state.veto_pending and clear_veto(host, state) then
        log_line(host, 'HG work veto cleared')
    end
end

---@param game table?
---@return table<string, integer>
local function discover_region_bits(game)
    local out = {}
    if type(game) ~= 'table' or type(game.Get_Terrain_Region_Name) ~= 'function' then
        return out
    end
    for i = 0, 31 do
        local ok, name = pcall(game.Get_Terrain_Region_Name, i)
        if ok and type(name) == 'string' and #name > 0 and out[name] == nil then
            out[name] = i
        end
    end
    return out
end

---@param data table
---@param cp_name string
---@param bit_map table<string, integer>
---@param hg table
---@return integer?
local function carried_sector_mask(data, cp_name, bit_map, hg)
    local meta = data.control_points[cp_name]
    local reg = meta and meta.region or nil
    if type(reg) ~= 'string' or data.home_regions[reg] then
        return nil
    end
    return hg.region_bit_mask(bit_map[reg])
end

---@param host table
---@param pos table
---@param radius number
---@param mask integer?
---@return boolean, any, any, boolean
local function add_veto_entry(host, pos, radius, mask)
    if mask ~= nil then
        local ok, added, total = pcall(host.add_work_veto, pos.x, pos.y, radius, mask)
        if ok and added == nil and type(total) == 'string' and total:find('ERR_ARG_COUNT', 1, true) then
            local ok3, added3, total3 = pcall(host.add_work_veto, pos.x, pos.y, radius)
            return ok3, added3, total3, false
        end
        return ok, added, total, true
    end
    local ok3, added3, total3 = pcall(host.add_work_veto, pos.x, pos.y, radius)
    return ok3, added3, total3, false
end

---@param data table
---@param host table
---@param state table
---@param hg table
local function arm_nobuild(data, host, state, hg)
    state.nobuild_armed = true
    if not clear_veto(host, state) then
        return
    end
    local bit_map = discover_region_bits(host.game)
    local count, sectors = 0, 0
    for _, cp in ipairs(data.cp_order) do
        if state.carried[cp] then
            local pos = state.cp_positions[cp]
            if not pos then
                log_fault_once(host, state, 'veto_position', cp)
                release_veto(host, state)
                return
            end
            state.veto_pending = true
            local mask = carried_sector_mask(data, cp, bit_map, hg)
            local ok, added, total, used_sector = add_veto_entry(host, pos, data.area_radius, mask)
            if not ok or added ~= true or total ~= count + 1 then
                log_fault_once(host, state, 'veto_add', cp)
                release_veto(host, state)
                return
            end
            count = total
            if used_sector then
                sectors = sectors + 1
            end
        end
    end
    log_line(host, 'HG work veto count=' .. count .. ' radius=' .. data.area_radius .. ' sectors=' .. sectors)
end

---@param env table
---@param host table
---@param state table
---@param obj any
---@return any?, string?
local function candidate_new_work(env, host, state, obj)
    local hg, data, game = env.held_ground, env.held_groundData, host.game
    if not removal_allowed(state) or not obj or type(host.remove_work) ~= 'function' then
        return nil, nil
    end
    local ok_id, oid = pcall(game.Get_Object_ID, obj)
    if not ok_id or oid == nil or state.initial_works[oid] then
        return nil, nil
    end
    local ok_t, wtype = pcall(game.Get_Object_Type_Name, obj)
    if not ok_t or not hg.is_removable_work_type(wtype, data) then
        return nil, nil
    end
    return oid, tostring(wtype)
end

---@param env table
---@param host table
---@param state table
---@param obj any
local function remove_if_illegal_new_work(env, host, state, obj)
    local oid, wtype = candidate_new_work(env, host, state, obj)
    if oid == nil or not wtype then
        return
    end
    local x, y = object_xy(host, obj)
    if not x or not y then
        return
    end
    -- Preserve pre-existing/restored trench sites across in-place upgrades (Basic -> Advanced changes object ID).
    if near_initial_site(x, y, state.initial_sites) then
        state.initial_works[oid] = true
        return
    end
    local hg, data = env.held_ground, env.held_groundData
    local regs = regions_at(host, hg, x, y)
    local cp_name = hg.in_work_veto_area(x, y, regs, state.cp_positions, state.carried, data)
    if not cp_name then
        return
    end
    -- Native Sell_Structure(force_sell=true) already refunds 100% Supply for newly built Pre-Battle works;
    -- Lua fallback must never issue a second Supply refund.
    local ok_rm, removed = pcall(host.remove_work, oid)
    if ok_rm and removed == true then
        log_line(host, hg.log_nobuild_remove(oid, wtype, cp_name))
    end
end

---@param env table
---@param host table
---@param state table
local function audit_new_works(env, host, state)
    local game = host.game
    if
        not removal_allowed(state)
        or type(host.remove_work) ~= 'function'
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Objects_By_Classification) ~= 'function'
    then
        return
    end
    local set = game.Create_ObjectSet()
    local ok_c, res_c = pcall(game.Collect_Objects_By_Classification, set, 'Building')
    if not ok_c or res_c == false then
        log_fault_once(host, state, 'nobuild', ok_c and 'collect returned false' or res_c)
        return
    end
    for obj in game.ObjectSet_Values(set) do
        remove_if_illegal_new_work(env, host, state, obj)
    end
end

---@param host table
---@return string?
local function resolve_ticket(host)
    if type(host.ticket) == 'string' and #host.ticket > 0 then
        return host.ticket
    end
    local ok_ticket, raw_ticket = pcall(host.link.KV_Get, 'df.in')
    if ok_ticket and type(raw_ticket) == 'string' and #raw_ticket > 0 then
        return raw_ticket
    end
    return nil
end

---@param host table
---@param st_name any
---@return boolean
local function nobuild_state_valid(host, st_name)
    if type(st_name) ~= 'string' or #st_name == 0 then
        return false
    end
    local check_valid = host.game and host.game.Is_Object_State_String_Valid
    if type(check_valid) == 'function' then
        local ok, valid = pcall(check_valid, st_name)
        return ok and valid == true
    end
    return true
end

---@param env table
---@param host table
---@param state table?
---@param clear_all boolean?
local function clear_nobuild_states(env, host, state, clear_all)
    local data, game = env.held_groundData, host.game
    local remove_state = host.server and host.server.Remove_Object_State
    local st_name = data and data.nobuild_state
    if type(remove_state) ~= 'function' or not nobuild_state_valid(host, st_name) then
        if state then
            state.nobuild_cps = {}
        end
        return
    end
    local marked = state and state.nobuild_cps or nil
    for _, cp_name in ipairs(data.cp_order) do
        if clear_all or (marked and marked[cp_name]) then
            local cp_ref = game.Get_Object_By_Name(cp_name)
            if cp_ref then
                pcall(remove_state, cp_ref, st_name)
            end
        end
    end
    if state then
        state.nobuild_cps = {}
    end
end

---@param env table
---@param host table
---@param state table
---@return integer
local function apply_nobuild_states(env, host, state)
    local hg, data, game = env.held_ground, env.held_groundData, host.game
    local add_state = host.server and host.server.Add_Object_State
    local st_name = data and data.nobuild_state
    state.nobuild_cps = {}
    if type(add_state) ~= 'function' or not nobuild_state_valid(host, st_name) then
        return 0
    end
    local count = 0
    for _, cp_name in ipairs(data.cp_order) do
        if state.carried[cp_name] then
            local cp_ref = game.Get_Object_By_Name(cp_name)
            if cp_ref then
                local ok = pcall(add_state, cp_ref, st_name)
                if ok then
                    state.nobuild_cps[cp_name] = true
                    count = count + 1
                end
            end
        end
    end
    if count > 0 then
        log_line(host, hg.log_nobuild_state(count))
    end
    return count
end

---@param host table
local function clear_setup_snapshot(host)
    if type(host.save_setup_state) == 'function' then
        pcall(host.save_setup_state, nil)
    end
end

---@param host table
---@param sm table
---@return table?
local function live_side_pair(host, sm)
    local sa = type(sm.side_a) == 'table' and player_side(host, sm.side_a.PlayerRef) or nil
    local sb = type(sm.side_b) == 'table' and player_side(host, sm.side_b.PlayerRef) or nil
    if not sa or not sb or sa == sb then
        return nil
    end
    return { side_a = sa, side_b = sb }
end

---@param env table
---@param host table
---@param sm table
---@param state table
local function save_setup_snapshot(env, host, sm, state)
    if type(host.save_setup_state) ~= 'function' then
        return
    end
    local sides = live_side_pair(host, sm)
    if not sides then
        clear_setup_snapshot(host)
        return
    end
    local packed = env.held_ground.pack_setup_state(
        state.field,
        state.carried,
        state.cp_positions,
        sides,
        env.held_groundData,
        state.ticket
    )
    pcall(host.save_setup_state, packed)
end

---@param env table
---@param host table
---@param sm table
---@param state table
local function save_battle_snapshot(env, host, sm, state)
    if type(host.save_setup_state) ~= 'function' then
        return
    end
    local sides = live_side_pair(host, sm)
    if not sides then
        clear_setup_snapshot(host)
        return
    end
    local locked_carried = {}
    if state.active and state.lock and not state.lock.unlocked_all then
        for cp_name, owner in pairs(state.carried) do
            local slot = state.lock.slots and state.lock.slots[cp_name]
            if slot and slot.locked then
                locked_carried[cp_name] = owner
            end
        end
    end
    local packed = env.held_ground.pack_setup_state(
        state.field,
        locked_carried,
        state.cp_positions,
        sides,
        env.held_groundData,
        state.ticket,
        { phase = 'BATTLE', elapsed = state.battle_elapsed }
    )
    pcall(host.save_setup_state, packed)
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param cp_name string
local function sync_prebattle_cp_flip(env, host, sm, state, cp_name)
    restore_one_cp_score(env, host, cp_name)
    state.carried[cp_name] = nil
    state.cp_positions[cp_name] = nil
    if state.lock and state.magnets then
        local evs = env.held_ground.step_lockout(state.lock, 0, cp_name, env.held_groundData)
        if #evs > 0 then
            unlock_magnets(env, host, sm, state.magnets, evs)
        end
    end
    if next(state.carried) ~= nil then
        state.notice_flag = single_human_flag(host, sm, state.carried)
        if state.notice_shown then
            show_held_notice(env, host, state)
        end
        if state.nobuild_armed then
            arm_nobuild(env.held_groundData, host, state, env.held_ground)
        end
    else
        state.active = false
        release_veto(host, state)
        hide_held_notice(host, state)
    end
    save_setup_snapshot(env, host, sm, state)
    push_ai_context(env, host, sm, state)
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param cp_name string
local function clear_cp_nobuild_state(env, host, sm, state, cp_name)
    local had_state = state.nobuild_cps and state.nobuild_cps[cp_name] == true
    local had_carried = state.phase == 'PRE_BATTLE' and state.carried[cp_name] ~= nil
    if not had_state and not had_carried then
        return
    end
    if state.nobuild_cps then
        state.nobuild_cps[cp_name] = nil
    end
    local remove_state = host.server and host.server.Remove_Object_State
    local st_name = env.held_groundData.nobuild_state
    if had_state and type(remove_state) == 'function' and nobuild_state_valid(host, st_name) then
        local cp_ref = host.game.Get_Object_By_Name(cp_name)
        if cp_ref then
            pcall(remove_state, cp_ref, st_name)
        end
    end
    if had_carried then
        sync_prebattle_cp_flip(env, host, sm, state, cp_name)
    end
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param cp_name string
---@param owner string?
local function maybe_clear_flipped_cp(env, host, sm, state, cp_name, owner)
    local tracked = state.nobuild_cps[cp_name]
        or (state.phase == 'PRE_BATTLE' and state.carried[cp_name] ~= nil)
    if tracked and owner ~= state.carried[cp_name] then
        clear_cp_nobuild_state(env, host, sm, state, cp_name)
    end
end

local MAX_HG_KV_BYTES = 16384
local MAX_HG_BUCKETS = 8
-- Leave room for df.in, Battle Scars buckets, and tactical closing packets.
local MIN_HG_SPARE_SLOTS = 10

---@param index integer
---@param data table?
---@return string
function runtime.bucket_key(index, data)
    local prefix = type(data) == 'table' and type(data.kv_prefix) == 'string' and data.kv_prefix or 'df.hg'
    return prefix .. '.b' .. tostring(index)
end

---@param link table
---@param region integer
---@param depth integer
---@param hg table
---@param data table
---@return string?
local function read_field_packet(link, region, depth, hg, data)
    for i = 1, MAX_HG_BUCKETS do
        local ok_b, bucket = pcall(link.KV_Get, runtime.bucket_key(i, data))
        if not ok_b or type(bucket) ~= 'string' then
            break
        end
        for line in bucket:gmatch('[^\n]+') do
            local r_s, d_s = line:match('^HG1:[^:]+:(%d+):(%d+):')
            if tonumber(r_s) == region and tonumber(d_s) == depth then
                return line
            end
        end
    end
    local ok_raw, raw = pcall(link.KV_Get, hg.kv_key(region, depth, data))
    if ok_raw and type(raw) == 'string' then
        return raw
    end
    return nil
end

---@param env table
---@param host table
---@param sm table
---@param state table
local function activate_if_carried(env, host, sm, state)
    local hg, data = env.held_ground, env.held_groundData
    clear_nobuild_states(env, host, state, true)
    clear_setup_snapshot(host)
    local raw = read_field_packet(host.link, state.field.region, state.field.depth, hg, data)
    if type(raw) ~= 'string' then
        return
    end
    local decoded = hg.decode_packet(raw, state.ticket, data)
    if not decoded then
        log_line(host, hg.log_skip(state.field.region, state.field.depth, 'bad_packet'))
        return
    end
    if decoded.hq_fell then
        log_line(host, hg.log_skip(state.field.region, state.field.depth, 'hq_fell'))
        return
    end
    -- The saved ticket still names the exact closing surface. Only the
    -- detached, verified packet may follow its field into another season.
    if state.field.early and env.depth.same_opening(env.depthData, state.field, decoded.instance) then
        decoded.instance = state.field.instance
    end
    local matched = hg.match_for_battle(decoded, state.field, data)
    if not matched.matched then
        log_line(host, hg.log_skip(state.field.region, state.field.depth, matched.reason))
        return
    end
    log_line(
        host,
        hg.log_match(
            state.field.region,
            state.field.depth,
            matched.previous,
            matched.saved_previous,
            matched.count
        )
    )
    state.active = true
    state.carried = matched.carried
    state.notice_flag = single_human_flag(host, sm, state.carried)
    state.lock = hg.init_lockout(state.carried, data)
    collect_cp_positions(env, host, state)
    state.suppress_capture = true
    restore_carried_cps(env, host, sm, state.field, state.carried)
    state.suppress_capture = false
    apply_nobuild_states(env, host, state)
    save_setup_snapshot(env, host, sm, state)
    state.magnets = lock_spawn_magnets(env, host, sm, state.lock)
    snapshot_initial_works(host, state)
    show_held_notice(env, host, state)
    local deferred_restore = type(host.is_restoring) == 'function' and host.is_restoring() ~= false
    state.defer_nobuild = deferred_restore
    if not deferred_restore then
        arm_nobuild(env.held_groundData, host, state, env.held_ground)
    end
    audit_forward_cap(env, host, sm, state)
    push_ai_context(env, host, sm, state)
end

---@param host table
---@param state table
local function stop_battle_timer(host, state)
    if state.battle_timer and host.timers and type(host.timers.stop) == 'function' then
        pcall(host.timers.stop, state.battle_timer)
        state.battle_timer = nil
    end
end

---@param host table
---@param state table
---@param on_tick fun(dt: number)
local function start_battle_timer(host, state, on_tick)
    if host.timers and type(host.timers.start_battle_tick) == 'function' then
        state.battle_timer = host.timers.start_battle_tick(function()
            local ok, err = pcall(on_tick, 1)
            if not ok then
                log_fault_once(host, state, 'tick', err)
            end
        end)
    end
end

---@param host table
---@param state table
---@param handle any
local function track_signal_handle(host, state, handle)
    if handle ~= nil and type(host.unregister_signal) == 'function' then
        state.signal_handles[#state.signal_handles + 1] = handle
    end
end

---@param host table
---@param state table
local function unbind_signals(host, state)
    local handles = state.signal_handles
    if type(handles) ~= 'table' then
        return
    end
    state.signal_handles = {}
    if type(host.unregister_signal) ~= 'function' then
        return
    end
    for i = 1, #handles do
        pcall(host.unregister_signal, handles[i])
    end
end

---@param env table
---@param host table
---@param state table
---@param on_capture fun(event_data: table)
local function bind_capture_signals(env, host, state, on_capture)
    if type(host.register_capture) ~= 'function' then
        return
    end
    local function safe_capture(event_data)
        local ok, err = pcall(on_capture, event_data)
        if not ok then
            log_fault_once(host, state, 'capture', err)
        end
    end
    local data = env.held_groundData
    for _, cp_name in ipairs(data.cp_order) do
        local ref = host.game.Get_Object_By_Name(cp_name)
        if ref then
            local ok, h = pcall(host.register_capture, ref, safe_capture)
            if ok then
                track_signal_handle(host, state, h)
            end
        end
    end
    for hq_name in pairs(data.hq_objects) do
        local ref = host.game.Get_Object_By_Name(hq_name)
        if ref then
            local ok, h = pcall(host.register_capture, ref, safe_capture)
            if ok then
                track_signal_handle(host, state, h)
            end
        end
    end
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param dt number?
local function tick_pre_battle(env, host, sm, state, dt)
    state.pre_ticks = state.pre_ticks + (dt or 1)
    -- When Deep Front restores works, defer new-work audits until host.is_restoring()
    -- confirms restoration finished (keeping tick-0 baseline + protect_work).
    if state.defer_nobuild and not state.nobuild_armed then
        local still_restoring = type(host.is_restoring) == 'function' and host.is_restoring() ~= false
        if not still_restoring then
            arm_nobuild(env.held_groundData, host, state, env.held_ground)
        end
    end
    if removal_allowed(state) then
        local ok_w, err_w = pcall(audit_new_works, env, host, state)
        if not ok_w then
            log_fault_once(host, state, 'nobuild', err_w)
        end
    end
    audit_forward_cap(env, host, sm, state)
end

local TERMINAL_PLAYER_STATES = {
    PlayerSurrendered = true,
    PlayerLost = true,
}

---@param host table
---@param sm table
---@param obj any
---@return boolean
local function is_combatant_player(host, sm, obj)
    if not obj then
        return false
    end
    local get_id = host.game and host.game.Get_Object_ID
    local ok_o, obj_id = false, nil
    if type(get_id) == 'function' then
        ok_o, obj_id = pcall(get_id, obj)
    end
    for _, side in ipairs({ sm.side_a, sm.side_b }) do
        local ref = type(side) == 'table' and side.PlayerRef or nil
        if ref then
            if obj == ref then
                return true
            end
            if ok_o and obj_id ~= nil then
                local ok_r, ref_id = pcall(get_id, ref)
                if ok_r and ref_id == obj_id then
                    return true
                end
            end
        end
    end
    return false
end

---@param host table
---@param sm table
---@param event_data any
---@return string?
local function terminal_state_event(host, sm, event_data)
    if type(event_data) ~= 'table' or event_data.ChangeType ~= 'Added' then
        return nil
    end
    if TERMINAL_PLAYER_STATES[event_data.State] ~= true then
        return nil
    end
    if not is_combatant_player(host, sm, event_data.Object) then
        return nil
    end
    return 'player_state:' .. event_data.State
end

---@param host table
---@param sm table
---@param state table
---@param on_state fun(event_data: table)
local function bind_player_state_signals(host, sm, state, on_state)
    if type(host.register_state) ~= 'function' then
        return
    end
    local seen = {}
    for _, side in ipairs({ sm.side_a, sm.side_b }) do
        local ref = type(side) == 'table' and side.PlayerRef or nil
        if ref and not seen[ref] then
            seen[ref] = true
            local ok, h = pcall(host.register_state, ref, on_state)
            if ok then
                track_signal_handle(host, state, h)
            end
        end
    end
end

---@param host table
---@param sm table
---@return string?
local function check_terminal_player_state(host, sm)
    local in_state = host.game and host.game.Is_Object_In_State
    if type(in_state) ~= 'function' then
        return nil
    end
    for _, side in ipairs({ sm.side_a, sm.side_b }) do
        local ref = type(side) == 'table' and side.PlayerRef or nil
        if ref then
            for st in pairs(TERMINAL_PLAYER_STATES) do
                local ok, yes = pcall(in_state, ref, st)
                if ok and yes == true then
                    return 'player_state:' .. st
                end
            end
        end
    end
    return nil
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param reason string
local function freeze_decision(env, host, sm, state, reason)
    local hg = env.held_ground
    local pkt, eval = write_end_packet(env, host, sm, state.field, state.ticket, false, state.reloaded)
    if not pkt then
        if not state.logged_freeze_fail then
            state.logged_freeze_fail = true
            log_line(host, hg.log_freeze_skip(state.field.region, state.field.depth, 'unpackable', state.phase))
        end
        return
    end
    state.frozen = true
    state.frozen_reason = reason
    stop_battle_timer(host, state)
    hide_held_notice(host, state)
    state.frozen_packet = pkt
    state.frozen_eval = eval
    log_line(
        host,
        hg.log_freeze(
            state.field.region,
            state.field.depth,
            reason,
            eval_carried_count(eval),
            state.battle_elapsed,
            remaining_seconds(host)
        )
    )
    if eval then
        emit_record_logs(env, host, state.field, eval)
    end
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param cp_name string
local function handle_live_recapture(env, host, sm, state, cp_name)
    if not (state.active and state.phase == 'BATTLE' and state.lock) or cp_name == 'UNKNOWN' then
        return
    end
    local events = env.held_ground.step_lockout(state.lock, 0, cp_name, env.held_groundData)
    if #events > 0 then
        unlock_magnets(env, host, sm, state.magnets, events)
        save_battle_snapshot(env, host, sm, state)
        push_ai_context(env, host, sm, state)
    end
end

---@param host table
---@param event_data table
---@return string
local function event_cp_name(host, event_data)
    if event_data.Object then
        local ok_n, raw_name = pcall(host.game.Get_Object_Name, event_data.Object)
        if ok_n and type(raw_name) == 'string' and #raw_name > 0 then
            return raw_name
        end
    end
    return 'UNKNOWN'
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param dt number?
local function step_battle_lockout(env, host, sm, state, dt)
    if state.active and state.lock and not state.lock.unlocked_all then
        local events = env.held_ground.step_lockout(state.lock, dt or 1, nil, env.held_groundData)
        if #events > 0 then
            unlock_magnets(env, host, sm, state.magnets, events)
            push_ai_context(env, host, sm, state)
        end
        save_battle_snapshot(env, host, sm, state)
    end
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param on_tick fun(dt: number)
local function enter_battle_phase(env, host, sm, state, on_tick)
    if state.closed or state.phase == 'BATTLE' then
        return
    end
    state.phase = 'BATTLE'
    clear_nobuild_states(env, host, state, true)
    release_veto(host, state)
    hide_held_notice(host, state)
    if state.active then
        restore_cp_scores(env, host, state.carried)
    end
    save_battle_snapshot(env, host, sm, state)
    start_battle_timer(host, state, on_tick)
end

---@param env table
---@param host table
---@param state table
---@param preserve_saved boolean?
---@return boolean
local function teardown_common(env, host, state, preserve_saved)
    if state.closed then
        return false
    end
    state.closed = true
    clear_nobuild_states(env, host, state, true)
    if preserve_saved ~= true then
        unbind_signals(host, state)
        clear_setup_snapshot(host)
    end
    release_veto(host, state)
    stop_battle_timer(host, state)
    hide_held_notice(host, state)
    return true
end

---@param env table
---@param host table
---@param state table
---@param x number?
---@param y number?
---@return boolean
local function can_edit_work_at(env, host, state, x, y)
    if state.closed or not state.active then
        return true
    end
    local regs = type(x) == 'number' and type(y) == 'number' and regions_at(host, env.held_ground, x, y) or nil
    return env.held_ground.can_edit_work(x, y, regs, state.cp_positions, state.carried, env.held_groundData)
        == true
end

---@param env table
---@param host table
---@param sm table
---@param state table
---@param is_reload boolean
---@return table
local function make_driver(env, host, sm, state, is_reload)
    local hg, data = env.held_ground, env.held_groundData
    local driver = {}

    if is_reload then
        function driver.is_reload()
            return true
        end
    else
        function driver.disable_removal(reason)
            if state.closed then
                return
            end
            state.baseline_ready = false
            state.removal_disabled = true
            log_fault_once(host, state, 'protect', reason or 'uncertain restore placement')
        end

        function driver.protect_work(ref)
            if state.closed then
                return
            end
            if not ref or type(host.game.Get_Object_ID) ~= 'function' then
                driver.disable_removal('missing restored work ref')
                return
            end
            local ok_id, oid = pcall(host.game.Get_Object_ID, ref)
            local x, y = object_xy(host, ref)
            if not ok_id or oid == nil or not x or not y then
                driver.disable_removal('incomplete restored work identity')
                return
            end
            state.initial_works[oid] = true
            state.initial_sites[#state.initial_sites + 1] = { x = x, y = y }
        end
    end

    function driver.can_edit_work(x, y)
        return can_edit_work_at(env, host, state, x, y)
    end

    function driver.on_work(event_data)
        if state.closed or not state.active or state.phase ~= 'PRE_BATTLE' or not removal_allowed(state) then
            return
        end
        local obj = type(event_data) == 'table' and event_data.Object or nil
        local ok, err = pcall(function()
            if obj then
                remove_if_illegal_new_work(env, host, state, obj)
            else
                audit_new_works(env, host, state)
            end
        end)
        if not ok then
            log_fault_once(host, state, 'nobuild', err)
        end
    end

    function driver.on_company()
        if state.closed or not state.active or state.phase ~= 'PRE_BATTLE' then
            return
        end
        audit_forward_cap(env, host, sm, state)
        push_ai_context(env, host, sm, state)
    end

    function driver.on_decision(reason)
        if state.closed or state.frozen then
            return
        end
        if state.phase ~= 'BATTLE' then
            log_line(host, hg.log_freeze_skip(state.field.region, state.field.depth, 'early', state.phase))
            return
        end
        local why = type(reason) == 'string' and #reason > 0 and reason or 'decision'
        freeze_decision(env, host, sm, state, why)
    end

    function driver.on_prebattle_tick(dt)
        if state.closed or state.frozen or state.phase ~= 'PRE_BATTLE' or not state.active then
            return
        end
        tick_pre_battle(env, host, sm, state, dt)
    end

    function driver.on_tick(dt)
        if state.closed or state.frozen then
            return
        end
        if state.phase == 'PRE_BATTLE' then
            if state.active then
                tick_pre_battle(env, host, sm, state, dt)
            end
            return
        end
        if state.phase == 'BATTLE' then
            state.battle_elapsed = state.battle_elapsed + (dt or 1)
            local ended = check_terminal_player_state(host, sm)
            if ended then
                driver.on_decision(ended)
                return
            end
            step_battle_lockout(env, host, sm, state, dt)
        end
    end

    function driver.on_state(event_data)
        local reason = terminal_state_event(host, sm, event_data)
        if not reason then
            return
        end
        local ok, err = pcall(driver.on_decision, reason)
        if not ok then
            log_fault_once(host, state, 'decision', err)
        end
    end

    function driver.on_capture(event_data)
        if state.closed or state.suppress_capture or type(event_data) ~= 'table' then
            return
        end
        if event_data.CaptureEventType ~= 'Captured' then
            return
        end
        local cp_name = event_cp_name(host, event_data)
        local owner = cp_owner_side(host, sm, event_data.Object) or 'UNKNOWN'
        log_line(
            host,
            hg.log_capture(
                state.field.region,
                state.field.depth,
                cp_name,
                owner,
                state.battle_elapsed,
                remaining_seconds(host),
                state.frozen
            )
        )
        if state.frozen then
            return
        end
        maybe_clear_flipped_cp(env, host, sm, state, cp_name, owner)
        if state.phase == 'BATTLE' then
            hide_held_notice(host, state)
        end
        handle_live_recapture(env, host, sm, state, cp_name)
    end

    function driver.on_phase(phase_name)
        if state.closed then
            return
        end
        if
            phase_name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS'
            and state.active
            and state.phase == 'PRE_BATTLE'
        then
            audit_forward_cap(env, host, sm, state)
            push_ai_context(env, host, sm, state)
            state.phase = 'EVENTS'
        elseif phase_name == 'GAME_PHASE_TACTICAL_BATTLE' then
            enter_battle_phase(env, host, sm, state, driver.on_tick)
        end
    end

    function driver.on_close(preserve_saved)
        if not teardown_common(env, host, state, preserve_saved) then
            return
        end
        if preserve_saved == true then
            return
        end
        if state.frozen then
            if state.frozen_packet then
                pcall(host.link.KV_Set, data.kv_prefix .. '.end', state.frozen_packet)
            end
            log_line(
                host,
                hg.log_close(
                    state.field.region,
                    state.field.depth,
                    true,
                    false,
                    eval_carried_count(state.frozen_eval)
                )
            )
            return
        end
        if is_reload and state.phase ~= 'BATTLE' then
            return
        end
        local pkt, eval = write_end_packet(env, host, sm, state.field, state.ticket, true, state.reloaded)
        log_line(
            host,
            hg.log_close(
                state.field.region,
                state.field.depth,
                false,
                true,
                pkt and eval_carried_count(eval) or 0
            )
        )
    end

    function driver.active()
        return state.active and not state.closed
    end

    return driver
end

---@param env table
---@param host table
---@return table?
function runtime.open(env, host)
    local hg, data = env.held_ground, env.held_groundData
    local ticket = hg and data and resolve_ticket(host) or nil
    if not ticket then
        return nil
    end
    local ok_field, field = pcall(host.locate)
    if not ok_field or type(field) ~= 'table' then
        return nil
    end
    local sm = side_map(host)
    ---@type table<string, any>
    local state = {
        ticket = ticket,
        field = field,
        phase = 'PRE_BATTLE',
        active = false,
        closed = false,
        frozen = false,
        frozen_reason = nil,
        frozen_packet = nil,
        frozen_eval = nil,
        auditing = false,
        suppress_capture = false,
        carried = {},
        cp_positions = {},
        nobuild_cps = {},
        initial_works = {},
        initial_sites = {},
        notice_shown = false,
        nobuild_armed = false,
        veto_pending = false,
        defer_nobuild = false,
        baseline_ready = false,
        removal_disabled = false,
        magnets = {},
        signal_handles = {},
        by_flag = {},
        seq = {},
        relocated = {},
        logged_relocate = {},
        faults = {},
        pre_ticks = 0,
        battle_elapsed = 0,
        next_seq = 0,
    }
    activate_if_carried(env, host, sm, state)

    local driver = make_driver(env, host, sm, state, false)
    bind_capture_signals(env, host, state, driver.on_capture)
    bind_player_state_signals(host, sm, state, driver.on_state)

    return driver
end

---@param env table
---@param host table
---@param region integer?
---@param instance string?
---@return integer?
local function resolve_live_depth(env, host, region, instance)
    local depth_mod, depth_data = env.depth, env.depthData
    if type(depth_mod) ~= 'table' or type(depth_data) ~= 'table' or type(region) ~= 'number' then
        return nil
    end
    local route = depth_data.routes and depth_data.routes[region]
    if type(route) ~= 'table' or type(instance) ~= 'string' then
        return nil
    end
    local ok_a, age = pcall(host.live_age)
    local ok_p, prev = pcall(host.live_previous)
    if not ok_a or not ok_p or type(age) ~= 'number' or type(prev) ~= 'number' then
        return nil
    end
    local matched
    for i = 1, route.maximum do
        local field = depth_mod.field(depth_data, region, i, age, prev)
        if field and field.instance == instance then
            if matched ~= nil then
                return nil
            end
            matched = i
        end
    end
    return matched
end

---@param host table
---@param sm table
---@return boolean
local function live_battle_active(host, sm)
    if not live_side_pair(host, sm) then
        return false
    end
    local a_ref, b_ref = sm.side_a.PlayerRef, sm.side_b.PlayerRef
    if type(host.human) == 'function' then
        local ok_a, ha = pcall(host.human, a_ref)
        local ok_b, hb = pcall(host.human, b_ref)
        if not ok_a or not ok_b or ha == hb then
            return false
        end
    end
    return check_terminal_player_state(host, sm) == nil
end

---@param env table
---@param host table
---@param sm table
---@return table<string, 'F1'|'F2'>
local function collect_live_cp_owners(env, host, sm)
    local cp_owners = {}
    for _, cp_name in ipairs(env.held_groundData.cp_order) do
        local ref = host.game.Get_Object_By_Name(cp_name)
        local owner = cp_owner_side(host, sm, ref)
        if owner then
            cp_owners[cp_name] = owner
        end
    end
    return cp_owners
end

---@param env table
---@param host table
---@param sm table
---@return table
local function collect_live_reload_ctx(env, host, sm)
    local ok_c, camp = pcall(host.is_campaign)
    local ok_p, pre = pcall(host.is_pre_battle)
    local ok_r, raw_region = pcall(host.live_region)
    local ok_i, raw_inst = pcall(host.live_instance)
    local region = ok_r and raw_region or nil
    local inst = ok_i and type(raw_inst) == 'string' and raw_inst:upper() or nil
    local sides = live_side_pair(host, sm)
    return {
        campaign = ok_c and camp == true,
        phase = (ok_p and pre == true) and 'PRE_BATTLE' or 'BATTLE',
        active_battle = live_battle_active(host, sm),
        region = region,
        depth = resolve_live_depth(env, host, region, inst),
        instance = inst,
        side_a = sides and sides.side_a or nil,
        side_b = sides and sides.side_b or nil,
        cp_owners = collect_live_cp_owners(env, host, sm),
    }
end

---@param host table
---@param saved table
---@return integer?
local function resolve_reload_previous(host, saved)
    if
        type(saved.previous) == 'number'
        and saved.previous >= 0
        and saved.previous == math.floor(saved.previous)
    then
        return saved.previous
    end
    if type(host.live_previous) == 'function' then
        local ok, prev = pcall(host.live_previous)
        if ok and type(prev) == 'number' and prev >= 0 and prev == math.floor(prev) then
            return prev
        end
    end
    return nil
end

---@param env table
---@param host table
---@param sm table
---@param live_ctx table
---@param saved table
---@param entries table[]
---@param ticket string?
---@return table
local function build_reload_state(env, host, sm, live_ctx, saved, entries, ticket)
    local is_battle = saved.phase == 'BATTLE'
    local carried, cp_positions = {}, {}
    for i = 1, #entries do
        local row = entries[i]
        if not is_battle or live_ctx.cp_owners[row.cp] == row.owner then
            carried[row.cp] = row.owner
            cp_positions[row.cp] = { x = row.x, y = row.y }
        end
    end
    local lock = env.held_ground.init_lockout(carried, env.held_groundData)
    local elapsed = is_battle and (saved.elapsed or 0) or 0
    return {
        ticket = ticket,
        reloaded = true,
        field = {
            region = live_ctx.region,
            depth = live_ctx.depth,
            instance = live_ctx.instance,
            previous = resolve_reload_previous(host, saved),
            holder = saved.holder,
        },
        phase = saved.phase,
        active = next(carried) ~= nil,
        closed = false,
        frozen = false,
        frozen_reason = nil,
        frozen_packet = nil,
        frozen_eval = nil,
        auditing = false,
        suppress_capture = false,
        carried = carried,
        cp_positions = cp_positions,
        nobuild_cps = {},
        initial_works = {},
        initial_sites = {},
        notice_flag = is_battle and nil or single_human_flag(host, sm, carried),
        lock = lock,
        magnets = scan_carried_magnets(env, host, lock, nil),
        signal_handles = {},
        by_flag = {},
        seq = {},
        relocated = {},
        logged_relocate = {},
        notice_shown = false,
        nobuild_armed = false,
        veto_pending = false,
        defer_nobuild = false,
        baseline_ready = false,
        removal_disabled = false,
        pre_ticks = 0,
        battle_elapsed = elapsed,
        next_seq = 0,
        faults = {},
    }
end

---@param env table
---@param host table
---@param sm table
---@param live_ctx table
---@param state table
---@return table
local function finish_battle_reload(env, host, sm, live_ctx, state)
    local hg, data = env.held_ground, env.held_groundData
    if state.active and state.battle_elapsed > 0 then
        local evs = hg.step_lockout(state.lock, state.battle_elapsed, nil, data)
        if #evs > 0 then
            unlock_magnets(env, host, sm, state.magnets, evs)
        end
    end
    push_ai_context(env, host, sm, state)
    local driver = make_driver(env, host, sm, state, true)
    save_battle_snapshot(env, host, sm, state)
    start_battle_timer(host, state, driver.on_tick)
    local retained = 0
    for cp_name in pairs(state.carried) do
        local slot = state.lock and state.lock.slots and state.lock.slots[cp_name]
        if slot and slot.locked then
            retained = retained + 1
        end
    end
    log_line(host, hg.log_reload_restore(live_ctx.region, live_ctx.depth, retained, 0))
    return driver
end

---@param env table
---@param host table
---@param sm table
---@param live_ctx table
---@param state table
---@param count integer
---@return table
local function finish_setup_reload(env, host, sm, live_ctx, state, count)
    local hg, data = env.held_ground, env.held_groundData
    snapshot_initial_works(host, state)
    local states_count = apply_nobuild_states(env, host, state)
    arm_nobuild(data, host, state, hg)
    show_held_notice(env, host, state)
    audit_forward_cap(env, host, sm, state)
    push_ai_context(env, host, sm, state)
    log_line(host, hg.log_reload_restore(live_ctx.region, live_ctx.depth, count, states_count))
    return make_driver(env, host, sm, state, true)
end

-- Thin tactical save-in-setup or mid-battle reload path (PG_Load only; never replays terrain,
-- orders, or payments). Always clears any stale V2_HeldGroundNoBuild / work vetoes / notice first,
-- then re-applies Pre-Battle guards or resumes Battle-phase magnet lockouts and closing capture.
---@param env table
---@param host table
---@return table?, string?
function runtime.on_setup_load(env, host)
    local hg, data = env.held_ground, env.held_groundData
    if not hg or not data then
        return nil, 'missing_rules'
    end
    clear_nobuild_states(env, host, nil, true)
    if type(host.clear_work_veto) == 'function' then
        pcall(host.clear_work_veto)
    end
    if type(host.hide_notice) == 'function' then
        pcall(host.hide_notice, true)
    end
    local saved = type(host.read_setup_state) == 'function' and host.read_setup_state() or nil
    if saved == nil then
        return nil, 'no_saved_state'
    end
    local sm = side_map(host)
    local live_ctx = collect_live_reload_ctx(env, host, sm)
    local entries, why = hg.validate_setup_state(saved, live_ctx, data)
    if not entries then
        clear_setup_snapshot(host)
        log_line(host, hg.log_reload_skip(why or 'invalid'))
        return nil, why
    end
    local ticket = (type(saved.ticket) == 'string' and #saved.ticket > 0) and saved.ticket
        or resolve_ticket(host)
    local state = build_reload_state(env, host, sm, live_ctx, saved, entries, ticket)
    -- Build 17044257 GameSignals is SaveLoad-persisted: open()'s top-level
    -- V2_HeldGround_OnCapture/V2_HeldGround_OnState registrations survive PG_Load
    -- automatically, so reload must not register duplicate object signal handles.
    if saved.phase == 'BATTLE' then
        return finish_battle_reload(env, host, sm, live_ctx, state), nil
    end
    return finish_setup_reload(env, host, sm, live_ctx, state, #entries), nil
end

---@param link table
---@param name string
local function kv_del_checked(link, name)
    local removed, why = link.KV_Del(name)
    assert(type(removed) == 'boolean' and not why, 'kv delete failed')
end

---@param env table
---@param saved table?
---@return table
local function restored_hg_book(env, saved)
    local hg, data = env.held_ground, env.held_groundData
    local empty = { version = 1, serial = 0, fields = {} }
    if type(saved) ~= 'table' or type(saved.held_ground) ~= 'table' then
        return empty
    end
    if hg.valid(saved.held_ground, data, 0, env.rt.util) then
        return hg.restore_book(saved.held_ground, data, env.rt.util)
    end
    env.log('HG invalid saved book; reset')
    return empty
end

---@param pkt table
---@param field table
---@return boolean
local function packet_matches_field(pkt, field)
    local f_inst = type(field.instance) == 'string' and field.instance:upper() or nil
    return f_inst ~= nil
        and pkt.region == field.region
        and pkt.depth == field.depth
        and pkt.instance == f_inst
        and pkt.previous == field.previous
end

---@param env table
---@param link table
---@param hg_book table
---@return table
local function reconcile_book(env, link, hg_book)
    if type(link.region_state) ~= 'function' then
        return hg_book
    end
    local next_book, dropped = env.held_ground.reconcile_regions(hg_book, link.region_state, env.rt.util)
    for _, item in ipairs(dropped) do
        env.log(env.held_ground.log_drop(item.region, item.depth, item.reason))
    end
    return next_book
end

---@param link table
---@param data table
---@return any
local function take_closing_packet(link, data)
    local end_key = data.kv_prefix .. '.end'
    local raw, read_err = link.KV_Get(end_key)
    if read_err ~= nil then
        error('hg mailbox unreadable: ' .. tostring(read_err))
    end
    if raw ~= nil then
        kv_del_checked(link, end_key)
    end
    return raw
end

---@param env table
---@param pkt table
---@return boolean, string?
local function known_route_surface(env, pkt)
    local depth_data = env.depthData
    local route = type(depth_data) == 'table'
        and type(depth_data.routes) == 'table'
        and depth_data.routes[pkt.region]
    if type(route) ~= 'table' or type(route.sites) ~= 'table' then
        return false, nil
    end
    local site_name = route.sites[pkt.depth]
    local site = site_name and type(depth_data.sites) == 'table' and depth_data.sites[site_name]
    if type(site) ~= 'table' then
        return false, nil
    end
    local ok_inst = pkt.instance == site.instance
        or (type(site.early) == 'string' and pkt.instance == site.early)
        or (type(site.late) == 'string' and pkt.instance == site.late)
    return ok_inst, route.defender
end

---@param env table
---@param link table
---@param hg_book table
---@param pkt table
---@param default_holder string?
---@param ticket string
---@return table
local function store_closing_packet(env, link, hg_book, pkt, default_holder, ticket)
    local hg, data = env.held_ground, env.held_groundData
    if pkt.hq_fell or pkt.count == 0 then
        hg_book = hg.clear_field(hg_book, pkt.region, nil, env.rt.util)
        env.log(hg.log_store(pkt.region, pkt.depth, 0, ticket))
        return reconcile_book(env, link, hg_book)
    end
    hg_book = hg.apply_snapshot(hg_book, {
        region = pkt.region,
        depth = pkt.depth,
        instance = pkt.instance,
        previous = pkt.previous,
        holder = pkt.holder or default_holder,
        hq_owners = data.hq_objects,
        cp_owners = pkt.flags,
    }, data, env.rt.util)
    -- A changed front can retire the packet on this very return. Report
    -- only flags that survived, not the pre-reconciliation mailbox.
    hg_book = reconcile_book(env, link, hg_book)
    local kept = hg_book.fields[hg.address(pkt.region, pkt.depth)]
    env.log(hg.log_store(pkt.region, pkt.depth, kept and pkt.count or 0, ticket))
    return hg_book
end

---@param env table
---@param link table
---@param hg_book table
---@param raw any
---@param prior string
---@param ticket string
---@return table?
local function apply_reload_closing(env, link, hg_book, raw, prior, ticket)
    if type(raw) ~= 'string' then
        return nil
    end
    local pkt = env.held_ground.decode_packet(raw, prior, env.held_groundData)
    if not pkt or pkt.reloaded ~= true then
        return nil
    end
    local known, def_holder = known_route_surface(env, pkt)
    if not known then
        env.log('HG ignored unknown reload closing surface')
        return nil
    end
    hg_book = env.held_ground.clear_region_other_depths(hg_book, pkt.region, pkt.depth, env.rt.util)
    return store_closing_packet(env, link, hg_book, pkt, def_holder, ticket)
end

-- Strategic Standing hook: consume df.hg.end ONLY on an accepted tactical return whose
-- packet matches Settlement's accepted field (region, depth, instance, previous) — or on a
-- reload-signed tactical return where PG.IsLoad skipped Survey (field == nil, reloaded == true) —
-- and reconcile persisted records against live strategic region state (depth + holder) on
-- every resume/load so auto-resolve or quiet star/holder shifts permanently retire stale entries.
---@param env table
---@param link table
---@param saved table?
---@param prior string?
---@param ticket string
---@param field table?
---@param phase string
---@return table?
function runtime.standing_resume(env, link, saved, prior, ticket, field, phase)
    local hg, data = env.held_ground, env.held_groundData
    if not hg or not data then
        return nil
    end
    local hg_book = restored_hg_book(env, saved)
    local raw = take_closing_packet(link, data)
    if phase == 'return' and type(field) == 'table' and type(prior) == 'string' then
        -- Front moved to field.depth (stars changed): permanently drop stale carried flags on any
        -- other depth in this region so later return to the old depth cannot revive them.
        hg_book = hg.clear_region_other_depths(hg_book, field.region, field.depth, env.rt.util)
        if type(raw) == 'string' then
            local pkt = hg.decode_packet(raw, prior, data)
            if not pkt then
                env.log('HG ignored unreadable closing packet')
            elseif not packet_matches_field(pkt, field) then
                env.log('HG ignored mismatched closing packet')
            else
                return store_closing_packet(env, link, hg_book, pkt, field.holder or field.defender, ticket)
            end
        end
    elseif
        field == nil
        and type(phase) == 'string'
        and phase:sub(1, 18) == 'no closing record:'
        and type(prior) == 'string'
    then
        -- After Pre-Battle or Mid-Battle PG_Load, V2_FirstField skips Survey so df.field is absent.
        local applied = apply_reload_closing(env, link, hg_book, raw, prior, ticket)
        if applied then
            return applied
        end
    end
    return reconcile_book(env, link, hg_book)
end

---@param packets string[]
---@return string[]
local function pack_hg_buckets(packets)
    local buckets, cur = {}, ''
    for i = 1, #packets do
        local pkt = packets[i]
        local cand = cur == '' and pkt or (cur .. '\n' .. pkt)
        if #cand <= MAX_HG_KV_BYTES then
            cur = cand
        else
            if cur ~= '' then
                buckets[#buckets + 1] = cur
                if #buckets >= MAX_HG_BUCKETS then
                    return buckets
                end
            end
            cur = #pkt <= MAX_HG_KV_BYTES and pkt or ''
        end
    end
    if cur ~= '' and #buckets < MAX_HG_BUCKETS then
        buckets[#buckets + 1] = cur
    end
    return buckets
end

---@param env table
---@param link table
---@param ticket string
---@param hg_book table?
---@return string[]
local function collect_hg_packets(env, link, ticket, hg_book)
    local hg, data = env.held_ground, env.held_groundData
    local fields = type(hg_book) == 'table' and hg_book.fields or nil
    local rows = {}
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local name = hg.kv_key(region, depth, data)
            local ok_g, existing = pcall(link.KV_Get, name)
            if ok_g and existing ~= nil then
                pcall(link.KV_Del, name)
            end
            local rec = fields and fields[hg.address(region, depth)] or nil
            if rec then
                rows[#rows + 1] = {
                    region = region,
                    depth = depth,
                    packet = hg.encode_packet(ticket, {
                        region = rec.region,
                        depth = rec.depth,
                        instance = rec.instance,
                        previous = rec.previous,
                        holder = rec.holder,
                        hq_fell = false,
                        flags = rec.flags,
                    }, data),
                }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.region ~= b.region then
            return a.region < b.region
        end
        return a.depth < b.depth
    end)
    local packets = {}
    for i = 1, #rows do
        packets[i] = rows[i].packet
    end
    return packets
end

---@param env table
---@param link table
---@param ticket string
---@param hg_book table?
local function publish_hg_buckets(env, link, ticket, hg_book)
    local data = env.held_groundData
    local buckets = pack_hg_buckets(collect_hg_packets(env, link, ticket, hg_book))
    local written =
        env.rt.util.kv_publish_buckets(link, data.kv_prefix, buckets, MAX_HG_BUCKETS, MIN_HG_SPARE_SLOTS)
    if written < #buckets and type(env.log) == 'function' then
        env.log(
            'HG publish paused at bucket '
                .. tostring(written + 1)
                .. '/'
                .. tostring(#buckets)
                .. ' preserving '
                .. tostring(MIN_HG_SPARE_SLOTS)
                .. ' spare KV slots'
        )
    end
end

-- Strategic Standing hook: pack ticket-signed HG packets into <= 8 df.hg.b* buckets
-- while reserving spare KV headroom, clearing stale df.hg.end and legacy per-field keys.
---@param env table
---@param link table
---@param ticket string
---@param hg_book table?
function runtime.standing_publish(env, link, ticket, hg_book)
    local hg, data = env.held_ground, env.held_groundData
    if not hg or not data then
        return
    end
    pcall(link.KV_Del, data.kv_prefix .. '.end')
    publish_hg_buckets(env, link, ticket, hg_book)
end

---@param env table
---@param link table
---@param state table?
---@return boolean
local function valid_reconcile_inputs(env, link, state)
    return env.held_ground ~= nil
        and env.held_groundData ~= nil
        and type(state) == 'table'
        and type(state.held_ground) == 'table'
        and type(state.ticket) == 'string'
        and type(link) == 'table'
        and type(link.region_state) == 'function'
        and type(link.KV_Get) == 'function'
end

-- Live strategic reconciliation hook for round advance / ownership change so auto-resolve
-- star or holder shifts retire stale carried flags before a later quiet recovery returns to the old depth.
-- Refuses while df.in does not match state.ticket or while an unconsumed df.hg.end exists, and never deletes df.hg.end.
---@param env table
---@param link table
---@param state table?
---@return boolean
function runtime.standing_reconcile(env, link, state)
    if not valid_reconcile_inputs(env, link, state) then
        return false
    end
    ---@cast state table
    local ok_in, in_val, in_err = pcall(link.KV_Get, 'df.in')
    if not ok_in or in_err ~= nil or in_val ~= state.ticket then
        return false
    end
    local ok_end, end_val, end_err = pcall(link.KV_Get, env.held_groundData.kv_prefix .. '.end')
    if not ok_end or end_err ~= nil or end_val ~= nil then
        return false
    end
    local next_book, dropped =
        env.held_ground.reconcile_regions(state.held_ground, link.region_state, env.rt.util)
    if #dropped == 0 then
        return false
    end
    for _, item in ipairs(dropped) do
        env.log(env.held_ground.log_drop(item.region, item.depth, item.reason))
    end
    state.held_ground = next_book
    publish_hg_buckets(env, link, state.ticket, next_book)
    return true
end

---@param link table
---@param region integer
---@param sites table
---@return boolean
local function has_bucket_region_packet(link, region, sites)
    for i = 1, MAX_HG_BUCKETS do
        local ok_b, bucket = pcall(link.KV_Get, runtime.bucket_key(i, nil))
        if not ok_b or type(bucket) ~= 'string' then
            return false
        end
        for line in bucket:gmatch('[^\n]+') do
            local r_s, d_s = line:match('^HG1:[^:]+:(%d+):(%d+):')
            if tonumber(r_s) == region and sites[tonumber(d_s)] ~= nil then
                return true
            end
        end
    end
    return false
end

---@param link table
---@param depth_data table
---@param get_region fun():integer?
---@return boolean
local function has_region_packet(link, depth_data, get_region)
    local ok_r, region = pcall(get_region)
    if not ok_r or type(region) ~= 'number' then
        return false
    end
    local route = type(depth_data) == 'table'
        and type(depth_data.routes) == 'table'
        and depth_data.routes[region]
    if not route then
        return false
    end
    if has_bucket_region_packet(link, region, route.sites) then
        return true
    end
    for depth in pairs(route.sites) do
        local ok_v, val = pcall(link.KV_Get, 'df.hg.' .. tostring(region) .. '.' .. tostring(depth))
        if ok_v and type(val) == 'string' and #val > 0 then
            return true
        end
    end
    return false
end

-- Thin tactical lifecycle controller for V2_FirstField so the return adapter owns zero HG logic.
---@param spec table
---@return table
function runtime.attach(spec)
    local driver, ticket = nil, nil
    local function peek()
        if ticket then
            return
        end
        local link = spec.bridge()
        local ok_t, val = pcall(link.KV_Get, 'df.in')
        if ok_t and type(val) == 'string' and #val > 0 then
            ticket = val
        end
    end
    local function close_cb()
        if driver then
            pcall(driver.on_close)
        end
    end
    local function open_driver(force)
        if driver then
            return
        end
        peek()
        local link, game = spec.bridge()
        if not force and not has_region_packet(link, spec.depth_data(), spec.region) then
            return
        end
        local env = spec.env(link)
        if not env then
            return
        end
        local ok_hg, opened = pcall(spec.open, env, link, game, spec.locate(env), ticket)
        if ok_hg and type(opened) == 'table' then
            driver = opened
        end
    end
    return {
        peek = peek,
        wrap_cache = function(raw_cache)
            return function(cb)
                return raw_cache(function()
                    cb()
                    close_cb()
                end)
            end
        end,
        on_objective = function()
            open_driver(false)
        end,
        on_tick = function()
            if driver then
                pcall(driver.on_tick, 1)
            end
        end,
        on_phase = function(name, armed)
            if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' and driver then
                pcall(driver.on_phase, name)
            elseif name == 'GAME_PHASE_TACTICAL_BATTLE' then
                open_driver(true)
                if driver then
                    pcall(driver.on_phase, name)
                    if not armed and type(spec.register_cache) == 'function' then
                        pcall(spec.register_cache, close_cb)
                    end
                end
            end
        end,
    }
end

return runtime
