local function routes(confirm, rule, cfg, rt)
    local function reject(invalid)
        rt.modules[1].data = invalid
        confirm(not pcall(rt.store.start, rt, 0))
        local site, reason = rule.field(invalid, 19, 2)
        confirm(not site and reason)
    end
    for key in pairs(cfg.routes[19]) do
        local invalid = rt.util.copy(cfg)
        invalid.routes[19][key] = nil
        reject(invalid)
    end
    for key, bad in pairs({
        maximum = 6,
        originMaximum = 1.5,
        year = '1916',
        source = 19,
        attacker = cfg.routes[19].defender,
        defender = '',
        sites = { [2] = 'absent' },
    }) do
        local invalid = rt.util.copy(cfg)
        invalid.routes[19][key] = bad
        reject(invalid)
    end
    for _, bad in ipairs({ '0', false, math.huge, 0 / 0 }) do
        local invalid = rt.util.copy(cfg)
        invalid.sites.ornes.homeX = bad
        reject(invalid)
    end
    local invalid = rt.util.copy(cfg)
    for _, bad in ipairs({ false, '', ' ', string.rep('a', 29) }) do
        invalid.sites.ornes.title = bad
        reject(invalid)
    end
    invalid = rt.util.copy(cfg)
    invalid.sites.ornes.late = cfg.sites.opening.late
    reject(invalid)
    local bad = rt.util.copy(cfg)
    bad.sites.opening.title = 'Keep stock'
    confirm(not rule.field(bad, 32, 1))
    bad.sites.opening.title = nil
    bad.sites.opening.late = nil
    confirm(not rule.field(bad, 32, 1))
    bad.sites.opening.late = bad.sites.opening.instance
    confirm(not rule.field(bad, 32, 1))
    bad.sites.opening.late = cfg.sites.opening.late
    bad.sites.opening.stock = false
    confirm(not rule.field(bad, 32, 1))
    confirm(not rule.field(cfg, 32, 1, 17))
    confirm(not rule.field(cfg, 32, 1, nil, 2))
    rt.modules[1].data = cfg
end

