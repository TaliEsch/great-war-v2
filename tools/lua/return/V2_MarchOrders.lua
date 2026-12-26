-- Tactical entry for the mapped 1916 campaigns. No choice, damage or result is scripted.
local bind = require('MapScripts.V2_FirstField')
-- Stock supplies its own campaign heading only for maps in InstanceInfo.
local function notices(data, field, attacking)
    local route = data.routes[field.region]
    local site = data.sites[route.sites[field.depth]]
    local title
    if not site.stock then
        assert(site.instance == field.instance, 'changed field')
        title = (attacking and 'Attacking ' or 'Defending ') .. site.title
    end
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
local function returning(leaf, routes)
    local live, region, depth, side, _, name = V2Engine.Get_Native_Recreate_Suppressed()
    if live ~= true or depth ~= 1 then
        return false
    end
    if routes then
        -- An overridden opening has no stock-leaf receipt. Match the exact
        -- region, mapped alias and attacking army before reserving a line.
        local route = routes.routes[region]
        local site = route and routes.sites[route.sites[1]]
        local army = route and (route.attacker == 'Faction1_Strategic' and 'ALLIED' or 'GERMAN')
        return name == nil and side == army and site and site.parent and site.instance == leaf
    end
    return region == 32 and side == 'ALLIED' and name == leaf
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
        if offer.standing and offer.target.depth == 1 then
            local data = env.depthData
            local route = data.routes[offer.target.region]
            if data.sites[route.sites[1]].parent then
                assert(returning(offer.target.instance, data), 'wrong approach receipt')
            end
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
        host.notice, hide = notices(env.depthData, offer.target, attacking)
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
