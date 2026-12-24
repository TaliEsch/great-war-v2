-- Tactical entry for the mapped 1916 campaigns. No choice, damage or result is scripted.
local bind = require('MapScripts.V2_FirstField')
-- Stock hides the group in campaign. Its heading has no InstanceInfo
-- translation for our two custom maps. Keep the native title elsewhere.
local function notices(sites, instance, attacking)
    local role = attacking and 'Attacking ' or 'Defending '
    local titles =
        { [sites.bezonvaux.instance] = role .. 'Bezonvaux', [sites.ornes.instance] = role .. 'Ornes' }
    local title = titles[instance]
    local shown = false
    local function hide()
        if shown then
            Misc.ListBoxText_Set_Hidden('designerTextGroup', true)
            shown = false
        end
    end
    local function show(text)
        local row = Phase01_ObjectiveObjects.Bonus_02.Obj
        assert(row == 'designerTextListBoxrow2' and #text <= 38, 'HUD')
        if title then
            -- Stock campaign adds the heading immediately before the checked row 2.
            Misc.ListBoxText_Set_Text('designerTextListBox', 'designerTextListBoxrow1', title, false)
        end
        Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false)
        shown = true
        Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
        return true
    end
    return show, hide
end
local function debit(player, price)
    assert(price == 1, 'unexpected price')
    Misc.GiveTacticalSupply(player, -1)
end
local function ports(host)
    local game = host.game
    game.Get_Object_By_ID = PGGame.Get_Object_By_ID
    game.Get_Object_Classification = PGGame.Get_Object_Classification
    game.Get_Player_Currency = PGGame.Get_Player_Currency
    game.Get_Player_Supply = PGGame.Get_Player_Supply
    game.Collect_Objects_In_Range_Of_Point = PGGame.Collect_Objects_In_Range_Of_Point
    host.link.suppressed = V2Engine.Get_Native_Recreate_Suppressed
    host.preview = V2Engine.Check_Structure_Placement
    host.sell = V2Engine.Remove_Structure
    host.wound = V2Engine.Set_Object_Health
    host.place = PGServer.Request_Create_Structure
    host.human = Is_Player_Human
    host.show = Misc.StartTacticalStrategicGameEvent
    host.debit = debit
end
-- TEST camera notes only. Distance is from the checked Allied HQ. Use the
-- current work's own position, not an assumed grid or an old object ID.
local function mapPoint(field, x, y)
    local u, v = (1 + x / field.width) / 2, (1 - y / field.height) / 2
    assert(u >= 0 and u <= 1 and v >= 0 and v <= 1, 'outside map')
    return string.format(
        '%.4f,%.4f @%d,%d',
        u,
        v,
        1081 + math.floor(176 * u + 0.5),
        29 + math.floor(200 * v + 0.5)
    )
