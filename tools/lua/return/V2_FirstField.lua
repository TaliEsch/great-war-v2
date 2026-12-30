-- Private player observer. Stock chooses the side; these two maps supply the layouts.
require('MapScripts.FAR_20x22_MAP_03')

local function sides()
    local a, b = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    assert(a and b and a ~= b and Is_Player_Human(a) == true and Is_Player_Human(b) == false, 'unknown sides')
    return a, b
end

local function known(value, kind, reason)
    assert(type(value) == kind, reason)
    return value
end

-- Stock SideA is always human, even when the enemy initiated the battle.
local function role()
    local attacking = known(Get_Is_Human_Attacker(), 'boolean', 'unknown role')
    local a, b = sides()
    if attacking then
        return a, b, true
    end
    return b, a, false
end

local function location(env, march)
    assert(not PG.IsLoad and Get_Is_Campaign() == true, 'not campaign')
    local a, b, attacking = role()
    assert(attacking or march, 'not attacking')
    local name = known(Get_Instance_Name(), 'string', 'missing field name'):upper()
    local region = PGServer.Get_Current_Defender_Strategic_Region()
    local data = env.depthData
    assert(data.routes[region], 'unknown region')
    local age = known(PGServer.Get_Current_Front_Age(), 'number', 'missing front age')
    local previous = known(PGServer.Get_Current_Front_Battle_Count(), 'number', 'missing front count')
    local level
    for i = march and 1 or 2, data.routes[region].maximum do
        local field = env.depth.field(data, region, i, age, previous)
        if field and field.instance == name then
            assert(not level, 'ambiguous field')
            level = i
        end
    end
    return {
        fresh = true,
        campaign = true,
        confirmed = level ~= nil,
        instance = name,
        region = region,
        depth = level,
        -- The strategic entry binds the campaign; the suffix dates the terrain only.
        year = data.routes[region].year,
        previous = previous,
        age = age,
        attacker = known(PGGame.Get_Player_Faction(a), 'string', 'missing attacker faction') .. '_Strategic',
        defender = known(PGGame.Get_Player_Faction(b), 'string', 'missing defender faction') .. '_Strategic',
    }
end

local function refused(phase, why)
    local message = 'DF tactical ' .. phase .. ' unavailable: '
    local reason = type(why) == 'string' and why:gsub('^.-:%d+: ', ''):gsub('%c', ' ') or 'entry failed'
    message = message .. reason:sub(1, 160)
    local ok, logged = pcall(function()
        return V2Engine.Log('INFO', message)
    end)
    if ok and logged == true then
        return
    end
    print(message)
end

local function landing(march, env, host, offer)
    -- Missing transport after suppression still leaves the player entitled
    -- to a line. Never consider relief on an ordinary unsuppressed visit.
    if not offer and march.suppressed and march.suppressed() == true then
        offer = { target = host.locate(), standing = true, relief = true }
    end
    if not offer then
        return
    end
    -- Standing returns still preview each site after stock, even on a late timer.
    if offer.target.depth == 1 and not host.entry and not offer.standing then
        refused('landing', 'stop reason=late need=fill got=timer')
        return
    end
    return march.deploy(env, host, offer)
end

local function deploy(march, env, host, offer)
    local ok, driver = pcall(landing, march, env, host, offer)
    if not ok then
        pcall(refused, 'landing', driver)
    else
        return driver
    end
end

local function make_bridge(wrap_cache)
    local link = {
        Log = V2Engine.Log,
        KV_Get = V2Engine.KV_Get,
        KV_Set = V2Engine.KV_Set,
        KV_Del = V2Engine.KV_Del,
        On_Before_Cache_Tactical = V2Engine.On_Before_Cache_Tactical,
        Get_Object_Health = V2Engine.Get_Object_Health,
        Get_Trench_Links = V2Engine.Get_Trench_Links,
        Get_Trench_Occupied = V2Engine.Get_Trench_Occupied,
    }
    if type(wrap_cache) == 'function' then
        link.On_Before_Cache_Tactical = wrap_cache(link.On_Before_Cache_Tactical)
    end
    local game = {
        Is_Object_Valid = PGGame.Is_Object_Valid,
        Get_Object_ID = PGGame.Get_Object_ID,
        Get_Player_Faction = PGGame.Get_Player_Faction,
        Get_Object_By_Name = PGGame.Get_Object_By_Name,
        Is_Object_In_State = PGGame.Is_Object_In_State,
        Get_Object_Owner_Player = PGGame.Get_Object_Owner_Player,
        Get_Object_X = PGGame.Get_Object_X,
        Get_Object_Y = PGGame.Get_Object_Y,
        Get_Object_Facing = PGGame.Get_Object_Facing,
        Get_Object_Type_Name = PGGame.Get_Object_Type_Name,
        Create_ObjectSet = PGGame.Create_ObjectSet,
        ObjectSet_Values = PGGame.ObjectSet_Values,
        Collect_Objects_By_Classification = PGGame.Collect_Objects_By_Classification,
    }
    return link, game
