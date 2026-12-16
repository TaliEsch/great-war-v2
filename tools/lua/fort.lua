-- F1a: isolate the ordinary skirmish lists from any custom goal or settlement.
-- Nothing here installs templates or infers control from occupancy.
local _, confirm = dofile('tools/lua/harness.lua')
return function(source, load, sandbox, restricted)
    local names = {
        'CAPTURE_POINT_ALLIED_01_000',
        'CAPTURE_POINT_GERMAN_01_000',
        'PLAYER_COMMAND_TRENCH',
        'GERMAN_COMMAND_TRNCH',
    }
    local function fixture(human)
        local g = restricted:new():get_sandbox_env()
        local host = sandbox()
        local refs, handlers, rows = {}, {}, {}
        for i, name in ipairs(names) do
            refs[name] = { name = name, owner = (i - 1) % 2 + 1 }
        end
        function host.Register_Object_Signal(ref, signal, handler)
            confirm(signal == 'ObjectCaptureEvent' and not handlers[ref] and handler == g.VictoryCPCheck)
            handlers[ref] = handler
        end
        function host.RPC_Widget_Call_Function(_, widget, method, _, column, _, text)
            confirm(
                widget == 'designerTextListBox'
                    and column == 'Column0'
                    and method == 'Set_Text_Data_Via_Text_ID'
            )
            rows[#rows + 1] = text
        end
        local misc = load(source .. 'pglua/Design/Misc.lua', host)
        misc.Print_Table = host.print
        function g.PG_Import(lib)
            if lib == 'Design.Misc' then
                return misc
            end
            return host.PG_Import(lib)
        end
        g.print = host.print
        function g.Get_Instance_Name()
            return 'FAR_20X25_MAP_02'
        end
        function g.Get_Object_By_Name(name)
            return refs[name]
        end
        function g.Get_Object_Name(ref)
            return ref.name
        end
        function g.Localize(key)
            return key
        end
        function g.Replace_Tokens(_, args)
            return table.concat(args, ':')
        end
        function g.Is_Timer_Paused(t)
            return t.paused
        end
        function g.Is_Timer_Active(t)
            return not t.paused
        end
        function g.Pause_Timer(t)
            t.paused = true
        end
        function g.Resume_Timer(t)
            t.paused = false
        end
        function g.Timeout_Timer_Now(t)
            t.ended = true
        end
        load(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', g)
        local m = g.MapData
        m.CurrentPhase, m.MainTimer, m.EnvironInfo = 'PHASE_01', { paused = false }, { TeamRef = 3 }
        local players = {}
        for i, control in ipairs({ g.Faction1Control, g.Faction2Control }) do
            local side =
                { CPoints = { CPointsOwned = 0, CPointsMax = 4 }, FactionRef = 'Faction' .. i, PlayerRef = i }
            players[i] = side
            for _, list in ipairs({ control.CommandTrenchIds, control.ControlPointsIds }) do
                misc.UpdateCPointsOwned(list, side)
                misc.RegisterCPMapData(list, g.VictoryCPCheck)
            end
            confirm(side.CPoints.CPointsOwned == 2)
        end
        for _, ref in pairs(refs) do
            confirm(handlers[ref])
        end
        m.SideAInfo, m.SideBInfo = players[human], players[3 - human]
        local function event(index, kind, duplicate)
            local ref = refs[names[index]]
            local team = duplicate and ref.owner or 3 - ref.owner
            if kind == 'Captured' then
                ref.owner = team
            end
            handlers[ref]({ Object = ref, TeamID = team, OwningTeamID = ref.owner, CaptureEventType = kind })
            local count = 0
            for _, r in pairs(refs) do
                if r.owner == human then
                    count = count + 1
                end
            end
            local actual = m.SideAInfo.CPoints.CPointsOwned
            confirm(actual + m.SideBInfo.CPoints.CPointsOwned == 4)
            return actual == count
        end
        return g, event, rows
    end

    local sequences, steps = 0, 0
    for seat = 1, 2 do
        for mask = 0, 15 do
            local g, event, rows = fixture(seat)
            for i = 0, 3 do
                local pick = 1 + math.floor(mask / 2 ^ i) % 2
                confirm(event(pick, 'Attacking') and g.MapData.MainTimer.paused)
                confirm(event(pick, 'Captured') and not g.MapData.MainTimer.paused)
                confirm(not g.MapData.MainTimer.ended)
                confirm(rows[i + 1] == '4:' .. g.MapData.SideAInfo.CPoints.CPointsOwned)
                steps = steps + 1
            end
            sequences = sequences + 1
        end
        local g, event = fixture(seat)
        confirm(event(1, 'Attacking') and event(2, 'Attacking'))
        confirm(event(1, 'Captured') and g.MapData.MainTimer.paused)
        confirm(event(2, 'Captured') and not g.MapData.MainTimer.paused)
        -- Duplicate delivery is a negative control, not a claim it happens.
        confirm(not event(2, 'Captured', true))
        for side = 1, 2 do
            local f, take = fixture(seat)
            confirm(take(side, 'Captured') and not f.MapData.MainTimer.ended)
            confirm(take(side + 2, 'Captured') and f.MapData.MainTimer.ended)
        end
        -- Execute dispatch with the north held by each faction in turn.
        function g.Get_Is_Campaign()
            return false
        end
        for _, location in ipairs({ 'NORTH', 'SOUTH' }) do
            local seen = {}
            g.MapData.SideBInfo.CTrenchMapLoc = location
            function g.SpawnPlayerAssetsCount(owner, key)
                local letter, faction =
                    key:match('^TrenchTemplates%.FAR_20x25_MAP_02_TMP_FORT_([ABC])_0([12])$')
                confirm(tonumber(faction) == owner and not seen[letter])
                local north = (location == 'NORTH') and 3 - seat or seat
                confirm(owner == (letter == 'C' and north or 3 - north))
                local entries = load(source .. 'lua/' .. key:gsub('%.', '/') .. '.lua', {})
                local n, nearest = 0, math.huge
                for _, item in ipairs(entries) do
                    if
                        item.ObjectType == 'FIRING_TRENCH_BASIC'
                        or item.ObjectType:match('^FIRING_TRENCH_BASIC_%d+$')
                    then
                        n = n + 1
                        for _, other in ipairs(entries) do
                            if other ~= item then
                                local a, b = item.Position, other.Position
                                nearest = math.min(nearest, math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2))
                            end
                        end
                    end
                end
                seen[letter] = true
                if seat == 1 then
                    print('SM09 package', letter .. faction, #entries, n, nearest)
                end
            end
            g.Build_20x25_MAP_02_Fort_Guns()
            confirm(seen.A and seen.B and seen.C)
        end
    end
    print('F1a stock capture sequences / flips', sequences, steps)
end
