-- Offline adapter. Export the one authored deployment only, never the opening or a wildcard.
-- The table cannot encode the attack direction or prove that a push occurred.
local function probe(cfg)
    local function region(name)
        local id =
            assert(type(name) == 'string' and name:match('^STRATEGIC_REGION_([1-9]%d?%d?)$'), 'invalid region')
        return id
    end
    local target = region(cfg.dest)
    assert(
        region(cfg.source) ~= target
            and cfg.attacker == 'Faction1_Strategic'
            and cfg.defender == 'Faction2_Strategic',
        'not an Allied advance'
    )
    local ground = cfg.ground[2]
    assert(
        type(ground) == 'string' and ground:match('^V2_[A-Z0-9_]+$') and ground ~= cfg.ground[1],
        'invalid ground'
    )
    -- This isolated trial has only mid-war art. -1 retains the stock Allied start marker.
    local leaf = ground .. '_ALLIED_1916'
    assert(#leaf <= 128, 'long name')
    return 'schema=1\nregion,depth,faction,instance_name,marker\n' .. target .. ',2,ALLIED,' .. leaf .. ',-1\n'
end

-- A custom landscape is unconditional. A stock family with an undated
-- opening keeps the same three age bands even when another border supplied
-- the original instance. Tables without such families stay on schema 1.
local function campaign(cfg, rule)
    local rows, dates = {}, {}
    for region, route in pairs(cfg.routes) do
        for depth, name in pairs(route.sites) do
            local leaf = assert(rule.field(cfg, region, depth)).instance
            local site = cfg.sites[name]
            -- A depth belongs in the selector, never in the deployment heading.
            if not site.stock then
                assert(not site.title:find('%f[%w]D%d+%f[%W]'), 'depth in deployment heading: ' .. name)
            end
            local function add(instance, low, high)
                assert(#instance <= 128, 'long map name')
                local function place(faction, marker)
                    local key = string.format('%d,%d,%s,%s,%d', region, depth, faction, instance, marker)
                    if low then
                        dates[key] = string.format(',%d,%d,%d', rule.dates.weight, low, high)
                    end
                    table.insert(rows, key)
                end
                if not cfg.fixedBanks then
                    return place('ANY', -1)
                end
                -- 000 is south. Home is Allied even where the German HQ is south.
                assert(site.homeY * site.awayY < 0, 'opposing HQs required')
                place('ALLIED', site.homeY < 0 and 0 or 1)
                place('GERMAN', site.awayY < 0 and 0 or 1)
            end
            if site.early then
                local band = rule.dates
                add(site.early, 0, band.early)
                add(leaf, band.early + 1, band.middle)
                add(site.late, band.middle + 1, 2147483647)
            elseif not site.stock then
                assert(leaf:match('^V2_[A-Z0-9_]+$'), 'invalid override')
                add(leaf)
            end
        end
    end
    table.sort(rows)
    local columns = 'region,depth,faction,instance_name,marker'
    local header = 'schema=1\n' .. columns
    if next(dates) then
        header = 'schema=2\n' .. columns .. ',weight,min_score,max_score'
        for i, key in ipairs(rows) do
            rows[i] = key .. (dates[key] or ',0,0,0')
        end
    end
    local text = header .. '\n' .. table.concat(rows, '\n') .. '\n'
    -- engine/maps.hpp bounds both the record array and the parser input.
    assert(#rows > 0 and #rows <= 512 and #text < 65536, 'invalid map table size')
    return text
end

return function(cfg, rule)
    if rule then
        return campaign(cfg, rule)
    end
    return probe(cfg)
end
