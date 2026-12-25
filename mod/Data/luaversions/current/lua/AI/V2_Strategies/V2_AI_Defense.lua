-- Tactical yield-ground defence adapter: live reserve/supply queries, prepared rear trench
-- finder, comm-trench withdrawal, yielded-trench re-feed block, defensive artillery killbox,
-- and reserve-gated counterattack.
local M = {}

local LIGHT_SUPPRESSION = 'UNIVERSAL_Light_Artillery_Suppression_Barrage_Ability_Item'
local HEAVY_AREA = 'UNIVERSAL_Artillery_Area_Barrage_Ability_Item'

local function dist_sq(ax, ay, bx, by)
    local dx = ax - bx
    local dy = ay - by
    return dx * dx + dy * dy
end

local function safe_pos(game, obj)
    if not obj or game.Is_Object_Valid(obj) ~= true then
        return nil, nil
    end
    local x = game.Get_Object_X(obj)
    local y = game.Get_Object_Y(obj)
    if type(x) ~= 'number' or type(y) ~= 'number' then
        return nil, nil
    end
    return x, y
end

---Read live AI infantry company reserve count from the engine attribute.
---@param game table
---@param data table?
---@return integer
function M.read_reserves(game, data)
    if type(data) ~= 'table' or data.AIPlayer == nil then
        return 0
    end
    if type(game.Get_Object_Attribute_Value) ~= 'function' then
        return 0
    end
    local ok, value = pcall(game.Get_Object_Attribute_Value, data.AIPlayer, 'InfantryCompanyCount')
    if ok and type(value) == 'number' and value > 0 then
        return math.floor(value)
    end
    return 0
end

---Read live AI Supply balance.
---@param game table
---@param data table?
---@return number
function M.read_supply(game, data)
    if type(data) ~= 'table' or data.AIPlayer == nil or type(game.Get_Player_Currency) ~= 'function' then
        return 0
    end
    local ok, value = pcall(game.Get_Player_Currency, data.AIPlayer)
    if ok and type(value) == 'number' then
        return value
    end
    return 0
end

local function is_firing_trench(game, data, ref)
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return false
    end
    if data.AIPlayer ~= nil and game.Get_Object_Owner_Player(ref) ~= data.AIPlayer then
        return false
    end
    local name = game.Get_Object_Type_Name(ref)
    return type(data.ObjectsToTrack) ~= 'table' or data.ObjectsToTrack[name] == 'TRENCH'
end

