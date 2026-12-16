-- Unregistered local field only. Exactly the same input, two fresh sandbox VMs.
local _, confirm = dofile('tools/lua/harness.lua')
local allied = { 'CAPTURE_POINT_ALLIED_01_000', 'CAPTURE_POINT_ALLIED_02_000' }
local german = { 'CAPTURE_POINT_GERMAN_01_000', 'CAPTURE_POINT_GERMAN_02_000' }
local function trial(make, run, seat, swap, reply, mode, duty)
    local t = make(reply)
    local hold = t.base == 'V2_WAIST_00'
    local home, away = allied, german
    if seat == 2 then
        home, away = german, allied
    end
    if swap then
        t.team = { 1, 0, 2 }
    end
    t.duty = duty
    if duty then
        t.map = V2_SCRIPTS .. t.base .. '_trial.lua'
        t.imports = 'V2_Field:' .. t.imports
    end
    local trace, final, result = {}, nil, nil
    function t.tape(g, event, advance, rows, ids, visibility)
        confirm(#ids == 3 and visibility.designerTextGroup == duty and visibility.gameTimerGroup == not duty)
        local m = g.MapData
        local function stamp()
            trace[#trace + 1] = table.concat({
                g.Get_Timer_Remaining_Time(m.MainTimer),
                m.SideAInfo.CPoints.CPointsOwned,
                m.SideBInfo.CPoints.CPointsOwned,
                m.SideAInfo.PlayerVictoryScore,
                m.SideBInfo.PlayerVictoryScore,
            }, ':')
        end
        local function bonus(text)
            stamp()
            if duty then
                local line = rows[ids[1]]
                assert(
                    line.method == 'Set_Text_Data_Via_Raw_String' and line.value:find(text, 1, true),
                    line.value
                )
            end
        end
        local changes = {}
        local function flip(name)
            event(name, 'Captured')
            changes[#changes + 1] = name
            stamp()
        end
        local i = swap and 2 or 1
        local function resolve_line()
            if mode ~= 'intact' then
                flip(home[i])
            end
            if mode == 'offset' or mode == 'none' then
                flip(away[i])
            end
            if mode == 'none' then
                flip(home[3 - i])
                flip(away[3 - i])
            end
            advance(179.75)
            bonus('in 1s')
            advance(0.25)
            bonus(({
                intact = 'home line intact',
                none = 'no home point',
                offset = 'loss offset',
                short = 'too few',
            })[mode])
        end
        if mode == 'early' then
            advance(1)
            bonus(hold and 'take an enemy' or '179s')
            final = hold and 'Bonus incomplete' or 'Bonus unassessed'
        elseif hold then
            flip(away[i])
            advance(59)
            bonus('59/60')
            flip(away[i])
            advance(0.25)
            flip(away[3 - i])
            event(home[i], 'Attacking')
            advance(1.25)
            -- Refresh at :60 measured only 0.75 s of the new hold.
            bonus(' 0/60')
            advance(0.5)
            assert(g.Is_Timer_Paused(m.MainTimer))
            bonus(' 1/60')
            advance(58)
            bonus('59/60')
            advance(0.25)
            bonus('complete: foothold')
            flip(home[i])
            assert(g.Is_Timer_Active(m.MainTimer))
        else
            resolve_line()
        end
        if not final then
            final = rows[ids[1]].value
        end
        for j = #changes, 1, -1 do
            event(changes[j], 'Captured')
            stamp()
        end
        advance(1)
        stamp()
    end
    function t.compare(line, counts, clock)
        if duty then
            assert(line:find(final, 1, true), line)
        end
        trace[#trace + 1] = table.concat(counts, ';')
        trace[#trace + 1] = table.concat(clock, ';')
    end
    function t.result(...)
        result = table.concat({ ... }, '|')
    end
    run(t, seat, reply)
    return confirm(result) .. '/' .. table.concat(trace, '|')
end
return function(make, run)
    local modes = FIELD_STEM == 'V2_WAIST_00' and { 'hold', 'early' }
        or { 'intact', 'offset', 'short', 'none', 'early' }
    local n = 0
    for seat = 1, 2 do
        for _, swap in ipairs({ false, true }) do
            for _, mode in ipairs(modes) do
                for _, reply in ipairs({ 'accept', 'decline', 'refuse' }) do
                    -- A rejected purchase runs to natural expiry, not an early exit.
                    if not (mode == 'early' and reply == 'refuse') then
                        local a = trial(make, run, seat, swap, reply, mode, false)
                        local b = trial(make, run, seat, swap, reply, mode, true)
                        assert(a == b, mode .. ' ' .. reply .. ' changed ordinary handoff or settlement')
                        n = n + 1
                    end
                end
            end
        end
    end
    print('Unregistered duty vs ordinary: ' .. FIELD_STEM .. ' ' .. n .. ' pairs')
end
