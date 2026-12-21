-- P121: wire is a spatial observation, not a state on the company. Use only
-- the commander's own tracked contacts. No visibility or resource writes.
local function enemy_wire(ctx, ref, kind, util)
    if not ref or util.is_tank_kind(kind) then
        return false
    end
    local game = ctx and ctx.game
    local data = ctx and type(ctx.data) == 'function' and ctx.data()
    local wires = data and data.Assets and data.Assets.TrackedEnemyWire
    if not game or type(wires) ~= 'table' then
        return false
    end
    for _, wire in pairs(wires) do
        if wire and game.Is_Object_Valid(wire) == true
            and (not data.AIPlayer or not game.Get_Object_Owner_Player or game.Get_Object_Owner_Player(wire) ~= data.AIPlayer)
            and util.obj_dist(game, ref, wire) <= 200 then
            return true
        end
    end
    return false
end

local function owned(data, add)
    if type(data.MyControlPoints) == 'table' then
        for _, ref in pairs(data.MyControlPoints) do
            add(ref)
        end
    end
end

return { enemy_wire = enemy_wire, owned = owned }
