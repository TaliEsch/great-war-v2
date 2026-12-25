package.path = 'mod/Data/luaversions/current/lua/?.lua;' .. package.path

local Registry = require('ModSettings.Registry')
local Server = require('ModSettings.Server')
local UI = require('UI.V2_ModSettingsUI')

local function check(cond, msg)
    if not cond then
        error(msg or 'assertion failed', 2)
    end
end

local function make_widget(name, parent, bounds)
    local w = {
        name = name,
        parent = parent,
        bounds = bounds or { x = 0, y = 0, width = 0.1, height = 0.05 },
        hidden = false,
        tint = { 1, 1, 1, 1 },
        text = nil,
        tooltip = nil,
        check_state = 0,
        slider_value = 0,
        combo_items = {},
        combo_selected = 0,
        children = {},
        mouse_collision = false,
        event_source = false,
        automated = true,
    }
    function w:Get_Parent()
        return self.parent
    end
    function w:Get_Bounds()
        return {
            x = self.bounds.x,
            y = self.bounds.y,
            width = self.bounds.width,
            height = self.bounds.height,
        }
    end
    function w:Set_Bounds(x, y, width, height)
        self.bounds = { x = x, y = y, width = width, height = height }
    end
    function w:Translate(dx, dy)
        self.bounds.x = self.bounds.x + dx
        self.bounds.y = self.bounds.y + dy
    end
    function w:Set_Hidden(h)
        self.hidden = h
    end
    function w:Set_Tint(r, g, b, a)
        self.tint = { r, g, b, a }
    end
    function w:Set_Text(t)
        self.text = t
    end
    function w:Set_Formatted_Text(fmt, val)
        self.text = fmt .. ':' .. tostring(val)
    end
    function w:Set_Tooltip_Text_ID(t)
        self.tooltip = t
    end
    function w:Set_Tooltip_Preformatted_Text(t)
        self.tooltip = t
    end
    function w:Enable_Mouse_Collision(v)
        self.mouse_collision = v
    end
    function w:Set_Is_Event_Source(v)
        self.event_source = v
    end
    function w:Set_Is_Automated(v)
        self.automated = v
    end
    function w:Set_Check_State(v)
        self.check_state = v
    end
    function w:Get_Check_State()
        return self.check_state
    end
    function w:Set_Value(_, _, _, val)
        self.slider_value = val
    end
    function w:Get_Value()
        return self.slider_value
    end
    function w:Clear()
        self.combo_items = {}
    end
    function w:Add_Item(label)
        local idx = #self.combo_items
        self.combo_items[idx + 1] = label
        return idx
    end
    function w:Set_Selected_Index(idx)
        self.combo_selected = idx
    end
    function w:Get_Selected_Index()
        return self.combo_selected
    end
    function w.Refresh() end
    function w:Remove_All_Children()
        self.children = {}
    end
    function w:Clone(new_parent, new_name)
        local c = make_widget(new_name, new_parent, self:Get_Bounds())
        new_parent.children[new_name] = c
        return c
    end
    return w
end

