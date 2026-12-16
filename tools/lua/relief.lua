-- Execute the real V2 skirmish lifecycle with synthetic labels and team IDs.
-- No assumptions about final SOB names, starting owners or templates.
local _, confirm = dofile('tools/lua/harness.lua')
return function(mod, maps, load, sandbox, restricted, clock)
    local started, count, wins = os.clock(), 0, 0
    local function trial(human, refs, play)
        count = count + 1
        local enemy = 1 - human
        local owner = { S = human, V = enemy, B = enemy, E = human, H = human, N = 2 }
        local id = {
            CAPTURE_POINT_ALLIED_01_000 = 'S',
            CAPTURE_POINT_ALLIED_02_000 = 'E',
            CAPTURE_POINT_ALLIED_03_000 = 'N',
            CAPTURE_POINT_GERMAN_01_000 = 'V',
            CAPTURE_POINT_GERMAN_02_000 = 'B',
            PLAYER_COMMAND_TRENCH = 'H',
        }
        local g = restricted:new():get_sandbox_env()
        local tick, active = clock(g)
        local row
        g.PG_Import, g.print = sandbox().PG_Import, function(_) end
        function g.Get_Object_By_Name(name)
            return id[name]
        end
        function g.Get_Instance_Name()
            return 'TEST_ONLY'
        end
        function g.Get_Capture_Point_Owning_Team(ref)
            return owner[ref]
        end
        function g.require(name)
            confirm(name == 'MapScripts.FAR_20x22_MAP_03')
            load(maps .. 'FAR_20x22_MAP_03.lua', g)
            g.GamePhaseStarted_Handler, g.VictoryCPCheck = g.print, g.print
            g.MainObjectiveTimerComplete, g.ServerTacticalStrategicScriptEvent_Handler = g.print, g.print
            g.SetObjectiveText = g.print
            local m = g.Misc
            m.ListBoxText_Set_Hidden, m.TextControl_Set_Hidden = g.print, g.print
            function m.ListBoxText_Set_Text(_, _, text)
                row = text
                confirm(#text <= 55)
            end
            g.MapData.SideAInfo, g.MapData.SideBInfo = { TeamRef = human }, { TeamRef = enemy }
        end
        local begin = load('tools/lua/retired/V2_Relief.lua', g)
        load(mod .. 'V2_Field.lua', g)({
            base = 'TEST',
            tag = 'TEST',
            intro = 'Relief',
            early = 'unassessed',
            begin = function(field)
                begin(field, refs)
            end,
        })
        g.SetObjectiveText()
        g.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
        local function take(point, ours)
            local nextOwner = ours and human or enemy
            -- Callback arrives before ownership readback in this fixture.
            g.VictoryCPCheck({ CaptureEventType = 'Captured', Object = point, OwningTeamID = nextOwner })
            owner[point] = nextOwner
        end
        local function status(text)
            assert(row:find(text, 1, true), row)
        end
        local function endNow()
            g.ServerTacticalStrategicScriptEvent_Handler({
                ScriptString = 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue',
            })
        end
        if play then
            play(take, tick, status, endNow)
        else
            status('unavailable')
        end
        confirm(not active())
        local result = row
        endNow()
        take('V', true)
        tick(300)
        confirm(row == result)
        if row:find('Bonus complete', 1, true) then
            wins = wins + 1
            return true
        end
        return false
    end
    local refs = { 'S', 'V', 'B' }
    -- Brute-force oracle: pick an unbroken link and two DIFFERENT partners.
    local function expected(a, b, c)
        for _, link in ipairs(refs) do
            if a[link] and b[link] and c[link] then
                for _, first in ipairs(refs) do
                    for _, last in ipairs(refs) do
                        if first ~= last and first ~= link and last ~= link and a[first] and c[last] then
                            return true
                        end
                    end
                end
            end
        end
        return false
    end
    local states = {}
    for mask = 0, 7 do
        local s = {}
        for i, key in ipairs(refs) do
            s[key] = bit.band(mask, 2 ^ (i - 1)) ~= 0
        end
        states[#states + 1] = s
    end
    for h = 0, 1 do
        for _, a in ipairs(states) do
            for _, b in ipairs(states) do
                for _, c in ipairs(states) do
                    local actual = trial(h, refs, function(take, tick)
                        local function set(t)
                            for _, k in ipairs(refs) do
                                take(k, t[k])
                            end
                        end
                        set(a)
                        tick(120)
                        set(b)
                        tick(119.875)
                        set(c)
                        tick(0.125)
                    end)
                    confirm(actual == expected(a, b, c))
                end
            end
        end
        for _, bad in ipairs({
            {},
            { 'S', 'S', 'B' },
            { 'S', 'V', 'H' },
            { 'S', 'V', 'N' },
            { 'S', 'V', '?' },
            { 'S', 'V', 'B', 'E' },
        }) do
            trial(h, bad)
        end
        trial(h, refs, function(take, tick, status, stop)
            tick(119.875)
            take('V', true)
            tick(0.125)
            status('Own Bridge')
            take('S', false)
            take('S', true)
            status('Keep 1: Village')
            take('E', false)
            take('B', true)
            take('B', true)
            tick(119.875)
            stop()
            status('unassessed')
        end)
        trial(h, refs, function(take, tick, status)
            take('B', true)
            tick(120)
            take('S', false)
            take('S', true)
            take('B', false)
            take('B', true)
            status('no continuous link')
        end)
        trial(h, refs, function(take, tick, status)
            take('B', true)
            tick(120)
            tick(120)
            take('V', true)
            status('no new pair')
        end)
    end
    print(
        'D3 pair histories and guards:',
        count,
        'of which completed:',
        wins,
        'CPU seconds:',
        os.clock() - started
    )
end
