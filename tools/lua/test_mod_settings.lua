package.path = 'mod/Data/luaversions/current/lua/?.lua;' .. package.path

local Registry = require('ModSettings.Registry')
local ModStore = require('ModSettings.ModStore')
local Server = require('ModSettings.Server')
local UI = require('UI.V2_ModSettingsUI')

local function check(cond, msg)
    if not cond then
        error(msg or 'assertion failed', 2)
    end
end

local remove_all_children_calls = 0
local set_check_state_calls = 0
local clone_count = 0
local queued_signals = nil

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
        enabled = true,
        user_id = 42,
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
    function w:Get_World_Bounds()
        if not self.parent then
            return self:Get_Bounds()
        end
        local pb = self.parent:Get_World_Bounds()
        return {
            x = pb.x + (self.bounds.x * pb.width),
            y = pb.y + (self.bounds.y * pb.height),
            width = self.bounds.width * pb.width,
            height = self.bounds.height * pb.height,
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
    function w:Enable(v)
        self.enabled = v == true
    end
    function w:Is_Enabled()
        return self.enabled
    end
    function w:Clear_User_ID()
        self.user_id = nil
    end
    function w:Set_Check_State(v)
        set_check_state_calls = set_check_state_calls + 1
        self.check_state = v
        if queued_signals then
            queued_signals[#queued_signals + 1] = { event = 'Button_Clicked', target = self }
        end
    end
    function w:Set_Checked(checked, fire_event, _)
        self.check_state = checked and 1 or 0
        if fire_event ~= false and queued_signals then
            queued_signals[#queued_signals + 1] = { event = 'Button_Clicked', target = self }
        end
    end
    function w:Get_Check_State()
        return self.check_state
    end
    function w:Set_Value(_, _, _, val, raise_event)
        self.slider_value = val
        if raise_event ~= false and queued_signals then
            queued_signals[#queued_signals + 1] = { event = 'Slider_Bar_Value_Changed', target = self }
        end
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
    function w:Set_Selected_Index(idx, raise_event)
        self.combo_selected = idx
        if raise_event ~= false and queued_signals then
            queued_signals[#queued_signals + 1] = { event = 'List_Selected_Index_Changed', target = self }
        end
    end
    function w:Get_Selected_Index()
        return self.combo_selected
    end
    function w.Refresh() end
    function w:Remove_All_Children()
        remove_all_children_calls = remove_all_children_calls + 1
        self.children = {}
    end
    function w:Clone(new_parent, new_name)
        clone_count = clone_count + 1
        local c = make_widget(new_name, new_parent, self:Get_Bounds())
        c.check_state = self.check_state
        c.enabled = self.enabled
        c.user_id = self.user_id
        new_parent.children[new_name] = c
        return c
    end
    return w
end

local function make_mock_options_scene()
    local root = make_widget('UI_GameOptionsConsolidated', nil, { x = 0, y = 0, width = 1280, height = 720 })
    local comps = {}
    local function add(name, parent, bounds)
        local w = make_widget(name, parent or root, bounds)
        comps[name] = w
        if parent then
            parent.children[name] = w
        end
        return w
    end

    local main = add('Main_Group', root, { x = 0.24, y = 0.025, width = 0.52, height = 0.95 })
    local menu = add('Main_Menu_Group', main, { x = 0, y = 0, width = 1, height = 1 })
    local titles = add('CategoryTitles_Group', main, { x = 0, y = 0, width = 1, height = 1 })
    local on_grp = add('CategoryOnFrames_Group', main, { x = 0, y = 0, width = 1, height = 1 })
    local off_grp = add('CategoryOffFrames_Group', main, { x = 0, y = 0, width = 1, height = 1 })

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
            0.285,
        },
        {
            'Audio_Settings_Button',
            'AudioTitle_Text',
            'AudioOff_Frame',
            'AudioOnFrames_Group',
            'AudioAnimFrames_Group',
            'Audio_Group',
            0.51,
        },
        {
            'Key_Bindings_Button',
            'BindingsTitle_Text',
            'BindingsOff_Frame',
            'BindingsOnFrames_Group',
            'BindingsAnimFrames_Group',
            'Key_Bindings_Group',
            0.735,
        },
    }
    for i = 1, #specs do
        local s = specs[i]
        local b = { x = s[7], y = 0.075, width = 0.205, height = 0.041 }
        add(s[1], menu, b)
        add(s[2], titles, b)
        add(s[3], off_grp, b)
        add(s[4], on_grp, b)
        add(s[5], off_grp, b)
        add(s[6], main, { x = 0.06, y = 0.14, width = 0.88, height = 0.60 })
    end

    local credits = add('Credits_Button', menu, { x = 0.735, y = 0.075, width = 0.205, height = 0.041 })
    credits.hidden = true

    local gen = comps.General_Group
    local row1 = add('ConstrainCursorGroup', gen, { x = 0, y = 0, width = 1, height = 0.068 })
    add('ConstrainCursorBG_Quad', row1, { x = 0, y = 0, width = 1, height = 1 })
    add('ConstrainCursorText', row1, { x = 0.02, y = 0.1, width = 0.48, height = 0.85 })
    local cc_btn = add('ConstrainCursorButton', row1, { x = 0.52, y = 0.1, width = 0.04, height = 0.8 })
    cc_btn.check_state = 1
    cc_btn.enabled = false

    local row2 = add('ProfanityFilterGroup', gen, { x = 0, y = 0.068, width = 1, height = 0.068 })
    add('ProfanityFilterBG_Quad', row2, { x = 0, y = 0, width = 1, height = 1 })
    local pf_btn = add('ProfanityFilterButton', row2, { x = 0.52, y = 0.1, width = 0.04, height = 0.8 })
    pf_btn.check_state = 1
    pf_btn.enabled = false

    local srow = add('ScrollSpeedGroup', gen, { x = 0, y = 0.34, width = 1, height = 0.068 })
    add('ScrollSpeedText', srow, { x = 0.02, y = 0.1, width = 0.45, height = 0.85 })
    add('ScrollSpeedSlider', srow, { x = 0.50, y = 0.15, width = 0.30, height = 0.7 })
    add('ScrollSpeedValue_Text', srow, { x = 0.82, y = 0.1, width = 0.14, height = 0.85 })

    local vid = comps.Video_Group
    local arow = add('AdapterSelectGroup', vid, { x = 0, y = 0.08, width = 1, height = 0.068 })
    add('AdapterSelectText', arow, { x = 0.02, y = 0.1, width = 0.45, height = 0.85 })
    add('AdapterSelect_ComboBox', arow, { x = 0.50, y = 0.05, width = 0.34, height = 0.9 })

    local scene = { comps = comps, valid = true }
    function scene:Get_Local_Component(name)
        return self.comps[name]
    end
    function scene:Is_Valid()
        return self.valid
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

    -- Regression: default=true boolean set to false must survive re-registration (false or nil bug).
    local bool_spec = {
        mod_id = 'bool_keep',
        title = 'Bool Keep',
        order = 150,
        settings = { { key = 'enabled', label = 'Enabled', type = 'bool', default = true } },
    }
    check(Registry.register(reg, bool_spec), 'register default-true bool')
    check(Registry.set(reg, 'bool_keep', 'enabled', false) == false, 'toggle default-true bool to false')
    check(Registry.register(reg, bool_spec), 're-register default-true bool')
    check(Registry.get(reg, 'bool_keep', 'enabled') == false, 'false preserved across re-registration')

    local list = Registry.list(reg)
    check(
        #list == 4
            and list[1].mod_id == 'alpha_mod'
            and list[2].mod_id == 'probe_a'
            and list[3].mod_id == 'bool_keep'
            and list[4].mod_id == 'probe_b',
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

local function assert_plain_serializable(val, path)
    local kind = type(val)
    check(
        kind == 'table' or kind == 'string' or kind == 'number' or kind == 'boolean',
        'ModSettingsServer plain serializable type at ' .. path .. ' (got ' .. kind .. ')'
    )
    if kind == 'table' then
        check(getmetatable(val) == nil, 'ModSettingsServer has no metatable at ' .. path)
        for k, v in pairs(val) do
            assert_plain_serializable(k, path .. '.<key>')
            assert_plain_serializable(v, path .. '.' .. tostring(k))
        end
    end
end

local function verify_bool_toggle_and_live_sync(
    env,
    flag_btn,
    keep_btn,
    srv_after_load,
    get_sends,
    set_reentrant,
    fire,
    dispatch_one
)
    check(flag_btn.check_state == 0, 'flag starts unchecked even when cloned from checked template checkbox')
    check(flag_btn.enabled == true, 'cloned bool checkbox is explicitly enabled via Enable(true)')
    check(
        flag_btn.automated == true,
        'bool checkbox keeps Set_Is_Automated(true) so mouse clicks toggle and emit Button_Set_Checked'
    )
    check(flag_btn.user_id == nil, 'cloned bool checkbox cleared stock C++ User ID')
    local sends_before_toggle = get_sends()
    set_reentrant(function()
        -- Simulate synchronous re-entry during dispatch; must be blocked by slot.in_change.
        dispatch_one('Button_Set_Checked', flag_btn)
    end)
    local traces = {}
    UI.attach_trace(function(tag)
        traces[tag] = (traces[tag] or 0) + 1
    end)
    -- Simulate real ClientG64 toggle checkbox: engine flips state to 1 and emits Button_Set_Checked.
    fire('Mouse_On', flag_btn)
    flag_btn.check_state = 1
    fire('Button_Set_Checked', flag_btn)
    -- If Button_Clicked also fires after Button_Set_Checked with check_state==1, it must be idempotent (0 extra RPCs).
    fire('Button_Clicked', flag_btn, { skip_auto_flip = true })
    check(traces.bool_btn_mouse_on == 1, 'trace captured Mouse_On on bool checkbox')
    check(
        traces.bool_btn_signal == 3,
        'trace captured Button_Set_Checked, re-entry, and idempotent Button_Clicked'
    )
    check(traces.slot_early_in_change == 1, 'trace captured re-entrant early return')
    check(traces.bool_on_change == 2, 'trace captured bool on_change entries')
    check(traces.before_net_set == 1, 'trace captured exactly one before_net_set')
    UI.attach_trace(nil)
    check(flag_btn.check_state == 1, 'flag checked')
    check(env.ModSettings.Get('probe_b', 'flag') == true, 'client updated flag')
    check(Server.get('probe_b', 'flag') == true, 'server received flag')
    check(get_sends() == sends_before_toggle + 1, 'checkbox click ON sent exactly one MODSETTINGS_SET')
    check(set_check_state_calls == 0, 'checkbox click never called Set_Check_State')

    -- Clicking again emits Button_Set_Unchecked and updates false -> sends 1 MODSETTINGS_SET.
    flag_btn.check_state = 0
    fire('Button_Set_Unchecked', flag_btn)
    check(flag_btn.check_state == 0 and env.ModSettings.Get('probe_b', 'flag') == false, 'flag toggled OFF')
    check(Server.get('probe_b', 'flag') == false, 'server received flag=false')
    check(get_sends() == sends_before_toggle + 2, 'checkbox click OFF sent exactly one MODSETTINGS_SET')
    -- Fallback Button_Clicked with engine auto-flip also works.
    fire('Button_Clicked', flag_btn)
    check(flag_btn.check_state == 1 and env.ModSettings.Get('probe_b', 'flag') == true, 'flag toggled back ON')
    check(get_sends() == sends_before_toggle + 3, 'checkbox re-check sent exactly one MODSETTINGS_SET')
    check(set_check_state_calls == 0, 'repeated checkbox toggles never called Set_Check_State')

    -- Live MODSETTINGS_SYNC_VALUE while MODS tab is open refreshes widget with zero MODSETTINGS_SET echo.
    check(keep_btn and keep_btn.check_state == 0, 'keep_on starts unchecked after sync_all')
    check(srv_after_load.set('probe_b', 'keep_on', true) == true, 'server restores keep_on=true')
    local sends_before_live_sync = get_sends()
    srv_after_load.sync_all()
    check(keep_btn.check_state == 1, 'open MODS tab checkbox refreshed by real MODSETTINGS_SYNC_VALUE')
    check(
        get_sends() == sends_before_live_sync,
        'live MODSETTINGS_SYNC_VALUE refresh echoed zero MODSETTINGS_SET messages'
    )
    check(srv_after_load.set('probe_b', 'keep_on', false) == false, 'restore keep_on=false for ResetMod test')
    srv_after_load.sync_all()
    check(keep_btn.check_state == 0, 'keep_on back to unchecked before ResetMod')
end

local function verify_rate_limit_circuit_breaker(env, set_clock, get_sends)
    set_clock(200.0)
    local sends_before_burst = get_sends()
    for i = 1, 90 do
        env.ModSettings.Set('probe_b', 'flag', (i % 2) == 1)
    end
    check(get_sends() - sends_before_burst == 64, 'rate-limit circuit breaker capped burst to 64 RPCs/sec')
    set_clock(201.0)
    local sends_next_sec = get_sends()
    env.ModSettings.Set('probe_b', 'flag', not env.ModSettings.Get('probe_b', 'flag'))
    check(get_sends() == sends_next_sec + 1, 'rate-limit circuit breaker recovered on next second')

    -- Missing clock (Get_CPU_Seconds returns nil) must bypass window clamping rather than locking out sends.
    set_clock(nil)
    local sends_no_clock = get_sends()
    for _ = 1, 70 do
        env.ModSettings.Set('probe_b', 'flag', not env.ModSettings.Get('probe_b', 'flag'))
    end
    check(get_sends() - sends_no_clock == 70, 'missing clock does not permanently lock out RPC sends')
end

local function verify_look_support(graphics, caps)
    local query = graphics.Get_Capabilities
    graphics.Get_Capabilities = function()
        error('unavailable')
    end
    check(ModStore.current_look() == nil, 'query failure cannot break Options')
    graphics.Get_Capabilities = query
    local read, set = graphics.Get_Colour_Look, graphics.Set_Colour_Look
    graphics.Set_Colour_Look = nil
    check(ModStore.current_look() == nil, 'read-only renderer cannot advertise live switching')
    graphics.Set_Colour_Look = set
    for k, invalid in pairs({
        supported = false,
        crash_stopped = true,
        dx12_active = false,
        faulted = true,
        live_look_switch = false,
        looks = { 'warm', 'warm' },
    }) do
        local orig = caps[k]
        caps[k] = invalid
        check(ModStore.current_look() == nil, 'hide incompatible renderer: ' .. k)
        caps[k] = orig
    end
    local lost = false
    graphics.Get_Colour_Look = function()
        if lost then
            error('renderer lost')
        end
        return 'experimental'
    end
    check(ModStore.current_look() == nil, 'unknown look is not a saved choice')
    lost = true
    check(ModStore.current_look() == nil, 'bridge errors do not break settings')
    graphics.Get_Colour_Look = read
end

local function verify_look_picker(scene, btn, fire, sends)
    local caps = {
        supported = true,
        crash_stopped = false,
        dx12_active = true,
        faulted = false,
        live_look_switch = true,
        looks = { 'warm', 'neutral_daylight' },
    }
    local current, writes = 'neutral_daylight', 0
    local graphics = {
        Get_Capabilities = function()
            return caps
        end,
        Get_Colour_Look = function()
            return current
        end,
        Set_Colour_Look = function(value)
            current = value
            writes = writes + 1
            return true
        end,
    }
    ModStore.set_bridge({ Graphics = graphics })
    verify_look_support(graphics, caps)
    local group = scene.comps.Main_Group.children
    fire('Button_Clicked', scene.comps.Video_Settings_Button)
    fire('Button_Clicked', btn)
    local box = group.V2ModCmb_1
    check(group.V2ModHdr_1.text == 'TEXT_V2_MODS_RAW:Graphics', 'graphics section instead of empty message')
    check(box and box.hidden == false and box.combo_selected == 0 and writes == 0, 'opens without writing')
    check(box.combo_items[1] == 'Neutral daylight' and box.combo_items[2] == 'Warm', 'two named looks')
    local before = sends()
    local function select_index(idx)
        box.combo_selected = idx
        fire('List_Selected_Index_Changed', box)
    end
    select_index(1)
    check(writes == 1 and current == 'warm' and box.combo_selected == 1, 'apply Warm once')
    select_index(1)
    check(writes == 1, 'same choice does not write again')
    fire('Button_Clicked', scene.comps.Video_Settings_Button)
    fire('Button_Clicked', btn)
    check(writes == 1 and box.combo_selected == 1, 'reopening preserves explicit Warm without write')
    select_index(0)
    check(writes == 2 and current == 'neutral_daylight' and box.combo_selected == 0, 'return to daylight')
    current = 'warm'
    select_index(1)
    check(writes == 2 and box.combo_selected == 1, 'stale row refreshes without writing')
    for _, reject in ipairs({
        function()
            return false
        end,
        function()
            error('lost')
        end,
        function()
            return true
        end,
    }) do
        graphics.Set_Colour_Look = reject
        select_index(0)
        check(box.combo_selected == 1, 'rejected or unconfirmed edit snaps back to the renderer')
    end
    caps.faulted = true
    select_index(0)
    check(box.hidden and group.V2ModHdr_1.text == 'TEXT_V2_MODS_EMPTY', 'fault hides stale row')
    check(sends() == before, 'colour change never sends a game setting or sync request')
    ModStore.set_bridge(nil)
    caps.faulted = false
    return graphics
end

local function verify_remains(scene, btn, fire, sends)
    local current, writes, before = true, 0, sends()
    local caps = { armed = true, live_switch = true, supported = true }
    local client = {
        Get_Capabilities = function()
            return caps
        end,
        Get_Keep_Bodies_And_Shell_Holes = function()
            return current
        end,
        Set_Keep_Bodies_And_Shell_Holes = function(keep)
            writes = writes + 1
            current = keep
            return true
        end,
    }
    ModStore.set_bridge({ Remains = client })
    for key in pairs(caps) do
        caps[key] = false
        check(ModStore.current_remains() == nil, 'requires ' .. key)
        caps[key] = true
    end
    local function open()
        fire('Button_Clicked', scene.comps.Video_Settings_Button)
        fire('Button_Clicked', btn)
    end
    open()
    local group = scene.comps.Main_Group.children
    local box, label = group.V2ModBoolBtn_1, group.V2ModBoolLbl_1
    check(group.V2ModHdr_1.text == 'TEXT_V2_MODS_RAW:Battlefield', 'local battlefield section')
    check(
        label.text == 'TEXT_V2_MODS_RAW:Keep bodies, shell holes and wrecks until battle ends',
        'named preference'
    )
    check(
        label.bounds.x + label.bounds.width < box.bounds.x and label.bounds.width > 0.7,
        'wide row, clear switch'
    )
    check(not box.hidden and box.check_state == 1 and writes == 0, 'reads client without writing')
    local function click(on)
        box.check_state = on and 1 or 0
        fire(on and 'Button_Set_Checked' or 'Button_Set_Unchecked', box)
        fire('Button_Clicked', box, { skip_auto_flip = true })
    end
    click(false)
    open()
    check(current == false and box.check_state == 0 and writes == 1, 'stock timing persists across tabs')
    click(true)
    check(current == true and box.check_state == 1 and writes == 2, 'keep through battle, one write')
    current = false
    click(false)
    check(writes == 2 and box.check_state == 0, 'stale choice refreshes without a write')
    for _, reject in ipairs({
        function()
            return false
        end,
        function()
            error('lost client')
        end,
        function()
            return true
        end,
    }) do
        client.Set_Keep_Bodies_And_Shell_Holes = reject
        click(true)
        check(box.check_state == 0, 'false, error or unconfirmed write restores stock timing')
    end
    caps.armed = false
    click(true)
    check(box.hidden and group.V2ModHdr_1.text == 'TEXT_V2_MODS_EMPTY', 'disarmed client hides setting')
    check(sends() == before, 'no gameplay message for local effect timing')
    ModStore.set_bridge(nil)
end

local function verify_credits_empty_and_cutoff(env, mock_lazy, fire, sends)
    UI._reset_for_test()
    Server._reset_for_test()
    env.ModSettings = nil
    env.ModSettingsPending = nil
    UI.init_client(mock_lazy)
    local empty_scene = make_mock_options_scene()
    check(UI.attach(empty_scene), 'attach options tab with zero registered mods')
    local empty_btn = empty_scene.comps.Main_Menu_Group.children.Mods_Settings_Button
    fire('Button_Clicked', empty_btn)
    local expected = {
        'TEXT_V2_ADDON_MISSING_NOTICE',
        'TEXT_V2_MODS_EMPTY',
        'TEXT_V2_CREDITS_HEADER',
        'TEXT_V2_CREDITS_PHOTOS',
        'TEXT_V2_CREDITS_MUSIC',
    }
    for i = 1, #expected do
        local hdr = empty_scene.comps.Main_Group.children['V2ModHdr_' .. tostring(i)]
        check(hdr ~= nil, 'empty mods header exists ' .. tostring(i))
        check(hdr.hidden == false, 'empty mods header visible ' .. tostring(i))
        check(hdr.text == expected[i], 'empty mods header text ' .. tostring(i))
    end

    local graphics = verify_look_picker(empty_scene, empty_btn, fire, sends)
    verify_remains(empty_scene, empty_btn, fire, sends)

    local dense_settings = {}
    for i = 1, 18 do
        dense_settings[i] = {
            key = 'opt_' .. tostring(i),
            label = 'Option ' .. tostring(i),
            type = 'bool',
            default = false,
        }
    end
    check(
        env.ModSettings.Register({
            mod_id = 'dense_mod',
            title = 'Dense Mod',
            version = '0.1',
            order = 10,
            settings = dense_settings,
        }),
        'register dense_mod filling all panel rows'
    )
    fire('Button_Clicked', empty_scene.comps.Video_Settings_Button)
    fire('Button_Clicked', empty_btn)
    local first_hdr = empty_scene.comps.Main_Group.children.V2ModHdr_1
    local second_hdr = empty_scene.comps.Main_Group.children.V2ModHdr_2
    check(first_hdr ~= nil and first_hdr.hidden == false, 'missing add-on header visible')
    check(
        first_hdr.text == 'TEXT_V2_ADDON_MISSING_NOTICE',
        'missing add-on notice precedes mods when bridge absent'
    )
    check(second_hdr ~= nil and second_hdr.hidden == false, 'dense mod header visible')
    check(second_hdr.text == 'TEXT_V2_MODS_RAW:Dense Mod', 'dense mod header text')
    for i = 3, 5 do
        local hdr = empty_scene.comps.Main_Group.children['V2ModHdr_' .. tostring(i)]
        check(hdr ~= nil, 'max_rows cutoff header slot exists ' .. tostring(i))
        check(hdr.hidden == true, 'max_rows cutoff hides Credits row ' .. tostring(i))
    end
    ModStore.set_bridge({ Graphics = graphics })
    fire('Button_Clicked', empty_scene.comps.Video_Settings_Button)
    fire('Button_Clicked', empty_btn)
    local group = empty_scene.comps.Main_Group.children
    check(first_hdr.text == 'TEXT_V2_MODS_RAW:Graphics', 'Graphics stays on page one with long mod lists')
    check(
        not group.V2ModCmb_1.hidden and group.V2ModCmb_1.combo_selected == 1,
        'show current daylight on reopen'
    )
    check(group.V2ModHdr_2.text == 'TEXT_V2_MODS_RAW:Dense Mod', 'registered controls follow Graphics')
    local before = sends()
    fire('Button_Clicked', group.V2ModNext_Button)
    check(group.V2ModCmb_1.hidden, 'the local combo is hidden on the next page')
    group.V2ModCmb_1.combo_selected = 0
    fire('List_Selected_Index_Changed', group.V2ModCmb_1)
    fire('Button_Clicked', group.V2ModPrev_Button)
    check(group.V2ModCmb_1.combo_selected == 1, 'paging restores the live selection, not a stale control')
    check(sends() == before, 'paging through Graphics does not send a gameplay setting')
    ModStore.set_bridge(nil)
end

local function run_ui_and_rpc_tests()
    local env = getfenv(0)
    local signals = {}
    local unregister_calls = 0
    local sfx_played = {}
    local net_handlers = {}
    local server_set_sends = 0
    local server_sync_reqs = 0
    local reentrant_hook = nil
    local fake_clock = 100.0
    local mock_lazy = {
        Get_CPU_Seconds = function()
            return fake_clock
        end,
    }

    env.Register_GUI_Event_Signal = function(ev, target, fn)
        local entry = { event = ev, target = target, fn = fn, active = true }
        signals[#signals + 1] = entry
        return entry
    end
    env.Unregister_GUI_Event_Signal = function(entry)
        unregister_calls = unregister_calls + 1
        entry.active = false
    end
    env.Client_Start_SFX_Event_2D = function(name)
        sfx_played[#sfx_played + 1] = name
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
            if msg == 'MODSETTINGS_SET' then
                server_set_sends = server_set_sends + 1
            elseif msg == 'MODSETTINGS_REQUEST_SYNC' then
                server_sync_reqs = server_sync_reqs + 1
            end
            if type(reentrant_hook) == 'function' then
                local hook = reentrant_hook
                reentrant_hook = nil
                hook()
            end
            for i = 1, #net_handlers do
                net_handlers[i](msg, param)
            end
        end,
    }

    local function dispatch_one(ev, target, data)
        for i = 1, #signals do
            local s = signals[i]
            if s.active and s.event == ev and s.target == target then
                s.fn(ev, target, nil, s, data)
            end
        end
    end

    -- Emulate GameSignals.lua's 'while has_signal do' pending-signal queue so self-retriggering loops fail loudly.
    local function fire(ev, target, data)
        local skip_flip = type(data) == 'table' and data.skip_auto_flip == true
        if ev == 'Button_Clicked' and target and target.automated and not skip_flip then
            target.check_state = (target.check_state == 1) and 0 or 1
        end
        local q = { { event = ev, target = target, data = data } }
        queued_signals = q
        local idx = 1
        while idx <= #q do
            check(idx <= 50, 'infinite GUI signal loop detected in Handle_Pending_Signals')
            local item = q[idx]
            idx = idx + 1
            dispatch_one(item.event, item.target, item.data)
        end
        queued_signals = nil
    end

    local saved_index_loaded = package.loaded['ModSettings.Specs.Index']
    local saved_index_preload = package.preload['ModSettings.Specs.Index']
    package.loaded['ModSettings.Specs.Index'] = nil
    package.preload['ModSettings.Specs.Index'] = function()
        return {}
    end

    remove_all_children_calls = 0
    set_check_state_calls = 0
    clone_count = 0
    UI._reset_for_test()
    Server._reset_for_test()
    env.ModSettings = nil
    env.ModSettingsPending = nil

    check(dofile('tools/lua/V2_TESTModSettingsProbeA.lua') ~= nil, 'load probe_a')
    UI.init_client(mock_lazy)
    check(#net_handlers == 1, 'real client network handler registered')
    local real_client_handler = net_handlers[1]
    check(env.ModSettings.Get('probe_a', 'timer') == 90, 'probe_a default')
    check(env.ModSettings.Set('probe_a', 'timer', 999) == 300, 'probe_a clamp')
    check(env.ModSettings.Set('probe_a', 'timer', 90) == 90, 'probe_a restore')

    -- Simulate Petroglyph Sandbox.lua non-caching restricted_require on BOTH UI and Server.
    local ui_reload = dofile('mod/Data/luaversions/current/lua/UI/V2_ModSettingsUI.lua')
    local srv_reload = dofile('mod/Data/luaversions/current/lua/ModSettings/Server.lua')
    local probe_b_spec = {
        mod_id = 'probe_b',
        title = 'Probe B Server',
        version = '0.1',
        order = 200,
        settings = {
            { key = 'flag', label = 'Server Probe Flag', type = 'bool', default = false },
            { key = 'keep_on', label = 'Keep On', type = 'bool', default = true },
        },
    }
    local srv_listener_hits = 0
    check(Server.register(probe_b_spec), 'server register probe_b')
    check(
        Server.on_change('probe_b', 'flag', function()
            srv_listener_hits = srv_listener_hits + 1
        end),
        'server on_change listener'
    )
    check(srv_reload.get('probe_b', 'flag') == false, 'reloaded server shares singleton registry')
    check(env.ModSettings.Get('probe_b', 'flag') == false, 'probe_b synced to client')
    assert_plain_serializable(env.ModSettingsServer, 'ModSettingsServer')

    -- Two separate require('ModSettings.Server') instances in one live VM still fire the first listener.
    srv_reload.rebind()
    check(env.ModSettings.Set('probe_b', 'flag', true) == true, 'live client set reaches superseded listener')
    check(srv_listener_hits == 1, 'earlier Server.on_change fired across non-caching require')
    check(env.ModSettings.Set('probe_b', 'flag', false) == false, 'restore probe_b flag=false')
    check(srv_listener_hits == 2, 'earlier Server.on_change fired on restore')

    -- Simulate server save/load where server handlers clear while real V2_ModSettingsUI client handler stays live.
    net_handlers = { real_client_handler }
    local srv_after_load = dofile('mod/Data/luaversions/current/lua/ModSettings/Server.lua')
    srv_after_load.rebind()
    local handlers_after_rebind = #net_handlers
    srv_after_load.rebind()
    check(#net_handlers == handlers_after_rebind, 'rebind is idempotent on live PGGame')
    assert_plain_serializable(env.ModSettingsServer, 'ModSettingsServer_post_rebind')

    check(srv_after_load.set('probe_b', 'keep_on', false) == false, 'server toggles keep_on=false')
    local sends_before_sync = server_set_sends
    srv_after_load.sync_all()
    check(
        env.ModSettings.Get('probe_b', 'keep_on') == false,
        'real UI MODSETTINGS_SYNC_VALUE handler applied false value'
    )
    check(
        server_set_sends == sends_before_sync,
        'real UI MODSETTINGS_SYNC_VALUE handler echoed zero MODSETTINGS_SET messages'
    )

    local scene = make_mock_options_scene()
    check(ui_reload.attach(scene), 'attach options tab from reloaded module')
    local clones_after_attach = clone_count
    local signals_after_attach = #signals
    check(ui_reload.attach(scene), 'double attach is idempotent')
    check(clone_count == clones_after_attach, 'double attach cloned zero widgets')
    check(#signals == signals_after_attach, 'double attach bound zero extra signals')
    local mods_btn = scene.comps.Main_Menu_Group.children.Mods_Settings_Button
    local mods_title = scene.comps.CategoryTitles_Group.children.ModsTitle_Text
    local mods_on = scene.comps.CategoryOffFrames_Group.children.ModsOn_Quad
    check(mods_btn and mods_title and mods_on, 'cloned leaf mods tab widgets')
    check(mods_btn.user_id == nil, 'cloned MODS tab button cleared stock C++ User ID')
    check(mods_title.text == 'TEXT_V2_MODS_TAB', 'tab title')
    check(scene.comps.Credits_Button.hidden == true, 'hidden credits untouched')
    check(scene.comps.Main_Group.children.V2_Mods_Group == nil, 'no General_Group clone')

    local tab_btns = {
        scene.comps.Game_Settings_Button,
        scene.comps.Video_Settings_Button,
        scene.comps.Audio_Settings_Button,
        scene.comps.Key_Bindings_Button,
        mods_btn,
    }
    for i = 1, 4 do
        check(
            tab_btns[i].bounds.x + tab_btns[i].bounds.width < tab_btns[i + 1].bounds.x,
            'non-overlapping tab slot ' .. tostring(i)
        )
    end

    -- If PGGame net API is absent on first open, sync_requested stays false so a later open retries sync.
    local saved_send = env.PGGame.Server_Send_Network_Message
    env.PGGame.Server_Send_Network_Message = nil
    fire('Button_Clicked', mods_btn)
    check(server_sync_reqs == 0, 'no sync sent while Server_Send_Network_Message is absent')
    env.PGGame.Server_Send_Network_Message = saved_send
    fire('Button_Clicked', scene.comps.Video_Settings_Button)

    local sends_before_open = server_set_sends
    fire('Button_Clicked', mods_btn)
    check(mods_on.hidden == false, 'mods tab orange highlight visible')
    check(scene.comps.General_Group.hidden == true, 'general group hidden')
    check(sfx_played[#sfx_played] == 'SFX_GUI_Pane_Tab_Button_Clicked', 'tab sound played')
    check(set_check_state_calls == 0, 'never calls Set_Check_State (must use Set_Checked fire_event=false)')
    check(
        server_set_sends == sends_before_open,
        'opening MODS tab with bool setting sends zero MODSETTINGS_SET'
    )
    check(server_sync_reqs == 1, 'opening MODS tab sends exactly one MODSETTINGS_REQUEST_SYNC')

    -- Repeated MODS tab switches clone zero extra widgets, bind zero extra signals, and do not re-spam sync.
    local clones_after_open = clone_count
    local signals_after_open = #signals
    for _ = 1, 5 do
        fire('Button_Clicked', scene.comps.Video_Settings_Button)
        fire('Button_Clicked', mods_btn)
    end
    check(clone_count == clones_after_open, 'repeated MODS opens cloned zero extra widgets')
    check(#signals == signals_after_open, 'repeated MODS opens registered zero extra signals')
    check(server_sync_reqs == 1, 'repeated MODS opens sent zero extra MODSETTINGS_REQUEST_SYNC')

    -- Re-attaching a reused Options scene (e.g. after battle return or campaign load) resets sync_requested
    -- so the next MODS tab open requests fresh server values without re-cloning widgets.
    fire('Button_Clicked', scene.comps.Video_Settings_Button)
    check(UI.attach(scene) == true, 're-attach on reused Options scene succeeds')
    fire('Button_Clicked', mods_btn)
    check(clone_count == clones_after_open, 're-attach on reused scene cloned zero extra widgets')
    check(server_sync_reqs == 2, 're-attach on reused scene triggered fresh MODSETTINGS_REQUEST_SYNC')

    local hdr1 = scene.comps.Main_Group.children.V2ModHdr_1
    local hdr2 = scene.comps.Main_Group.children.V2ModHdr_2
    local hdr3 = scene.comps.Main_Group.children.V2ModHdr_3
    local sld = scene.comps.Main_Group.children.V2ModSld_1
    local sld_val = scene.comps.Main_Group.children.V2ModSldVal_1
    local cmb = scene.comps.Main_Group.children.V2ModCmb_1
    local flag_btn = scene.comps.Main_Group.children.V2ModBoolBtn_1
    check(hdr1 and hdr2 and hdr3 and sld and cmb and flag_btn, 'pooled leaf setting widgets created')
    check(hdr1.text == 'TEXT_V2_ADDON_MISSING_NOTICE', 'missing add-on notice rendered when bridge absent')
    check(hdr2.text == 'TEXT_V2_MODS_RAW:Probe A Settings', 'probe_a visible after module reload')
    check(hdr3.text == 'TEXT_V2_MODS_RAW:Probe B Server', 'probe_b visible sorted after probe_a')
    local hdr4 = scene.comps.Main_Group.children.V2ModHdr_4
    local hdr5 = scene.comps.Main_Group.children.V2ModHdr_5
    local hdr6 = scene.comps.Main_Group.children.V2ModHdr_6
    check(hdr4 ~= nil, 'Credits header slot exists')
    check(hdr4.text == 'TEXT_V2_CREDITS_HEADER', 'Options MODS tab appends read-only Credits header')
    check(hdr5 ~= nil, 'Credits photos slot exists')
    check(hdr5.text == 'TEXT_V2_CREDITS_PHOTOS', 'Options MODS tab appends read-only Credits photos row')
    check(hdr6 ~= nil, 'Credits music slot exists')
    check(hdr6.text == 'TEXT_V2_CREDITS_MUSIC', 'Options MODS tab appends read-only Credits music row')
    check(hdr1.bounds.height >= 0.034, 'row text height matches stock 28px scale')

    local keep_btn = scene.comps.Main_Group.children.V2ModBoolBtn_2
    verify_bool_toggle_and_live_sync(env, flag_btn, keep_btn, srv_after_load, function()
        return server_set_sends
    end, function(fn)
        reentrant_hook = fn
    end, fire, dispatch_one)

    local sends_before_slider = server_set_sends
    reentrant_hook = function()
        -- Simulate synchronous re-entry into slider on_change during dispatch; must be blocked by slot.in_change.
        sld.slider_value = 45
        dispatch_one('Slider_Bar_Value_Changed', sld)
        sld.slider_value = 999
    end
    sld.slider_value = 999
    fire('Slider_Bar_Value_Changed', sld)
    check(env.ModSettings.Get('probe_a', 'timer') == 300, 'slider clamped')
    check(sld_val.text == 'TEXT_V2_MODS_RAW:300', 'slider value text')
    check(server_set_sends == sends_before_slider + 1, 'slider change sent exactly one MODSETTINGS_SET')

    local sends_before_combo = server_set_sends
    reentrant_hook = function()
        -- Simulate synchronous re-entry into dropdown on_change during dispatch; must be blocked by slot.in_change.
        cmb.combo_selected = 0
        dispatch_one('List_Selected_Index_Changed', cmb)
        cmb.combo_selected = 2
    end
    cmb.combo_selected = 2
    fire('List_Selected_Index_Changed', cmb)
    check(env.ModSettings.Get('probe_a', 'mode') == 'strict', 'combo updated via List_Selected_Index_Changed')
    check(server_set_sends == sends_before_combo + 1, 'dropdown change sent exactly one MODSETTINGS_SET')

    -- ResetMod and ResetAll route through apply_setting so server receives defaults and UI refreshes.
    check(env.ModSettings.ResetMod('probe_b') == 2, 'reset probe_b resets both changed flags')
    check(
        Server.get('probe_b', 'flag') == false and Server.get('probe_b', 'keep_on') == true,
        'reset synced to server'
    )
    check(flag_btn.check_state == 0, 'open MODS tab checkbox refreshed on reset')
    check(env.ModSettings.ResetAll() >= 2, 'reset all restores probe_a slider and combo')
    check(
        env.ModSettings.Get('probe_a', 'timer') == 90 and env.ModSettings.Get('probe_a', 'mode') == 'normal',
        'probe_a reset'
    )

    fire('Button_Clicked', scene.comps.Key_Bindings_Button)
    check(mods_on.hidden == true, 'mods highlight hidden on controls click')
    check(flag_btn.hidden == true and hdr1.hidden == true, 'pooled rows hidden on controls click')
    check(scene.comps.Key_Bindings_Group.hidden == false, 'controls panel restored')

    fire('Button_Clicked', mods_btn)
    fire('Button_Clicked', scene.comps.Game_Settings_Button)
    check(scene.comps.General_Group.hidden == false, 'general group restored')
    check(scene.comps.GameplayOnFrames_Group.hidden == false, 'gameplay tab highlight restored')

    scene.valid = false
    fire('Button_Clicked', mods_btn)
    check(remove_all_children_calls == 0, 'never calls Remove_All_Children on stock Options scene')
    check(unregister_calls == 0, 'never calls Unregister_GUI_Event_Signal on stock Options close')

    verify_rate_limit_circuit_breaker(env, function(t)
        fake_clock = t
    end, function()
        return server_set_sends
    end)
    verify_credits_empty_and_cutoff(env, mock_lazy, fire, function()
        return server_set_sends + server_sync_reqs
    end)

    package.loaded['ModSettings.Specs.Index'] = saved_index_loaded
    package.preload['ModSettings.Specs.Index'] = saved_index_preload
end

local function run_rebind_order_tests()
    local env = getfenv(0)
    local handlers = {}
    local saved_pggame = env.PGGame
    env.PGGame = {
        Register_Network_Message_Handler = function(fn)
            handlers[#handlers + 1] = fn
        end,
        Client_Send_Network_Message = function() end,
        Server_Send_Network_Message = function() end,
    }
    Server._reset_for_test()
    package.loaded['ModSettings.Server'] = nil
    local srv_a = require('ModSettings.Server')
    package.loaded['ModSettings.Server'] = nil
    local srv_b = require('ModSettings.Server')
    package.loaded['ModSettings.Server'] = Server

    srv_a.register({
        mod_id = 'rebind_mod',
        title = 'Rebind Mod',
        order = 5,
        settings = { { key = 'flag', label = 'Flag', type = 'bool', default = false } },
    })
    srv_b.rebind()
    -- Now srv_b is primary (handler #2) and srv_a is secondary (handler #1).
    local a_events, b_events = {}, {}
    srv_a.on_change('rebind_mod', 'flag', function(_, _, nv, ov)
        a_events[#a_events + 1] = { nv = nv, ov = ov }
    end)
    srv_b.on_change('rebind_mod', 'flag', function(_, _, nv, ov)
        b_events[#b_events + 1] = { nv = nv, ov = ov }
    end)
    -- Primary first (LIFO / post-rebind order), then secondary: secondary MUST still fire!
    local p1 = Registry.encode_set('rebind_mod', 'flag', true)
    handlers[2]('MODSETTINGS_SET', p1)
    handlers[1]('MODSETTINGS_SET', p1)
    check(
        #b_events == 1 and b_events[1].nv == true and b_events[1].ov == false,
        'primary fired on primary-first dispatch'
    )
    check(
        #a_events == 1 and a_events[1].nv == true and a_events[1].ov == false,
        'secondary fired even when primary ran first'
    )
    -- Secondary first (FIFO order), then primary: both MUST fire exactly once!
    local p2 = Registry.encode_set('rebind_mod', 'flag', false)
    handlers[1]('MODSETTINGS_SET', p2)
    handlers[2]('MODSETTINGS_SET', p2)
    check(
        #a_events == 2 and a_events[2].nv == false and a_events[2].ov == true,
        'secondary fired once on secondary-first dispatch'
    )
    check(
        #b_events == 2 and b_events[2].nv == false and b_events[2].ov == true,
        'primary fired once on secondary-first dispatch'
    )
    -- Late-loaded instance initialized after dispatch_seq > 0, superseded by a 3rd rebind, must NOT
    -- falsely replay stale last_change when a duplicate no-op MODSETTINGS_SET arrives.
    package.loaded['ModSettings.Server'] = nil
    local srv_c = require('ModSettings.Server')
    package.loaded['ModSettings.Server'] = nil
    local srv_d = require('ModSettings.Server')
    package.loaded['ModSettings.Server'] = Server
    srv_c.rebind()
    local c_events = {}
    srv_c.on_change('rebind_mod', 'flag', function(_, _, nv, ov)
        c_events[#c_events + 1] = { nv = nv, ov = ov }
    end)
    srv_d.rebind()
    handlers[4]('MODSETTINGS_SET', p2)
    handlers[3]('MODSETTINGS_SET', p2)
    check(#c_events == 0, 'late-loaded secondary did NOT falsely replay stale last_change on no-op duplicate')
    env.PGGame = saved_pggame
    Server._reset_for_test()
end

local function run_pagination_tests()
    local env = getfenv(0)
    local saved_index_loaded = package.loaded['ModSettings.Specs.Index']
    local saved_index_preload = package.preload['ModSettings.Specs.Index']
    local saved_pggame = env.PGGame
    local saved_reg = env.Register_GUI_Event_Signal
    package.loaded['ModSettings.Specs.Index'] = {}
    package.preload['ModSettings.Specs.Index'] = function()
        return {}
    end
    local sigs = {}
    env.Register_GUI_Event_Signal = function(ev, target, fn, ud)
        sigs[#sigs + 1] = { event = ev, target = target, fn = fn, ud = ud }
    end
    env.PGGame = {
        Register_Network_Message_Handler = function() end,
        Server_Send_Network_Message = function() end,
    }
    local function click(target)
        for i = 1, #sigs do
            if sigs[i].event == 'Button_Clicked' and sigs[i].target == target then
                sigs[i].fn('Button_Clicked', target, nil, sigs[i])
            end
        end
    end

    Server._reset_for_test()
    UI._reset_for_test()
    queued_signals = nil
    local big_settings = {}
    for i = 1, 18 do
        big_settings[i] = {
            key = 'opt_' .. tostring(i),
            label = 'Option ' .. tostring(i),
            type = 'bool',
            default = false,
        }
    end
    local scene = make_mock_options_scene()
    check(UI.attach(scene) == true, 'pagination scene attached')
    env.ModSettings.Register({
        mod_id = 'big_mod',
        title = 'Big Mod',
        order = 1,
        settings = big_settings,
    })
    local mods_btn = scene.comps.Main_Menu_Group.children.Mods_Settings_Button
    click(mods_btn)
    local mg = scene.comps.Main_Group.children
    check(mg.V2ModPage_Text ~= nil and mg.V2ModPage_Text.hidden == false, 'pager visible on overflow')
    check(mg.V2ModPage_Text.text == 'TEXT_V2_MODS_RAW:Page 1 / 2', 'initial page is 1 / 2')
    check(mg.V2ModPrev_Button.enabled == false and mg.V2ModNext_Button.enabled == true, 'page 1 buttons')
    check(
        mg.V2ModPrev_Text ~= nil
            and mg.V2ModNext_Text ~= nil
            and mg.V2ModPrev_Button.text == nil
            and mg.V2ModNext_Button.text == nil,
        'fallback pager renders single caption on overlay labels without setting button text'
    )
    click(mg.V2ModNext_Button)
    check(mg.V2ModPage_Text.text == 'TEXT_V2_MODS_RAW:Page 2 / 2', 'advanced to page 2 / 2')
    check(mg.V2ModPrev_Button.enabled == true and mg.V2ModNext_Button.enabled == false, 'page 2 buttons')
    local saw_credits = false
    for name, child in pairs(mg) do
        if
            string.find(name, 'V2ModHdr_', 1, true)
            and not child.hidden
            and child.text == 'TEXT_V2_CREDITS_HEADER'
        then
            saw_credits = true
        end
    end
    check(saw_credits == true, 'Credits header reachable on page 2 instead of silently dropped')
    click(mg.V2ModPrev_Button)
    check(mg.V2ModPage_Text.text == 'TEXT_V2_MODS_RAW:Page 1 / 2', 'returned to page 1 / 2')

    env.PGGame = saved_pggame
    env.Register_GUI_Event_Signal = saved_reg
    UI._reset_for_test()
    Server._reset_for_test()
    package.loaded['ModSettings.Specs.Index'] = saved_index_loaded
    package.preload['ModSettings.Specs.Index'] = saved_index_preload
end

local function copy_plain_table(v)
    if type(v) ~= 'table' then
        return v
    end
    local out = {}
    for k, val in pairs(v) do
        out[copy_plain_table(k)] = copy_plain_table(val)
    end
    return out
end

local function count_sync_values(sent)
    local n = 0
    for i = 1, #sent do
        if sent[i].msg == 'MODSETTINGS_SYNC_VALUE' then
            n = n + 1
        end
    end
    return n
end

local function run_multi_instance_post_load_tests()
    local env = getfenv(0)
    local saved_pggame = env.PGGame
    local net_handlers, sent = {}, {}
    env.PGGame = {
        Register_Network_Message_Handler = function(fn)
            net_handlers[#net_handlers + 1] = fn
        end,
        Client_Send_Network_Message = function(_, msg, param)
            sent[#sent + 1] = { msg = msg, param = param }
        end,
    }
    Server._reset_for_test()
    ModStore.set_bridge(nil)

    local spec = {
        mod_id = 'multi_post_load',
        title = 'Multi Post Load',
        version = '0.1',
        order = 50,
        settings = { { key = 'flag', label = 'Flag', type = 'bool', default = false } },
    }
    local s1 = dofile('mod/Data/luaversions/current/lua/ModSettings/Server.lua')
    local s2 = dofile('mod/Data/luaversions/current/lua/ModSettings/Server.lua')
    check(s1.register(spec), 's1 register')
    s2.init()
    local hits1, hits2 = 0, 0
    s1.on_change('multi_post_load', 'flag', function(_, _, nv, ov)
        check(nv == true and ov == false, 's1 saw exact false->true transition')
        hits1 = hits1 + 1
    end)
    s2.on_change('multi_post_load', 'flag', function(_, _, nv, ov)
        check(nv == true and ov == false, 's2 saw exact false->true transition')
        hits2 = hits2 + 1
    end)

    -- Simulate PG_Load replacing _G.ModSettingsServer with deserialized state (stale handler_id=99).
    local saved_tbl = copy_plain_table(env.ModSettingsServer)
    saved_tbl.handler_id = 99
    env.ModSettingsServer = copy_plain_table(saved_tbl)
    sent = {}
    for i = 1, #net_handlers do
        net_handlers[i]('MODSETTINGS_REQUEST_SYNC', '')
    end
    check(
        count_sync_values(sent) == 1,
        'multi-instance post-PG_Load sync emits exactly one SYNC_VALUE (no duplicate)'
    )

    local set_payload = Registry.encode_set('multi_post_load', 'flag', true)
    for i = 1, #net_handlers do
        net_handlers[i]('MODSETTINGS_SET', set_payload)
    end
    check(hits1 == 1 and hits2 == 1, 'both non-cached Server instances fired local_listeners post-PG_Load')

    -- Repeated in-session PG_Load of a table carrying an older claim tag re-claims cleanly without duplicate sync.
    local saved_after = copy_plain_table(env.ModSettingsServer)
    saved_after.handler_id = 77
    env.ModSettingsServer = copy_plain_table(saved_after)
    sent = {}
    for i = 1, #net_handlers do
        net_handlers[i]('MODSETTINGS_REQUEST_SYNC', '')
    end
    check(count_sync_values(sent) == 1, 'second in-session PG_Load re-claims cleanly with zero duplicate sync')

    env.PGGame = saved_pggame
    Server._reset_for_test()
end

local function assert_page2_flags_synced(env, mg, phase)
    for idx = 1, 12 do
        local btn = mg['V2ModBoolBtn_' .. tostring(idx)]
        local lbl = mg['V2ModBoolLbl_' .. tostring(idx)]
        if btn and not btn.hidden and lbl then
            local num = tonumber(string.match(lbl.text, 'Paged Flag (%d+)$'))
            if num then
                local want = env.ModSettings.Get('paged_save', 'pflag_' .. tostring(num)) == true
                check(
                    (btn.check_state == 1) == want,
                    'page-2 bool slot synced ' .. phase .. ' ' .. tostring(idx)
                )
            end
        end
    end
end

local function verify_paged_save_error_and_recovery(env, scene, mods_btn, mg, fire, set_allow_write)
    local paged_settings = {}
    for i = 1, 13 do
        paged_settings[i] = {
            key = 'pflag_' .. tostring(i),
            label = 'Paged Flag ' .. tostring(i),
            type = 'bool',
            default = (i % 2 == 0),
        }
    end
    paged_settings[14] = {
        key = 'pslider',
        label = 'Paged Slider',
        type = 'int',
        min = 0,
        max = 100,
        step = 10,
        default = 40,
    }
    check(
        env.ModSettings.Register({
            mod_id = 'paged_save',
            title = 'Paged Save',
            version = '1.0',
            order = 20,
            settings = paged_settings,
        }),
        'register paged_save mod'
    )
    fire('Button_Clicked', scene.comps.Video_Settings_Button)
    fire('Button_Clicked', mods_btn)
    fire('Button_Clicked', mg.V2ModNext_Button)
    check(
        mg.V2ModPage_Text ~= nil and string.find(mg.V2ModPage_Text.text, 'Page 2 /', 1, true) ~= nil,
        'navigated to page 2'
    )
    set_allow_write(false)
    local p2_bool = mg.V2ModBoolBtn_1
    p2_bool.check_state = (p2_bool.check_state == 1) and 0 or 1
    fire('Button_Clicked', p2_bool)
    check(
        mg.V2ModHdr_1.text == 'TEXT_V2_DLL_SAVE_FAILED' and mg.V2ModHdr_1.hidden == false,
        'page-2 save failure pins error banner visibly on page 2'
    )
    check(
        string.find(mg.V2ModPage_Text.text, 'Page 2 /', 1, true) ~= nil,
        'page-2 save failure keeps player on page 2'
    )
    assert_page2_flags_synced(env, mg, 'after fail')

    set_allow_write(true)
    local rec_num = tonumber(string.match(mg.V2ModBoolLbl_1.text, 'Paged Flag (%d+)$'))
    check(rec_num ~= nil, 'first page-2 slot is a paged flag')
    local rec_want = env.ModSettings.Get('paged_save', 'pflag_' .. tostring(rec_num)) ~= true
    mg.V2ModBoolBtn_1.check_state = rec_want and 1 or 0
    fire('Button_Clicked', mg.V2ModBoolBtn_1)
    check(
        env.ModSettings.Get('paged_save', 'pflag_' .. tostring(rec_num)) == rec_want,
        'page-2 recovery persisted toggled flag'
    )
    check(mg.V2ModHdr_1.text ~= 'TEXT_V2_DLL_SAVE_FAILED', 'page-2 recovery cleared pinned error banner')
    assert_page2_flags_synced(env, mg, 'after recovery')
end

local function run_addon_status_and_save_error_tests()
    local env = getfenv(0)
    local saved_pggame = env.PGGame
    local saved_reg = env.Register_GUI_Event_Signal
    local saved_sfx = env.Client_Start_SFX_Event_2D
    local signals = {}
    local sfx_count = 0
    env.Register_GUI_Event_Signal = function(ev, target, fn)
        signals[#signals + 1] = { event = ev, target = target, fn = fn }
    end
    env.Client_Start_SFX_Event_2D = function()
        sfx_count = sfx_count + 1
    end
    env.PGGame = {
        Register_Network_Message_Handler = function() end,
        Server_Send_Network_Message = function() end,
    }
    local function fire(ev, target)
        for i = 1, #signals do
            local s = signals[i]
            if s.event == ev and s.target == target then
                s.fn()
            end
        end
    end

    UI._reset_for_test()
    Server._reset_for_test()
    ModStore.set_bridge(nil)
    UI.init_client()
    local scene = make_mock_options_scene()
    check(UI.attach(scene), 'attach options for status/save tests')
    local mods_btn = scene.comps.Main_Menu_Group.children.Mods_Settings_Button
    check(
        env.ModSettings.Register({
            mod_id = 'save_test',
            title = 'Save Test',
            version = '1.0',
            order = 5,
            settings = {
                { key = 'flag', label = 'Flag', type = 'bool', default = false },
                { key = 'timer', label = 'Timer', type = 'int', min = 0, max = 100, step = 10, default = 20 },
                {
                    key = 'mode',
                    label = 'Mode',
                    type = 'enum',
                    default = 'a',
                    choices = { { id = 'a', label = 'A' }, { id = 'b', label = 'B' } },
                },
            },
        }),
        'register save_test mod'
    )

    -- 1. Missing/dormant native add-on shows plain notice with tooltip.
    fire('Button_Clicked', mods_btn)
    local mg = scene.comps.Main_Group.children
    check(
        mg.V2ModHdr_1.text == 'TEXT_V2_ADDON_MISSING_NOTICE' and mg.V2ModHdr_1.hidden == false,
        'missing add-on notice shown when bridge is absent'
    )
    check(type(mg.V2ModHdr_1.tooltip) == 'string' and #mg.V2ModHdr_1.tooltip > 0, 'missing add-on tooltip set')
    check(mg.V2ModHdr_1.mouse_collision == true, 'missing add-on header enables mouse collision for tooltip')

    -- 2. Bridge active with core_crash_stopped surfaces TEXT_V2_DLL_NOTICE_CORE_CRASH.
    local allow_write = false
    local stored_blob = ''
    ModStore.set_bridge({
        Settings_Read = function()
            return stored_blob
        end,
        Settings_Write = function(payload)
            if not allow_write then
                return false
            end
            stored_blob = payload
            return true
        end,
        DLL_State_Read = function()
            return '{"core_crash_stopped":true,"discovered":[]}'
        end,
    })
    fire('Button_Clicked', scene.comps.Video_Settings_Button)
    fire('Button_Clicked', mods_btn)
    check(
        mg.V2ModHdr_1.text == 'TEXT_V2_DLL_NOTICE_CORE_CRASH' and mg.V2ModHdr_1.hidden == false,
        'core crash-stop notice shown in Options MODS when bridge active'
    )
    check(mg.V2ModHdr_1.mouse_collision == false, 'plain header without tooltip disables mouse collision')

    -- 3. Failed Settings_Write reverts bool, slider, and enum controls and shows TEXT_V2_DLL_SAVE_FAILED.
    local sfx_before = sfx_count
    mg.V2ModBoolBtn_1.check_state = 1
    fire('Button_Clicked', mg.V2ModBoolBtn_1)
    check(env.ModSettings.Get('save_test', 'flag') == false, 'failed save reverts bool in registry')
    check(mg.V2ModBoolBtn_1.check_state == 0, 'failed save reverts bool control visually')
    check(mg.V2ModHdr_1.text == 'TEXT_V2_DLL_SAVE_FAILED', 'failed save surfaces error banner')
    check(sfx_count == sfx_before, 'failed save does not play confirmation click')

    mg.V2ModSld_1.slider_value = 80
    fire('Slider_Bar_Value_Changed', mg.V2ModSld_1)
    check(env.ModSettings.Get('save_test', 'timer') == 20, 'failed save reverts slider in registry')
    check(mg.V2ModSldVal_1.text == 'TEXT_V2_MODS_RAW:20', 'failed save reverts slider value label')
    check(mg.V2ModHdr_1.text == 'TEXT_V2_DLL_SAVE_FAILED', 'failed slider save keeps error banner')

    mg.V2ModCmb_1.combo_selected = 1
    fire('List_Selected_Index_Changed', mg.V2ModCmb_1)
    check(env.ModSettings.Get('save_test', 'mode') == 'a', 'failed save reverts enum in registry')
    check(mg.V2ModCmb_1.combo_selected == 0, 'failed save reverts enum selection visually')

    -- 4. Subsequent successful save clears TEXT_V2_DLL_SAVE_FAILED and persists change.
    allow_write = true
    mg.V2ModBoolBtn_1.check_state = 1
    fire('Button_Clicked', mg.V2ModBoolBtn_1)
    check(env.ModSettings.Get('save_test', 'flag') == true, 'successful save persists bool')
    check(mg.V2ModHdr_1.text == 'TEXT_V2_DLL_NOTICE_CORE_CRASH', 'successful save clears save-error banner')

    -- 5. Multi-page save failure on Page 2 pins TEXT_V2_DLL_SAVE_FAILED on Page 2 without shifting adjacent slots.
    verify_paged_save_error_and_recovery(env, scene, mods_btn, mg, fire, function(v)
        allow_write = v
    end)

    ModStore.set_bridge(nil)
    UI._reset_for_test()
    Server._reset_for_test()
    env.PGGame = saved_pggame
    env.Register_GUI_Event_Signal = saved_reg
    env.Client_Start_SFX_Event_2D = saved_sfx
end

run_registry_tests()
run_codec_and_pending_tests()
run_ui_and_rpc_tests()
run_rebind_order_tests()
run_pagination_tests()
run_multi_instance_post_load_tests()
run_addon_status_and_save_error_tests()
print('test_mod_settings: OK')