end
local function hints(log, field, works)
    local list = {}
    for id, w in pairs(works) do
        local dx, dy = w.x - field.homeX, w.rawY - field.homeY
        list[#list + 1] = { id = id, distance = dx * dx + dy * dy, x = w.x, y = w.rawY }
    end
    table.sort(list, function(a, b)
        return a.distance < b.distance or a.distance == b.distance and a.id < b.id
    end)
    if #list == 0 then
        log('March map none eligible')
    end
    for i, w in ipairs(list) do
        local here = mapPoint(field, w.x, w.y)
        local back = mapPoint(field, w.x, w.y + field.shift)
        local rank = i == 1 and 'pick' or tostring(i)
        assert(
            log('March map ' .. rank .. ' id=' .. w.id .. ' here=' .. here .. ' back=' .. back) == true,
            'missing hint'
        )
    end
end
local function withMap(turn, log, field)
    local function open(enabled, host, seat, ...)
        local driver = turn.open(enabled, host, seat, ...)
        if driver and seat.side == 'F1' and not pcall(hints, log, field, seat.works) then
            pcall(log, 'March map unavailable: invalid coordinates or missing log')
        end
        return driver
    end
    return { open = open }
end
local function deploy(host, offer, env, seat)
    ports(host)
    local entry = host.entry
    local place = host.place
    host.place = function(...)
        -- A missing handle cannot prove that nothing was built.
        host.started = true
        if entry then
            entry.started = true
        end
        return place(...)
    end
    if entry then
        assert(
            offer.target.depth == 1 and (offer.standing or offer.earlier and offer.field.depth == 2),
            'wrong return'
        )
        entry.place = place
        -- Stock objective setup has not run yet. Do not touch its rows.
        local notice = host.notice
        host.notice = function(text)
            if entry.ready then
                return notice(text)
            end
            return true
        end
    end
    env.turn = withMap(env.turn, env.log, offer.target)
    env.orderRuntime = env.rt
    env.orderRuntime.modules = { { rule = env.parapet, data = env.reverse } }
    local function attempt()
        return env.deployment.open(true, env, host, offer, seat)
    end
    local driver, why
    if not offer.relief then
        driver, why = attempt()
    end
    if not offer.standing or host.started or not host.guard() then
        return assert(driver, why)
    end
    if driver then
        driver.close()
    end
    assert(
        env.log('DF stock fill before relief: ' .. tostring(why or 'missing plan'):sub(1, 160)) == true,
        'lost fallback log'
    )
    offer.relief = true
    -- The early stock hook has not seeded the fort yet. One check after
    -- pre-battle starts, never retry an uncertain or partial placement.
    if not entry then
        return assert(attempt())
    end
    entry.deferred = true
    local pending = true
    return {
        tick = function()
            if pending then
                pending = false
                if not entry.filled then
                    assert(env.log('DF relief stopped: no completed stock fill') == true, 'lost relief log')
                    return
                end
                driver, why = attempt()
                if not driver then
                    assert(env.log('DF relief stopped: ' .. tostring(why):sub(1, 150)), 'lost relief log')
                end
            elseif driver then
                driver.tick()
            end
        end,
        answer = function(data)
            if driver then
                driver.answer(data)
            end
        end,
        selection = function(...)
            if driver then
                driver.selection(...)
            end
        end,
        close = function()
            pending = false
            if driver then
                driver.close()
            end
        end,
    }
end
local function returning(leaf)
    local live, region, depth, side, _, name = V2Engine.Get_Native_Recreate_Suppressed()
    return live == true and region == 32 and depth == 1 and side == 'ALLIED' and name == leaf
end
local function install()
    if type(bind) ~= 'function' then
        return
    end
    local stock = ServerTacticalStrategicScriptEvent_Handler
    assert(type(stock) == 'function', 'no stock answer')
    local driver, active
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        if driver then
            driver.answer(data)
        end
        return stock(data, ...)
    end
    local function select(data)
        if driver then
            driver.selection(data, true)
        end
    end
    local function release(data)
        if driver then
            driver.selection(data, false)
        end
    end
    return bind(function(env, host, offer)
        if offer.standing and V2Engine.Get_Native_Recreate_Suppressed() ~= true then
            assert(
                env.log('DF native field ' .. offer.target.region .. ':' .. offer.target.depth) == true,
                'lost log'
            )
            return
        end
        assert(not active, 'repeated deployment')
        active = true
        local current = host.guard
        local attacker, defender, attacking = host.role()
        local seats = { Faction1 = 'ALLIED', Faction2 = 'GERMAN' }
        local seat =
            assert(seats[host.game.Get_Player_Faction(attacking and attacker or defender)], 'unknown player')
        assert(attacking or offer.standing, 'legacy attack only')
        host.guard = function()
            if not active or not current() then
                return false
            end
            local a, b, now = host.role()
            return a == attacker and b == defender and now == attacking
        end
        assert(Register_Global_Signal('ObjectSelected', select), 'selection unavailable')
        assert(Register_Global_Signal('ObjectUnselected', release), 'release unavailable')
        local hide
        host.notice, hide = notices(env.depthData.sites, offer.target.instance, attacking)
        local ok, result = pcall(deploy, host, offer, env, seat)
        if not ok then
            -- No driver will reach close; FirstField still owns the survey.
            active = false
            pcall(hide)
            error(result)
        end
        driver = result
        return {
            tick = function()
                if host.entry then
                    host.entry.ready = true
                end
                driver.tick()
            end,
            close = function()
                active = false
                local last = driver
                driver = nil
                last.close()
                hide()
            end,
        }
    end, require('MapScripts.V2_MarchRules'), returning, V2Engine.Get_Native_Recreate_Suppressed)
end
local ok, why = pcall(install)
if not ok then
    local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'missing binding'
    pcall(print, 'DF orders unavailable: ' .. reason:sub(1, 64))
else
    return why
end
