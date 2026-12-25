-- Tactical attack helpers: spatial TrackedEnemyWire proximity, capture points,
-- fog-honest shelling, and bomber classification.
local M = {}

local function distance(game, a, b)
    local ax = game.Get_Object_X(a)
    local ay = game.Get_Object_Y(a)
    local bx = game.Get_Object_X(b)
    local by = game.Get_Object_Y(b)
    if type(ax) ~= 'number' or type(ay) ~= 'number' or type(bx) ~= 'number' or type(by) ~= 'number' then
        return math.huge
    end
    local dx = ax - bx
    local dy = ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function is_enemy_wire(game, ai_player, wire)
    if not wire or game.Is_Object_Valid(wire) ~= true then
        return false
    end
    return not ai_player or game.Get_Object_Owner_Player(wire) ~= ai_player
end

---Return shortest distance to a tracked enemy wire object (nil when none or for tanks).
---@param game table
---@param data table?
---@param company any
---@param is_tank boolean?
---@param radius number
---@return boolean, number?
function M.in_enemy_wire(game, data, company, is_tank, radius)
    if not company or is_tank == true or type(data) ~= 'table' or type(data.Assets) ~= 'table' then
        return false, nil
    end
    local wires = data.Assets.TrackedEnemyWire
    if type(wires) ~= 'table' then
        return false, nil
    end
    local best = nil
    for _, wire in pairs(wires) do
        if is_enemy_wire(game, data.AIPlayer, wire) then
            local d = distance(game, company, wire)
            if best == nil or d < best then
                best = d
            end
        end
    end
    return (best ~= nil and best <= radius), best
end

local function add_unique_cp(game, seen, out, ref, hq_id)
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return
    end
    local id = game.Get_Object_ID(ref)
    if id == nil or id == hq_id or seen[id] then
        return
    end
    if type(game.Get_Object_Classification) == 'function' then
        local cls = game.Get_Object_Classification(ref)
        if cls ~= nil and cls ~= 'ScoreTrackCapturePoint' then
            return
        end
    end
    seen[id] = true
    out[#out + 1] = ref
end

---Collect deduplicated capture points from MyControlPoints and AttackTargets.Targets.
---@param game table
---@param data table?
---@return table[]
function M.collect_control_points(game, data)
    local out = {}
    if type(data) ~= 'table' then
        return out
    end
    local seen = {}
    local hq_id = data.MyHQTrench and game.Get_Object_ID(data.MyHQTrench) or nil
    if type(data.MyControlPoints) == 'table' then
        for _, ref in pairs(data.MyControlPoints) do
            add_unique_cp(game, seen, out, ref, hq_id)
        end
    end
    if type(data.AttackTargets) == 'table' and type(data.AttackTargets.Targets) == 'table' then
        for _, ref in pairs(data.AttackTargets.Targets) do
            add_unique_cp(game, seen, out, ref, hq_id)
        end
    end
    return out
end

---Return true when an air mission name is a bomber or harassment sortie banned on defence.
---@param mission string?
---@return boolean
function M.is_bomber_mission(mission)
    if type(mission) ~= 'string' then
        return false
    end
    local upper = string.upper(mission)
    return string.find(upper, 'BOMBER', 1, true) ~= nil
        or string.find(upper, 'BOMBING', 1, true) ~= nil
        or string.find(upper, 'HARASSMENT', 1, true) ~= nil
end

return M
