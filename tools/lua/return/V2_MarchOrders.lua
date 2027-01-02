-- Tactical entry for the mapped 1916 campaigns. No choice, damage or result is scripted.
local bind = require('MapScripts.V2_FirstField')
-- Stock supplies its own campaign heading only for maps in InstanceInfo.
local function custom_site(data, field)
    local route = type(data) == 'table' and data.routes and data.routes[field.region] or nil
    local site = route and data.sites and data.sites[route.sites[field.depth]] or nil
    if not site or site.stock then
        return nil
    end
    local dated = site.parent and (site.early == field.instance or site.late == field.instance)
    assert(site.instance == field.instance or dated, 'changed field')
    return site
end
local function field_title(data, field, attacking)
    local site = custom_site(data, field)
    if not site then
        return nil
    end
    -- The raw client widget takes char*, not a documented UTF-8 string.
    -- Send ASCII keys for accented names. Both roles use the game's UTF-16 table.
    if site.title:find('[\128-\255]') then
        local role = attacking and 'ATTACK' or 'DEFEND'
        return 'TEXT_V2_FIELD_' .. role .. '_' .. field.region .. '_' .. field.depth
    end
    return (attacking and 'Attacking ' or 'Defending ') .. site.title
end
local function write_title(row, text)
    Misc.ListBoxText_Set_Text('designerTextListBox', row, text, text:find('^TEXT_V2_FIELD_') ~= nil)
end
local function first_line(held, title, full)
    -- Only the first two rows painted in P241b. Put the rule first so even
    -- a narrow viewport leaves the deployment limit intact. Keep the goal.
    local row = 'designerTextListBoxrow1'
    write_title(row, held or title)
    if held and title then
        -- A rejected combined caption must leave the rule in place. A key
        -- cannot be concatenated with raw text; translate the complete line.
        local both = title:find('^TEXT_V2_FIELD_') and title .. (full and '_FULL' or '_HELD')
            or held .. ' | ' .. title
        pcall(write_title, row, both)
    end