local function make_mock_options_scene()
    local root = make_widget('UI_GameOptionsConsolidated', nil, { x = 0, y = 0, width = 1, height = 1 })
    local comps = {}
    local function add(name, parent, bounds)
        local w = make_widget(name, parent or root, bounds)
        comps[name] = w
        if parent then
            parent.children[name] = w
        end
        return w
    end

    local main = add('Main_Group', root, { x = 0.05, y = 0.05, width = 0.9, height = 0.9 })
    add('BG_1', main, { x = 0.05, y = 0.05, width = 0.9, height = 0.9 })
    local menu = add('Main_Menu_Group', main)
    local titles = add('CategoryTitles_Group', main)
    local on_grp = add('CategoryOnFrames_Group', main)
    local off_grp = add('CategoryOffFrames_Group', main)

    local specs = {
        {
            'Game_Settings_Button',
            'GameplayTitle_Text',
            'GameplayOff_Frame',
            'GameplayOnFrames_Group',
            'GameplayAnimFrames_Group',
            'General_Group',
            0.06,
        },
        {
            'Video_Settings_Button',
            'VideoTitle_Text',
            'VideoOff_Frame',
            'VideoOnFrames_Group',
            'VideoAnimFrames_Group',
            'Video_Group',
            0.20,
        },
        {
            'Audio_Settings_Button',
            'AudioTitle_Text',
            'AudioOff_Frame',
            'AudioOnFrames_Group',
            'AudioAnimFrames_Group',
            'Audio_Group',
            0.34,
        },
        {
            'Key_Bindings_Button',
            'BindingsTitle_Text',
            'BindingsOff_Frame',
            'BindingsOnFrames_Group',
            'BindingsAnimFrames_Group',
            'Key_Bindings_Group',
            0.48,
        },
        {
            'Credits_Button',
            'CreditsTitle_Text',
            'CreditsOff_Frame',
            'CreditsOnFrames_Group',
            'CreditsAnimFrames_Group',
            nil,
            0.62,
        },
    }
    for i = 1, #specs do
        local s = specs[i]
        local b = { x = s[7], y = 0.08, width = 0.13, height = 0.05 }
        add(s[1], menu, b)
        add(s[2], titles, b)
        add(s[3], off_grp, b)
        add(s[4], on_grp, b)
        add(s[5], off_grp, b)
        if s[6] then
            add(s[6], main, { x = 0.08, y = 0.16, width = 0.84, height = 0.7 })
        end
    end

    local gen = comps.General_Group
    local row1 = add('ConstrainCursorGroup', gen, { x = 0.02, y = 0.02, width = 0.8, height = 0.05 })
    add('ConstrainCursorBG_Quad', row1, { x = 0, y = 0, width = 0.8, height = 0.05 })
    add('ConstrainCursorText', row1, { x = 0.02, y = 0.01, width = 0.5, height = 0.03 })
    add('ConstrainCursorButton', row1, { x = 0.7, y = 0.01, width = 0.04, height = 0.03 })

    local row2 = add('ProfanityFilterGroup', gen, { x = 0.02, y = 0.08, width = 0.8, height = 0.05 })
    add('ProfanityFilterBG_Quad', row2, { x = 0, y = 0, width = 0.8, height = 0.05 })

    local srow = add('ScrollSpeedGroup', gen, { x = 0.02, y = 0.14, width = 0.8, height = 0.05 })
    add('ScrollSpeedText', srow, { x = 0.02, y = 0.01, width = 0.4, height = 0.03 })
    add('ScrollSpeedSlider', srow, { x = 0.45, y = 0.01, width = 0.25, height = 0.03 })
    add('ScrollSpeedValue_Text', srow, { x = 0.72, y = 0.01, width = 0.06, height = 0.03 })

    local vid = comps.Video_Group
    add('BasicVideo_Text', vid, { x = 0.02, y = 0.02, width = 0.4, height = 0.04 })
    local arow = add('AdapterSelectGroup', vid, { x = 0.02, y = 0.08, width = 0.8, height = 0.05 })
    add('AdapterSelectText', arow, { x = 0.02, y = 0.01, width = 0.4, height = 0.03 })
    add('AdapterSelect_ComboBox', arow, { x = 0.45, y = 0.01, width = 0.3, height = 0.03 })

    add('Okay_Button', main)
    add('Cancel_Button', main)

    local scene = { comps = comps }
    function scene:Get_Local_Component(name)
        return self.comps[name]
    end
    return scene
end