local function player(confirm, rule, cfg, rt)
    local french, german = 'Faction1_Strategic', 'Faction2_Strategic'
    local function reading(region, stars)
        local north = region == 32
        return {
            source = north and 19 or 32,
            dest = region,
            attacker = north and french or german,
            defender = north and german or french,
            origin = north and 3 or 4,
            originMaximum = 4,
            stars = stars,
            maximum = 4,
        }
    end
    local function request(region, stars, result, settled)
        local history = { confirmed = true, continuous = true, year = 1916, before = reading(region, stars) }
        if settled then
            history.settled = reading(region, settled)
        end
        return { kind = 'depth_progress', result = result or 'order', round = 0, payload = history }
    end
    local function check(event, depth, holder)
        local root = rt.store.start(rt, 0)
        rt.core.dispatch(rt, root, event)
        confirm(not next(root.active) and not root.slots.depth.disabled)
        local loaded = rt.store.start(rt, 0, root, true)
        local value = loaded.slots.depth.data.progress
        confirm(value and value.depth == depth and value.holder == holder)
        if depth or holder then
            confirm(value.region == event.payload.before.dest and not value.reason)
        else
            confirm(not value.region and type(value.reason) == 'string' and value.reason ~= '')
        end
        return loaded
    end
    local function field(region, depth, leaf, x, y, u, v)
        local site = assert(rule.field(cfg, region, depth))
        confirm(site.region == region and site.maximum == 4 and site.depth == depth and site.instance == leaf)
        confirm(site.defender == (region == 32 and german or french))
        confirm(site.homeX == x and site.homeY == y and site.awayX == u and site.awayY == v)
        site.homeX = 0
        confirm(rule.field(cfg, region, depth).homeX == x)
    end
    field(32, 1, 'FAR_20X25_MAP_02_000_ALLIED_1916', 8180, -12380, -7660, 12420)
    local middle, late = 'FAR_20X25_MAP_02_000_ALLIED_1916', 'FAR_20X25_MAP_02_000_ALLIED_1918'
    confirm(not rule.field(cfg, 32, 1, 11, 0))
    confirm(not rule.field(cfg, 32, 1, 17, -1))
    confirm(not rule.field(cfg, 32, 1, 20, '2'))
    confirm(assert(rule.field(cfg, 32, 1, 12, 0)).instance == middle)
    confirm(assert(rule.field(cfg, 32, 1, 25, 1)).instance == middle)
    confirm(assert(rule.field(cfg, 32, 1, 26, 1)).instance == late)
    for age = 19, 21 do
        confirm(assert(rule.field(cfg, 32, 1, age, 2)).instance == late)
    end
    local function approach(region, pusher, defender, bezonvaux, ornes)
        field(region, bezonvaux, 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916', -7660, -9980, 4820, 12420)
        field(region, ornes, 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916', 4820, -9980, 6740, 12420)
        -- P132g north and P135 south: one missing star at attack, two after the push.
        check(request(region, 4))
        check(request(region, 3), 2)
        check(request(region, 3, 'battle', 2), 2, pusher)
        check(request(region, 2), 3)
        check(request(region, 2, 'battle', 2), 3, defender) -- HQ loss is not a campaign push.
        check(request(region, 2), 3)
        check(request(region, 2, 'quiet', 3), 2, defender)
        check(request(region, 1, 'quiet', 2), 3, defender)
        check(request(region, 2, 'quiet', 2))
        local flip = request(region, 2, 'quiet', 3)
        flip.payload.settled.defender = pusher
        check(flip)
        check(request(region, 3), 2)
        check(request(region, 3, 'auto', 3), 2, defender)
        check(request(region, 3, 'auto', 2), 2, pusher)
        check(request(region, 1)) -- No fourth map. A confirmed final capture ends the approach.
        for _, mode in ipairs({ 'battle', 'auto' }) do
            local captured = request(region, 1, mode, 4)
            captured.payload.settled.defender = pusher
            check(captured, nil, pusher)
            captured.payload.before.stars = 2
            check(captured)
        end
    end
    approach(32, french, german, 2, 3)
    approach(19, german, french, 3, 2)
    check(request(32, 3, 'quiet', 4), 1, german)
    check(request(19, 3, 'quiet', 4))
    check(request(32, 4, 'battle', 3), 1, french)
    check(request(19, 4, 'battle', 3))
    check(request(19, 2, 'battle', 3))
    check(request(32, 4, 'auto', 2))
    check(request(32, 2, 'quiet', 4))
    check(request(32, 2, 'unknown', 2))
    check(request(19, 3, 'auto'))
    check(request(19, 2, 'order', 2))
    local moved = request(19, 3, 'battle', 2)
    moved.payload.settled.origin = 3
    check(moved)
    local recovered = request(32, 2, 'quiet', 3)
    recovered.payload.settled.origin = 4
    check(recovered, 2, german)
    local absent = rt.util.copy(cfg)
    absent.sites.ornes.homeY = nil
    confirm(not rule.field(absent, 19, 2))
    for _, bad in ipairs({ 0, 5, 2.5, '3', false }) do
        check(request(32, bad))
        local site, reason = rule.field(cfg, 19, bad)
        confirm(not site and reason)
    end
    for _, frame in ipairs({ 'before', 'settled' }) do
        for key in pairs(reading(32, 3)) do
            local missing = request(32, 3, 'battle', 2)
            missing.payload[frame][key] = nil
            check(missing)
        end
    end
    absent.routes[32].defender = nil
    confirm(not rule.field(absent, 32, 2))
    local event = request(32, 3)
    local swapped = rt.util.copy(event)
    swapped.payload.before.attacker, swapped.payload.before.defender = german, french
    check(swapped)
    for key, bad in pairs({ source = 85, dest = 19, defender = french, attacker = german, maximum = 5 }) do
        local wrong = rt.util.copy(event)
        wrong.payload.before[key] = bad
        check(wrong)
    end
    for key, bad in pairs({ year = 1917, continuous = false, confirmed = false, before = false }) do
        local wrong = rt.util.copy(event)
        wrong.payload[key] = bad
        local closed = check(wrong)
        rt.core.dispatch(rt, closed, event)
        confirm(closed.slots.depth.data.progress.reason)
    end
    local recoveredRoot = check(recovered, 2, german)
    for key, value in pairs({ holder = 'unknown', extra = true }) do
        local tampered = rt.util.copy(recoveredRoot)
        tampered.slots.depth.data.progress[key] = value
        confirm(not pcall(rt.store.start, rt, 0, tampered, true))
    end
    local saved = check(event, 2)
    saved.slots.depth.data.progress.depth = 1
    confirm(not pcall(rt.store.start, rt, 0, saved, true))
end

local function fixed(confirm, export, cfg, rule, rt, header)
    local a = ',ANY,V2_THIONVILLE_EXT_SLICE2_ALLIED_1916,-1\n'
    local b = ',ANY,V2_THIONVILLE_EXT_SLICE3_ALLIED_1916,-1\n'
    local expected = header .. '19,2' .. b .. '19,3' .. a .. '32,2' .. a .. '32,3' .. b
    for _, year in ipairs({ 1914, 1916, 1918 }) do
        local same = rt.util.copy(cfg)
        for _, route in pairs(same.routes) do
            route.year = year
            route.attacker, route.defender = route.defender, route.attacker
        end
        confirm(export(same, rule) == expected)
    end
    confirm(export(cfg, rule) == expected)
    local changed = rt.util.copy(cfg)
    for _, invalid in ipairs({ 'Standard', 'small', 1, false, {} }) do
        changed.routes[19].frame = invalid
        confirm(not rule.valid({}, changed, 0, rt.util) and not rule.field(changed, 19, 2))
        confirm(not pcall(export, changed, rule))
    end
    local fourth = rt.util.copy(cfg)
    fourth.routes[19].sites[1] = 'ornes'
    fourth.routes[32].sites[4] = 'ornes'
    confirm(export(fourth, rule) == header .. '19,1' .. b .. expected:sub(#header + 1) .. '32,4' .. b)
    for _, malformed in ipairs({ 'V2_TEST,1', 'V2_TEST\n', 'FAR_REPLACEMENT', 'V2_' .. string.rep('A', 126) }) do
        fourth.sites.ornes.instance = malformed
        confirm(not pcall(export, fourth, rule))
    end
end

-- Nancy has only two stars. Metz has four, starting with a fixed approach.
-- Meaux has three stars and swaps at full strength, even for the same order.
local function regional(confirm, rt, integrated)
    local first = rt.modules[1]
    local previous = first.data
    local function advance(origin, dest, french, stars, maximum, depth, limit, strength)
        local allied, german = 'Faction1_Strategic', 'Faction2_Strategic'
        local capacity = limit or (french and 2 or 4)
        local start = {
            source = origin,
            dest = dest,
            attacker = french and allied or german,
            defender = french and german or allied,
            origin = strength or capacity,
            originMaximum = capacity,
            stars = stars,
            maximum = maximum,
        }
        first.data = first.rule.for_region(integrated, dest, rt.util)
        confirm(first.data.routes[origin] == nil and (first.data.sites.opening == nil) == (dest ~= 32))
        local history = { confirmed = true, continuous = true, year = 1916, before = start }
        local root = rt.store.start(rt, 0)
        local event = { kind = 'depth_progress', result = 'order', round = 0, payload = history }
        rt.core.dispatch(rt, root, event)
        local saved = rt.store.start(rt, 0, root, true).slots.depth
        local value = saved.data.progress
        confirm(not saved.disabled and value.depth == depth)
        if depth then
            confirm(value.region == dest and not value.reason)
        else
            confirm(not value.region and value.reason == 'unmapped depth')
        end
    end
    advance(13, 20, true, 4, 4, 1)
    for stars = 3, 1, -1 do
        advance(13, 20, true, stars, 4, 5 - stars)
        advance(16, 91, false, stars, 3, 4 - stars)
    end
    for _, approach in ipairs({
        { 62, 16, false, 2 },
        { 39, 23, false, 2 },
        { 19, 33, true, 4 },
        { 37, 40, true, 3 },
    }) do
        local from, to, french, limit = unpack(approach)
        advance(from, to, french, 4, 4, 1, limit)
        for stars = 3, 1, -1 do
            advance(from, to, french, stars, 4, 5 - stars, limit)
        end
    end
    for _, road in ipairs({ { 33, 14, 4, 2 }, { 38, 24, 2, 3 }, { 40, 37, 4, 3 }, { 57, 105, 3, 2 } }) do
        local from, to, limit, maximum = unpack(road)
        for stars = maximum, 1, -1 do
            advance(from, to, false, stars, maximum, maximum + 1 - stars, limit)
        end
    end
    -- In May both sides of the Verdun–Stenay front have three stars.
    -- A fourth star at Verdun changes nothing on the German bank.
    advance(19, 33, true, 3, 4, 2, 4, 3)
    advance(19, 33, true, 4, 4, 1, 4, 3)
    -- In May Verdun starts one star down. Longwy is still at full strength.
    -- Neither the home loss nor an order from a restored HQ skips Beuveille.
    for stars = 2, 1, -1 do
        advance(19, 85, true, stars, 2, 3 - stars, 4, 3)
        advance(19, 85, true, stars, 2, 3 - stars, 4)
        advance(62, 15, false, stars, 2, 3 - stars, 2)
        advance(104, 21, true, stars, 2, 3 - stars, 2)
        advance(43, 41, false, stars, 2, 3 - stars, 2)
        advance(57, 43, true, stars, 2, 3 - stars, 3)
        advance(21, 104, false, stars, 2, 3 - stars, 2)
        advance(24, 38, true, stars, 2, 3 - stars, 3)
        advance(56, 61, true, stars, 2, 3 - stars, 3)
        advance(15, 62, true, stars, 2, 3 - stars, 2)
        advance(20, 88, false, stars, 2, 3 - stars, 4)
        advance(13, 100, true, stars, 2, 3 - stars, 2)
        advance(23, 39, true, stars, 2, 3 - stars, 4, 3)
        advance(23, 39, true, stars, 2, 3 - stars, 4)
        advance(20, 29, true, stars, 2, 3 - stars, 4)
        advance(16, 134, false, stars, 2, 3 - stars, 4)
        advance(110, 153, true, stars, 2, 3 - stars, 2)
        advance(155, 154, true, stars, 2, 3 - stars, 2)
    end
    for stars = 3, 1, -1 do
        advance(43, 57, false, stars, 3, 4 - stars, 2)
    end
    advance(19, 32, true, 1, 4, 4, 4)
    first.data = previous
end

local function routeChecks(confirm, rt, rule, integrated)
    confirm(rule.army('Faction1_Strategic') == 'ALLIED' and rule.army('Faction2_Strategic') == 'GERMAN')
    confirm(not rule.army('Faction1') and not rule.army('Faction3_Strategic'))
    local function rejectParent(value)
        local data = rule.for_region(integrated, 20, rt.util)
        data.sites.metza.parent = value
        confirm(not rule.field(data, 20, 1))
    end
    confirm(rule.valid({}, integrated, 0, rt.util))
    confirm(not pcall(rule.for_region, integrated, 999, rt.util))
    local incomplete = rule.for_region(integrated, 20, rt.util)
    incomplete.sites.metza = nil
    confirm(not pcall(rule.for_region, incomplete, 20, rt.util))
    confirm(integrated.sites.metza and integrated.routes[20].sites[1] == 'metza')
    local unknown = rule.for_region(integrated, 16, rt.util)
    unknown.routes[16].attacker = 'Faction3_Strategic'
    confirm(not rule.field(unknown, 16, 1))
    rejectParent(false)
    rejectParent('FAR_20X25_MAP_06_000_GERMAN_1916')
    rejectParent('FAR_20X25_MAP_06_000_ALLIED_1918')
    rejectParent('FAR_20X25_MAP_06_V2_000_ALLIED_1916')
end

local function expectedRows(header)
    local rows = { header }
    rows[#rows + 1] = '105,1,ANY,V2_LABUISSIERE_D0_LOOS_EN_GOHELLE_1916,-1\n'
    rows[#rows + 1] = '105,2,ANY,V2_LABUISSIERE_D1_DOUBLE_CRASSIER_1916,-1\n'
    rows[#rows + 1] = '14,1,ANY,V2_SAINTE_MENEHOULD_D0_CHEPPY_1916,-1\n'
    rows[#rows + 1] = '14,2,ANY,V2_SAINTE_MENEHOULD_D1_VAUQUOIS_1916,-1\n'
    rows[#rows + 1] = '16,1,ANY,V2_CHATEAU_THIERRY_D0_APPROACH_1916,-1\n'
    rows[#rows + 1] = '16,2,ANY,V2_CHATEAU_THIERRY_D1_MONTHIERS_HILL193_1916,-1\n'
    rows[#rows + 1] = '16,3,ANY,V2_CHATEAU_THIERRY_D2_CLIGNON_BELLEAU_1916,-1\n'
    rows[#rows + 1] = '16,4,ANY,V2_CHATEAU_THIERRY_D3_BOIS_DE_BELLEAU_LUCY_1916,-1\n'
    for level, name in ipairs({ 'VILLE_DEVANT_CHAUMONT', 'BOIS_DES_CAURES', 'BEAUMONT', 'LOUVEMONT' }) do
        rows[#rows + 1] = '19,' .. level .. ',ANY,V2_VERDUN_D' .. (level - 1) .. '_' .. name .. '_1916,-1\n'
    end
    rows[#rows + 1] = '20,1,ANY,V2_METZ_D0_APPROACH_1916,-1\n'
    for i, name in ipairs({ 'VIONVILLE_FLAVIGNY', 'REZONVILLE', 'REZONVILLE_GRAVELOTTE' }) do
        rows[#rows + 1] = '20,' .. (i + 1) .. ',ANY,V2_METZ_D' .. i .. '_' .. name .. '_1916,-1\n'
    end
    rows[#rows + 1] = '23,1,ANY,V2_SOISSONS_D0_APPROACH_1916,-1\n'
    rows[#rows + 1] = '23,2,ANY,V2_SOISSONS_D1_CHAVIGNON_PARGNY_1916,-1\n'
    rows[#rows + 1] = '23,3,ANY,V2_SOISSONS_D2_CHEMIN_DES_DAMES_1916,-1\n'
    rows[#rows + 1] = '23,4,ANY,V2_SOISSONS_D3_AIZY_JOUY_1916,-1\n'
    rows[#rows + 1] = '24,1,ANY,V2_COMPIEGNE_D0_DIVES_THIESCOURT_1916,-1\n'
    rows[#rows + 1] = '24,2,ANY,V2_COMPIEGNE_D1_THIESCOURT_HEIGHTS_1916,-1\n'
    rows[#rows + 1] = '24,3,ANY,V2_COMPIEGNE_D2_THIESCOURT_CREST_1916,-1\n'
    rows[#rows + 1] = '32,2,ANY,V2_THIONVILLE_EXT_SLICE2_ALLIED_1916,-1\n'
    rows[#rows + 1] = '32,3,ANY,V2_THIONVILLE_EXT_SLICE3_ALLIED_1916,-1\n'
    rows[#rows + 1] = '32,4,ANY,V2_THIONVILLE_D3_GREMILLY_AZANNES_1916,-1\n'
    rows[#rows + 1] = '33,1,ANY,V2_STENAY_D0_APPROACH_1916,-1\n'
    rows[#rows + 1] = '33,2,ANY,V2_STENAY_D1_CHASSOGNE_1916,-1\n'
    rows[#rows + 1] = '33,3,ANY,V2_STENAY_D2_VILLERS_1916,-1\n'
    rows[#rows + 1] = '33,4,ANY,V2_STENAY_D3_TAILLY_1916,-1\n'
    rows[#rows + 1] = '37,1,ANY,V2_VILLERS_BRETONNEUX_D0_BOIS_DU_SART_1916,-1\n'
    rows[#rows + 1] = '37,2,ANY,V2_VILLERS_BRETONNEUX_D1_BAYONVILLERS_1916,-1\n'
    rows[#rows + 1] = '37,3,ANY,V2_VILLERS_BRETONNEUX_D2_LAMOTTE_EN_SANTERRE_1916,-1\n'
    rows[#rows + 1] = '40,1,ANY,V2_PERONNE_D0_APPROACH_1916,-1\n'
    rows[#rows + 1] = '40,2,ANY,V2_PERONNE_D1_HARDECOURT_1916,-1\n'
    rows[#rows + 1] = '40,3,ANY,V2_PERONNE_D2_MAUREPAS_1916,-1\n'
    rows[#rows + 1] = '40,4,ANY,V2_PERONNE_D3_COMBLES_1916,-1\n'
    rows[#rows + 1] = '57,1,ANY,V2_HAZEBROUCK_D0_WULVERGEM_1916,-1\n'
    rows[#rows + 1] = '57,2,ANY,V2_HAZEBROUCK_D1_KEMMELBERG_1916,-1\n'
    rows[#rows + 1] = '57,3,ANY,V2_HAZEBROUCK_D2_LOKER_1916,-1\n'
    rows[#rows + 1] = '85,1,ANY,V2_LONGWY_D0_BEUVEILLE_DONCOURT_1916,-1\n'
    rows[#rows + 1] = '85,2,ANY,V2_LONGWY_D1_LA_CAURE_PRAUCOURT_1916,-1\n'
    for i, name in ipairs({ 'TROCY_EN_MULTIEN', 'ETREPILLY_THEROUANNE', 'BARCY_CHAMBRY' }) do
        rows[#rows + 1] = '91,' .. i .. ',ANY,V2_MEAUX_D' .. (i - 1) .. '_' .. name .. '_1916,-1\n'
    end
    rows[#rows + 1] = '15,1,ANY,V2_CHATILLON_SUR_MARNE_D0_JONQUERY_1916,-1\n'
    rows[#rows + 1] = '15,2,ANY,V2_CHATILLON_SUR_MARNE_D1_CUISLES_1916,-1\n'
    rows[#rows + 1] = '21,1,ANY,V2_VOUZIERS_D0_MARVAUX_1916,-1\n'
    rows[#rows + 1] = '21,2,ANY,V2_VOUZIERS_D1_MONTHOIS_1916,-1\n'
    rows[#rows + 1] = '41,1,ANY,V2_ARRAS_D0_VIMY_RIDGE_1916,-1\n'
    rows[#rows + 1] = '41,2,ANY,V2_ARRAS_D1_BETHUNE_ROAD_1916,-1\n'
    rows[#rows + 1] = '43,1,ANY,V2_LILLE_D0_FAUQUISSART_1916,-1\n'
    rows[#rows + 1] = '43,2,ANY,V2_LILLE_D1_FROMELLES_1916,-1\n'
    rows[#rows + 1] = '104,1,ANY,V2_CHALONS_EN_CHAMPAGNE_D0_PERTHES_1916,-1\n'
    rows[#rows + 1] = '104,2,ANY,V2_CHALONS_EN_CHAMPAGNE_D1_CHAUSSEE_1916,-1\n'
    rows[#rows + 1] = '38,1,ANY,V2_NOYON_D0_PIMPREZ_1916,-1\n'
    rows[#rows + 1] = '38,2,ANY,V2_NOYON_D1_OURSCAMPS_1916,-1\n'
    rows[#rows + 1] = '61,1,ANY,V2_GHENT_D0_AARSELE_1916,-1\n'
    rows[#rows + 1] = '61,2,ANY,V2_GHENT_D1_VINKT_1916,-1\n'
    rows[#rows + 1] = '62,1,ANY,V2_RETHEL_D0_BERGNICOURT_1916,-1\n'
    rows[#rows + 1] = '62,2,ANY,V2_RETHEL_D1_GARENNE_ST_LOUP_1916,-1\n'
    rows[#rows + 1] = '88,1,ANY,V2_BAR_LE_DUC_D0_BELRAIN_1916,-1\n'
    rows[#rows + 1] = '88,2,ANY,V2_BAR_LE_DUC_D1_RUMONT_1916,-1\n'
    rows[#rows + 1] = '100,1,ANY,V2_MORHANGE_D0_BURLIONCOURT_1916,-1\n'
    rows[#rows + 1] = '100,2,ANY,V2_MORHANGE_D1_HABOUDANGE_1916,-1\n'
    rows[#rows + 1] = '39,1,ANY,V2_LAON_D0_LIERVAL_1916,-1\n'
    rows[#rows + 1] = '39,2,ANY,V2_LAON_D1_NOUVION_1916,-1\n'
    rows[#rows + 1] = '29,1,ANY,V2_ST_AVOLD_D0_CREHANGE_1916,-1\n'
    rows[#rows + 1] = '29,2,ANY,V2_ST_AVOLD_D1_FAULQUEMONT_1916,-1\n'
    rows[#rows + 1] = '134,1,ANY,V2_MONTMIRAIL_D0_ARTONGES_1916,-1\n'
    rows[#rows + 1] = '134,2,ANY,V2_MONTMIRAIL_D1_ROUGE_FOSSE_1916,-1\n'
    rows[#rows + 1] = '153,1,ANY,V2_STRASBOURG_D0_BALBRONN_1916,-1\n'
    rows[#rows + 1] = '153,2,ANY,V2_STRASBOURG_D1_IRMSTETT_1916,-1\n'
    rows[#rows + 1] = '154,1,ANY,V2_FREIBURG_D0_HARDTLE_1916,-1\n'
    rows[#rows + 1] = '154,2,ANY,V2_FREIBURG_D1_TUNIBERG_1916,-1\n'
    return rows
end

local function datedRows(rows, confirm, rule, integrated, rt, export)
    local family = 'FAR_20X25_MAP_02_000_ALLIED'
    local function dated(age, count, suffix)
        local map = assert(rule.field(integrated, 32, 1, age, count))
        confirm(map.instance == family .. suffix and map.early == family)
    end
    dated(0, 0, '')
    dated(0, 1, '')
    dated(11, 0, '')
    dated(1, 1, '_1916')
    dated(25, 1, '_1916')
    dated(26, 1, '_1918')
    dated(999, 9999, '_1918')
    confirm(not rule.field(integrated, 32, 1, -1, 0))
    confirm(not rule.field(integrated, 32, 1, 0, -1))
    local bad = rule.for_region(integrated, 32, rt.util)
    confirm(bad.fixedBanks == true)
    confirm(bad.newBorders == true and rule.field(bad, 32, 1, 0, 0).newBorders == true)
    for _, key in ipairs({ false, '', family .. '_1916', 'FAR_20X25_MAP_06_000_ALLIED' }) do
        bad.sites.opening.early = key
        confirm(not pcall(export, bad, rule))
    end
    rows[#rows + 1] = '32,1,ANY,' .. family .. ',-1,11,0,11\n'
    rows[#rows + 1] = '32,1,ANY,' .. family .. '_1916,-1,11,12,36\n'
    rows[#rows + 1] = '32,1,ANY,' .. family .. '_1918,-1,11,37,2147483647\n'
end

local function aliases(confirm, rule, integrated, rt, export)
    for _, region in ipairs({ 16, 20, 23, 33, 40 }) do
        local data = rule.for_region(integrated, region, rt.util)
        local site = data.sites[data.routes[region].sites[1]]
        for _, visit in ipairs({ { 0, 0, '1914' }, { 25, 1, '1916' }, { 15, 2, '1918' } }) do
            local map = assert(rule.field(data, region, 1, visit[1], visit[2]))
            confirm(map.instance == site.instance:gsub('1916$', visit[3]))
            confirm(map.homeX == site.homeX and map.awayY == site.awayY)
        end
        local prefix = 'V2_' .. string.rep('A', 111) .. '_D0_APPROACH_'
        local middle, early = site.instance, site.early
        site.instance, site.early, site.late = prefix .. '1916', prefix .. '1914', prefix .. '1918'
        confirm(not pcall(export, data, rule))
        site.instance, site.early, site.late = middle, early, early
        confirm(not pcall(export, data, rule))
    end
end

local function campaignRows(confirm, rule, integrated, rt, export, header)
    local obsolete = rule.for_region(integrated, 19, rt.util)
    for _, title in ipairs({ 'Verdun D0', 'Verdun D1 Bois des Caures', 'D2: Beaumont' }) do
        obsolete.sites.verduna.title = title
        confirm(not pcall(export, obsolete, rule), title)
    end
    local rows = expectedRows(header)
    rows[1] = 'schema=2\nregion,depth,faction,instance_name,marker,weight,min_score,max_score\n'
    for i = 2, #rows do
        local middle = rows[i]:sub(1, -2)
        if middle:find('_APPROACH_1916', 1, true) then
            rows[#rows + 1] = middle:gsub('_1916', '_1914') .. ',11,0,11\n'
            rows[i] = middle .. ',11,12,36\n'
            rows[#rows + 1] = middle:gsub('_1916', '_1918') .. ',11,37,2147483647\n'
        else
            rows[i] = middle .. ',0,0,0\n'
        end
    end
    aliases(confirm, rule, integrated, rt, export)
    datedRows(rows, confirm, rule, integrated, rt, export)
    local columns = table.remove(rows, 1)
    table.sort(rows)
    local inherited = { sites = integrated.sites, routes = integrated.routes }
    confirm(export(inherited, rule) == columns .. table.concat(rows))
    -- Independent of the exporter's HQ lookup. The campaign survey puts
    -- the Allied HQ north in thirteen regions, including Montmirail, south in sixteen.
    local north = {
        [14] = true,
        [15] = true,
        [16] = true,
        [23] = true,
        [24] = true,
        [37] = true,
        [41] = true,
        [57] = true,
        [88] = true,
        [91] = true,
        [104] = true,
        [105] = true,
        [134] = true,
    }
    local paired = {}
    for _, row in ipairs(rows) do
        local id = tonumber(row:match('^(%d+),'))
        local marker = north[id] and 1 or 0
        for side, index in pairs({ ALLIED = marker, GERMAN = 1 - marker }) do
            local expected = row:gsub(',ANY,', ',' .. side .. ','):gsub(',%-1,', ',' .. index .. ',')
            paired[#paired + 1] = expected
        end
    end
    table.sort(paired)
    confirm(#paired == 176 and export(integrated, rule) == columns .. table.concat(paired))
    for _, y in ipairs({ 0, -5000 }) do
        local wrong = rule.for_region(integrated, 19, rt.util)
        wrong.sites.verduna.awayY = y
        confirm(not pcall(export, wrong, rule))
    end
end

-- The fixture supplies the uninterrupted history. Neither campaign nor observer emits it yet.
return function(confirm, fixture, source, export)
    local rule, cfg, rt, lib = fixture.mechanic('depth', source)
    confirm(not rt.config.enabled and not rt.config.effects)
    rt.modules = { { rule = rule, data = cfg } }
    rt.config.enabled = true
    local opening, deeper = 'FAR_20X25_MAP_02', 'V2_THIONVILLE_EXT_SLICE2'
    local header = 'schema=1\nregion,depth,faction,instance_name,marker\n'
    fixed(confirm, export, cfg, rule, rt, header)
    local integrated = lib('Mechanics/V2_CampaignFields')(lib('Mechanics/depthData'))
    routeChecks(confirm, rt, rule, integrated)
    campaignRows(confirm, rule, integrated, rt, export, header)
    regional(confirm, rt, integrated)
    confirm(export(cfg) == header .. '32,2,ALLIED,' .. deeper .. '_ALLIED_1916,-1\n')
    for key, bad in pairs({
        source = cfg.dest,
        dest = 'STRATEGIC_REGION_032',
        attacker = cfg.defender,
        defender = cfg.attacker,
        ground = { opening, 'V2_ALT\n32,2,ALLIED,X' },
    }) do
        local invalid = rt.util.copy(cfg)
        invalid[key] = bad
        confirm(not pcall(export, invalid))
    end
    local function reading(stars)
        return {
            source = 'STRATEGIC_REGION_19',
            dest = 'STRATEGIC_REGION_32',
            attacker = 'Faction1_Strategic',
            defender = 'Faction2_Strategic',
            origin = 3,
            originMaximum = 4,
            stars = stars,
            maximum = 4,
        }
    end
    local function order(mode, stars)
        local history = { order = reading(stars), continuous = true }
        if mode == 'return' then
            history.grade = stars == 4 and 'TacticalMinorLoss' or 'TacticalGreatVictory'
            history.before, history.settled = reading(4), reading(stars)
        end
        return { kind = 'depth_order', round = 0, result = mode, payload = history }
    end
    local cases = 0
    local function check(event, expected)
        expected = expected or false
        local root = rt.store.start(rt, 0)
        rt.core.dispatch(rt, root, event)
        local slot = root.slots.depth
        confirm(not slot.disabled and slot.data.ground == expected and not next(root.active))
        local reloaded = rt.store.start(rt, 0, root, true)
        confirm(reloaded.slots.depth.data.ground == expected and reloaded.slots.depth.data ~= slot.data)
        cases = cases + 1
        return reloaded
    end
    check(order('opening', 4), opening)
    check(order('return', 4), opening) -- E11: unchanged target, even though the battle count increased.
    local push = check(order('return', 3), deeper) -- E27: only the target lost a star.
    rt.core.dispatch(rt, push, order('return', 4))
    confirm(push.slots.depth.data.ground == deeper)
    push.slots.depth.data.ground = 'FAR_20X25_MAP_02_000_ALLIED_1918'
    confirm(not pcall(rt.store.start, rt, 0, push, true))
    for _, n in ipairs({ 0, 1, 2, 3, 3.5, 5, '3', false }) do
        check(order('opening', n))
        if n ~= 3 then
            check(order('return', n))
        end
    end
    for _, frame in ipairs({ 'before', 'settled', 'order' }) do
        local missing = order('return', 3)
        missing.payload[frame] = nil
        check(missing)
        for key, wrong in pairs({
            source = 'STRATEGIC_REGION_85',
            dest = 'STRATEGIC_REGION_20',
            attacker = cfg.defender,
            defender = cfg.attacker,
            origin = 2,
            originMaximum = 5,
            maximum = 5,
            stars = frame == 'before' and 3 or 4,
        }) do
            local event = order('return', 3)
            event.payload[frame][key] = wrong
            check(event)
            event.payload[frame][key] = nil
            check(event)
        end
    end
    local gap = order('return', 3)
    gap.payload.continuous = false
    local closed = check(gap)
    rt.core.dispatch(rt, closed, order('return', 3))
    confirm(closed.slots.depth.data.ground == false)
    gap.payload.continuous = nil
    check(gap)
    local mixed = order('return', 4)
    mixed.result = 'opening'
    check(mixed)
    check(order('GreatVictory', 3))
    local evidence = order('return', 4)
    evidence.payload.grade = 'TacticalGreatVictory'
    check(evidence, opening) -- A result without lost ground is not a push.
    evidence = order('return', 3)
    for _, wrong in ipairs({ 'TacticalMinorLoss', 'TacticalMajorVictory', 'GreatVictory', true }) do
        evidence.payload.grade = wrong
        check(evidence)
    end
    evidence.payload.grade = nil
    check(evidence)
    local early = order('opening', 4)
    early.payload.grade = 'TacticalGreatVictory'
    check(early)
    confirm(cases == 80)
    player(confirm, rule, cfg, rt)
    routes(confirm, rule, cfg, rt)
    local pending = rt.store.start(rt, 0)
    confirm(not next(pending.slots.depth.data))
    pending.slots.depth.data.extra = 'unexpected'
    confirm(not pcall(rt.store.start, rt, 0, pending, true))
    confirm(not pcall(rt.store.start, rt, 1))
    for key, value in pairs(cfg) do
        local invalid = rt.util.copy(cfg)
        invalid[key] = nil
        rt.modules[1].data = invalid
        confirm(not pcall(rt.store.start, rt, 0), key)
        confirm(cfg[key] == value)
    end
    rt.modules[1].data = cfg
    for _, invalid in ipairs({ false, { opening }, { '', deeper }, { opening, opening } }) do
        cfg.ground = invalid
        confirm(not pcall(rt.store.start, rt, 0))
    end
end