end
local function make_hud()
    local state = { title = nil, march = nil, held = nil, shown = false }
    local function render()
        if not state.native and state.march == nil and state.held == nil then
            if state.shown then
                Misc.ListBoxText_Set_Hidden('designerTextGroup', true)
                state.shown = false
            end
            return
        end
        local row = Phase01_ObjectiveObjects.Bonus_02.Obj
        assert(row == 'designerTextListBoxrow2', 'HUD')
        local row1 = state.held or state.native or state.title
        if type(row1) == 'string' then
            -- Stock campaign rewrites row 2 on capture events; keep the held limit on row 1.
            first_line(state.held, state.native or state.title, state.full)
        end
        if state.march ~= nil then
            assert(type(state.march) == 'string', 'HUD')
            Misc.ListBoxText_Set_Text('designerTextListBox', row, state.march, false)
        else
            assert(type(row1) == 'string', 'HUD')
        end
        Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
        state.shown = true
    end
    return {
        -- An ordinary deployment has a stock goal but no March orders. Never
        -- replace that goal or displace a held-flag limit with the field name.
        native = function(title)
            if not title then
                return
            end
            if state.held then
                -- The earlier survey may not have had a human faction yet.
                -- The held driver still owns cleanup; do not install a second.
                state.title = title
                render()
                return
            end
            -- Stock creates the heading immediately before the goal. As for a
            -- held flag, render checks for the second row before writing either.
            state.native = title
            local ok, why = pcall(render)
            if not ok then
                state.native = nil
                error(why)
            end
            return {
                tick = function() end,
                close = function()
                    state.native = nil
                    render()
                end,
            }
        end,
        bind_march = function(title)
            state.title = title
            return function(text)
                local row = Phase01_ObjectiveObjects.Bonus_02.Obj
                assert(row == 'designerTextListBoxrow2' and #text <= 38, 'HUD')
                state.march = text
                render()
                return true
            end, function()
                local had_march = state.march ~= nil
                state.march = nil
                if had_march and state.held ~= nil then
                    local row = Phase01_ObjectiveObjects.Bonus_02.Obj
                    assert(row == 'designerTextListBoxrow2', 'HUD')
                    Misc.ListBoxText_Set_Text('designerTextListBox', row, '', false)
                end
                render()
            end
        end,
        show_held = function(text, title, full)
            if type(text) ~= 'string' or #text == 0 or #text > 38 then
                return false
            end
            local prev_title, prev_held, prev_full = state.title, state.held, state.full
            if state.title == nil and type(title) == 'string' and #title > 0 then
                state.title = title
            end
            state.held, state.full = text, full
            local ok, err = pcall(render)
            if not ok then
                state.title, state.held, state.full = prev_title, prev_held, prev_full
                error(err)
            end
            return true
        end,
        hide_held = function(force)
            if state.held == nil and force ~= true then
                return
            end
            state.held, state.full = nil, nil
            -- Only a setup reload invalidates the survey. A flag can flip
            -- before a bound March driver receives its first selection.
            if force == true and state.march == nil then
                state.title = nil
            end
            if force == true and not state.native and state.march == nil then
                Misc.ListBoxText_Set_Hidden('designerTextGroup', true)
                state.shown = false
                return
            end
            render()
        end,
    }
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
        restored = function()
            return not pending and driver ~= nil and driver.restored() == true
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
local function openingReceipt(site, leaf, name)
    if site.early then
        -- Survey matches the actual date, region and players before the first write.
        local same = leaf == site.early or leaf == site.instance or leaf == site.late
        return same and (name == nil or site.stock and name == leaf)
    end
    return false
end
local function approachArmy(route, fixed, attacker, rules)
    if not route then
        return nil
    end
    if fixed == true then
        return (attacker == route.attacker or attacker == route.defender) and rules.army(attacker)
    end
    return rules.army(route.attacker)
end
local function returning(leaf, routes, attacker, rules)
    local live, region, depth, side, _, name = V2Engine.Get_Native_Recreate_Suppressed()
    if live ~= true or depth ~= 1 then
        return false
    end
    if routes then
        -- An overridden opening has no stock-leaf receipt. Match the exact
        -- region, mapped alias and attacking army before reserving a line.
        local route = routes.routes[region]
        local site = route and routes.sites[route.sites[1]]
        local army = approachArmy(route, routes.fixedBanks, attacker, rules)
        if not army or side ~= army or not site then
            return false
        end
        return openingReceipt(site, leaf, name)
    end
    return region == 32 and side == 'ALLIED' and name == leaf
end
local function human_player()
    local md = type(MapData) == 'table' and MapData or nil
    if not md then
        return nil
    end
    local sides = { md.SideAInfo, md.SideBInfo }
    local found = nil
    for i = 1, 2 do
        local side = sides[i]
        local ref = type(side) == 'table' and side.PlayerRef or nil
        if ref then
            local ok, is_human = pcall(Is_Player_Human, ref)
            if ok and is_human == true then
                if found ~= nil then
                    return nil
                end
                found = ref
            end
        end
    end
    return found
end
local function held_title(env, base_game, locate)
    local ok_f, field = pcall(locate)
    if not ok_f or type(field) ~= 'table' then
        return nil
    end
    local holder = field.holder or field.defender
    if holder ~= 'Faction1_Strategic' and holder ~= 'Faction2_Strategic' then
        return nil
    end
    local human = human_player()
    if not human or type(base_game.Get_Player_Faction) ~= 'function' then
        return nil
    end
    local ok_fac, fac = pcall(base_game.Get_Player_Faction, human)
    if not ok_fac or (fac ~= 'Faction1' and fac ~= 'Faction2') then
        return nil
    end
    local ok_t, title = pcall(field_title, env.depthData, field, holder ~= fac .. '_Strategic')
    return ok_t and title or nil
end
local function hg_host(link, base_game, locate, ticket, ops)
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
    game.Is_Object_State_String_Valid = PGGame.Is_Object_State_String_Valid
    local timers = ops.timers
    local host = {
        link = link,
        game = game,
        locate = locate,
        ticket = ticket,
        human = Is_Player_Human,
        timers = timers,
        show_notice = ops.show_notice,
        hide_notice = ops.hide_notice,
        remove_work = ops.remove_work,
        is_restoring = ops.is_restoring,
        save_setup_state = ops.save_setup_state,
        read_setup_state = ops.read_setup_state,
        is_campaign = ops.is_campaign,
        is_pre_battle = ops.is_pre_battle,
        live_region = ops.live_region,
        live_instance = ops.live_instance,
        live_age = ops.live_age,
        live_previous = ops.live_previous,
        clear_work_veto = V2Engine.Clear_Work_Veto_Circles,
        add_work_veto = V2Engine.Add_Work_Veto_Circle,
        register_capture = ops.register_capture,
        register_state = ops.register_state,
        unregister_signal = ops.unregister_signal,
        remaining_time = function()
            local timer = type(MapData) == 'table' and MapData.MainTimer or nil
            if not timer or type(Get_Timer_Remaining_Time) ~= 'function' then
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
    local driver, hg_driver, hg_spec, reload_cache_armed, hg_globals_armed
    local hg_battle_timer, hg_battle_tick_fn
    local active, restored_ready, uncertain_place
    local hud = make_hud()
    local remove_work = V2Engine.Remove_Structure
    local function save_setup_state(val)
        V2_HeldGround_SetupState = val
    end
    local function read_setup_state()
        return V2_HeldGround_SetupState
    end
    local function is_pre_battle()
        return type(MapData) == 'table' and MapData.MainTimer == nil
    end
    local function is_restoring()
        if V2Engine.Get_Native_Recreate_Suppressed() == false then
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
    -- Registered at script load so SaveLoad can serialize selection and timer callbacks.
    function V2_March_OnSelect(data)
        if driver then
            driver.selection(data, true)
        end
    end
    function V2_March_OnUnselect(data)
        if driver then
            driver.selection(data, false)
        end
    end
    function V2_HeldGround_OnBattleTick(_, handle)
        if
            not hg_battle_tick_fn
            or (handle ~= nil and hg_battle_timer ~= nil and handle ~= hg_battle_timer)
        then
            if handle ~= nil and type(Stop_Timer) == 'function' then
                pcall(Stop_Timer, handle)
            end
            return
        end
        local t = handle or hg_battle_timer
        -- Match V2_Handover: engine clears pending timer before firing, so
        -- Is_Timer_Active(t) == true only on a duplicate delivered after rearm.
        if t ~= nil and type(Is_Timer_Active) == 'function' and Is_Timer_Active(t) == true then
            return
        end
        hg_battle_tick_fn()
    end
    function V2_HeldGround_OnCompany()
        if hg_driver and type(hg_driver.on_company) == 'function' then
            pcall(hg_driver.on_company)
        end
    end
    function V2_HeldGround_OnWork(data)
        if hg_driver and type(hg_driver.on_work) == 'function' then
            pcall(hg_driver.on_work, data)
        end
    end
    function V2_HeldGround_OnCapture(ev)
        if hg_driver and type(hg_driver.on_capture) == 'function' then
            pcall(hg_driver.on_capture, ev)
        end
    end
    function V2_HeldGround_OnState(ev)
        if hg_driver and type(hg_driver.on_state) == 'function' then
            pcall(hg_driver.on_state, ev)
        end
    end
    local function register_obj_signal(ref, kind, fn)
        if type(Register_Object_Signal) == 'function' then
            local ok, handle = pcall(Register_Object_Signal, ref, kind, fn)
            if ok then
                return handle
            end
        end
        return nil
    end
    local function register_capture(ref)
        return register_obj_signal(ref, 'ObjectCaptureEvent', V2_HeldGround_OnCapture)
    end
    local function register_state(ref)
        return register_obj_signal(ref, 'ObjectStateChanged', V2_HeldGround_OnState)
    end
    local function unregister_signal(handle)
        if handle ~= nil and type(Unregister_Object_Signal) == 'function' then
            pcall(Unregister_Object_Signal, handle)
        end
    end
    local timers
    if type(Create_Timer) == 'function' and type(Start_Timer) == 'function' then
        timers = {
            start_battle_tick = function(fn)
                if hg_battle_timer ~= nil and type(Stop_Timer) == 'function' then
                    pcall(Stop_Timer, hg_battle_timer)
                end
                local t = Create_Timer()
                hg_battle_timer = t
                hg_battle_tick_fn = fn
                Start_Timer(t, true, 1.0, V2_HeldGround_OnBattleTick)
                return t
            end,
            stop = function(t)
                if t == hg_battle_timer then
                    hg_battle_timer = nil
                    hg_battle_tick_fn = nil
                end
                if type(Stop_Timer) == 'function' then
                    Stop_Timer(t)
                end
            end,
        }
    end
    local function hg_ops(title)
        return {
            timers = timers,
            remove_work = remove_work,
            is_restoring = is_restoring,
            save_setup_state = save_setup_state,
            read_setup_state = read_setup_state,
            is_campaign = Get_Is_Campaign,
            is_pre_battle = is_pre_battle,
            live_region = PGServer.Get_Current_Defender_Strategic_Region,
            live_instance = Get_Instance_Name,
            live_age = PGServer.Get_Current_Front_Age,
            live_previous = PGServer.Get_Current_Front_Battle_Count,
            register_capture = register_capture,
            register_state = register_state,
            unregister_signal = unregister_signal,
            show_notice = function(text, full)
                return hud.show_held(text, title, full)
            end,
            hide_notice = hud.hide_held,
        }
    end
    local function open_hg(env, link, base_game, locate, ticket)
        if
            not env.held_ground_rt
            or (type(PG) == 'table' and PG.IsLoad == true)
            or (hg_driver and hg_driver.is_reload and hg_driver.is_reload())
        then
            return nil
        end
        if hg_driver and type(hg_driver.on_close) == 'function' then
            pcall(hg_driver.on_close)
        end
        hg_driver = nil
        local title = held_title(env, base_game, locate)
        local opened = env.held_ground_rt.open(env, hg_host(link, base_game, locate, ticket, hg_ops(title)))
        if opened then
            hg_driver = opened
            if uncertain_place then
                opened.disable_removal('uncertain restore placement')
            end
            if opened.active() and not hg_globals_armed and type(Register_Global_Signal) == 'function' then
                hg_globals_armed = true
                pcall(Register_Global_Signal, 'CompanyObjectCreated', V2_HeldGround_OnCompany)
                pcall(Register_Global_Signal, 'TrenchObjectCreated', V2_HeldGround_OnWork)
            end
        end
        return opened
    end
    local function reload_hg()
        if not hg_spec then
            return nil
        end
        if hg_driver and type(hg_driver.on_close) == 'function' then
            pcall(hg_driver.on_close, true)
        end
        hg_driver = nil
        local link, base_game = hg_spec.bridge()
        local env = hg_spec.env(link)
        if not env or not env.held_ground_rt then
            return nil
        end
        local reloaded = env.held_ground_rt.on_setup_load(env, hg_host(link, base_game, nil, nil, hg_ops(nil)))
        if reloaded then
            hg_driver = reloaded
            if not reload_cache_armed and type(hg_spec.register_cache) == 'function' then
                reload_cache_armed = true
                pcall(hg_spec.register_cache, function()
                    if hg_driver and hg_driver.is_reload and hg_driver.is_reload() then
                        pcall(hg_driver.on_close, false)
                    end
                end)
            end
        end
        return reloaded
    end
    local stock_load = Main_Load
    function Main_Load(...)
        if type(stock_load) == 'function' then
            stock_load(...)
        end
        if type(PG) == 'table' and PG.IsLoad == true then
            pcall(reload_hg)
        end
    end
    local stock_phase = GamePhaseStarted_Handler
    if type(stock_phase) == 'function' then
        function GamePhaseStarted_Handler(data, ...)
            local name = type(data) == 'table' and data.PhaseName
            if name and hg_driver and hg_driver.is_reload and hg_driver.is_reload() then
                pcall(hg_driver.on_phase, name)
            end
            return stock_phase(data, ...)
        end
    end
    local stock_pause_tick = CTrenchPauseTimer
    if type(stock_pause_tick) == 'function' then
        function CTrenchPauseTimer(...)
            if
                is_pre_battle()
                and hg_driver
                and hg_driver.is_reload
                and hg_driver.is_reload()
                and type(hg_driver.on_prebattle_tick) == 'function'
            then
                pcall(hg_driver.on_prebattle_tick, 1)
            end
            return stock_pause_tick(...)
        end
    end
    local function bind_hg(spec)
        hg_spec = spec
        spec.open = open_hg
        return require('V2.V2_HeldGround').attach(spec)
    end
    local function native_field(env, host, target, suppressed)
        -- An unavailable receipt proves neither native fill nor completed restoration.
        restored_ready = suppressed == false
        local status = restored_ready and 'native field ' or 'unknown restoration '
        assert(env.log('DF ' .. status .. target.region .. ':' .. target.depth) == true, 'lost log')
        if restored_ready and not host.entry and host.guard() then
            local _, _, attacking = host.role()
            return hud.native(field_title(env.depthData, target, attacking))
        end
    end
    return bind(function(env, host, offer)
        if offer.standing then
            local suppressed = V2Engine.Get_Native_Recreate_Suppressed()
            if suppressed ~= true then
                return native_field(env, host, offer.target, suppressed)
            end
        end
        if offer.standing and offer.target.depth == 1 then
            local data = env.depthData
            local route = data.routes[offer.target.region]
            local site = data.sites[route.sites[1]]
            if site.early then
                local attacking = offer.target.holder and route.defender or route.attacker
                assert(returning(offer.target.instance, data, attacking, env.depth), 'wrong approach receipt')
            end
        end
        assert(not active, 'repeated deployment')
        local current = host.guard
        local attacker, defender, attacking = host.role()
        local faction = host.game.Get_Player_Faction(attacking and attacker or defender)
        local seat = assert(env.depth.army(faction .. '_Strategic'), 'unknown player')
        assert(attacking or offer.standing, 'legacy attack only')
        local title = field_title(env.depthData, offer.target, attacking)
        active = true
        host.guard = function()
            if not active or not current() then
                return false
            end
            local a, b, now = host.role()
            return a == attacker and b == defender and now == attacking
        end
        ---@type userdata?
        local sel_handle =
            assert(Register_Global_Signal('ObjectSelected', V2_March_OnSelect), 'selection unavailable')
        ---@type userdata?
        local rel_handle = Register_Global_Signal('ObjectUnselected', V2_March_OnUnselect)
        local function unbind_selection()
            if type(Unregister_Global_Signal) ~= 'function' then
                sel_handle, rel_handle = nil, nil
                return
            end
            if sel_handle ~= nil then
                pcall(Unregister_Global_Signal, sel_handle)
                sel_handle = nil
            end
            if rel_handle ~= nil then
                pcall(Unregister_Global_Signal, rel_handle)
                rel_handle = nil
            end
        end
        if not rel_handle then
            active = false
            unbind_selection()
            error('release unavailable')
        end
        local hide
        host.notice, hide = hud.bind_march(title)
        host.editable = function(x, y)
            return not hg_driver or hg_driver.can_edit_work(x, y)
        end
        local ok, result = pcall(deploy, host, offer, env, seat, remove_work, mark_placed)
        if not ok then
            -- No driver will reach close; FirstField still owns the survey.
            active = false
            unbind_selection()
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
                unbind_selection()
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
