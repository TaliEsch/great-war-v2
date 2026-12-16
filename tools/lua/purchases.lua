-- Use the shipped AI purchase code; replace only the host queries/placement.
-- No validity claim: either all requests work, all fail, or one group fails (west for woods, south for canal).
local _, confirm = dofile('tools/lua/harness.lua')
return function(host, source, load, provide, game, server, misc, cpu, reply)
    local mgr = provide('AI.PreBattleManager')
    function host.require(key)
        confirm(key == 'pglua.AI.Trench_Equivalents')
        load(source .. 'pglua/AI/Trench_Equivalents.lua', host)
    end
    local cash, writes, placed, wanted, n = 1000, {}, {}, {}, 0
    local function key(x, y)
        return x .. ',' .. y
    end
    local valid = game.Is_Object_Valid
    function game.Is_Object_Valid(o)
        return valid(o) or o ~= nil and o.kind ~= nil and placed[key(o.easting, o.northing)] == o
    end
    function game.Get_Object_Type_Name(o)
        return confirm(o.kind)
    end
    function game.Get_Object_Attribute_Value(o, attr)
        if o == 1 or o == 2 then
            return 0
        end -- player company counts, as in discovery.lua
        confirm(
            attr == 'TACTICALPRICE'
                and (o.kind == 'FIRING_TRENCH_BASIC' or o.kind:match('^FIRING_TRENCH_BASIC_0[1-5]$'))
        )
        return 2
    end
    function game.Get_Player_Currency(id)
        confirm(id == cpu)
        return cash
    end
    function server.Set_Player_Currency(id, value)
        confirm(id == cpu)
        writes[#writes + 1] = value - cash
        cash = value
    end
    function misc.GetObjectsInRadius(pos, r, types)
        confirm(r == 10 or r == 500)
        -- Distinct centres >500 apart. No props or third-party trenches.
        local o = placed[key(pos.x, pos.y)]
        if o and (not types or types[o.kind]) then
            return { o }
        end
        return {}
    end
    function server.Request_Create_Structure(id, kind, x, y, facing, pop, persist)
        local k = key(x, y)
        local a = confirm(wanted[k])
        confirm(id == cpu and pop and not persist and kind == a[1] and facing == a[2])
        wanted[k] = nil
        local group = (FIELD_COORDS and x < 0) or (not FIELD_COORDS and y < -7000)
        if reply == 'refuse' or reply == 'decline' and group then
            return nil, 'fixture rejection'
        end
        local o = { kind = kind, easting = x, northing = y, team = game.Get_Player_Team_ID(id) }
        placed[k] = o
        cash = cash - 2
        n = n + 1
        return o, ''
    end
    local original = mgr.PurchaseTrenches
    local function purchase(self, id, budget, layout)
        local size = tonumber(CROSSING_COUNT)
        confirm(#layout == size and budget == 400)
        local survivors = FIELD_COORDS and size / 2 or confirm(({ [6] = 4, [16] = 10 })[size])
        for _, r in ipairs(layout) do
            local k = key(r.Position.X, r.Position.Y)
            confirm(not wanted[k])
            wanted[k] = { r.ObjectType, r.Facing }
        end
        local spent = original(self, id, budget, layout)
        confirm(not next(wanted) and n == ({ accept = size, decline = survivors, refuse = 0 })[reply])
        -- Record, do not compensate for, stock minimum supplement on *spend*.
        confirm(spent == 100 and #writes == 1 and writes[1] == 100 - 2 * n)
        confirm(#self.GameplayData.Assets.DefensiveTrenches == n)
        for _, o in pairs(placed) do
            confirm(game.Get_Object_Owner_Player(o) == id and o.team == game.Get_Player_Team_ID(id))
        end
        return spent
    end
    return purchase
end
