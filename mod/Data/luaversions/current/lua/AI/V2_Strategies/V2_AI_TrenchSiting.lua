-- Stateless game-API adapter for Stage 5 Design-C Tactical Trench Siting.
-- Connects PreBattleManager:PurchaseTrenches to pure V2.Mechanics.trench_siting with
-- zero free-Supply supplements, zero difficulty queries, zero module-level state
-- (safe under build-17044257 non-caching Sandbox:restricted_require), and optional
-- TEST witness reporting for E1 (0-Supply refusal) and E2 (zero silent-snap) verification.

local M = {}

local function safe_call(fn, ...)
    if type(fn) ~= 'function' then
        return false, nil
    end
    return pcall(fn, ...)
end

local function num(v, fallback)
    local n = tonumber(v)
    return n == nil and fallback or n
end

local function read_building_row(game, obj)
    local ok_cls, cls = safe_call(game.Get_Object_Classification, obj)
    if not ok_cls or cls ~= 'Building' then
        return nil
    end
    local _, dead = safe_call(game.Is_Object_In_State, obj, 'Dead')
    if dead == true then
        return nil
    end
    local _, tname = safe_call(game.Get_Object_Type_Name, obj)
    local _, x = safe_call(game.Get_Object_X, obj)
    local _, y = safe_call(game.Get_Object_Y, obj)
    if type(tname) ~= 'string' or type(x) ~= 'number' or type(y) ~= 'number' then
        return nil
    end
    local _, facing = safe_call(game.Get_Object_Facing, obj)
    local _, owner = safe_call(game.Get_Object_Owner_Player, obj)
    return { object_type = tname, x = x, y = y, facing = num(facing, 0), owner = owner, dead = false }
end

