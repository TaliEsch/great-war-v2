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
local function ports(host, remove_work)
    local game = host.game
    game.Get_Object_By_ID = PGGame.Get_Object_By_ID
    game.Get_Object_Classification = PGGame.Get_Object_Classification
    game.Get_Player_Currency = PGGame.Get_Player_Currency
    game.Get_Player_Supply = PGGame.Get_Player_Supply
    game.Collect_Objects_In_Range_Of_Point = PGGame.Collect_Objects_In_Range_Of_Point
    host.link.suppressed = V2Engine.Get_Native_Recreate_Suppressed
    host.preview = V2Engine.Check_Structure_Placement
    host.sell = remove_work
    host.wound = V2Engine.Set_Object_Health
    host.place = PGServer.Request_Create_Structure
    host.human = Is_Player_Human
    host.show = Misc.StartTacticalStrategicGameEvent
    host.debit = debit
end
local function deploy(host, offer, env, seat, remove_work, protect_work)
    ports(host, remove_work)
    local entry = host.entry
    local place = host.place
    host.place = function(...)
        -- A missing handle cannot prove that nothing was built.
        host.started = true
        if entry then
            entry.started = true
        end
        local ok_p, ref, why = pcall(place, ...)
        if type(protect_work) == 'function' then
            pcall(protect_work, ok_p and ref or nil)
        end
        if not ok_p then
            error(ref)
        end
        return ref, why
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
local approachArmies = { Faction1_Strategic = 'ALLIED', Faction2_Strategic = 'GERMAN' }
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
        local army = route and approachArmies[route.attacker]
        return army ~= nil and side == army and name == nil and site and site.parent and site.instance == leaf
    end
    return region == 32 and side == 'ALLIED' and name == leaf
end
local HG_MARKERS = {
    V2_HeldGround_NoBuild_Zone = true,
    V2_HeldGround_SpawnNotice = true,
}
local function spawn_hg_marker(player, kind, x, y)
    assert(HG_MARKERS[kind] == true, 'disallowed marker')
    if type(PGServer.Create_Object) ~= 'function' then
        return nil
    end
    return PGServer.Create_Object(player, kind, x, y, 0, false)
end
local function hg_host(link, base_game, locate, ticket, remove_work, is_restoring)
    local game = {}
    for k, v in pairs(base_game) do
        game[k] = v
    end
    game.Get_Object_By_ID = PGGame.Get_Object_By_ID
    game.Get_Capture_Point_Owning_Team = PGGame.Get_Capture_Point_Owning_Team
    game.Get_Object_Name = PGGame.Get_Object_Name
    game.Get_Terrain_Region_Bits_At_Location = PGGame.Get_Terrain_Region_Bits_At_Location
    game.Get_Terrain_Region_Name = PGGame.Get_Terrain_Region_Name
    game.Collect_Objects_By_Type = PGGame.Collect_Objects_By_Type
    game.Get_Nearest_Passable_Point = PGGame.Get_Nearest_Passable_Point
    game.Get_Trench_Occupation = PGGame.Get_Trench_Occupation
    game.Get_Trench_Max_Occupation = PGGame.Get_Trench_Max_Occupation
    local timers
    if type(Create_Timer) == 'function' and type(Start_Timer) == 'function' then
        timers = {
            start_battle_tick = function(fn)
                local t = Create_Timer()
                Start_Timer(t, true, 1.0, function()
                    -- Match V2_Handover: engine clears pending timer before firing, so
                    -- Is_Timer_Active(t) == true only on a duplicate delivered after rearm.
                    if type(Is_Timer_Active) == 'function' and Is_Timer_Active(t) == true then
                        return
                    end
                    fn()
                end)
                return t
            end,
            stop = function(t)
                if type(Stop_Timer) == 'function' then
                    Stop_Timer(t)
                end
            end,
        }
    end
    local host = {
        link = link,
        game = game,
        locate = locate,
        ticket = ticket,
        human = Is_Player_Human,
        timers = timers,
        spawn_marker = spawn_hg_marker,
        remove_work = remove_work,
        is_restoring = is_restoring,
        register_capture = function(ref, fn)
            if type(Register_Object_Signal) == 'function' then
                pcall(Register_Object_Signal, ref, 'ObjectCaptureEvent', fn)
            end
        end,
        register_state = function(ref, fn)
            if type(Register_Object_Signal) == 'function' then
                pcall(Register_Object_Signal, ref, 'ObjectStateChanged', fn)
            end
        end,
        remaining_time = function()
            local timer = type(MapData) == 'table' and MapData.MainTimer or nil
            if not timer or type(Get_Timer_Remaining_Time) ~= 'function' then
                return nil
            end
            if type(Is_Timer_Active) == 'function' and Is_Timer_Active(timer) ~= true then
                return nil
            end
            local ok, rem = pcall(Get_Timer_Remaining_Time, timer)
            return ok and type(rem) == 'number' and rem or nil
        end,
        server = {
            Set_Capture_Point_Owning_Team = PGServer.Set_Capture_Point_Owning_Team,
            Set_Object_Attribute = PGServer.Set_Object_Attribute,
            Remove_Object_State = PGServer.Remove_Object_State,
            Add_Object_State = PGServer.Add_Object_State,
            Order_Company_Garrison_Trench = PGServer.Order_Company_Garrison_Trench,
            Order_Company_With_Target_Position = PGServer.Order_Company_With_Target_Position,
            Send_AI_Function_Call = PGServer.Send_AI_Function_Call,
        },
        sides_info = function()
            local md = type(MapData) == 'table' and MapData or {}
            return {
                side_a = md.SideAInfo,
                side_b = md.SideBInfo,
                env_player = type(md.EnvironInfo) == 'table' and md.EnvironInfo.PlayerRef or nil,
                controls = { Faction1Control, Faction2Control },
            }
        end,
    }
    host.set_owner = PGServer.Set_Owner_Player
    return host