local function collect_owned_trenches(game, data, hqx, hqy, hq_id)
    local list = {}
    local fwd, fwd_d = nil, -1
    for _, ref in pairs(data.Assets.DefensiveTrenches) do
        local id = is_firing_trench(game, data, ref) and game.Get_Object_ID(ref) or nil
        local x, y = nil, nil
        if id ~= nil and id ~= hq_id then
            x, y = safe_pos(game, ref)
        end
        if x ~= nil and y ~= nil then
            local d = dist_sq(x, y, hqx, hqy)
            list[#list + 1] = { ref = ref, id = id, d = d }
            if d > fwd_d then
                fwd, fwd_d = ref, d
            end
        end
    end
    return list, fwd, fwd_d
end

local function pick_rear_trench(list, fwd_id, fwd_d)
    local rear, rear_d = nil, -1
    for i = 1, #list do
        local item = list[i]
        if item.id ~= fwd_id and item.d < fwd_d * 0.85 and item.d > rear_d then
            rear, rear_d = item.ref, item.d
        end
    end
    return rear
end

---Find the furthest forward owned trench and a verified prepared rear trench closer to MyHQTrench.
---@param game table
---@param data table?
---@return any, any
function M.find_forward_and_rear(game, data)
    if
        type(data) ~= 'table'
        or type(data.Assets) ~= 'table'
        or type(data.Assets.DefensiveTrenches) ~= 'table'
    then
        return nil, nil
    end
    local hqx, hqy = safe_pos(game, data.MyHQTrench)
    if hqx == nil or hqy == nil then
        return nil, nil
    end
    local hq_id = game.Get_Object_ID(data.MyHQTrench)
    local list, fwd, fwd_d = collect_owned_trenches(game, data, hqx, hqy, hq_id)
    if fwd == nil then
        return nil, nil
    end
    return fwd, pick_rear_trench(list, game.Get_Object_ID(fwd), fwd_d)
end

local function collect_occupants(game, trench)
    local out = {}
    if not trench or type(game.Create_ObjectSet) ~= 'function' then
        return out
    end
    local set = game.Create_ObjectSet()
    game.Get_Companies_Occupying_Trench(trench, set)
    for company in game.ObjectSet_Values(set) do
        if company and game.Is_Object_Valid(company) == true then
            out[#out + 1] = company
        end
    end
    return out
end

local function fallback_companies(game, data, limit)
    local out = {}
    local list = type(data) == 'table' and data.Assets and data.Assets.DefenseForce
    if type(list) ~= 'table' then
        return out
    end
    for _, ref in pairs(list) do
        if ref and game.Is_Object_Valid(ref) == true then
            out[#out + 1] = ref
            if #out >= limit then
                break
            end
        end
    end
    return out
end

---Order forward trench defenders to withdraw to the prepared rear trench via comm trench routing.
---@param ctx table
---@param fwd any
---@param rear any
---@param orig_garrison fun(company: any, trench: any)
---@return integer
function M.withdraw_to_rear(ctx, fwd, rear, orig_garrison)
    if not rear or type(orig_garrison) ~= 'function' then
        return 0
    end
    local companies = collect_occupants(ctx.game, fwd)
    if #companies == 0 then
        companies = fallback_companies(ctx.game, ctx.data, 2)
    end
    local moved = 0
    for i = 1, #companies do
        local ok = pcall(orig_garrison, companies[i], rear)
        if ok then
            moved = moved + 1
        end
    end
    return moved
end

local function battery_ability(game, bat)
    local name = string.upper(tostring(game.Get_Object_Type_Name(bat) or ''))
    if string.find(name, 'HEAVY', 1, true) or string.find(name, 'SIEGE', 1, true) then
        return HEAVY_AREA
    end
    return LIGHT_SUPPRESSION
end

---Find a ready artillery battery not currently executing a barrage.
---@param game table
---@param data table?
---@return any, string?
function M.find_ready_artillery(game, data)
    local list = type(data) == 'table' and data.AllMyArtillery
    if type(list) ~= 'table' then
        return nil, nil
    end
    for _, bat in pairs(list) do
        if bat and game.Is_Object_Valid(bat) == true then
            local busy = game.Is_Object_In_State(bat, 'BarrageInProgress') == true
                or game.Is_Object_In_State(bat, 'CombatAbilityInUse') == true
            if not busy then
                return bat, battery_ability(game, bat)
            end
        end
    end
    return nil, nil
end

---Fire defensive artillery onto the yielded or contested forward sector.
---@param ctx table
---@param target_obj any
---@return boolean
function M.fire_defensive_artillery(ctx, target_obj)
    local bat, ability = M.find_ready_artillery(ctx.game, ctx.data)
    if not bat or not ability then
        return false
    end
    local tx, ty = safe_pos(ctx.game, target_obj)
    if tx == nil or ty == nil then
        return false
    end
    if type(ctx.server.Can_Ability_Target_Position) == 'function' then
        local ok_can, can = pcall(ctx.server.Can_Ability_Target_Position, bat, ability, tx, ty)
        if ok_can and can == false then
            return false
        end
    end
    local ok = pcall(ctx.server.Use_Ability_Item_With_Target_Position, bat, ability, tx, ty)
    return ok == true
end

---Order available reserves to counterattack the yielded forward sector.
---@param ctx table
---@param target_obj any
---@param rear any
---@return integer
function M.launch_counterattack(ctx, target_obj, rear)
    local tx, ty = safe_pos(ctx.game, target_obj)
    if tx == nil or ty == nil or type(ctx.server.Order_Company_With_Target_Position) ~= 'function' then
        return 0
    end
    local companies = collect_occupants(ctx.game, rear)
    if #companies == 0 then
        companies = fallback_companies(ctx.game, ctx.data, 2)
    end
    local sent = 0
    for i = 1, math.min(2, #companies) do
        local ok = pcall(ctx.server.Order_Company_With_Target_Position, companies[i], 'Attack', tx, ty)
        if ok then
            sent = sent + 1
        end
    end
    return sent
end

---Check whether a trench is currently banned from re-feeding after yielding.
---@param state table
---@param game table
---@param trench any
---@return boolean
function M.is_trench_yielded(state, game, trench)
    if type(state) ~= 'table' or state.yielded_trench_id == nil or not trench then
        return false
    end
    return game.Get_Object_ID(trench) == state.yielded_trench_id
end

return M
