-- Offline adapter. Export the one authored deployment only, never the opening or a wildcard.
-- The table cannot encode the attack direction or prove that a push occurred.
return function(cfg)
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