end
local function install()
    if type(bind) ~= 'function' then
        return
    end
    local stock = ServerTacticalStrategicScriptEvent_Handler
    assert(type(stock) == 'function', 'no stock answer')
    local driver, hg_driver, active, restored_ready, uncertain_place
    local remove_work = V2Engine.Remove_Structure
    local function is_restoring()
        if V2Engine.Get_Native_Recreate_Suppressed() ~= true then
            return false
        end
        if restored_ready then
            return false
        end
        if driver and type(driver.restored) == 'function' and driver.restored() == true then
            restored_ready = true
            return false
        end
        return true
    end
    local function mark_placed(ref)
        if ref then
            if hg_driver then
                hg_driver.protect_work(ref)
            end
        elseif is_restoring() then
            uncertain_place = true
            if hg_driver then
                hg_driver.disable_removal('uncertain restore placement')
            end
        end
    end
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        if driver then
            driver.answer(data)
        end
        return stock(data, ...)
    end
    local stock_complete = MainObjectiveTimerComplete
    if type(stock_complete) == 'function' then
        function MainObjectiveTimerComplete(...)
            if hg_driver and type(hg_driver.on_decision) == 'function' then
                pcall(hg_driver.on_decision, 'timer_complete')
            end
            return stock_complete(...)
        end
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
    local function on_company()
        if hg_driver then
            pcall(hg_driver.on_company)
        end
    end
    local function on_work(data)
        if hg_driver then
            pcall(hg_driver.on_work, data)
        end
    end
    local function open_hg(env, link, base_game, locate, ticket)
        if not env.held_ground_rt then
            return nil
        end
        if hg_driver and type(hg_driver.on_close) == 'function' then
            pcall(hg_driver.on_close)
        end
        hg_driver = nil
        local opened =
            env.held_ground_rt.open(env, hg_host(link, base_game, locate, ticket, remove_work, is_restoring))
        if opened then
            hg_driver = opened
            if uncertain_place then
                opened.disable_removal('uncertain restore placement')
            end
            if opened.active() and type(Register_Global_Signal) == 'function' then
                pcall(Register_Global_Signal, 'CompanyObjectCreated', on_company)
                pcall(Register_Global_Signal, 'TrenchObjectCreated', on_work)
            end
        end
        return opened
    end
    local function bind_hg(spec)
        spec.open = open_hg
        return require('V2.V2_HeldGround').attach(spec)
    end
    return bind(function(env, host, offer)
        if offer.standing and V2Engine.Get_Native_Recreate_Suppressed() ~= true then
            restored_ready = true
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
        host.editable = function(x, y)
            return not hg_driver or hg_driver.can_edit_work(x, y)
        end
        local ok, result = pcall(deploy, host, offer, env, seat, remove_work, mark_placed)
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
    end, require('MapScripts.V2_MarchRules'), returning, V2Engine.Get_Native_Recreate_Suppressed, bind_hg)
end
local ok, why = pcall(install)
if not ok then
    local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'missing binding'
    pcall(print, 'DF orders unavailable: ' .. reason:sub(1, 64))
else
    return why
end
