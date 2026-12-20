-- One May deployment as a positive control. Two independent June snapshots.
local function census(read)
    local controls, names, counts = {}, {}, {}
    local works, firing = 0, 0
    local function visit(_, name, x, y, command)
        if command then
            controls[command] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
            return
        end
        if not counts[name] then
            names[#names + 1] = name
        end
        counts[name] = (counts[name] or 0) + 1
        if name:find('TRENCH', 1, true) or name:find('WIRE', 1, true) then
            works = works + 1
        end
        if name:match('^FIRING_TRENCH') then
            firing = firing + 1
        end
    end
    local found = read(-20000, 20000, true, visit)
    -- P110/E100 pinned both Thionville command centres before any order.
    assert(found:sub(1, 1) ~= '?' and controls.P == '8180,-12380' and controls.G == '-7660,12420', 'scan')
    -- List every other Building type so a new class cannot pass for an empty field.
    table.sort(names)
    return names, counts, works, firing
end

local function observe(link, read, phase, previous)
    local year = previous == 0 and '1916' or '1918'
    assert(Get_Is_Campaign() == true and Get_Is_Human_Attacker() == true, 'wrong mode')
    assert(Get_Instance_Name():upper() == 'FAR_20X25_MAP_02_000_ALLIED_' .. year, 'wrong leaf')
    assert(PGServer.Get_Current_Defender_Strategic_Region() == 32, 'wrong region')
    assert(PGServer.Get_Current_Front_Battle_Count() == previous, 'wrong visit')
    assert(PGServer.Get_Current_Front_Age() == 17 + previous, 'wrong age')
    assert(link.KV_Get('c1') == (previous == 0 and 'may' or 'june'), 'wrong ticket')
    local names, counts, works, firing = census(read)
    local prefix = 'C1 ' .. phase .. ' '
    for _, name in ipairs(names) do
        assert(link.Log('INFO', prefix .. name .. ' ' .. counts[name]) == true, 'missing type')
    end
    local line = string.format('hq=2 types=%d works=%d firing=%d', #names, works, firing)
    assert(link.Log('INFO', prefix .. line) == true, 'missing summary')
    if previous == 0 then
        assert(firing > 0 and link.KV_Set('c1', 'stock') == true, 'missing control')
    end
end

local function once(read, phase, previous)
    local spent = false
    return function()
        if not spent and type(V2Engine) == 'table' then
            spent = true
            if not pcall(observe, V2Engine, read, phase, previous) then
                pcall(V2Engine.Log, 'INFO', 'C1 ' .. phase .. ' failed')
            end
        end
    end
end

return function(read, entry)
    if entry == 'B' and type(FillTrenchDataByInstance) == 'function' then
        local fill, first = FillTrenchDataByInstance, once(read, 'early', 1)
        function FillTrenchDataByInstance(...)
            first()
            return fill(...)
        end
    end
    -- The stock objective timer follows setup. Do not resample on a redraw.
    if type(SetObjectiveText) == 'function' then
        local stock = SetObjectiveText
        local sample = entry == 'A' and once(read, 'may', 0) or once(read, 'deploy', 1)
        local function after(...)
            sample()
            return ...
        end
        function SetObjectiveText(...)
            return after(stock(...))
        end
    end
end