end

local function observe(march, current, entry, get_env, wrap_cache)
    local link, game = make_bridge(wrap_cache)
    local env = (type(get_env) == 'function' and get_env(link))
        or (march and march.rules(link))
        or {
            rt = { config = require('V2.Config'), util = require('V2.Util') },
            depth = require('V2.Mechanics.depth'),
            depthData = require('V2.Mechanics.depthData'),
            carry = require('V2.Mechanics.carry'),
            carryData = require('V2.Mechanics.carryData'),
        }
    local roster = env.roster or require('V2.Roster')
    local survey = env.survey or require('V2.Survey')
    local host = {
        link = link,
        field = function()
            return location(env, march)
        end,
        trim = function(report, field, out)
            roster.trim(env, report, field, out)
        end,
        census = function(field, phase)
            return roster.read(env, { game = game, sides = sides, link = link }, field, phase)
        end,
    }
    local begin, offer = survey.open(env, host)
    if march and current() then
        host.guard, host.entry = current, entry
        host.game, host.sides, host.role = game, sides, role
        host.locate = function()
            return survey.locate(env, host)
        end
        return begin, deploy(march, env, host, offer)
    end
    return begin
end

-- Stock still chooses the owner, fort and variant. These are the only
-- templates seeded by the five stock fill helpers on build 17044257.
local forts = {
    ['TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_A_01'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_A_01')
    end,
    ['TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_A_02'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_A_02')
    end,
    ['TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_B_01'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_B_01')
    end,
    ['TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_B_02'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_B_02')
    end,
    ['TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_C_01'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_C_01')
    end,
    ['TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_C_02'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_C_02')
    end,
    ['TrenchTemplates.FAR_20x25_MAP_06_TMP_FORT_01'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_06_TMP_FORT_01')
    end,
    ['TrenchTemplates.FAR_20x25_MAP_06_TMP_FORT_02'] = function()
        return require('TrenchTemplates.FAR_20x25_MAP_06_TMP_FORT_02')
    end,
}
local lines = {
    ['TrenchTemplates.FAR_20x25_MAP_04_NOMANS_NORTH'] = true,
    ['TrenchTemplates.FAR_20x25_MAP_04_NOMANS_SOUTH'] = true,
    ['TrenchTemplates.FAR_20x25_MAP_05_NOMANS_NORTH'] = true,
    ['TrenchTemplates.FAR_20x25_MAP_05_NOMANS_NORTH_BUNKERS'] = true,
    ['TrenchTemplates.FAR_20x25_MAP_05_NOMANS_SOUTH'] = true,
    ['TrenchTemplates.FAR_20x25_MAP_05_NOMANS_SOUTH_BUNKERS'] = true,
}
local guns = {
    TURRET_FORT_MACHINE_GUN_ALLIES = true,
    TURRET_FORT_CANNON_ALLIES = true,
    TURRET_FORT_MACHINE_GUN_GERMAN = true,
    TURRET_FORT_CANNON_GERMAN = true,
}
-- These four non-line types cost zero. Never spend or refund Supply here.
local function fort(entry, player, name)
    local count = 0
    for index, asset in pairs(forts[name]()) do
        if guns[asset.ObjectType] then
            local function post()
                local pos = asset.Position
                assert(entry.place(player, asset.ObjectType, pos.X, pos.Y, asset.Facing, false, true))
            end
            if pcall(post) then
                count = count + 1
            else
                refused(
                    'fort',
                    'stop reason=placement need=' .. asset.ObjectType .. ' got=refused row=' .. index
                )
            end
        end
    end
    V2Engine.Log('INFO', 'DF fort ' .. name .. ' posts=' .. count)
end
local function reserved(stock, entry)
    local spawn, seen = SpawnPlayerAssetsCount, {}
    function SpawnPlayerAssetsCount(player, name, amount, saved)
        if amount ~= -1 or saved ~= true or not (forts[name] or lines[name]) then
            return spawn(player, name, amount, saved)
        end
        if forts[name] and not seen[name] then
            seen[name] = true
            if not pcall(fort, entry, player, name) then
                refused('fort', 'stop reason=template need=posts got=' .. name)
            end
        end
    end
    local ok, result = pcall(stock)
    SpawnPlayerAssetsCount = spawn
    if not ok then
        error(result)
    end
    return result
end

-- Generated fields use their own templates. Start still selects by command position.
local function templates(early)
    local custom, mapped = {}, {}
    local data = require('V2.Mechanics.depthData')
    for _, site in pairs(data.sites) do
        if site.early then
            mapped[site.early], mapped[site.instance], mapped[site.late] = true, true, true
        elseif not site.stock then
            custom[site.instance] = true
        end
    end
    local stock = FillTrenchDataByInstance
    assert(type(stock) == 'function', 'missing map lookup')
    function FillTrenchDataByInstance()
        local id = Get_Instance_Name()
        local leaf = type(id) == 'string' and id:upper()
        if not custom[leaf] then
            local entry = early(leaf, mapped[leaf] and data)
            if entry == false then
                return
            end
            if entry and entry.deferred then
                -- No relief while stock is still seeding or after it failed.
                local result = stock()
                entry.filled = true
                return result
            end
            if entry then
                return reserved(stock, entry)
            end
            return stock()
        end
        local prefix = 'TrenchTemplates.' .. leaf .. '_TMP_'
        MapData.InstanceName = id
        MapData.TrenchDataNorth = prefix .. 'NORTH_000'
        MapData.TrenchDataSouth = prefix .. 'SOUTH_000'
        MapData.UsePLayerTenchData = false
        MapData.TrenchDataNorthPlayer = nil
        MapData.TrenchDataSouthPlayer = nil
    end
end

local function compose_wrap(first, second)
    if type(first) ~= 'function' then
        return second
    end
    if type(second) ~= 'function' then
        return first
    end
    return function(register_fn)
        return first(second(register_fn))
    end
end

local function call_sc(sc, method, ...)
    if type(sc) == 'table' and type(sc[method]) == 'function' then
        pcall(sc[method], ...)
    end
end

local function is_reload()
    return type(PG) == 'table' and PG.IsLoad == true
end

-- Objective setup and one-second timer are scheduled by the stock pre-battle
-- handler. A repeated or reordered signal must not take a later sample.
local function install()
    if require('V2.Config').enabled ~= true then
        return
    end
    local phase, setup, timer = GamePhaseStarted_Handler, SetObjectiveText, CTrenchPauseTimer
    assert(
        type(phase) == 'function' and type(setup) == 'function' and type(timer) == 'function',
        'missing callback'
    )
    local extension, driver, hg, sc, cached_env, changing, epoch = nil, nil, nil, nil, nil, false, 0
    local function cache_wrap()
        return compose_wrap(hg and hg.wrap_cache, sc and sc.wrap_cache)
    end
    local function make_locate(env)
        return function()
            return env.survey.locate(env, {
                field = function()
                    return location(env, extension)
                end,
            })
        end
    end
    local function ensure_env(link)
        if not cached_env and type(extension) == 'table' then
            local ok_env, env = pcall(extension.rules, link)
            if ok_env and type(env) == 'table' then
                cached_env = env
            end
        end
        return cached_env
    end
    local function close()
        if driver then
            local old = driver
            driver = nil
            pcall(old.close)
        end
    end
    local state, ticks, begin, armed = 'fresh', nil, nil, false
    local filled, filling, taken, claim, deferred = false, false, false, nil, nil
    local function candidate(leaf, routes)
        local attacker
        if routes and routes.fixedBanks then
            local first = role()
            attacker = known(PGGame.Get_Player_Faction(first), 'string', 'missing attacker') .. '_Strategic'
        end
        return extension
            and extension.returning
            and type(SpawnPlayerAssetsCount) == 'function'
            and extension.returning(leaf, routes, attacker, routes and require('V2.Mechanics.depth'))
    end
    local function decision(entry)
        if entry.deferred and driver and not claim then
            deferred = true
        elseif not claim then
            close()
            pcall(refused, 'return', 'stop reason=no-write need=landing got=stock')
        elseif not driver then
            pcall(refused, 'return', 'stop reason=interrupted need=landing got=partial')
        end
        if claim or deferred then
            return entry
        end
    end
    local function early(leaf, routes)
        if filling or claim or deferred then
            pcall(refused, 'return', 'stop reason=repeat need=one-fill got=another')
            return false
        end
        if filled or state ~= 'fresh' or changing then
            return
        end
        filled = true
        local ok, match = pcall(candidate, leaf, routes)
        if not ok or not match then
            return
        end
        local entry = {}
        local function current()
            return not changing and (state == 'fresh' or state == 'deploy')
        end
        filling, taken = true, true
        if hg then
            hg.peek()
        end
        call_sc(sc, 'peek')
        local success, sample, opened = pcall(observe, extension, current, entry, ensure_env, cache_wrap())
        filling = false
        if entry.started then
            claim = true
        end
        if not success then
            pcall(refused, 'return', sample)
        elseif current() then
            begin, driver = sample, opened
        elseif opened then
            pcall(opened.close)
        end
        return decision(entry)
    end
    templates(early)
    local function leave_deploy(name)
        local active, start = state == 'deploy' or state == 'events', begin
        state, begin = 'closed', nil
        if active and start and name == 'GAME_PHASE_TACTICAL_BATTLE' then
            armed = start() == true
        end
        if hg and name == 'GAME_PHASE_TACTICAL_BATTLE' then
            hg.on_phase(name, armed)
        end
        call_sc(sc, 'on_phase', name, armed)
    end
    local function entered(data)
        changing = false
        local name = data.PhaseName
        if state == 'fresh' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_INIT' then
            return
        end
        if state == 'fresh' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
            state = 'deploy'
            call_sc(sc, 'on_phase', name, armed)
        elseif state == 'deploy' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' then
            state = 'events'
            if hg then
                hg.on_phase(name, armed)
            end
            call_sc(sc, 'on_phase', name, armed)
        else
            leave_deploy(name)
        end
    end
    local function post_phase(data)
        if state == 'closed' and sc and type(data) == 'table' then
            local name = data.PhaseName
            if type(name) == 'string' and name ~= 'GAME_PHASE_TACTICAL_BATTLE' then
                call_sc(sc, 'on_phase', name, armed)
            end
        end
    end
    local function objective()
        if state == 'deploy' and not ticks then
            ticks = 0
            if hg then
                hg.on_objective()
            end
            call_sc(sc, 'peek')
        else
            error('unexpected objective')
        end
    end
    local function tick()
        if changing then
            return
        end
        if state == 'deploy' and hg then
            hg.on_tick()
        end
        if state == 'deploy' and ticks and driver then
            driver.tick()
        elseif state == 'deploy' and not taken and ticks and ticks < 10 then
            ticks = ticks + 1
            if ticks == 10 then
                local stamp = epoch
                local function current()
                    return stamp == epoch and not changing and state == 'deploy'
                end
                local sample, opened = observe(extension, current, nil, ensure_env, cache_wrap())
                if current() then
                    begin, driver = sample, opened
                elseif opened then
                    pcall(opened.close)
                end
            end
        end
    end
    local function after(callback, data, ...)
        if state ~= 'closed' then
            local ok, why = pcall(callback, data)
            if not ok then
                state, begin = 'closed', nil
                close()
                pcall(refused, 'observer', why)
            end
        elseif callback == entered then
            post_phase(data)
        end
        return ...
    end
    function GamePhaseStarted_Handler(data, ...)
        -- The incoming signal closes permission before stock can reenter.
        armed = false
        epoch = epoch + 1
        local name = type(data) == 'table' and data.PhaseName
        if changing or filling or (claim and state == 'fresh' and name ~= 'GAME_PHASE_TACTICAL_PRE_BATTLE') then
            state, begin = 'closed', nil
        end
        changing = true
        if not ((claim or deferred) and state == 'fresh' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE') then
            close()
        end
        return after(entered, data, phase(data, ...))
    end
    function SetObjectiveText(...)
        return after(objective, nil, setup(...))
    end
    function CTrenchPauseTimer(...)
        return after(tick, nil, timer(...))
    end
    local function bind_scars(scars)
        if type(scars) ~= 'function' then
            return nil
        end
        local ok_sc, ctrl = pcall(scars, {
            bridge = make_bridge,
            env = ensure_env,
            locate = make_locate,
            is_load = is_reload,
            register_cache = V2Engine.On_Before_Cache_Tactical,
        })
        return ok_sc and type(ctrl) == 'table' and ctrl or nil
    end
    local function cache_register_for_hg()
        if sc and type(sc.wrap_cache) == 'function' then
            return sc.wrap_cache(V2Engine.On_Before_Cache_Tactical)
        end
        return V2Engine.On_Before_Cache_Tactical
    end
    return function(march, rules, returning, suppressed, held_ground, scars)
        assert(state == 'fresh' and not extension and type(march) == 'function', 'late entry')
        assert(type(rules) == 'function', 'missing module check')
        extension = {
            deploy = march,
            rules = rules,
            returning = returning,
            suppressed = suppressed,
            held_ground = held_ground,
            scars = scars,
        }
        sc = bind_scars(scars)
        if type(held_ground) == 'function' then
            hg = held_ground({
                bridge = make_bridge,
                region = PGServer.Get_Current_Defender_Strategic_Region,
                depth_data = function()
                    return require('V2.Mechanics.depthData')
                end,
                env = ensure_env,
                locate = make_locate,
                register_cache = cache_register_for_hg(),
            })
        end
        return function()
            return armed and not changing
        end
    end
end
local installed, reason = pcall(install)
if not installed then
    pcall(refused, 'startup', reason)
else
    return reason
end
