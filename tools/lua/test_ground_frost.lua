-- Load the actual native campaign entry. Stock supplies the callback and
-- the sides; never use a second require to acquire the weather functions.
return function(dir, check, read, sandbox, restricted)
    local winter = 'StrategicWeatherSeasonWinter'

    local function players(mode, human, enemy, owner)
        owner.id = mode == 'enemy' and 2 or mode == 'human' and 1 or 9
        return {
            SideAInfo = { PlayerRef = human },
            SideBInfo = { PlayerRef = enemy },
            EnvironInfo = { PlayerRef = { id = mode == 'mismatch' and 8 or owner.id } },
        }
    end

    local function receipts(mode, warnings, readback, writes)
        local skipped = mode == 'summer' or mode == 'skirmish' or mode == 'swapped'
        if skipped or mode == 'winter' or mode == 'already' then
            check(warnings == 0, mode)
        else
            check(warnings == 1, mode)
        end
        check(readback == (mode == 'throw' and 0 or writes), mode)
    end

    local function scenario(mode, writes, frozen)
        local env = restricted and restricted:new():get_sandbox_env() or sandbox()
        local human, enemy, owner = { id = 1 }, { id = 2 }, { id = 9 }
        local state, sent, readback, weather, imports = mode == 'already', 0, 0, 0, 0
        local warnings = 0
        local function grant(player, key)
            sent = sent + 1
            check(weather == 1 and player == owner and key == winter)
            if mode == 'throw' then
                error('unavailable')
            end
            state = mode ~= 'no effect'
        end
        local game = {}
        function game.Get_Is_Campaign()
            return mode ~= 'skirmish'
        end
        function game.Is_Object_In_State(ref, key)
            check(key == winter)
            if ref == human then
                return mode ~= 'summer'
            end
            check(ref == owner)
            if sent > 0 then
                readback = readback + 1
            end
            if mode ~= 'unknown' then
                return state
            end
        end
        function game.Get_Object_ID(ref)
            return ref.id
        end
        function game.Get_Environment_Player()
            if mode ~= 'missing' then
                return owner
            end
        end
        function game.Is_Player_Human(player)
            return player == human and mode ~= 'swapped'
        end
        function game.Is_Object_Valid(ref)
            return ref ~= owner or mode ~= 'invalid'
        end
        local function stock(...)
            weather = weather + 1
            return 'stock', nil, ...
        end
        function env.require(name)
            imports = imports + 1
            if imports == 1 then
                check(name == 'MapScripts.FAR_20x22_MAP_03')
                env.Check_Weather = stock
                env.PGGame, env.PGServer = game, { Add_Object_State = grant }
            else
                check(imports == 2 and name == 'MapScripts.V2_Ground_Frost')
                read(dir .. 'MapScripts/V2_Ground_Frost.lua', env)
            end
        end
        env.print = function(line)
            check(line == 'V2 frost stop reason=winter-ground need=confirmed-owner-state got=unconfirmed')
            warnings = warnings + 1
        end
        read(dir .. 'MapScripts/V2_Ground_Painted.lua', env)
        check(imports == 2 and sent == 0 and weather == 0)
        env.MapData = players(mode, human, enemy, owner)
        for i = 1, 2 do
            local a, b, c = env.Check_Weather(i)
            check(a == 'stock' and b == nil and c == i and weather == i, mode)
            check(sent == writes and state == frozen, mode)
        end
        receipts(mode, warnings, readback, writes)
    end

    for _, mode in ipairs({
        'skirmish',
        'summer',
        'swapped',
        'enemy',
        'human',
        'unknown',
        'invalid',
        'missing',
        'mismatch',
    }) do
        scenario(mode, 0, false)
    end
    scenario('already', 0, true)
    scenario('throw', 1, false)
    scenario('no effect', 1, false)
    scenario('winter', 1, true)
end
