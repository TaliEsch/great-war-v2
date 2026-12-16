-- Compare the actual requests, not file names or intended connectivity.
local _, confirm = dofile('tools/lua/harness.lua')
return function(fixture, source, load, collect, seeds)
    local root = source .. 'lua/TrenchTemplates/'
    local function get(name)
        local file = assert(name:match('^TrenchTemplates%.(FAR_[%w_]+)$'))
        return load(root .. file:gsub('X', 'x') .. '.lua', {})
    end
    local function data(t)
        local a = {}
        for i, r in ipairs(t) do
            for k in pairs(r) do
                confirm(k == 'ObjectType' or k == 'Position' or k == 'Facing')
            end
            for k in pairs(r.Position) do
                confirm(k == 'X' or k == 'Y')
            end
            a[i] = string.format('%s,%.17g,%.17g,%.17g', r.ObjectType, r.Position.X, r.Position.Y, r.Facing)
        end
        confirm(#a > 0 and #a == #t)
        local ordered = table.concat(a, ';')
        table.sort(a)
        return ordered, table.concat(a, ';')
    end
    local function size(t)
        local n = 0
        for _ in pairs(t) do
            n = n + 1
        end
        return n
    end
    local index = load(root .. 'INSTANCE_TRENCH_LIST.lua', {})
    local stems = { 'FAR_20X25_MAP_03', 'FAR_20X25_MAP_03_V1' }
    local widths = { [stems[1]] = { 57, 73 }, [stems[2]] = { 61, 77 } }
    local targets, entries, orders, bags, player = 0, 0, 0, 0, {}
    local function catalogue_inputs()
        for _, family in ipairs(index) do
            local base = family.MapInstance
            for i, side in ipairs({ 'North', 'South' }) do
                local seen, sorted = {}, {}
                for draw = 0, 2 do
                    local file = family['AI_TrenchData' .. side .. '_00' .. draw]
                    confirm(
                        file:upper() == 'TRENCHTEMPLATES.' .. base .. '_TMP_' .. side:upper() .. '_00' .. draw
                    )
                    local t = get(file)
                    local order, bag = data(t)
                    seen[order], sorted[bag] = true, true
                    entries = entries + #t
                end
                local expected = base == stems[1] and i or (base == 'FAR_20X25_MAP_02_V1' and i == 1) and 2 or 3
                confirm(size(seen) == expected and size(sorted) == expected)
                if size(sorted) < 3 or widths[base] or base:match('^FAR_20X22_MAP_0[45]$') then
                    print('Distinct AI inputs (ordered / multiset)', base, side, size(seen), size(sorted))
                end
                orders, bags = orders + size(seen), bags + size(sorted)
                targets = targets + 1
                if widths[base] then
                    local t = get(family['PLAYER_TrenchData' .. side])
                    confirm(#t == widths[base][i])
                    player[base .. side] = data(t)
                end
            end
        end
    end
    catalogue_inputs()
    local function check_totals()
        confirm(targets == 30 and size(player) == 4 and orders == 86 and bags == 86 and entries == 13139)
        print(
            'AI template slots / ordered / multiset, counted within each family and side:',
            targets * 3,
            orders,
            bags,
            entries
        )
    end
    check_totals()
    local function compare_requests()
        local n = 0
        for _, base in ipairs(stems) do
            for seat = 1, 2 do
                for _, north in ipairs({ true, false }) do
                    local prior
                    for choice = 0, 2 do
                        for _, period in ipairs({ '', '_1916', '_1918' }) do
                            local probe = { base = base, period = period, counts = widths[base] }
                            local attempts, selected = fixture(
                                source,
                                load,
                                base,
                                seat,
                                north,
                                seeds[choice],
                                true,
                                nil,
                                'accept',
                                probe,
                                collect
                            )
                            confirm(selected == choice and (not prior or attempts == prior))
                            confirm(attempts == player[base .. ((seat == 1) == north and 'North' or 'South')])
                            prior = attempts
                            n = n + 1
                        end
                    end
                end
            end
        end
        confirm(n == 72)
        print('Belgian stock starts through player requests:', n)
    end
    compare_requests()
end
