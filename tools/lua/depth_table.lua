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

-- One schema-1 row per authored replacement. ANY covers both known factions;
-- observe.cpp rejects an unknown faction before consulting the map table.
local function campaign(cfg, rule)
    local rows = {}
    for region, route in pairs(cfg.routes) do
        for depth, name in pairs(route.sites) do
            local leaf = assert(rule.field(cfg, region, depth)).instance
            if not cfg.sites[name].stock then
                assert(leaf:match('^V2_[A-Z0-9_]+$') and #leaf <= 128, 'invalid override')
                table.insert(rows, string.format('%d,%d,ANY,%s,-1\n', region, depth, leaf))
            end
        end
    end
    table.sort(rows)
    local text = 'schema=1\nregion,depth,faction,instance_name,marker\n' .. table.concat(rows)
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