local function run_registry_tests()
    local reg = Registry.new()

    local ok_b, id_b = Registry.register(reg, {
        mod_id = 'probe_b',
        title = 'Probe B Mod',
        version = '1.0',
        order = 200,
        settings = {
            {
                key = 'flag',
                label = 'Enable Flag',
                tooltip = 'Toggles server probe flag',
                type = 'bool',
                default = false,
                scope = 'session',
            },
            {
                key = 'mode',
                label = 'Mode',
                type = 'enum',
                default = 'normal',
                choices = {
                    { id = 'quiet', label = 'Quiet' },
                    { id = 'normal', label = 'Normal' },
                    { id = 'strict', label = 'Strict' },
                },
            },
        },
    })
    check(ok_b and id_b == 'probe_b', 'probe_b register')

    local ok_a, id_a = Registry.register(reg, {
        mod_id = 'probe_a',
        title = 'Probe A Mod',
        version = '0.9',
        order = 100,
        settings = {
            {
                key = 'timer',
                label = 'Relief Timer (s)',
                type = 'int',
                default = 90,
                min = 30,
                max = 300,
                step = 15,
            },
            {
                key = 'scale',
                label = 'Scale Factor',
                type = 'float',
                default = 1.0,
                min = 0.5,
                max = 2.0,
                step = 0.25,
            },
        },
    })
    check(ok_a and id_a == 'probe_a', 'probe_a register')
    check(
        Registry.register(reg, { mod_id = 'alpha_mod', title = 'Alpha', order = 100, settings = {} }),
        'alpha'
    )

    local list = Registry.list(reg)
    check(
        #list == 3
            and list[1].mod_id == 'alpha_mod'
            and list[2].mod_id == 'probe_a'
            and list[3].mod_id == 'probe_b',
        'deterministic order'
    )

    local calls = {}
    check(
        Registry.on_change(reg, 'probe_a', 'timer', function(m, k, nv, ov)
            calls[#calls + 1] = string.format('%s:%s:%s->%s', m, k, tostring(ov), tostring(nv))
        end),
        'on_change'
    )

    local val, changed, clamped = Registry.set(reg, 'probe_a', 'timer', 999)
    check(val == 300 and changed and clamped, 'clamp high')
    check(#calls == 1 and calls[1] == 'probe_a:timer:90->300', 'listener fired')

    local low, low_ch, low_cl = Registry.set(reg, 'probe_a', 'timer', -10)
    check(low == 30 and low_ch and low_cl, 'clamp low')

    local ev, ev_ch, ev_cl = Registry.set(reg, 'probe_b', 'mode', 'bogus')
    check(ev == 'normal' and not ev_ch and ev_cl, 'enum fallback')
    check(Registry.set(reg, 'probe_b', 'mode', 'strict') == 'strict', 'enum set')
    check(
        Registry.reset_mod(reg, 'probe_b') == 1 and Registry.get(reg, 'probe_b', 'mode') == 'normal',
        'reset mod'
    )
end

local function run_codec_and_pending_tests()
    local reg = Registry.new()
    local pending = {
        {
            mod_id = 'queued_mod',
            title = 'Queued',
            order = 50,
            settings = { { key = 'en', label = 'En', type = 'bool', default = true } },
        },
        { mod_id = 'BAD ID!', title = 'Bad', settings = {} },
    }
    check(Registry.drain_pending(reg, pending) == 1 and #pending == 0, 'drain pending')
    check(Registry.list(reg)[1].mod_id == 'queued_mod', 'queued first')

    local enc, err = Registry.encode_spec({
        mod_id = 'probe_b',
        title = 'Probe B | Special = 100%, New\nLine',
        version = '1.2',
        order = 200,
        settings = {
            { key = 'flag', label = 'Flag | Test', tooltip = 'Tip=1,2', type = 'bool', default = false },
            {
                key = 'mode',
                label = 'Mode',
                type = 'enum',
                default = 'strict',
                choices = {
                    { id = 'normal', label = 'Normal, Default' },
                    { id = 'strict', label = 'Strict | High' },
                },
            },
        },
    })
    check(enc and not err, 'encode spec')
    local dec = Registry.decode_spec(enc)
    check(
        dec and dec.mod_id == 'probe_b' and dec.settings[2].choices[2].label == 'Strict | High',
        'decode spec'
    )
    check(Registry.decode_spec('garbage') == nil, 'reject garbage spec')
    check(Registry.decode_set('SET1|BAD ID|k|boolean|true') == nil, 'reject bad set')
end

local function run_ui_and_rpc_tests()
    local env = getfenv(0)
    local signals = {}
    local sfx_played = {}
    local net_handlers = {}
    ---@type { Name: string, CaptionText: string, Handler: fun(name: string, idx: integer) }?
    local last_dialog = nil

    env.Register_GUI_Event_Signal = function(ev, target, fn)
        local entry = { event = ev, target = target, fn = fn, active = true }
        signals[#signals + 1] = entry
        return entry
    end
    env.Unregister_GUI_Event_Signal = function(entry)
        entry.active = false
    end
    env.Client_Start_SFX_Event_2D = function(name)
        sfx_played[#sfx_played + 1] = name
    end
    env.GUI_Construct_Dialog_Params = function(name, text, handler)
        return { Name = name, CaptionText = text, Handler = handler }
    end
    env.GUI_Display_Dialog_Box = function(params)
        last_dialog = params
    end
    env.PGGame = {
        Register_Network_Message_Handler = function(fn)
            net_handlers[#net_handlers + 1] = fn
        end,
        Client_Send_Network_Message = function(_, msg, param)
            for i = 1, #net_handlers do
                net_handlers[i](msg, param)
            end
        end,
        Server_Send_Network_Message = function(msg, param)
            for i = 1, #net_handlers do
                net_handlers[i](msg, param)
            end
        end,
    }

    local function fire(ev, target, data)
        for i = 1, #signals do
            local s = signals[i]
            if s.active and s.event == ev and s.target == target then
                s.fn(ev, target, nil, s, data)
            end
        end
    end

    UI._reset_for_test()
    Server._reset_for_test()
    env.ModSettings = nil
    env.ModSettingsPending = nil

    check(dofile('tools/lua/V2_TESTModSettingsProbeA.lua') ~= nil, 'load probe_a')
    UI.init_client()
    check(env.ModSettings.Get('probe_a', 'timer') == 90, 'probe_a default')
    check(env.ModSettings.Set('probe_a', 'timer', 999) == 300, 'probe_a clamp')
    check(env.ModSettings.Set('probe_a', 'timer', 90) == 90, 'probe_a restore')

    check(
        Server.register({
            mod_id = 'probe_b',
            title = 'Probe B Server',
            version = '0.1',
            order = 200,
            settings = {
                { key = 'flag', label = 'Server Probe Flag', type = 'bool', default = false },
            },
        }),
        'server register probe_b'
    )
    check(env.ModSettings.Get('probe_b', 'flag') == false, 'probe_b synced to client')

    local scene = make_mock_options_scene()
    check(UI.attach(scene), 'attach options tab')
    local mods_btn = scene.comps.Main_Menu_Group.children.Mods_Settings_Button
    local mods_title = scene.comps.CategoryTitles_Group.children.ModsTitle_Text
    local mods_group = scene.comps.Main_Group.children.V2_Mods_Group
    check(mods_btn and mods_title and mods_group, 'cloned mods widgets')
    check(mods_title.text == 'TEXT_V2_MODS_TAB', 'tab title')
    check(mods_btn.bounds.x > scene.comps.Credits_Button.bounds.x, 'tab positioned right of credits')
    check(mods_group.hidden == true, 'mods group starts hidden')

    fire('Button_Clicked', mods_btn)
    check(mods_group.hidden == false, 'mods group visible')
    check(scene.comps.General_Group.hidden == true, 'general group hidden')
    check(sfx_played[#sfx_played] == 'SFX_GUI_Pane_Tab_Button_Clicked', 'tab sound played')

    local row_timer = mods_group.children.V2ModRow_2
    local row_mode = mods_group.children.V2ModRow_3
    local row_flag = mods_group.children.V2ModRow_5
    check(row_timer and row_mode and row_flag, 'setting rows created')

    local flag_btn = row_flag.children.V2ModBool_5
    check(flag_btn.check_state == 0, 'flag starts unchecked')
    fire('Button_Clicked', flag_btn)
    check(flag_btn.check_state == 1, 'flag checked')
    check(env.ModSettings.Get('probe_b', 'flag') == true, 'client updated flag')
    check(Server.get('probe_b', 'flag') == true, 'server received flag')

    local sld = row_timer.children.V2ModSld_2
    sld.slider_value = 999
    fire('Slider_Bar_Value_Changed', sld)
    check(env.ModSettings.Get('probe_a', 'timer') == 300, 'slider clamped')
    check(row_timer.children.V2ModVal_2.text == 'TEXT_V2_MODS_RAW:300', 'slider value text')

    local cmb = row_mode.children.V2ModCmb_3
    cmb.combo_selected = 2
    fire('Combo_Box_Selection_Changed', cmb)
    check(env.ModSettings.Get('probe_a', 'mode') == 'strict', 'combo updated')

    fire('Button_Clicked', scene.comps.Game_Settings_Button)
    check(mods_group.hidden == true, 'mods group hidden on stock tab')
    check(scene.comps.General_Group.hidden == false, 'general group restored')
    check(scene.comps.GameplayOnFrames_Group.hidden == false, 'gameplay tab highlight restored')

    local confirmed = false
    check(
        UI.prompt_restart(function()
            confirmed = true
        end),
        'restart prompt opened'
    )
    check(last_dialog and last_dialog.CaptionText == 'TEXT_V2_MODS_RESTART_PROMPT', 'restart prompt text')
    if last_dialog then
        last_dialog.Handler(last_dialog.Name, 1)
    end
    check(confirmed == true, 'restart confirmed')

    fire('Game_Command', scene, { GameCommand = 'COMMAND_DISMISS_DIALOG' })
    for i = 1, #signals do
        check(not signals[i].active, 'signal leaked after dismiss')
    end
end

run_registry_tests()
run_codec_and_pending_tests()
run_ui_and_rpc_tests()
print('test_mod_settings: OK')