local function read_existing_works(game, map_radius)
    local out = {}
    if type(game) ~= 'table' or type(game.Collect_Objects_In_Range_Of_Point) ~= 'function' then
        return out
    end
    local ok, objs = pcall(game.Collect_Objects_In_Range_Of_Point, 0, 0, map_radius or 30000)
    if not ok or type(objs) ~= 'table' then
        return out
    end
    for i = 1, #objs do
        local row = read_building_row(game, objs[i])
        if row then
            out[#out + 1] = row
        end
    end
    return out
end

local function side_from_existing_hq(existing, player)
    for i = 1, #existing do
        local w = existing[i]
        if w.owner == player and type(w.object_type) == 'string' then
            local u = string.upper(w.object_type)
            if string.find(u, 'COMMAND', 1, true) or u == 'H' then
                return (w.y or 0) >= 0 and 'NORTH' or 'SOUTH'
            end
        end
    end
    return nil
end

local function side_from_layout(layout)
    if type(layout) ~= 'table' or #layout == 0 then
        return nil
    end
    local sum_y, cnt = 0, 0
    for i = 1, #layout do
        local pos = layout[i] and layout[i].Position
        if type(pos) == 'table' and tonumber(pos.Y) then
            sum_y, cnt = sum_y + pos.Y, cnt + 1
        end
    end
    return cnt > 0 and ((sum_y / cnt) >= 0 and 'NORTH' or 'SOUTH') or nil
end

---Infer `'NORTH'` or `'SOUTH'` from AI HQ/existing works or candidate layout coordinates.
---@param existing table[]
---@param player any
---@param layout table[]?
---@return string
function M.detect_side(existing, player, layout)
    return side_from_existing_hq(existing, player) or side_from_layout(layout) or 'NORTH'
end

local function read_opt_num(created, fn, obj)
    if not created then
        return nil
    end
    local ok, val = safe_call(fn, obj)
    return ok and tonumber(val) or nil
end

local function notify_attempt(witness, ev)
    if type(witness) == 'table' and type(witness.on_structure_attempt) == 'function' then
        pcall(witness.on_structure_attempt, ev)
    end
end

local function make_request_wrapper(game, server, witness)
    return function(player, obj_type, x, y, facing, add_pop, from_persist, is_e1_probe)
        local _, before_sup = safe_call(game.Get_Player_Currency, player)
        local ok, obj = safe_call(
            server.Request_Create_Structure,
            player,
            obj_type,
            x,
            y,
            facing,
            add_pop == true,
            from_persist == true
        )
        local _, after_sup = safe_call(game.Get_Player_Currency, player)
        local created = ok and obj ~= nil
        notify_attempt(witness, {
            object_type = obj_type,
            req_x = x,
            req_y = y,
            req_facing = facing,
            accepted = created,
            is_e1_probe = is_e1_probe == true,
            before_supply = num(before_sup, 0),
            after_supply = num(after_sup, 0),
            created_x = read_opt_num(created, game.Get_Object_X, obj),
            created_y = read_opt_num(created, game.Get_Object_Y, obj),
            created_facing = read_opt_num(created, game.Get_Object_Facing, obj),
        })
        if created then
            return obj, nil
        end
        return nil, ok and 'refused' or 'error'
    end
end

local function read_front_age(server, gd)
    if type(server.Get_Current_Front_Age) == 'function' then
        local ok, age = safe_call(server.Get_Current_Front_Age)
        local n = ok and tonumber(age) or nil
        if n then
            return math.max(0, math.floor(n))
        end
    end
    return math.max(0, math.floor(num(gd.FrontAge, 0)))
end

local function can_build_check(game, player, obj_type)
    if type(game.Can_Player_Build_Structure) ~= 'function' then
        return true
    end
    local ok, v = safe_call(game.Can_Player_Build_Structure, player, obj_type)
    return ok and v == true
end

---Build a pure engine-facade table around stock `PGGame` + `PGServer` globals for `trench_siting.plan_and_build`.
---@param game table
---@param server table
---@param gdata table?
---@param witness table?
---@return table
function M.make_engine(game, server, gdata, witness)
    local gd = type(gdata) == 'table' and gdata or {}
    return {
        get_currency = function(player)
            local ok, v = safe_call(game.Get_Player_Currency, player)
            return ok and num(v, 0) or 0
        end,
        get_default_price = function(obj_type)
            local ok, v = safe_call(game.Get_Object_Type_Default_Price, obj_type)
            return ok and tonumber(v) or nil
        end,
        get_front_age = function()
            return read_front_age(server, gd)
        end,
        get_campaign_year = function()
            return math.floor(num(gd.CampaignYear, 1916))
        end,
        is_offensive = function()
            return gd.OffensiveMode == true
        end,
        is_foggy = function()
            return gd.WeatherIsFoggy == true or gd.IsFoggy == true
        end,
        has_tech = function(player, state_name)
            local ok, v = safe_call(game.Is_Object_In_State, player, state_name)
            return ok and v == true
        end,
        can_build_structure = function(player, obj_type)
            return can_build_check(game, player, obj_type)
        end,
        get_existing_works = function()
            return read_existing_works(game, 30000)
        end,
        request_create_structure = make_request_wrapper(game, server, witness),
    }
end

---Run one intentional out-of-bounds E1 refusal probe (TEST-only when witness requests E1 check).
---@param engine table
---@param player any
---@param obj_type string?
function M.run_e1_probe(engine, player, obj_type)
    local tname = obj_type or 'FIRING_TRENCH_BASIC_00'
    engine.request_create_structure(player, tname, 999999, 999999, 270, false, false, true)
end

---Execute Stage 5 Design-C siting using either an offline-exported candidate pool or
---a stock-template union fallback (`M.merge_template_pool`). Returns `(built, stats)`.
---@param siting_rule table
---@param siting_data table
---@param ctx table
---@param player any
---@param templates_or_pool table[]
---@param opts table?
---@return table[], table
function M.run(siting_rule, siting_data, ctx, player, templates_or_pool, opts)
    local o = type(opts) == 'table' and opts or {}
    local engine = M.make_engine(ctx.game, ctx.server, ctx.data, o.witness)
    if o.run_e1_probe == true then
        M.run_e1_probe(engine, player, o.e1_probe_type)
    end
    local existing = engine.get_existing_works()
    local side = o.side or M.detect_side(existing, player, templates_or_pool)
    local pool = o.is_candidate_pool == true and templates_or_pool
        or siting_rule.merge_template_pool({ templates_or_pool }, side)
    return siting_rule.plan_and_build(engine, player, pool, siting_data, {
        seed = o.seed or 1916,
        side = side,
        persona_id = o.persona_id,
        displaced = o.displaced,
        heavy_arty_type = o.heavy_arty_type,
        light_arty_type = o.light_arty_type,
    })
end

return M
