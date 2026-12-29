package.path = 'mod/Data/luaversions/current/lua/?.lua;' .. package.path

local Registry = require('ModSettings.Registry')
local ModStore = require('ModSettings.ModStore')
local Server = require('ModSettings.Server')
local DllUI = require('UI.V2_DllModsUI')

local function expect(cond, msg)
    if not cond then
        error(msg or 'assertion failed', 2)
    end
end

local function load_tsv_labels(path)
    local f = assert(io.open(path, 'r'))
    local labels = {}
    for line in f:lines() do
        local k, v = string.match(line, '^([^\t]+)\t(.+)$')
        if k and v then
            labels[k] = v
        end
    end
    f:close()
    return labels
end

local function make_gui_harness()
    local env = getfenv(0)
    local h = {
        signals = {},
        dialogs = {},
        sfx = {},
        remove_all_calls = 0,
        unregister_calls = 0,
        set_check_state_calls = 0,
        clones = {},
        queue = nil,
    }

    local function new_node(name, parent)
        local n = {
            name = name,
            parent = parent,
            hidden = false,
            enabled = false,
            user_id = 77,
            text = nil,
            checked = 0,
            mouse = false,
            event_src = false,
            auto = false,
            tint = { 1, 1, 1, 1 },
            tint_called = false,
            rect = { 0, 0, 0.1, 0.05 },
            world_rect = nil,
            tooltip_cleared = false,
            texture = nil,
            font = nil,
            word_wrap = false,
            hover_hilight = true,
            anim_stopped = false,
            anim_frame = 0,
            destroyed = false,
            kids = {},
        }
        function n:Get_Parent()
            return self.parent
        end
        function n:Get_Hidden()
            return self.hidden
        end
        function n:Clear_User_ID()
            self.user_id = nil
        end
        function n:Enable(v)
            self.enabled = v == true
        end
        function n:Set_Hidden(v)
            self.hidden = v == true
        end
        function n:Set_Texture(tex)
            self.texture = tex
        end
        function n:Set_Font(f)
            self.font = f
        end
        function n:Set_Word_Wrap(v)
            self.word_wrap = v == true
        end
        function n:Set_Is_Mouse_Over_Hilight_Enabled(v)
            self.hover_hilight = v == true
        end
        function n.Get_Animation_Length()
            return 10
        end
        function n:Set_Animation_Frame(f)
            self.anim_frame = f
        end
        function n:Stop_Animation()
            self.anim_stopped = true
        end
        function n:Destroy()
            self.destroyed = true
        end
        function n:Set_Bounds(x, y, w, ht)
            self.rect = { x, y, w, ht }
        end
        function n:Get_World_Bounds()
            if self.world_rect then
                return self.world_rect
            end
            return { x = self.rect[1], y = self.rect[2], width = self.rect[3], height = self.rect[4] }
        end
        function n:Set_Tooltip_Preformatted_Text(txt)
            if txt == '' then
                self.tooltip_cleared = true
            end
        end
        function n:Set_Tint(r, g, b, a)
            self.tint = { r, g, b, a }
            self.tint_called = true
        end
        function n:Set_Text(t)
            self.text = t
        end
        function n:Set_Formatted_Text(fmt, val)
            self.text = fmt .. ':' .. tostring(val)
        end
        function n:Enable_Mouse_Collision(v)
            self.mouse = v == true
        end
        function n:Set_Is_Event_Source(v)
            self.event_src = v == true
        end
        function n:Set_Is_Automated(v)
            self.auto = v == true
        end
        function n:Get_Check_State()
            return self.checked
        end
        function n:Set_Check_State(v)
            h.set_check_state_calls = h.set_check_state_calls + 1
            self.checked = v
        end
        function n:Set_Checked(v, fire_ev)
            self.checked = v and 1 or 0
            if fire_ev ~= false and h.queue then
                h.queue[#h.queue + 1] = { ev = 'Button_Clicked', target = self }
            end
        end
        function n:Remove_All_Children()
            h.remove_all_calls = h.remove_all_calls + 1
            self.kids = {}
        end
        function n:Clone(new_parent, new_name)
            local c = new_node(new_name, new_parent)
            c.template = self.name
            c.user_id = self.user_id
            c.enabled = false
            new_parent.kids[new_name] = c
            h.clones[#h.clones + 1] = c
            return c
        end
        return n
    end

    function h.make_scene()
        local root = new_node('UI_ModManager_Scene', nil)
        local map = {}
        local function add(name, parent)
            local node = new_node(name, parent or root)
            map[name] = node
            if parent then
                parent.kids[name] = node
            end
            return node
        end
        local mods_grp = add('Mods_Group', root)
        mods_grp.world_rect = { x = 0.10, y = 0.10, width = 0.80, height = 0.80 }
        add('ShadedBG', root)
        add('Black_BG', root)
        local list_box = add('Mods_ListBox', mods_grp)
        list_box.world_rect = { x = 0.14, y = 0.22, width = 0.72, height = 0.50 }
        add('Mod_Details_Group', mods_grp)
        local confirm_btn = add('Confirm_Button', mods_grp)
        confirm_btn.world_rect = { x = 0.62, y = 0.78, width = 0.22, height = 0.05 }
        add('Cancel_Button', mods_grp)
        add('Button_ModReference', mods_grp)
        add('ModReference_Button_Text', mods_grp)
        add('ModReference_Center_Quad', mods_grp)
        add('ModEnabled_CheckBox', mods_grp)

        local scene = { map = map, root = root, valid = true }
        function scene:Get_Local_Component(name)
            return self.map[name] or self.root.kids[name]
        end
        function scene:Is_Valid()
            return self.valid
        end
        return scene
    end

    env.Register_GUI_Event_Signal = function(ev, target, fn)
        local rec = { ev = ev, target = target, fn = fn, active = true }
        h.signals[#h.signals + 1] = rec
        return rec
    end
    env.Unregister_GUI_Event_Signal = function(rec)
        h.unregister_calls = h.unregister_calls + 1
        rec.active = false
    end
    env.Client_Start_SFX_Event_2D = function(name)
        h.sfx[#h.sfx + 1] = name
    end
    env.GUI_Construct_Dialog_Params = function(name, caption, handler)
        return { Name = name, CaptionText = caption, Handler = handler }
    end
    env.GUI_Display_Dialog_Box = function(params)
        h.dialogs[#h.dialogs + 1] = params
    end

    function h.fire(ev, target, signal_data)
        local q = { { ev = ev, target = target, signal_data = signal_data } }
        h.queue = q
        local i = 1
        while i <= #q do
            expect(i <= 40, 'infinite signal loop detected')
            local cur = q[i]
            i = i + 1
            for s = 1, #h.signals do
                local rec = h.signals[s]
                if rec.active and rec.ev == cur.ev and rec.target == cur.target then
                    rec.fn(cur.ev, cur.target, nil, rec, cur.signal_data)
                end
            end
        end
        h.queue = nil
    end

    return h
end

local function make_mock_bridge(initial_settings, initial_dll_state)
    local b = {
        settings_json = initial_settings,
        dll_state_json = initial_dll_state,
        dll_list_json = nil,
        settings_reads = 0,
        settings_writes = 0,
        dll_writes = 0,
        restart_calls = 0,
        restart_result = true,
    }
    function b.Settings_Read()
        b.settings_reads = b.settings_reads + 1
        return b.settings_json
    end
    function b.Settings_Write(payload)
        b.settings_writes = b.settings_writes + 1
        b.settings_json = payload
        return true
    end
    function b.DLL_State_Read()
        return b.dll_state_json
    end
    function b.DLL_List_Write(payload)
        b.dll_writes = b.dll_writes + 1
        b.dll_list_json = payload
        return true
    end
    function b.Request_Restart()
        b.restart_calls = b.restart_calls + 1
        return b.restart_result
    end
    return b
end

local function test_json_and_size_cap()
    local sample = {
        flag = true,
        off = false,
        count = 42,
        ratio = -1.25,
        text = 'quote " slash \\ tab\tline\nend',
        arr = { 1, 'two', true, false },
        empty_arr = ModStore.as_array({}),
        nested = { a = { b = 3 } },
    }
    local enc, err = ModStore.json_encode(sample)
    expect(enc and not err, 'json_encode failed: ' .. tostring(err))
    expect(string.find(enc, '"empty_arr":[]', 1, true) ~= nil, 'empty_arr encoded as []')
    local dec, derr = ModStore.json_decode(enc)
    expect(dec and not derr, 'json_decode failed: ' .. tostring(derr))
    expect(dec.flag == true and dec.off == false, 'booleans round-tripped')
    expect(dec.count == 42 and math.abs(dec.ratio + 1.25) < 1e-9, 'numbers round-tripped')
    expect(dec.text == sample.text, 'escaped string round-tripped')
    expect(#dec.arr == 4 and dec.arr[2] == 'two' and dec.arr[4] == false, 'array round-tripped')
    expect(type(dec.empty_arr) == 'table' and #dec.empty_arr == 0, 'empty array decoded')
    expect(dec.nested.a.b == 3, 'nested object round-tripped')

    local unicode_dec = ModStore.json_decode('{"dash":"a \\u2014 b","nil_key":null,"sci":1.5e2}')
    expect(unicode_dec and unicode_dec.dash == 'a — b', 'unicode em-dash decoded')
    expect(unicode_dec.nil_key == nil, 'null decoded to nil')
    expect(unicode_dec.sci == 150, 'scientific notation decoded')

    expect(ModStore.json_decode('{"a":1} trailing') == nil, 'trailing garbage rejected')
    expect(ModStore.json_decode('') == nil, 'empty json rejected')
    expect(ModStore.json_encode(0 / 0) == nil, 'NaN rejected')

    -- Fixed 64 KiB cap enforced before writes and on decode.
    local huge_str = string.rep('x', ModStore.MAX_BYTES + 10)
    expect(ModStore.json_decode('"' .. huge_str .. '"') == nil, 'decode rejects >64 KiB')

    local bridge = make_mock_bridge(nil, nil)
    ModStore.set_bridge(bridge)
    local reg = Registry.new()
    Registry.register(reg, {
        mod_id = 'huge_mod',
        title = 'Huge',
        settings = {
            {
                key = 'choice',
                label = 'Choice',
                type = 'enum',
                default = 'a',
                choices = { { id = 'a', label = 'A' } },
            },
        },
    })
    -- Inject an oversized value map to verify save_settings rejects payloads > 64 KiB before calling bridge.
    for i = 1, 4000 do
        reg.values['mod_' .. tostring(i)] = { padding = '0123456789abcdef' }
    end
    local ok_save, save_err = ModStore.save_settings(reg, { do_not_show_dll_warning = false })
    expect(not ok_save and save_err == 'payload_too_large', 'save_settings enforces 64 KiB cap')
    expect(bridge.settings_writes == 0, 'bridge.Settings_Write not called when >64 KiB')

    local huge_entries = {}
    for i = 1, 700 do
        huge_entries[i] = {
            mod_id = 'workshop_' .. tostring(i),
            workshop_id = tostring(100000 + i),
            enabled = false,
            sha256 = string.rep('a', 64),
            status = 'not_loaded',
        }
    end
    local ok_dll, dll_err = ModStore.save_dll_entries(huge_entries)
    expect(not ok_dll and dll_err == 'payload_too_large', 'save_dll_entries enforces 64 KiB cap')
    expect(bridge.dll_writes == 0, 'bridge.DLL_List_Write not called when >64 KiB')
    ModStore.set_bridge(nil)
end

local function test_options_server_persistence()
    local env = getfenv(0)
    local net_handlers = {}
    env.PGGame = {
        Register_Network_Message_Handler = function(fn)
            net_handlers[#net_handlers + 1] = fn
        end,
        Client_Send_Network_Message = function() end,
    }

    -- 1. Graceful no-op when no bridge installed.
    ModStore.set_bridge(nil)
    Server._reset_for_test()
    local spec = {
        mod_id = 'persist_mod',
        title = 'Persist Mod',
        order = 10,
        settings = {
            { key = 'flag', label = 'Flag', type = 'bool', default = false },
            { key = 'timer', label = 'Timer', type = 'int', default = 90, min = 30, max = 300, step = 15 },
        },
    }
    expect(Server.register(spec), 'register without bridge')
    expect(Server.set('persist_mod', 'timer', 180) == 180, 'set without bridge succeeds')

    -- 2. Round-trip with mock bridge preserving ui_prefs and clamping out-of-range persisted values.
    local initial_blob = ModStore.json_encode({
        schema = 1,
        ui = { do_not_show_dll_warning = true },
        mods = { persist_mod = { flag = true, timer = 999 } },
    })
    local bridge = make_mock_bridge(initial_blob, nil)
    ModStore.set_bridge(bridge)
    Server._reset_for_test()
    net_handlers = {}

    expect(Server.register(spec), 'register with bridge loads persisted settings')
    expect(Server.get('persist_mod', 'flag') == true, 'persisted bool applied')
    expect(Server.get('persist_mod', 'timer') == 300, 'persisted int clamped to max 300')

    -- Simulate primary MODSETTINGS_SET RPC from client UI -> writes persisted file preserving ui prefs.
    local set_wire = Registry.encode_set('persist_mod', 'timer', 120)
    for i = 1, #net_handlers do
        net_handlers[i]('MODSETTINGS_SET', set_wire)
    end
    expect(Server.get('persist_mod', 'timer') == 120, 'RPC updated server value')
    expect(bridge.settings_writes == 1, 'MODSETTINGS_SET persisted via bridge')

    -- Reload into fresh Server instance from persisted JSON.
    Server._reset_for_test()
    expect(Server.register(spec), 're-register after restart')
    expect(Server.get('persist_mod', 'timer') == 120, 'reloaded persisted timer=120')
    expect(Server.get('persist_mod', 'flag') == true, 'reloaded persisted flag=true')
    local prefs = ModStore.load_ui_prefs()
    expect(prefs.do_not_show_dll_warning == true, 'Server save preserved do_not_show_dll_warning')

    ModStore.set_bridge(nil)
    Server._reset_for_test()
end

local function verify_warning_modal_interactions(h, st, bridge)
    -- Ticking Alpha Tactics DLL ON opens approved warning modal BEFORE enabling.
    local writes_before = bridge.settings_writes + bridge.dll_writes
    h.fire('Button_Set_Checked', st.rows[2].chk)
    expect(st.modal_open == true, 'warning modal opened on tick ON')
    expect(st.entries[2].enabled == false, 'entry not enabled while modal open')
    expect(st.rows[2].chk.checked == 0, 'checkbox visually unchecked while modal open')
    expect(st.modal.title.text == 'TEXT_V2_DLL_WARN_TITLE', 'modal title ID')
    expect(st.modal.body.text == 'TEXT_V2_DLL_WARN_BODY', 'modal body ID')
    expect(st.modal.dont_show_lbl.text == 'TEXT_V2_DLL_WARN_DONT_SHOW', 'modal checkbox ID')
    expect(st.modal.confirm_btn.text == 'TEXT_V2_DLL_WARN_CONFIRM', 'modal Confirm ID')
    expect(st.modal.cancel_btn.text == 'TEXT_V2_DLL_WARN_CANCEL', 'modal Cancel ID')

    -- Clicking Cancel closes modal, leaves box unticked, writes nothing.
    h.fire('Button_Clicked', st.modal.cancel_btn)
    expect(st.modal_open == false, 'modal closed on Cancel')
    expect(st.entries[2].enabled == false and st.rows[2].chk.checked == 0, 'Cancel leaves entry unticked')
    expect(bridge.settings_writes + bridge.dll_writes == writes_before, 'Cancel writes nothing')

    -- Ticking Alpha ON again (engine flips check_state to 1 and fires Button_Clicked) + Confirm enables it.
    st.rows[2].chk.checked = 1
    h.fire('Button_Clicked', st.rows[2].chk)
    expect(st.modal_open == true, 'modal reopened on second tick ON')
    h.fire('Button_Clicked', st.modal.confirm_btn)
    expect(st.modal_open == false, 'modal closed on Confirm')
    expect(st.entries[2].enabled == true and st.entries[2].status == 'pending_on', 'Confirm enabled Alpha')
    expect(st.rows[2].chk.checked == 1, 'Alpha checkbox checked after Confirm')
    expect(st.rows[2].status_lbl.text == 'TEXT_V2_DLL_STATUS_PENDING_ON', 'Alpha status On - Pending Restart')
    -- Trailing Button_Clicked with check_state==1 after Confirm must be idempotent (no toggle-off).
    h.fire('Button_Clicked', st.rows[2].chk)
    expect(st.entries[2].enabled == true, 'idempotent trailing Button_Clicked keeps Alpha enabled')

    -- Unticking Alpha needs NO warning.
    h.fire('Button_Set_Unchecked', st.rows[2].chk)
    expect(st.modal_open == false, 'unticking needs no warning')
    expect(st.entries[2].enabled == false and st.entries[2].status == 'not_loaded', 'Alpha back to Not Loaded')

    -- Core engine stays locked ON on any click/uncheck attempt and never opens the third-party warning.
    h.fire('Button_Set_Unchecked', st.rows[1].chk)
    expect(st.modal_open == false, 'core uncheck never opens warning')
    expect(
        st.entries[1].enabled == true and st.entries[1].status == 'builtin',
        'core stays Built-in Always On after uncheck attempt'
    )
    expect(st.rows[1].chk.checked == 1, 'core checkbox stays checked')
    expect(st.rows[1].status_lbl.text == 'TEXT_V2_DLL_STATUS_BUILTIN', 'core status stays Built-in Always On')
end

local function verify_tab_switches_and_clones(h, scene, st)
    expect(st ~= nil and st.active_tab == 'mods', 'defaults to stock MODS tab')
    expect(scene.map.Mods_ListBox.hidden == false, 'stock mod list visible on MODS tab')
    expect(st.apply_btn.hidden == true, 'APPLY & RESTART hidden on MODS tab')

    -- Switch to DLL MODS tab.
    h.fire('Button_Clicked', st.tab_dlls_btn)
    expect(st.active_tab == 'dlls', 'switched to DLL MODS tab')
    expect(scene.map.Mods_ListBox.hidden == true, 'stock mod list hidden on DLL MODS tab')
    expect(st.apply_btn.hidden == false, 'APPLY & RESTART visible on DLL MODS tab')

    -- Repeated tab switches clone zero extra widgets and bind zero extra signals.
    local clones_after_dlls = #h.clones
    local sigs_after_dlls = #h.signals
    for _ = 1, 3 do
        h.fire('Button_Clicked', st.tab_mods_btn)
        h.fire('Button_Clicked', st.tab_dlls_btn)
    end
    expect(#h.clones == clones_after_dlls, 'repeated tab switches cloned zero extra widgets')
    expect(#h.signals == sigs_after_dlls, 'repeated tab switches bound zero extra signals')

    -- Verify every clone cleared User_ID, cleared inherited tooltip, and called Enable(true).
    for i = 1, #h.clones do
        expect(h.clones[i].user_id == nil, 'clone cleared user_id: ' .. h.clones[i].name)
        expect(h.clones[i].enabled == true, 'clone called Enable(true): ' .. h.clones[i].name)
        expect(h.clones[i].tooltip_cleared == true, 'clone cleared tooltip: ' .. h.clones[i].name)
    end
    -- Verify layout measured stock Mods_Group / Mods_ListBox / Confirm_Button bounds.
    expect(math.abs(st.layout.list_x - 0.05) < 0.001, 'measured list_x from Mods_ListBox')
    expect(math.abs(st.layout.list_w - 0.90) < 0.001, 'measured list_w from Mods_ListBox')
    expect(math.abs(st.layout.apply_btn.y - 0.85) < 0.001, 'measured footer_y from Confirm_Button')
end

local function test_mod_manager_tabs_warning_and_badges()
    local labels = load_tsv_labels('mod/Data/Text/V2_ModSettings.tsv')
    expect(labels.TEXT_V2_DLL_WARN_TITLE == 'ENABLE CODE MOD?', 'TSV approved warning title')
    local expected_body = "This mod runs the mod maker's own program code on your computer. "
        .. 'Only turn it on if you trust the author. '
        .. 'A broken mod can crash the game or harm your files.'
    expect(labels.TEXT_V2_DLL_WARN_BODY == expected_body, 'TSV approved warning body verbatim')
    expect(labels.TEXT_V2_DLL_WARN_DONT_SHOW == 'Do not show this again', 'TSV approved checkbox label')
    expect(labels.TEXT_V2_DLL_WARN_CONFIRM == 'CONFIRM', 'TSV approved stock-capitals CONFIRM button')
    expect(labels.TEXT_V2_DLL_WARN_CANCEL == 'CANCEL', 'TSV approved stock-capitals CANCEL button')

    local dll_state = ModStore.json_encode({
        is_test_kit = false,
        discovered = {
            {
                mod_id = 'ws_alpha',
                workshop_id = '111111',
                name = 'Alpha Tactics DLL',
                version = '1.2',
                sha256 = 'sha_alpha_v1',
                loaded = false,
                status = 'not_loaded',
            },
            {
                mod_id = 'ws_crash',
                workshop_id = '222222',
                name = 'Crashy Mod',
                version = '0.4',
                sha256 = 'sha_crash',
                loaded = false,
                status = 'crashed_auto_disabled',
            },
            {
                mod_id = 'ws_updated',
                workshop_id = '333333',
                name = 'Updated Mod',
                version = '2.0',
                sha256 = 'sha_new_hash',
                loaded = false,
                status = 'not_loaded',
            },
            {
                mod_id = 'ws_incompat',
                workshop_id = '444444',
                name = 'Old Build Mod',
                version = '0.1',
                sha256 = 'sha_old',
                loaded = false,
                status = 'incompatible_build',
            },
            {
                mod_id = 'ws_zeta',
                workshop_id = '555555',
                name = 'Zeta Helper DLL',
                version = '1.0',
                sha256 = 'sha_zeta',
                loaded = false,
                status = 'not_loaded',
            },
        },
        persisted = {
            mods = {
                {
                    mod_id = 'ws_updated',
                    workshop_id = '333333',
                    enabled = true,
                    sha256 = 'sha_old_hash',
                    status = 'loaded',
                },
            },
        },
    })
    local init_settings = ModStore.json_encode({
        schema = 1,
        ui = { do_not_show_dll_warning = false },
        mods = { kept_mod = { audio = 50 } },
    })
    local bridge = make_mock_bridge(init_settings, dll_state)
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()

    local h = make_gui_harness()
    local scene = h.make_scene()
    expect(DllUI.attach(scene), 'attach V2_DllModsUI')
    local clones_after_attach = #h.clones
    local sigs_after_attach = #h.signals
    expect(DllUI.attach(scene), 'double attach idempotent')
    expect(#h.clones == clones_after_attach, 'double attach cloned zero widgets')
    expect(#h.signals == sigs_after_attach, 'double attach bound zero extra signals')

    local st = DllUI.get_active_state()
    verify_tab_switches_and_clones(h, scene, st)

    -- Verify defaults: row 1 is core engine BUILT-IN (ALWAYS ON); workshop DLLs DISABLED + badges rendered cleanly.
    expect(#st.entries == 6, 'core + 5 discovered entries')
    expect(st.entries[1].mod_id == 'tgwv2_core', 'core entry listed FIRST')
    expect(st.entries[1].name == 'The Great War V2 Engine', 'core entry exact name')
    expect(st.entries[1].enabled == true and st.entries[1].status == 'builtin', 'core built-in & always on')
    expect(st.rows[1].chk.checked == 1, 'core checkbox checked')
    expect(st.rows[1].status_lbl.text == 'TEXT_V2_DLL_STATUS_BUILTIN', 'core status Built-in (Always On)')
    -- Clicking built-in core row keeps it checked ON and never opens third-party warning modal.
    h.fire('Button_Set_Checked', st.rows[1].chk)
    expect(st.modal_open == false and st.entries[1].enabled == true, 'core row locked ON, no modal')
    expect(st.rows[1].chk.checked == 1, 'core checkbox remains checked after click')
    -- Named third-party crash notice is visible on DLL MODS tab using stock templates (no bespoke tint).
    expect(st.notice_lbl.hidden == false, 'named third-party crash notice shown on DLL MODS tab')
    expect(
        st.notice_lbl.text == 'TEXT_V2_DLL_NOTICE_MOD_CRASH:Crashy Mod',
        'named third-party crash notice names Crashy Mod'
    )
    expect(st.notice_bg.tint_called == false, 'notice background reuses stock template without bespoke tint')

    -- Alpha Tactics DLL is row 2 (alphabetical) and starts DISABLED.
    expect(st.entries[2].mod_id == 'ws_alpha' and st.entries[2].enabled == false, 'workshop DLL starts off')
    expect(st.rows[2].chk.checked == 0, 'workshop DLL checkbox unchecked')
    expect(st.rows[2].status_lbl.text == 'TEXT_V2_DLL_STATUS_NOT_LOADED', 'workshop DLL status Not Loaded')

    -- Crash auto-disabled, incompatible build, updated-reconfirm badges.
    expect(st.entries[3].mod_id == 'ws_crash' and st.entries[3].enabled == false, 'crashy mod disabled')
    expect(st.rows[3].status_lbl.text == 'TEXT_V2_DLL_STATUS_CRASHED', 'crash badge rendered')
    expect(st.entries[4].mod_id == 'ws_incompat' and st.entries[4].enabled == false, 'incompat disabled')
    expect(st.rows[4].status_lbl.text == 'TEXT_V2_DLL_STATUS_INCOMPATIBLE', 'incompatible badge rendered')
    expect(st.entries[5].mod_id == 'ws_updated' and st.entries[5].enabled == false, 'updated forced off')
    expect(st.rows[5].status_lbl.text == 'TEXT_V2_DLL_STATUS_UPDATED', 'updated-reconfirm badge rendered')

    -- Incompatible build stays unchecked when clicked.
    h.fire('Button_Set_Checked', st.rows[4].chk)
    expect(st.modal_open == false and st.entries[4].enabled == false, 'incompatible build blocked')
    expect(st.rows[4].chk.checked == 0, 'incompatible build stays unchecked')

    verify_warning_modal_interactions(h, st, bridge)

    -- Ticking Alpha ON with "Do not show this again" + Confirm persists pref and skips later modals.
    h.fire('Button_Set_Checked', st.rows[2].chk)
    expect(st.modal_open == true, 'modal open before dont_show')
    expect(
        st.modal.backdrop.tint_called == false and st.modal.panel.tint_called == false,
        'warning modal uses stock look without custom tints'
    )
    expect(st.modal.cancel_btn.template == 'Cancel_Button', 'warning Cancel button reuses stock Cancel_Button')
    h.fire('Button_Set_Checked', st.modal.dont_show_chk)
    expect(st.modal_dont_show == true and st.modal.dont_show_chk.checked == 1, 'dont_show ticked')
    h.fire('Button_Clicked', st.modal.confirm_btn)
    expect(st.ui_prefs.do_not_show_dll_warning == true, 'ui_prefs updated')
    expect(bridge.settings_writes == 1, 'mod_settings.json saved on Confirm with dont_show')
    local saved_doc = ModStore.json_decode(bridge.settings_json)
    expect(
        saved_doc and saved_doc.ui.do_not_show_dll_warning == true and saved_doc.mods.kept_mod.audio == 50,
        'mod_settings.json saved do_not_show_dll_warning while preserving existing mods'
    )

    -- Subsequent tick ON (Zeta Helper DLL, row 6) skips modal immediately!
    h.fire('Button_Set_Checked', st.rows[6].chk)
    expect(st.modal_open == false, 'modal skipped after Do not show this again')
    expect(st.entries[6].enabled == true and st.entries[6].status == 'pending_on', 'Zeta enabled directly')

    -- Check zero dangerous C++ API calls.
    expect(h.remove_all_calls == 0, 'never called Remove_All_Children')
    expect(h.unregister_calls == 0, 'never called Unregister_GUI_Event_Signal')
    expect(h.set_check_state_calls == 0, 'never called Set_Check_State')

    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function verify_persisted_status_preservation()
    -- Persisted statuses (e.g. crashed_auto_disabled, loaded) must not be shadowed when
    -- C++ discovery omits status or reports generic not_loaded.
    local live_disc = {
        { mod_id = 'pers_crash', workshop_id = '950', name = 'Pers Crash', version = '1.0', sha256 = 'hc' },
        {
            mod_id = 'pers_loaded',
            workshop_id = '951',
            name = 'Pers Loaded',
            version = '1.0',
            sha256 = 'hl',
            status = 'not_loaded',
        },
    }
    ModStore.set_bridge(make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = false,
            discovered = live_disc,
            persisted = {
                mods = {
                    {
                        mod_id = 'pers_crash',
                        workshop_id = '950',
                        enabled = false,
                        sha256 = 'hc',
                        status = 'crashed_auto_disabled',
                    },
                    {
                        mod_id = 'pers_loaded',
                        workshop_id = '951',
                        enabled = true,
                        sha256 = 'hl',
                        status = 'loaded',
                    },
                },
            },
        })
    ))
    local live_entries = ModStore.load_dll_entries()
    expect(
        live_entries[2].mod_id == 'pers_crash' and live_entries[2].status == 'crashed_auto_disabled',
        'omitted disc.status preserves persisted crashed_auto_disabled'
    )
    expect(
        live_entries[3].mod_id == 'pers_loaded'
            and live_entries[3].enabled == true
            and live_entries[3].loaded == true
            and live_entries[3].status == 'loaded',
        'generic not_loaded disc.status preserves persisted loaded state'
    )
end

local function test_persisted_core_disabled_and_all_status_badges()
    local statuses = {
        'missing_dependency',
        'dependency_cycle',
        'load_failed',
        'init_failed',
    }
    local discovered = {}
    for i = 1, #statuses do
        discovered[i] = {
            mod_id = 'st_' .. tostring(i),
            workshop_id = tostring(900 + i),
            name = 'Status Mod ' .. tostring(i),
            version = '1.0',
            sha256 = 'h' .. tostring(i),
            loaded = false,
            status = statuses[i],
        }
    end
    local bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({
            discovered = discovered,
            persisted = {
                mods = {
                    {
                        mod_id = 'tgwv2_core',
                        workshop_id = '0',
                        enabled = false,
                        sha256 = '',
                        status = 'pending_off',
                    },
                },
            },
        })
    )
    ModStore.set_bridge(bridge)
    local entries = ModStore.load_dll_entries()
    expect(
        entries[1].mod_id == 'tgwv2_core' and entries[1].enabled == true and entries[1].status == 'builtin',
        'persisted core=false in third-party list is ignored; core stays always on'
    )
    entries[1].enabled = false
    entries[1].status = 'pending_off'
    local ok_save = ModStore.save_dll_entries(entries)
    expect(ok_save == true, 'save_dll_entries succeeds when normalizing core')
    local saved_list = ModStore.json_decode(bridge.dll_list_json)
    expect(
        saved_list
            and saved_list.mods[1].mod_id == 'tgwv2_core'
            and saved_list.mods[1].enabled == true
            and saved_list.mods[1].status == 'loaded',
        'serialize_dll_entries never persists tgwv2_core enabled=false'
    )
    for i = 1, #statuses do
        expect(entries[i + 1].status == statuses[i], 'status preserved: ' .. statuses[i])
        expect(DllUI.STATUS_LABELS[statuses[i]] ~= nil, 'TSV mapping exists for ' .. statuses[i])
    end
    verify_persisted_status_preservation()
    -- Spoofed Workshop manifest declaring mod_id='tgwv2_core' with non-zero workshop_id must NOT hijack core row.
    ModStore.set_bridge(make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = false,
            core_loaded = true,
            discovered = {
                {
                    mod_id = 'tgwv2_core',
                    workshop_id = '999999',
                    name = 'Spoofed Core',
                    version = '9.9',
                    sha256 = 'h_spoof',
                },
            },
            persisted = {
                mods = {
                    {
                        mod_id = 'tgwv2_core',
                        workshop_id = '999999',
                        enabled = false,
                        sha256 = 'h_spoof',
                        status = 'not_loaded',
                    },
                },
            },
        })
    ))
    local spoof_entries = ModStore.load_dll_entries()
    expect(#spoof_entries == 2, 'spoofed core listed separately, not merged into row 1')
    expect(
        spoof_entries[1].mod_id == 'tgwv2_core'
            and spoof_entries[1].workshop_id == '0'
            and spoof_entries[1].enabled == true,
        'row 1 remains genuine core engine enabled by default'
    )
    expect(
        spoof_entries[2].mod_id == 'tgwv2_core'
            and spoof_entries[2].workshop_id == '999999'
            and spoof_entries[2].enabled == false,
        'spoofed workshop_id=999999 stays disabled workshop row'
    )
    ModStore.set_bridge(nil)
end

local function attach_with_stock_counter(h, label)
    DllUI._reset_for_test()
    local scene = h.make_scene()
    local counter = { calls = 0 }
    expect(
        DllUI.attach(scene, {
            is_test_kit = false,
            stock_confirm_fn = function()
                counter.calls = counter.calls + 1
                return true
            end,
        }),
        label
    )
    return DllUI.get_active_state(), counter
end

local function test_apply_and_restart_policies()
    local labels = load_tsv_labels('mod/Data/Text/V2_ModSettings.tsv')
    expect(labels.TEXT_V2_DLL_QUIT_NOTICE ~= nil and #labels.TEXT_V2_DLL_QUIT_NOTICE > 10, 'quit notice text')

    -- 1. Stock restart preferred when stock_confirm_fn succeeds (never calls steam bridge).
    local bridge = make_mock_bridge(nil, ModStore.json_encode({ is_test_kit = false, discovered = {} }))
    ModStore.set_bridge(bridge)
    local h = make_gui_harness()
    local st, stock = attach_with_stock_counter(h, 'attach with stock_confirm_fn')
    h.fire('Button_Clicked', st.tab_dlls_btn)
    h.fire('Button_Clicked', st.apply_btn)
    expect(st.last_restart_mode == 'stock_restart', 'preferred stock_restart')
    expect(stock.calls == 1, 'stock_confirm_fn invoked once')
    expect(bridge.restart_calls == 0, 'bridge.Request_Restart skipped when stock_restart succeeded')
    expect(bridge.dll_writes == 1, 'enabled_dlls.json written before restart')
    local written = ModStore.json_decode(bridge.dll_list_json)
    expect(
        written and type(written.mods) == 'table' and written.mods[1].mod_id == 'tgwv2_core',
        'saved core entry'
    )

    -- 2. Live player install (non-test-kit, SetupEmptyUI path with nil quit_fn) invokes bridge.Request_Restart.
    DllUI._reset_for_test()
    local scene2 = h.make_scene()
    expect(DllUI.attach(scene2, { is_test_kit = false }), 'attach live SetupEmptyUI path without quit_fn')
    local st2_live = DllUI.get_active_state()
    h.fire('Button_Clicked', st2_live.tab_dlls_btn)
    h.fire('Button_Clicked', st2_live.apply_btn)
    expect(st2_live.last_restart_mode == 'steam_restart', 'live non-test-kit calls bridge.Request_Restart')
    expect(bridge.restart_calls == 1, 'bridge.Request_Restart invoked on live APPLY AND RESTART')

    local quit_calls = 0
    DllUI._reset_for_test()
    local scene2b = h.make_scene()
    expect(
        DllUI.attach(scene2b, {
            is_test_kit = false,
            quit_fn = function()
                quit_calls = quit_calls + 1
                return true
            end,
        }),
        'attach non-test-kit with quit_fn'
    )
    local st2 = DllUI.get_active_state()
    h.fire('Button_Clicked', st2.tab_dlls_btn)
    h.fire('Button_Clicked', st2.apply_btn)
    expect(st2.last_restart_mode == 'steam_restart', 'fell back to steam_restart with quit_fn')
    expect(bridge.restart_calls == 2, 'bridge.Request_Restart invoked with optional quit_fn too')
    expect(quit_calls == 1, 'quit_fn invoked cleanly alongside steam_restart')

    -- 3. CRITICAL SAFETY: TEST kit NEVER calls bridge.Request_Restart -> returns quit_notice & opens DialogBox.
    bridge.restart_calls = 0
    h.dialogs = {}
    DllUI._reset_for_test()
    local bridge_tk = make_mock_bridge(nil, ModStore.json_encode({ is_test_kit = true, discovered = {} }))
    ModStore.set_bridge(bridge_tk)
    local scene3 = h.make_scene()
    expect(DllUI.attach(scene3, { quit_fn = function() end }), 'attach reading is_test_kit=true from bridge')
    local st3 = DllUI.get_active_state()
    h.fire('Button_Clicked', st3.tab_dlls_btn)
    h.fire('Button_Clicked', st3.apply_btn)
    expect(st3.last_restart_mode == 'quit_notice', 'TEST kit returns quit_notice')
    expect(bridge_tk.restart_calls == 0, 'TEST kit NEVER invokes bridge.Request_Restart / steam://')
    expect(
        #h.dialogs == 1 and h.dialogs[1].CaptionText == 'TEXT_V2_DLL_QUIT_NOTICE',
        'quit notice dialog shown'
    )

    -- Also verify direct Store.request_restart safety guard.
    expect(ModStore.request_restart({ is_test_kit = true }) == 'quit_notice', 'direct test_kit guard')
    expect(bridge_tk.restart_calls == 0, 'direct guard never touched Request_Restart')

    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_save_failures_and_pagination()
    -- 1. nil/false returns from Settings_Write and DLL_List_Write must fail closed (never treated as success).
    local nil_bridge = {
        Settings_Read = function()
            return nil
        end,
        Settings_Write = function()
            return nil
        end,
        DLL_State_Read = function()
            return ModStore.json_encode({ is_test_kit = false, core_loaded = false, discovered = {} })
        end,
        DLL_List_Write = function()
            return nil
        end,
        Request_Restart = function()
            return true
        end,
    }
    ModStore.set_bridge(nil_bridge)
    local ok_s, err_s = ModStore.save_ui_prefs({ do_not_show_dll_warning = true })
    expect(not ok_s and err_s == 'write_failed', 'nil Settings_Write rejected as write_failed')
    local ok_d, err_d = ModStore.save_dll_entries({})
    expect(not ok_d and err_d == 'write_failed', 'nil DLL_List_Write rejected as write_failed')

    -- 2. apply_and_restart aborts restart and shows TEXT_V2_DLL_SAVE_FAILED on write failure.
    local h = make_gui_harness()
    local st, stock = attach_with_stock_counter(h, 'attach with failing write bridge')
    expect(st.entries[1].loaded == false, 'core_loaded=false reflected in core entry')
    h.fire('Button_Clicked', st.tab_dlls_btn)
    h.fire('Button_Clicked', st.apply_btn)
    expect(st.last_restart_mode == 'save_failed', 'apply_and_restart aborted with save_failed')
    expect(st.last_save_error == 'write_failed', 'last_save_error recorded')
    expect(stock.calls == 0, 'restart callback never invoked on save failure')
    expect(
        #h.dialogs == 1 and h.dialogs[1].CaptionText == 'TEXT_V2_DLL_SAVE_FAILED',
        'save failure dialog shown instead of quit notice'
    )

    -- 3. Pagination across 15 entries (core + 14 workshop mods -> 2 pages of 10 + 5).
    local many_disc = {}
    for i = 1, 14 do
        many_disc[i] = {
            mod_id = string.format('ws_mod_%02d', i),
            workshop_id = tostring(2000 + i),
            name = string.format('Workshop Mod %02d', i),
            version = '1.0',
            sha256 = 'sha' .. tostring(i),
        }
    end
    local paged_bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({ is_test_kit = true, core_loaded = true, discovered = many_disc })
    )
    ModStore.set_bridge(paged_bridge)
    DllUI._reset_for_test()
    local scene_p = h.make_scene()
    expect(DllUI.attach(scene_p), 'attach with 15 entries')
    local stp = DllUI.get_active_state()
    h.fire('Button_Clicked', stp.tab_dlls_btn)
    expect(stp.page == 1 and stp.page_lbl.hidden == false, 'pager visible on 15 entries')
    expect(stp.rows[1].entry_idx == 1 and stp.rows[10].entry_idx == 10, 'page 1 shows entries 1..10')
    h.fire('Button_Clicked', stp.next_btn)
    expect(stp.page == 2, 'Next advanced to page 2')
    expect(stp.rows[1].entry_idx == 11 and stp.rows[5].entry_idx == 15, 'page 2 shows entries 11..15')
    expect(stp.rows[6].bg.hidden == true, 'unused page 2 rows hidden')
    h.fire('Button_Clicked', stp.prev_btn)
    expect(stp.page == 1 and stp.rows[1].entry_idx == 1, 'Prev returned to page 1')

    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_client_spec_persistence()
    local UI = require('UI.V2_ModSettingsUI')
    local env = getfenv(0)
    local orig_pggame = env.PGGame
    local net_sent = 0
    env.PGGame = {
        Register_Network_Message_Handler = function() end,
        Server_Send_Network_Message = function()
            net_sent = net_sent + 1
        end,
    }
    local init_json = ModStore.json_encode({
        schema = 1,
        ui = { do_not_show_dll_warning = true },
        mods = {
            client_only_mod = { timer = 210 },
            second_client_mod = { flag = true },
        },
    })
    local bridge = make_mock_bridge(init_json, nil)
    ModStore.set_bridge(bridge)
    UI._reset_for_test()
    UI.init_client({})
    local ok = env.ModSettings.Register({
        mod_id = 'client_only_mod',
        title = 'Client Mod',
        order = 1,
        settings = {
            { key = 'timer', type = 'int', label = 'Timer', default = 90, min = 30, max = 300, step = 15 },
        },
    })
    expect(ok == true, 'client spec registered')
    expect(env.ModSettings.Get('client_only_mod', 'timer') == 210, 'client spec loaded persisted value 210')
    env.ModSettings.Set('client_only_mod', 'timer', 240)
    expect(net_sent == 1, 'PGGame.Server_Send_Network_Message was present and called')
    expect(
        bridge.settings_writes == 1,
        'client-only spec Set STILL persisted via ModStore when PGGame.Server_Send_Network_Message is bound'
    )
    -- Mutate live value in memory without rewriting bridge to prove registering a 2nd mod does NOT clobber mod 1.
    bridge.settings_json = init_json
    local ok2 = env.ModSettings.Register({
        mod_id = 'second_client_mod',
        title = 'Second Mod',
        order = 2,
        settings = {
            { key = 'flag', type = 'bool', label = 'Flag', default = false },
        },
    })
    expect(ok2 == true, 'second client spec registered')
    expect(
        env.ModSettings.Get('second_client_mod', 'flag') == true,
        'second spec loaded its own persisted value'
    )
    expect(
        env.ModSettings.Get('client_only_mod', 'timer') == 240,
        'registering second spec did NOT overwrite live value of first spec'
    )
    -- Repeated init_client calls (e.g. re-opening Options) must not re-read ModStore or clobber live edits.
    local reads_before_reinit = bridge.settings_reads
    UI.init_client({})
    UI.init_client({})
    expect(bridge.settings_reads == reads_before_reinit, 'repeated init_client skips redundant Settings_Read')
    expect(
        env.ModSettings.Get('client_only_mod', 'timer') == 240,
        'repeated init_client preserved live in-memory setting value'
    )

    -- Batch init_client across 3 freshly queued client mods must read Settings_Read ONCE (not once per mod).
    UI._reset_for_test()
    bridge.settings_reads = 0
    bridge.settings_json = ModStore.json_encode({
        schema = 1,
        ui = { do_not_show_dll_warning = false },
        mods = {
            batch_a = { flag = true },
            batch_b = { flag = true },
            batch_c = { flag = true },
        },
    })
    env.ModSettingsPending = {
        {
            mod_id = 'batch_a',
            title = 'A',
            order = 1,
            settings = { { key = 'flag', type = 'bool', label = 'F', default = false } },
        },
        {
            mod_id = 'batch_b',
            title = 'B',
            order = 2,
            settings = { { key = 'flag', type = 'bool', label = 'F', default = false } },
        },
        {
            mod_id = 'batch_c',
            title = 'C',
            order = 3,
            settings = { { key = 'flag', type = 'bool', label = 'F', default = false } },
        },
    }
    UI.init_client({})
    expect(bridge.settings_reads == 1, 'init_client batches ModStore Settings_Read to 1 call across 3 mods')
    expect(
        env.ModSettings.Get('batch_a', 'flag') == true
            and env.ModSettings.Get('batch_b', 'flag') == true
            and env.ModSettings.Get('batch_c', 'flag') == true,
        'all 3 batched client mods received persisted values'
    )
    env.PGGame = orig_pggame
    ModStore.set_bridge(nil)
    UI._reset_for_test()
end

local function test_core_only_mount_and_no_ui_host()
    local env = getfenv(0)
    local h = make_gui_harness()
    -- 1. No-UI-host (no TGWV2 bridge): SetupEmptyUI Load_User_UI_File leaves stock Mod Manager untouched.
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
    env.TGWV2 = nil
    ---@type fun(path: string): (function?, string?)
    local orig_loadfile = env.loadfile
    local orig_pg_import = env.PG_Import
    local orig_script_root = env.ScriptRootPath
    local orig_load_ui = env.Load_User_UI_File
    env.PG_Import = function()
        return {}
    end
    env.ScriptRootPath = 'stub/'
    local chunk, err = orig_loadfile('mod/Data/luaversions/current/lua/SetupEmptyUI.lua')
    expect(type(chunk) == 'function', 'load SetupEmptyUI.lua: ' .. tostring(err))
    if chunk then
        chunk()
    end
    env.loadfile = function(_)
        return function() end
    end
    local scene_no_host = h.make_scene()
    env.Load_User_UI_File('UI_ModManager_Scene', scene_no_host)
    expect(#h.clones == 0 and #h.signals == 0, 'no-UI-host leaves stock Mod Manager untouched')
    expect(DllUI.get_active_state() == nil, 'no-UI-host does not mount V2_DllModsUI')

    -- 2. Core-only (TGWV2 present, zero third-party mods, no prior Options/General visit): mounts cleanly.
    local core_only_state = ModStore.json_encode({
        is_test_kit = false,
        core_loaded = true,
        core_crash_stopped = false,
        discovered = {},
        persisted = { mods = {} },
    })
    env.TGWV2 = make_mock_bridge(nil, core_only_state)
    local scene_core = h.make_scene()
    env.Load_User_UI_File('UI_ModManager_Scene', scene_core)
    local st = DllUI.get_active_state()
    expect(st ~= nil and st.active_tab == 'mods', 'core-only mounts V2_DllModsUI on UI_ModManager_Scene')
    h.fire('Button_Clicked', st.tab_dlls_btn)
    expect(#st.entries == 1 and st.entries[1].mod_id == 'tgwv2_core', 'core-only shows built-in core row')
    expect(
        st.rows[1].chk.checked == 1 and st.rows[1].status_lbl.text == 'TEXT_V2_DLL_STATUS_BUILTIN',
        'core-only Built-in Always On'
    )
    expect(st.notice_lbl.hidden == true, 'core-only healthy hides crash notice banner')
    env.TGWV2 = nil
    env.loadfile = orig_loadfile
    env.PG_Import = orig_pg_import
    env.ScriptRootPath = orig_script_root
    env.Load_User_UI_File = orig_load_ui
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_crash_stop_notices_and_plain_tsv()
    local h = make_gui_harness()
    -- 1. Own crash safety stop fired: openly shows switched-off state, NEVER Always On, with in-UI reset button.
    local core_reset_calls = 0
    local core_stop_bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = false,
            core_loaded = false,
            core_crash_stopped = true,
            discovered = {},
            persisted = { mods = {} },
        })
    )
    core_stop_bridge.Core_Reset_Crash_Stop = function()
        core_reset_calls = core_reset_calls + 1
        return true
    end
    ModStore.set_bridge(core_stop_bridge)
    DllUI._reset_for_test()
    local scene_stop = h.make_scene()
    expect(DllUI.attach(scene_stop), 'attach when own crash stop fired')
    local st_stop = DllUI.get_active_state()
    h.fire('Button_Clicked', st_stop.tab_dlls_btn)
    expect(
        st_stop.entries[1].enabled == false and st_stop.entries[1].status == 'core_crashed_off',
        'core crashed off state'
    )
    expect(st_stop.rows[1].chk.checked == 0, 'core checkbox unchecked when own crash stop fired')
    expect(
        st_stop.rows[1].status_lbl.text == 'TEXT_V2_DLL_STATUS_CORE_CRASHED',
        'never shows Always On after own crash stop'
    )
    expect(
        st_stop.notice_lbl.hidden == false and st_stop.notice_lbl.text == 'TEXT_V2_DLL_NOTICE_CORE_CRASH',
        'own crash stop notice shown'
    )
    expect(
        st_stop.core_reset_btn.hidden == false and st_stop.core_reset_btn.text == 'TEXT_V2_DLL_CORE_RESET',
        'core reset button visible when crash stopped'
    )
    h.fire('Button_Set_Checked', st_stop.rows[1].chk)
    expect(
        st_stop.modal_open == false and st_stop.rows[1].chk.checked == 0,
        'clicking crashed core stays unchecked, no warning'
    )
    -- Clicking Try Again Next Launch clears client_disabled and marks core On after restart.
    h.fire('Button_Clicked', st_stop.core_reset_btn)
    expect(core_reset_calls == 1, 'Core_Reset_Crash_Stop invoked')
    expect(st_stop.meta.core_crash_stopped == false, 'core_crash_stopped cleared after reset')
    expect(st_stop.core_reset_btn.hidden == true, 'core reset button hidden after reset')
    expect(
        st_stop.entries[1].enabled == true and st_stop.entries[1].status == 'pending_on',
        'core pending_on after reset'
    )
    expect(
        st_stop.rows[1].status_lbl.text == 'TEXT_V2_DLL_STATUS_PENDING_ON',
        'core row shows On after restart'
    )

    -- 2. Unknown-culprit third-party crash: all other mods paused, notice shown, core stays Built-in Always On.
    local unk_bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = false,
            core_loaded = true,
            core_crash_stopped = false,
            discovered = {
                {
                    mod_id = 'other_a',
                    workshop_id = '201',
                    name = 'Other Add-On',
                    version = '1.0',
                    sha256 = 'ha',
                },
            },
            persisted = {
                mods = {
                    {
                        mod_id = 'other_a',
                        workshop_id = '201',
                        enabled = false,
                        sha256 = 'ha',
                        status = 'other_mods_crash_paused',
                    },
                },
            },
        })
    )
    unk_bridge.Mod_Call = function(mid, hname, arg)
        return mid .. ':' .. hname .. ':' .. tostring(arg or '')
    end
    ModStore.set_bridge(unk_bridge)
    local hook_res = ModStore.call_mod_hook('core_lib', 'echo', 'v2')
    expect(hook_res == 'core_lib:echo:v2', 'ModStore.call_mod_hook forwards to bridge.Mod_Call')
    DllUI._reset_for_test()
    local scene_unk = h.make_scene()
    expect(DllUI.attach(scene_unk), 'attach on unknown-culprit crash')
    local st_unk = DllUI.get_active_state()
    h.fire('Button_Clicked', st_unk.tab_dlls_btn)
    expect(
        st_unk.rows[1].chk.checked == 1 and st_unk.rows[1].status_lbl.text == 'TEXT_V2_DLL_STATUS_BUILTIN',
        'core stays ON on unknown third-party crash'
    )
    expect(
        st_unk.rows[2].chk.checked == 0 and st_unk.rows[2].status_lbl.text == 'TEXT_V2_DLL_STATUS_OTHER_PAUSED',
        'other mod paused'
    )
    expect(
        st_unk.notice_lbl.hidden == false and st_unk.notice_lbl.text == 'TEXT_V2_DLL_NOTICE_UNKNOWN_CRASH',
        'unknown-culprit notice shown'
    )

    -- 3. Verify TSV player-facing strings are plain words with no file names or abbreviations.
    local f = io.open('mod/Data/Text/V2_ModSettings.tsv', 'r')
    expect(f ~= nil, 'open V2_ModSettings.tsv')
    if not f then
        return
    end
    local content = f:read('*a')
    f:close()
    for line in string.gmatch(content, '[^\r\n]+') do
        local key, val = string.match(line, '^(TEXT_V2_DLL_%S+)\t(.+)$')
        if key and key ~= 'TEXT_V2_DLL_TAB_DLLS' then
            expect(not string.find(val, '%.json'), 'no .json filename in ' .. key)
            expect(not string.find(val, '%.dll'), 'no .dll filename in ' .. key)
            expect(not string.find(val, '%.txt'), 'no .txt filename in ' .. key)
            expect(not string.find(val, 'DLL'), 'no DLL abbreviation in ' .. key)
            expect(not string.find(val, '%f[%a]Prev%f[%A]'), 'no Prev abbreviation in ' .. key)
        end
    end
    expect(
        string.find(content, "mod maker's own program code"),
        'warning states plainly it runs native program code'
    )

    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_real_stock_modmanager_bui_widgets()
    -- Build a scene matching real stock UI_MODMANAGER_SCENE.BUI + nested UI_MODLIST_ENTRY.BUI names.
    local h = make_gui_harness()
    local base_scene = h.make_scene()
    local map = {}
    local function mk(name, rect)
        local n = base_scene.map.Confirm_Button:Clone(base_scene.map.Mods_Group, name)
        n.world_rect = rect
        n.hidden = false
        map[name] = n
        return n
    end
    map.Mods_Group = base_scene.map.Mods_Group
    map.ShadedBG = base_scene.map.ShadedBG
    map.Black_BG = base_scene.map.Black_BG
    map.Quad_1 = mk('Quad_1')
    map.ModReference_Center_Quad = mk('ModReference_Center_Quad')
    map.ModReference_Button_Text = mk('ModReference_Button_Text')
    map.ModList = mk('ModList', { x = 0.14, y = 0.24, width = 0.44, height = 0.50 })
    map.ModListColumnHeaders_Group = mk('ModListColumnHeaders_Group')
    map.ModDetails_Group = mk('ModDetails_Group')
    map.MoveUp_Button = mk('MoveUp_Button')
    map.MoveDown_Button = mk('MoveDown_Button')
    map.Refresh_Button = mk('Refresh_Button')
    map.ModsFolder_Button = mk('ModsFolder_Button')
    map.ModsFolder_Text = mk('ModsFolder_Text')
    map.Workshop_Button = mk('Workshop_Button')
    map.Workshop_Button.hidden = true
    map.ModListStatusTypes_Groups = mk('ModListStatusTypes_Groups')
    map.ModListLegalText = mk('ModListLegalText')
    map.ModlistColumnHeaderSeparator_Quad = mk('ModlistColumnHeaderSeparator_Quad')
    map.ModStatusIcon_Loaded_Quad = mk('ModStatusIcon_Loaded_Quad', {
        x = 0.16,
        y = 0.80,
        width = 0.017,
        height = 0.026,
    })
    map.ModStatusIcon_OnRestart_Quad = mk('ModStatusIcon_OnRestart_Quad', {
        x = 0.18,
        y = 0.80,
        width = 0.017,
        height = 0.026,
    })
    map.ModStatusIcon_OffRestart_Quad = mk('ModStatusIcon_OffRestart_Quad', {
        x = 0.19,
        y = 0.80,
        width = 0.017,
        height = 0.026,
    })
    map.ModStatusIcon_NotLoaded_Quad = mk('ModStatusIcon_NotLoaded_Quad', {
        x = 0.20,
        y = 0.80,
        width = 0.017,
        height = 0.026,
    })
    map.ModStatusHeader_Text = mk('ModStatusHeader_Text', { x = 0.15, y = 0.20, width = 0.04, height = 0.03 })
    map.ModNameHeader_Text = mk('ModNameHeader_Text', { x = 0.20, y = 0.20, width = 0.20, height = 0.03 })
    map.ModTypeHeader_Text = mk('ModTypeHeader_Text', { x = 0.50, y = 0.20, width = 0.08, height = 0.03 })
    map.ModDetailsTitle_Text = mk('ModDetailsTitle_Text')
    map.ModDetailsAuthor_Text = mk('ModDetailsAuthor_Text')
    map.ModDetailsType_Text = mk('ModDetailsType_Text')
    map.ModDetailsSeparator_Quad = mk('ModDetailsSeparator_Quad')
    map.ModDetailsDescription_Text = mk('ModDetailsDescription_Text')
    map.Button_ModReference = mk('Button_ModReference')
    map.Confirm_Button = mk('Confirm_Button', { x = 0.64, y = 0.80, width = 0.20, height = 0.05 })
    map.Cancel_Button = mk('Cancel_Button', { x = 0.42, y = 0.80, width = 0.20, height = 0.05 })
    -- Simulate Mods_Group mid-Anim_On slide-in (y=0.202 instead of settled 0.104) at attach() time.
    map.Mods_Group.world_rect = { x = 0.10, y = 0.202, width = 0.80, height = 0.80 }
    local stock_scene = { valid = true }
    function stock_scene.Get_Local_Component(_, name)
        return map[name]
    end
    function stock_scene:Is_Valid()
        return self.valid
    end

    local bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = false,
            core_loaded = true,
            core_crash_stopped = false,
            discovered = {
                {
                    mod_id = 'example_broken',
                    workshop_id = '2001',
                    name = 'Example Broken Add-On',
                    version = '1.0',
                    sha256 = 'hb',
                    status = 'init_failed',
                },
                {
                    mod_id = 'example_hello',
                    workshop_id = '2002',
                    name = 'Example Hello Add-On',
                    version = '1.0',
                    sha256 = 'hh',
                },
            },
            persisted = { mods = {} },
        })
    )
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()
    expect(DllUI.attach(stock_scene), 'attach to real UI_MODMANAGER_SCENE.BUI tree')
    local st = DllUI.get_active_state()
    -- Tabs stay docked cleanly ABOVE settled Mods_Group (y=0.104) even when Mods_Group is mid-Anim_On (y=0.202).
    expect(
        st.layout.tab_mods.y <= 0.042 and st.layout.tab_mods.y + st.layout.tab_mods.height < 0.104,
        'tabs docked strictly above settled Mods_Group even during Anim_On slide-in'
    )
    expect(st.layout.tab_mods.x >= 0.24, 'tabs stay clear of top-left HUD bar')
    expect(
        st.layout.prev_btn.y + st.layout.prev_btn.height <= st.layout.list_y + 0.626,
        'pager positioned inside list area without overlapping CANCEL or STATUS TYPES'
    )
    expect(map.Workshop_Button.hidden == true, 'hidden Workshop_Button never un-hidden on MODS tab')
    expect(
        bridge.settings_writes == 0 and DllUI.get_first_error() == nil,
        'healthy attach writes zero diagnostics'
    )
    -- Measure layout from real ModList (x=0.14 in Mods_Group x=0.10..0.90 -> local x=0.05, width=0.55).
    expect(math.abs(st.layout.list_x - 0.05) < 0.001, 'measured list_x from real ModList')
    expect(math.abs(st.layout.list_w - 0.55) < 0.001, 'measured list_w from real ModList')
    -- APPLY AND RESTART matches Confirm_Button bounds exactly (zero right-border overflow).
    expect(math.abs(st.layout.apply_btn.width - 0.25) < 0.001, 'APPLY AND RESTART matches Confirm_Button width')
    h.fire('Button_Clicked', st.tab_dlls_btn)
    local hidden_names = {
        'ModList',
        'ModDetails_Group',
        'MoveUp_Button',
        'MoveDown_Button',
        'Refresh_Button',
        'ModsFolder_Button',
        'ModsFolder_Text',
        'Confirm_Button',
    }
    for i = 1, #hidden_names do
        expect(map[hidden_names[i]].hidden == true, 'real stock widget hidden on DLL MODS: ' .. hidden_names[i])
    end
    -- Stock headers, legend, and legal text stay visible on DLL MODS!
    expect(map.ModListColumnHeaders_Group.hidden == false, 'column headers kept visible on DLL MODS')
    expect(map.ModListStatusTypes_Groups.hidden == false, 'status legend kept visible on DLL MODS')
    expect(map.ModListLegalText.hidden == false, 'legal disclaimer kept visible on DLL MODS')
    expect(map.Workshop_Button.hidden == true, 'hidden Workshop_Button stays hidden on DLL MODS')

    expect(
        st.rows[1].bg.template == 'ModlistColumnHeaderSeparator_Quad',
        'row 1 clones same-scene solid white beall quad (never cross-scene or Quad_1)'
    )
    expect(
        st.rows[2].bg.template == 'ModlistColumnHeaderSeparator_Quad'
            and st.rows[1].bg.tint[1] ~= st.rows[2].bg.tint[1],
        'row 2 clones same-scene solid quad with alternating dark tint'
    )
    expect(
        st.rows[1].selected_bg.template == 'ModlistColumnHeaderSeparator_Quad'
            and st.rows[1].selected_bg.tint[1] > 0.6,
        'selected row uses gold-tinted same-scene solid quad'
    )
    expect(st.rows[1].selected_bg.hidden == false, 'row 1 selected by default')
    expect(st.rows[2].selected_bg.hidden == true, 'row 2 unselected initially')
    expect(
        st.rows[1].icon_loaded
            and st.rows[1].icon_loaded.hidden == false
            and st.rows[1].icon_not_loaded.hidden == true,
        'core row shows same-scene ModStatusIcon_Loaded_Quad clone without Set_Texture'
    )
    expect(
        st.rows[2].icon_not_loaded
            and st.rows[2].icon_not_loaded.hidden == false
            and st.rows[2].icon_loaded.hidden == true,
        'init_failed row shows same-scene ModStatusIcon_NotLoaded_Quad clone'
    )
    expect(st.rows[1].chk.text == nil, 'icon checkbox hitbox draws zero [X] ASCII text')
    expect(
        st.rows[1].name_lbl.template == 'ModDetailsDescription_Text',
        'row name clones same-scene ModDetailsDescription_Text'
    )
    expect(
        st.rows[1].status_lbl.template == 'ModTypeHeader_Text',
        'row status clones same-scene ModTypeHeader_Text'
    )
    -- Right-hand details panel populated for row 1, then updates when clicking row 3 (Example Hello Add-On).
    expect(st.details ~= nil and st.details.bg.hidden == false, 'right details panel visible on DLL MODS')
    expect(
        st.details.title.text == 'TEXT_V2_MODS_RAW:The Great War V2 Engine',
        'details title shows core engine'
    )
    expect(st.details.desc.text == 'TEXT_V2_DLL_CORE_DESC', 'details description shows core description')
    h.fire('Button_Clicked', st.rows[3].select_btn)
    expect(st.selected_idx == 3 and st.rows[3].selected_bg.hidden == false, 'clicking row 3 selects it in gold')
    expect(st.rows[1].selected_bg.hidden == true, 'row 1 deselected')
    expect(
        st.details.title.text == 'TEXT_V2_MODS_RAW:Example Hello Add-On',
        'details title updated to Example Hello Add-On'
    )
    expect(
        st.details.desc.text == 'TEXT_V2_DLL_DEFAULT_DESC',
        'details description uses generic default description when manifest omits one'
    )
    -- Firing Button_Set_Checked followed by Button_Clicked on an icon-quad hitbox must NOT double-toggle.
    h.fire('Button_Set_Checked', st.rows[3].chk)
    expect(st.modal_open == false, 'icon-quad hitbox ignores Button_Set_Checked')
    h.fire('Button_Clicked', st.rows[3].chk)
    expect(st.modal_open == true and st.modal.panel.template == 'Black_BG', 'modal panel clones real Black_BG')
    h.fire('Button_Set_Checked', st.modal.dont_show_chk)
    expect(st.modal_dont_show == false, 'fallback icon-quad modal checkbox ignores Button_Set_Checked')
    h.fire('Button_Clicked', st.modal.dont_show_chk)
    expect(st.modal_dont_show == true, 'fallback icon-quad modal checkbox toggles once on Button_Clicked')
    h.fire('Button_Clicked', st.modal.cancel_btn)
    -- Switch back to stock MODS tab -> all hidden stock widgets restored, details hidden, Workshop stays hidden.
    h.fire('Button_Clicked', st.tab_mods_btn)
    for i = 1, #hidden_names do
        expect(map[hidden_names[i]].hidden == false, 'real stock widget restored on MODS: ' .. hidden_names[i])
    end
    expect(map.Workshop_Button.hidden == true, 'hidden Workshop_Button stays hidden after returning to MODS')
    expect(st.details.bg.hidden == true, 'details panel hidden on MODS tab')
    -- Dynamic C++ visibility: hide Confirm_Button on MODS, switch to DLL MODS & back -> Confirm_Button stays hidden.
    map.Confirm_Button.hidden = true
    h.fire('Button_Clicked', st.tab_dlls_btn)
    h.fire('Button_Clicked', st.tab_mods_btn)
    expect(map.Confirm_Button.hidden == true, 'C++-hidden stock widget stays hidden after returning to MODS')
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function verify_dialogbox_lifecycle_edges(h, mock_load_gui_scene)
    -- Re-attach while DialogBox is open destroys the previous DialogBox cleanly!
    local scene_re = h.make_scene()
    scene_re.map.ModStatusIcon_NotLoaded_Quad =
        scene_re.map.Confirm_Button:Clone(scene_re.map.Mods_Group, 'ModStatusIcon_NotLoaded_Quad')
    expect(
        DllUI.attach(scene_re, {
            lazy = {
                Load_GUI_Scene = mock_load_gui_scene,
                Unregister_GUI_Event_Signal = getfenv(0).Unregister_GUI_Event_Signal,
            },
        }),
        're-attach fresh scene'
    )
    local st_re = DllUI.get_active_state()
    h.fire('Button_Clicked', st_re.tab_dlls_btn)
    h.fire('Button_Clicked', st_re.rows[2].chk)
    local dlg_orphan = st_re.modal.dialog_scene
    expect(dlg_orphan ~= nil and dlg_orphan.destroyed == false, 'DialogBox open before re-attach')
    local scene_re2 = h.make_scene()
    expect(DllUI.attach(scene_re2), 'attach replacement scene destroys previous DialogBox')
    expect(dlg_orphan.destroyed == true, 'previous DialogBox destroyed on M.attach replacement')
    -- Re-open and CONFIRM -> destroys DialogBox, switches row 2 icon to onpendingrestart!
    DllUI._reset_for_test()
    local scene_ok = h.make_scene()
    scene_ok.map.ModStatusIcon_NotLoaded_Quad =
        scene_ok.map.Confirm_Button:Clone(scene_ok.map.Mods_Group, 'ModStatusIcon_NotLoaded_Quad')
    expect(
        DllUI.attach(scene_ok, {
            lazy = {
                Load_GUI_Scene = mock_load_gui_scene,
                Unregister_GUI_Event_Signal = getfenv(0).Unregister_GUI_Event_Signal,
            },
        }),
        'attach scene for CONFIRM test'
    )
    local st_ok = DllUI.get_active_state()
    h.fire('Button_Clicked', st_ok.tab_dlls_btn)
    h.fire('Button_Clicked', st_ok.rows[2].chk)
    local dlg2 = st_ok.modal.dialog_scene
    h.fire('Button_Clicked', dlg2.map.Button_1)
    expect(st_ok.modal_open == false and dlg2.destroyed == true, 'CONFIRM destroyed DialogBox scene cleanly')
    expect(
        st_ok.entries[2].enabled == true and st_ok.rows[2].icon.texture == 'ui_modliststatus_onpendingrestart',
        'CONFIRM enabled row 2 with onpendingrestart stock icon'
    )
    -- DialogBox without Black_BG keeps dont_show_chk visible & clickable (never hidden/broken).
    local function mock_load_no_blackbg(scene_name)
        local sc = mock_load_gui_scene(scene_name)
        if scene_name == 'DialogBox' then
            sc.map.Black_BG = nil
        end
        return sc
    end
    DllUI._reset_for_test()
    local scene_nb = h.make_scene()
    scene_nb.map.ModStatusIcon_NotLoaded_Quad =
        scene_nb.map.Confirm_Button:Clone(scene_nb.map.Mods_Group, 'ModStatusIcon_NotLoaded_Quad')
    expect(DllUI.attach(scene_nb, { lazy = { Load_GUI_Scene = mock_load_no_blackbg } }), 'attach no-Black_BG')
    local st_nb = DllUI.get_active_state()
    h.fire('Button_Clicked', st_nb.tab_dlls_btn)
    h.fire('Button_Clicked', st_nb.rows[2].chk)
    expect(
        st_nb.modal_open == true
            and st_nb.modal.dialog_scene ~= nil
            and st_nb.modal.dont_show_icon == nil
            and st_nb.modal.dont_show_chk.tint[4] == 1,
        'missing Black_BG keeps dont_show_chk visible'
    )
    h.fire('Button_Clicked', st_nb.modal.dont_show_chk)
    expect(st_nb.modal_dont_show == true, 'missing Black_BG dont_show_chk still toggles cleanly')
    -- DialogBox where Set_Texture returns false hides dont_show_icon and keeps text checkbox clickable!
    local function mock_load_false_tex(scene_name)
        local sc = mock_load_gui_scene(scene_name)
        if scene_name == 'DialogBox' and sc.map.Black_BG then
            local orig_clone = sc.map.Black_BG.Clone
            function sc.map.Black_BG:Clone(parent, name)
                local c = orig_clone(self, parent, name)
                function c.Set_Texture()
                    return false
                end
                return c
            end
        end
        return sc
    end
    DllUI._reset_for_test()
    local scene_ft = h.make_scene()
    scene_ft.map.ModStatusIcon_NotLoaded_Quad =
        scene_ft.map.Confirm_Button:Clone(scene_ft.map.Mods_Group, 'ModStatusIcon_NotLoaded_Quad')
    expect(DllUI.attach(scene_ft, { lazy = { Load_GUI_Scene = mock_load_false_tex } }), 'attach false-tex')
    local st_ft = DllUI.get_active_state()
    h.fire('Button_Clicked', st_ft.tab_dlls_btn)
    h.fire('Button_Clicked', st_ft.rows[2].chk)
    expect(
        st_ft.modal_open == true
            and st_ft.modal.dialog_scene ~= nil
            and st_ft.modal.dont_show_icon == nil
            and st_ft.modal.dont_show_chk.tint[4] == 1
            and st_ft.modal.dont_show_chk.text == 'TEXT_V2_DLL_TOGGLE_OFF',
        'Set_Texture=false falls back to visible text checkbox toggle'
    )
    h.fire('Button_Clicked', st_ft.modal.dont_show_chk)
    expect(
        st_ft.modal_dont_show == true and st_ft.modal.dont_show_chk.text == 'TEXT_V2_DLL_TOGGLE_ON',
        'Set_Texture=false fallback checkbox toggles ON cleanly'
    )
    h.fire('Button_Clicked', st_ft.modal.cancel_btn)
end

local function test_native_dialogbox_modal_same_scene()
    local h = make_gui_harness()
    local scene = h.make_scene()
    local mods_grp = scene.map.Mods_Group
    local function mk(name)
        local n = scene.map.Confirm_Button:Clone(mods_grp, name)
        n.hidden = false
        scene.map[name] = n
        return n
    end
    scene.map.ModStatusIcon_NotLoaded_Quad = mk('ModStatusIcon_NotLoaded_Quad')
    scene.map.ModlistColumnHeaderSeparator_Quad = mk('ModlistColumnHeaderSeparator_Quad')
    scene.map.ModDetailsTitle_Text = mk('ModDetailsTitle_Text')
    scene.map.ModDetailsAuthor_Text = mk('ModDetailsAuthor_Text')
    scene.map.ModDetailsType_Text = mk('ModDetailsType_Text')
    scene.map.ModDetailsSeparator_Quad = mk('ModDetailsSeparator_Quad')
    scene.map.ModDetailsDescription_Text = mk('ModDetailsDescription_Text')

    local loaded_scenes = {}
    local function mock_load_gui_scene(scene_name)
        local s_map = {}
        local root = scene.map.ShadedBG:Clone(mods_grp, 'Scene_' .. scene_name)
        root.hidden = false
        local function add_sc(cname, parent)
            local node = scene.map.Confirm_Button:Clone(parent or root, cname)
            node.hidden = false
            s_map[cname] = node
            return node
        end
        if scene_name == 'UI_ModList_Entry' then
            add_sc('ModListBG_0')
            add_sc('ModListBG_1')
            add_sc('ModListSelectedBG')
            add_sc('ModListEntry_Text')
            add_sc('ModListType_Text')
            add_sc('ModListEntryNotLoaded_Button')
        elseif scene_name == 'DialogBox' then
            add_sc('Black_BG')
            add_sc('ShadedBG')
            local grp = add_sc('DialogBox_Group')
            add_sc('Frame', grp)
            add_sc('Caption', grp)
            local bgrp = add_sc('Button_Group', grp)
            add_sc('Button_1', bgrp)
            add_sc('Button_2', bgrp)
            add_sc('Button_3', bgrp)
            add_sc('CloseButton', grp)
        end
        local sc = { name = scene_name, map = s_map, hidden = false, destroyed = false }
        function sc:Get_Local_Component(cname)
            return self.map[cname]
        end
        function sc:Set_Hidden(v)
            self.hidden = v == true
        end
        function sc:Destroy()
            self.destroyed = true
        end
        loaded_scenes[#loaded_scenes + 1] = sc
        return sc
    end

    local bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = true,
            core_loaded = true,
            discovered = {
                {
                    mod_id = 'ws_custom',
                    workshop_id = '777',
                    name = 'Custom Mod',
                    version = '2.1',
                    author = 'Jane Modder',
                    description = 'Custom authored description.',
                    sha256 = 'h777',
                    loaded = false,
                },
                {
                    mod_id = 'ws_live',
                    workshop_id = '778',
                    name = 'Live Mod',
                    version = '1.0',
                    sha256 = 'h778',
                    loaded = true,
                },
            },
            persisted = {
                mods = {
                    {
                        mod_id = 'ws_live',
                        workshop_id = '778',
                        enabled = true,
                        sha256 = 'h778',
                        status = 'loaded',
                    },
                },
            },
        })
    )
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()
    expect(
        DllUI.attach(scene, {
            lazy = {
                Load_GUI_Scene = mock_load_gui_scene,
                Unregister_GUI_Event_Signal = getfenv(0).Unregister_GUI_Event_Signal,
            },
        }),
        'attach with Lazy loader'
    )
    -- Zero cross-scene loading at attach() time: UI_ModList_Entry is never loaded.
    expect(#loaded_scenes == 0, 'attach never loads cross-scene UI_ModList_Entry')
    local st = DllUI.get_active_state()
    h.fire('Button_Clicked', st.tab_dlls_btn)
    -- Verify custom author/description rendered in right panel when row 2 is clicked.
    h.fire('Button_Clicked', st.rows[2].select_btn)
    expect(
        st.details.author.text == 'TEXT_V2_MODS_RAW:Jane Modder - Version 2.1',
        'custom author + version rendered'
    )
    expect(
        st.details.desc.text == 'TEXT_V2_MODS_RAW:Custom authored description.',
        'custom description rendered'
    )
    -- Verify unticking loaded row 3 switches icon to pending_off texture without opening modal.
    expect(st.rows[3].icon.texture == 'ui_modliststatus_loaded', 'loaded row starts with loaded checkmark')
    h.fire('Button_Clicked', st.rows[3].chk)
    expect(st.modal_open == false, 'untick opens no warning modal')
    expect(
        st.rows[3].icon.texture == 'ui_modliststatus_offpendingrestart',
        'unticked loaded row switches icon to offpendingrestart'
    )
    -- Click row 2 tick -> opens native DialogBox scene!
    h.fire('Button_Clicked', st.rows[2].chk)
    expect(st.modal_open == true and st.modal.dialog_scene ~= nil, 'opened native DialogBox scene')
    local dlg = st.modal.dialog_scene
    expect(dlg.name == 'DialogBox' and dlg.destroyed == false, 'DialogBox scene live')
    expect(dlg.map.DialogBox_Group.anim_stopped == true, 'DialogBox_Group Anim_On settled and stopped')
    expect(dlg.map.DialogBox_Group.anim_frame == 10, 'DialogBox_Group jumped to final Anim_On frame')
    expect(
        dlg.map.Button_2.hidden == true and dlg.map.CloseButton.hidden == true,
        'Button_2 and CloseButton hidden'
    )
    expect(dlg.map.Caption.text == 'TEXT_V2_DLL_WARN_BODY', 'DialogBox Caption has full warning body ID')
    expect(st.modal.title.text == 'TEXT_V2_DLL_WARN_TITLE', 'DialogBox Title has ENABLE CODE MOD? ID')
    expect(dlg.map.Button_1.text == 'TEXT_V2_DLL_WARN_CONFIRM', 'DialogBox Button_1 is CONFIRM')
    expect(dlg.map.Button_3.text == 'TEXT_V2_DLL_WARN_CANCEL', 'DialogBox Button_3 is CANCEL')
    expect(
        st.modal.dont_show_icon.texture == 'ui_modliststatus_notloaded',
        'suppression checkbox starts unchecked'
    )
    -- Toggle suppression checkbox icon -> loaded checkmark -> back to notloaded.
    h.fire('Button_Clicked', st.modal.dont_show_chk)
    expect(
        st.modal.dont_show_icon.texture == 'ui_modliststatus_loaded',
        'suppression tick switches to loaded icon'
    )
    h.fire('Button_Clicked', st.modal.dont_show_chk)
    expect(
        st.modal.dont_show_icon.texture == 'ui_modliststatus_notloaded',
        'suppression untick restores square'
    )
    -- Cancel destroys DialogBox cleanly, unregisters its 4 signals, and leaves row 2 unchecked!
    local unreg_before = h.unregister_calls
    h.fire('Button_Clicked', dlg.map.Button_3)
    expect(st.modal_open == false and dlg.destroyed == true, 'CANCEL destroyed DialogBox scene cleanly')
    expect(h.unregister_calls == unreg_before + 4, 'CANCEL unregistered all 4 DialogBox modal signals')
    expect(
        st.entries[2].enabled == false and st.rows[2].icon.texture == 'ui_modliststatus_notloaded',
        'row 2 stays off'
    )
    -- Esc (Game_Command COMMAND_DISMISS_DIALOG) dismisses DialogBox cleanly without enabling row 2!
    h.fire('Button_Clicked', st.rows[2].chk)
    local dlg_esc = st.modal.dialog_scene
    h.fire('Game_Command', dlg_esc, { GameCommand = 'COMMAND_DISMISS_DIALOG' })
    expect(st.modal_open == false and dlg_esc.destroyed == true, 'Esc dismissed and destroyed DialogBox')
    expect(st.entries[2].enabled == false, 'Esc left row 2 unchecked')
    -- Dead UI_ModManager_Scene while DialogBox is open: Cancel STILL destroys DialogBox (no zombie modal)!
    h.fire('Button_Clicked', st.rows[2].chk)
    local dlg_dead = st.modal.dialog_scene
    scene.valid = false
    h.fire('Button_Clicked', dlg_dead.map.Button_3)
    expect(st.modal_open == false and dlg_dead.destroyed == true, 'dead-scene Cancel still destroyed DialogBox')
    scene.valid = true
    verify_dialogbox_lifecycle_edges(h, mock_load_gui_scene)
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_row_reposition_and_reopen_after_core_reset()
    local h = make_gui_harness()
    local discovered = {}
    for i = 1, 10 do
        discovered[i] = {
            mod_id = string.format('mod_%02d', i),
            workshop_id = tostring(3000 + i),
            name = string.format('Mod %02d', i),
            version = '1.0',
            sha256 = 'sha_' .. tostring(i),
            loaded = false,
            status = 'not_loaded',
        }
    end
    local function make_state_json(core_crash_stopped)
        return ModStore.json_encode({
            is_test_kit = false,
            core_loaded = false,
            core_crash_stopped = core_crash_stopped,
            discovered = discovered,
            persisted = { mods = {} },
        })
    end
    local bridge = make_mock_bridge(nil, make_state_json(true))
    bridge.Core_Reset_Crash_Stop = function()
        bridge.dll_state_json = make_state_json(false)
        return true
    end
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()

    local scene1 = h.make_scene()
    expect(DllUI.attach(scene1), 'attach with 11 entries and active crash notice')
    local st1 = DllUI.get_active_state()
    h.fire('Button_Clicked', st1.tab_dlls_btn)
    expect(#st1.rows == 9, 'notice active renders 9 rows on page 1')
    local row1_y_before = st1.rows[1].bg.rect[2]

    -- Resetting core crash stop hides the banner, shifts rows 1..9 upward, and spawns row 10 below row 9.
    h.fire('Button_Clicked', st1.core_reset_btn)
    expect(#st1.rows == 10, 'banner cleared renders 10 rows on page 1')
    expect(st1.rows[1].bg.rect[2] < row1_y_before, 'cached row 1 shifted up after banner hidden')
    for i = 2, 10 do
        expect(
            st1.rows[i].bg.rect[2] > st1.rows[i - 1].bg.rect[2] + 0.001,
            'row ' .. tostring(i) .. ' strictly below row ' .. tostring(i - 1) .. ' without overlap'
        )
    end

    -- Reopening Mod Manager in the same session keeps core as pending_on (not builtin) until relaunch.
    DllUI._reset_for_test()
    local scene2 = h.make_scene()
    expect(DllUI.attach(scene2), 'reattach after core crash stop reset')
    local st2 = DllUI.get_active_state()
    h.fire('Button_Clicked', st2.tab_dlls_btn)
    expect(
        st2.entries[1].enabled == true
            and st2.entries[1].loaded == false
            and st2.entries[1].status == 'pending_on',
        'reopen after core reset reports pending_on'
    )
    expect(
        st2.rows[1].status_lbl.text == 'TEXT_V2_DLL_STATUS_PENDING_ON',
        'reopen after core reset shows pending_on label, not builtin'
    )
    expect(st2.notice_lbl.hidden == true, 'reopen after core reset hides crash notice')

    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_button_fallback_toggle_and_missing_dll_ui_guard()
    local h = make_gui_harness()
    local scene = h.make_scene()
    -- Remove dedicated checkbox template so V2_DllModsUI falls back to a Button (whose Get_Check_State stays 0).
    scene.map.ModEnabled_CheckBox = nil
    local bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = false,
            core_loaded = true,
            core_crash_stopped = false,
            discovered = {
                {
                    mod_id = 'fb_mod',
                    workshop_id = '4001',
                    name = 'Fallback Mod',
                    version = '1.0',
                    sha256 = 'hfb',
                },
            },
            persisted = { mods = {} },
        })
    )
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()
    expect(DllUI.attach(scene), 'attach with button fallback template')
    local st = DllUI.get_active_state()
    expect(st.templates.chk_is_button_fallback == true, 'detected button fallback mode')
    h.fire('Button_Clicked', st.tab_dlls_btn)

    -- Clicking row 2 button with Get_Check_State()==0 must still toggle ON and open the warning modal.
    st.rows[2].chk.checked = 0
    h.fire('Button_Clicked', st.rows[2].chk)
    expect(st.modal_open == true, 'button fallback row click opens warning modal')

    -- Clicking modal dont_show button with Get_Check_State()==0 must toggle true -> false -> true cleanly.
    st.modal.dont_show_chk.checked = 0
    h.fire('Button_Clicked', st.modal.dont_show_chk)
    expect(st.modal_dont_show == true, 'button fallback modal checkbox toggles to true')
    st.modal.dont_show_chk.checked = 0
    h.fire('Button_Clicked', st.modal.dont_show_chk)
    expect(st.modal_dont_show == false, 'button fallback modal checkbox toggles back to false')
    st.modal.dont_show_chk.checked = 0
    h.fire('Button_Clicked', st.modal.dont_show_chk)
    expect(st.modal_dont_show == true, 'button fallback modal checkbox toggles to true again')
    h.fire('Button_Clicked', st.modal.confirm_btn)
    expect(
        st.entries[2].enabled == true and st.ui_prefs.do_not_show_dll_warning == true,
        'confirm enabled + saved'
    )

    -- Clicking row 2 button again with Get_Check_State()==0 toggles back OFF cleanly.
    st.rows[2].chk.checked = 0
    h.fire('Button_Clicked', st.rows[2].chk)
    expect(st.entries[2].enabled == false, 'button fallback row click toggles OFF')

    -- Simulate integrated 0.28 player build where UI/V2_DllModsUI.lua is omitted: SetupEmptyUI must stay silent.
    local env = getfenv(0)
    local orig_require = env.require
    local orig_loaded = package.loaded['UI.V2_DllModsUI']
    local orig_loadfile = env.loadfile
    local orig_pg_import = env.PG_Import
    local orig_script_root = env.ScriptRootPath
    local orig_load_ui = env.Load_User_UI_File
    package.loaded['UI.V2_DllModsUI'] = nil
    env.require = function(mod_name)
        if mod_name == 'UI.V2_DllModsUI' then
            error("module 'UI.V2_DllModsUI' not found")
        end
        return orig_require(mod_name)
    end
    env.PG_Import = function()
        return {}
    end
    env.ScriptRootPath = 'stub/'
    env.TGWV2 = bridge
    local chunk, err = orig_loadfile('mod/Data/luaversions/current/lua/SetupEmptyUI.lua')
    expect(type(chunk) == 'function', 'load SetupEmptyUI.lua without V2_DllModsUI: ' .. tostring(err))
    if chunk then
        chunk()
    end
    env.loadfile = function(_)
        return function() end
    end
    local clones_before = #h.clones
    local ok_call, call_err = pcall(env.Load_User_UI_File, 'UI_ModManager_Scene', h.make_scene())
    expect(ok_call, 'SetupEmptyUI handles missing UI.V2_DllModsUI gracefully: ' .. tostring(call_err))
    expect(#h.clones == clones_before, 'missing UI.V2_DllModsUI clones nothing')

    env.require = orig_require
    package.loaded['UI.V2_DllModsUI'] = orig_loaded
    env.loadfile = orig_loadfile
    env.PG_Import = orig_pg_import
    env.ScriptRootPath = orig_script_root
    env.Load_User_UI_File = orig_load_ui
    env.TGWV2 = nil
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_sparse_widget_hide_and_dialog_fallback_guards()
    local h = make_gui_harness()
    local scene = h.make_scene()
    local mods_grp = scene.map.Mods_Group
    local dlg_failed_destroyed = false

    local function mock_failing_loader(scene_name)
        if scene_name == 'DialogBox' then
            -- Simulate DialogBox whose Caption:Clone() returns nil -> must Destroy() and fall back cleanly.
            local grp = scene.map.Confirm_Button:Clone(mods_grp, 'FailDlg_Group')
            local cap = scene.map.Confirm_Button:Clone(grp, 'FailDlg_Caption')
            function cap.Clone()
                return nil
            end
            local b1 = scene.map.Confirm_Button:Clone(grp, 'FailDlg_B1')
            local b3 = scene.map.Confirm_Button:Clone(grp, 'FailDlg_B3')
            local dmap = { DialogBox_Group = grp, Caption = cap, Button_1 = b1, Button_3 = b3 }
            local sc = {}
            function sc.Get_Local_Component(_, cname)
                return dmap[cname]
            end
            function sc.Destroy()
                dlg_failed_destroyed = true
            end
            return sc
        end
        return nil
    end

    local bridge = make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = true,
            core_loaded = true,
            discovered = {
                {
                    mod_id = 'sp_mod',
                    workshop_id = '501',
                    name = 'Sparse Mod',
                    version = '1.0',
                    sha256 = 'hsp',
                },
            },
            persisted = { mods = {} },
        })
    )
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()
    expect(
        DllUI.attach(scene, { lazy = { Load_GUI_Scene = mock_failing_loader } }),
        'attach succeeds cleanly using same-scene templates'
    )
    local st = DllUI.get_active_state()
    expect(st.templates.bg.destroyed ~= true, 'row bg template is a live same-scene widget')
    expect(st.templates.txt.destroyed ~= true, 'row text template is a live same-scene widget')
    expect(st.notice_bg ~= nil and st.notice_bg.hidden == true, 'notice_bg spawned hidden from live template')

    -- Switch to DLL MODS, verify sparse widgets (icon=nil, sep=nil) hide/show cleanly even with trailing nil holes.
    h.fire('Button_Clicked', st.tab_dlls_btn)
    expect(st.rows[1].icon == nil and st.details.sep == nil, 'sparse nil holes present in row and details')
    -- Simulate an extra trailing nil hole in row & details to prove fixed key iteration never stops early.
    local saved_status_lbl = st.rows[1].status_lbl
    local saved_desc = st.details.desc
    st.rows[1].status_lbl = nil
    st.details.desc = nil
    h.fire('Button_Clicked', st.tab_mods_btn)
    expect(
        st.rows[1].bg.hidden == true and st.rows[1].name_lbl.hidden == true,
        'sparse row hid non-nil widgets past nil holes'
    )
    expect(
        st.details.bg.hidden == true and st.details.status.hidden == true,
        'sparse details panel hid non-nil widgets past nil holes'
    )
    st.rows[1].status_lbl = saved_status_lbl
    st.details.desc = saved_desc

    -- Failed DialogBox child clone destroys DialogBox and opens fallback modal; sparse fallback hides cleanly.
    h.fire('Button_Clicked', st.tab_dlls_btn)
    h.fire('Button_Set_Checked', st.rows[2].chk)
    expect(dlg_failed_destroyed == true, 'DialogBox destroyed when child Clone returned nil')
    expect(st.modal_open == true and st.modal.dialog_scene == nil, 'fell back to in-scene warning modal')
    expect(st.modal.dont_show_icon == nil, 'fallback modal has sparse nil dont_show_icon hole')
    local saved_cancel = st.modal.cancel_btn
    st.modal.cancel_btn = nil
    h.fire('Button_Clicked', st.modal.confirm_btn)
    expect(
        st.modal_open == false and st.modal.backdrop.hidden == true and st.modal.confirm_btn.hidden == true,
        'sparse fallback modal hid every remaining widget cleanly'
    )
    st.modal.cancel_btn = saved_cancel

    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function assert_sanitized_no_paths(s, label)
    expect(type(s) == 'string' and #s > 0 and #s <= 160, label .. ': bounded non-empty')
    expect(string.find(s, '[/\\]') == nil, label .. ': zero slashes/backslashes: ' .. s)
    expect(string.find(s, '%f[%w_][A-Za-z]:') == nil, label .. ': zero drive letters: ' .. s)
    expect(string.find(s, '[%z\1-\31]') == nil, label .. ': zero control chars')
end

local function test_ui_error_sanitation_and_persistence()
    local win_err = 'C:\\Program Files (x86)\\Steam\\steamapps\\common\\The Great War\\V2_DllModsUI.lua:99: nil'
    local win_clean = ModStore.sanitize_ui_error('spawn_notice_bg', win_err)
    assert_sanitized_no_paths(win_clean, 'windows spaced path')
    expect(win_clean == 'spawn_notice_bg: V2_DllModsUI.lua:99: nil', 'windows path reduced to file:line')

    local unix_err = '/home/alice/my game/mod/V2_DllModsUI.lua:42: bad arg in /tmp/secret/file.txt\r\n'
    local unix_clean = ModStore.sanitize_ui_error('bind_apply', unix_err)
    assert_sanitized_no_paths(unix_clean, 'unix path')
    expect(string.find(unix_clean, 'alice', 1, true) == nil, 'unix username stripped')

    local long_clean = ModStore.sanitize_ui_error('step_x', string.rep('A', 400))
    assert_sanitized_no_paths(long_clean, 'oversized error')
    expect(#long_clean == 160, 'oversized error capped at 160 chars')

    -- record_ui_error preserves existing do_not_show_dll_warning & mods and never touches enabled_dlls.json.
    local init_blob = ModStore.json_encode({
        schema = 1,
        ui = { do_not_show_dll_warning = true, colour_look = 'neutral_daylight' },
        mods = { keep_me = { volume = 80 } },
    })
    local bridge = make_mock_bridge(init_blob, nil)
    ModStore.set_bridge(bridge)
    local ok_rec, msg = ModStore.record_ui_error('spawn_apply', win_err)
    expect(ok_rec == true, 'record_ui_error wrote mod_settings.json')
    assert_sanitized_no_paths(msg, 'recorded message')
    expect(bridge.dll_writes == 0, 'record_ui_error never touches enabled_dlls.json')
    local doc = ModStore.json_decode(bridge.settings_json)
    expect(
        doc
            and doc.ui.do_not_show_dll_warning == true
            and doc.ui.colour_look == 'neutral_daylight'
            and doc.ui.last_ui_error == msg
            and doc.mods.keep_me.volume == 80,
        'record_ui_error preserved existing ui prefs and mods'
    )
    -- Subsequent normal save_settings preserves last_ui_error.
    local ok_save = ModStore.save_ui_prefs({ do_not_show_dll_warning = true })
    expect(ok_save == true, 'save_ui_prefs succeeded')
    local doc2 = ModStore.json_decode(bridge.settings_json)
    expect(doc2 and doc2.ui.last_ui_error == msg, 'save_settings preserved recorded last_ui_error')

    expect(doc2 and doc2.ui.colour_look == 'neutral_daylight', 'warning save preserved local colour')
    bridge.settings_json = '{"schema":1,"ui":{"colour_look":"cycle"},"mods":{}}'
    expect(ModStore.save_ui_prefs({ do_not_show_dll_warning = false }), 'unrelated preferences still save')
    local sanitized = ModStore.json_decode(bridge.settings_json)
    expect(sanitized and sanitized.ui.colour_look == nil, 'experimental colour not persisted')

    -- Corrupt JSON in Settings_Read fails safe without clobbering mod_settings.json.
    bridge.settings_json = '{corrupt'
    local writes_before = bridge.settings_writes
    local ok_bad = ModStore.record_ui_error('step_bad', 'boom')
    expect(ok_bad == false and bridge.settings_writes == writes_before, 'corrupt settings not clobbered')
    expect(
        not ModStore.save_ui_prefs({ do_not_show_dll_warning = true }),
        'do not replace unreadable preferences'
    )
    expect(bridge.settings_writes == writes_before, 'warning save left corrupt settings untouched')
    ModStore.set_bridge(nil)
end

local function assert_abandoned_clone_inert(h, c, label)
    expect(c.destroyed == false, label .. ': never called :Destroy() on live stock child: ' .. c.name)
    expect(c.hidden == true, label .. ': clone hidden: ' .. c.name)
    expect(c.mouse == false, label .. ': clone mouse disabled: ' .. c.name)
    expect(c.event_src == false, label .. ': clone event_src disabled: ' .. c.name)
    expect(c.auto == false, label .. ': clone auto disabled: ' .. c.name)
    h.fire('Button_Clicked', c)
end

local function assert_clean_rollback_and_click_through(h, scene, bridge, label, stock_hits, expect_diag_write)
    expect(DllUI.get_active_state() == nil, label .. ': active_state nil after rollback')
    expect(h.unregister_calls == 0, label .. ': never called Unregister_GUI_Event_Signal on live stock scene')
    expect(bridge.dll_writes == 0, label .. ': never touched enabled_dlls.json')
    local err_msg = DllUI.get_first_error()
    assert_sanitized_no_paths(err_msg, label .. ': first_ui_error')
    if expect_diag_write then
        expect(bridge.settings_writes == 1, label .. ': recorded first error once in mod_settings.json')
        local doc = ModStore.json_decode(bridge.settings_json)
        expect(doc and doc.ui.last_ui_error == err_msg, label .. ': persisted last_ui_error matches')
    end
    local writes_before_inert = bridge.settings_writes
    for i = 1, #h.clones do
        assert_abandoned_clone_inert(h, h.clones[i], label)
    end
    expect(DllUI.get_active_state() == nil, label .. ': abandoned callbacks stayed inert')
    expect(
        bridge.dll_writes == 0 and bridge.settings_writes == writes_before_inert,
        label .. ': abandoned callbacks caused zero store writes'
    )
    expect(scene.map.Confirm_Button.hidden == false, label .. ': stock Confirm_Button remains visible')
    expect(scene.map.Cancel_Button.hidden == false, label .. ': stock Cancel_Button remains visible')
    h.fire('Button_Clicked', scene.map.Confirm_Button)
    h.fire('Button_Clicked', scene.map.Cancel_Button)
    expect(stock_hits.confirm == 1 and stock_hits.cancel == 1, label .. ': stock Confirm and Cancel clickable')
end

local function make_stock_click_harness()
    local env = getfenv(0)
    local h = make_gui_harness()
    local scene = h.make_scene()
    local stock_hits = { confirm = 0, cancel = 0 }
    env.Register_GUI_Event_Signal('Button_Clicked', scene.map.Confirm_Button, function()
        stock_hits.confirm = stock_hits.confirm + 1
    end)
    env.Register_GUI_Event_Signal('Button_Clicked', scene.map.Cancel_Button, function()
        stock_hits.cancel = stock_hits.cancel + 1
    end)
    return env, h, scene, stock_hits
end

local function run_injected_attach_failure(label, inject_fn, opts_extra)
    local env, h, scene, stock_hits = make_stock_click_harness()
    local bridge = make_mock_bridge(
        ModStore.json_encode({ schema = 1, ui = { do_not_show_dll_warning = false }, mods = { m = { x = 1 } } }),
        ModStore.json_encode({ is_test_kit = true, core_loaded = true, discovered = {} })
    )
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()
    local orig_reg = env.Register_GUI_Event_Signal
    local cleanup = inject_fn(h, scene, bridge)
    local attach_opts = {
        lazy = { Unregister_GUI_Event_Signal = env.Unregister_GUI_Event_Signal },
    }
    local ok_attach = DllUI.attach(scene, attach_opts)
    if cleanup then
        cleanup()
    end
    env.Register_GUI_Event_Signal = orig_reg
    expect(ok_attach == false, label .. ': attach returned false')
    local expect_write = not (opts_extra and opts_extra._expect_no_diag_write)
    assert_clean_rollback_and_click_through(h, scene, bridge, label, stock_hits, expect_write)
    -- Verify second error never overwrites first_ui_error or writes a second diagnostic.
    local first_err = DllUI.get_first_error()
    local writes_after_first = bridge.settings_writes
    local scene2 = h.make_scene()
    scene2.map.Mods_Group.Get_World_Bounds = function()
        error('C:\\second\\error.lua:2: later failure')
    end
    expect(DllUI.attach(scene2) == false, label .. ': second attach also fails safely')
    expect(DllUI.get_first_error() == first_err, label .. ': first_ui_error stays pinned to first failure')
    expect(bridge.settings_writes == writes_after_first, label .. ': second failure performs zero extra writes')
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function wrap_scene_clones(scene, match_fn)
    for _, node in pairs(scene.map) do
        local orig_clone = node.Clone
        function node:Clone(parent, name)
            return match_fn(orig_clone, self, parent, name)
        end
    end
end

local function fail_clone_nil(scene, target_name)
    wrap_scene_clones(scene, function(orig, self, parent, name)
        if name == target_name then
            return nil
        end
        return orig(self, parent, name)
    end)
end

local function test_transactional_rollback_and_click_through()
    -- 1. Failure during measure_layout.
    run_injected_attach_failure('measure_layout_throw', function(_, scene)
        scene.map.Mods_Group.Get_World_Bounds = function()
            error('C:\\Program Files (x86)\\Steam\\V2_DllModsUI.lua:10: layout boom')
        end
    end)

    -- 2. Every single tx_spawn_hidden widget: both Clone returning nil AND Clone throwing.
    local spawn_names = {
        'V2DllTab_Mods_Button',
        'V2DllTab_Dlls_Button',
        'V2DllPagePrev_Button',
        'V2DllPage_Text',
        'V2DllPageNext_Button',
        'V2DllApplyRestart_Button',
        'V2DllNotice_BG',
        'V2DllNotice_Text',
        'V2DllCoreReset_Button',
    }
    for i = 1, #spawn_names do
        local target_name = spawn_names[i]
        run_injected_attach_failure('clone_nil_' .. target_name, function(_, scene)
            fail_clone_nil(scene, target_name)
        end)
        run_injected_attach_failure('clone_throw_' .. target_name, function(_, scene)
            wrap_scene_clones(scene, function(orig, self, parent, name)
                if name == target_name then
                    error('/home/user/game/V2_DllModsUI.lua:55: clone boom ' .. name)
                end
                return orig(self, parent, name)
            end)
        end)
    end

    -- 3. Throw inside FIRST Set_Hidden(true) on a freshly cloned widget (proves handle recorded BEFORE Set_Hidden).
    run_injected_attach_failure('first_set_hidden_throw', function(_, scene)
        wrap_scene_clones(scene, function(orig, self, parent, name)
            local c = orig(self, parent, name)
            if name == 'V2DllApplyRestart_Button' then
                local threw = false
                local orig_hide = c.Set_Hidden
                function c.Set_Hidden(w, v)
                    if not threw then
                        threw = true
                        error('C:\\Steam\\V2_DllModsUI.lua:77: first Set_Hidden boom')
                    end
                    orig_hide(w, v)
                end
            end
            return c
        end)
    end)

    -- 4. Throw inside EVERY signal binding (1..6).
    for bind_idx = 1, 6 do
        run_injected_attach_failure('bind_throw_' .. tostring(bind_idx), function()
            local orig_reg = getfenv(0).Register_GUI_Event_Signal
            local count = 0
            getfenv(0).Register_GUI_Event_Signal = function(ev, target, fn)
                count = count + 1
                if count == bind_idx then
                    error('D:\\Game\\V2_DllModsUI.lua:88: bind boom ' .. tostring(bind_idx))
                end
                return orig_reg(ev, target, fn)
            end
        end)
    end

    -- 5. Throw when revealing tab 1 (show_tab_mods) and tab 2 (show_tab_dlls) LAST.
    for _, tab_name in ipairs({ 'V2DllTab_Mods_Button', 'V2DllTab_Dlls_Button' }) do
        run_injected_attach_failure('show_tab_throw_' .. tab_name, function(_, scene)
            wrap_scene_clones(scene, function(orig, self, parent, name)
                local c = orig(self, parent, name)
                if name == tab_name then
                    local orig_hide = c.Set_Hidden
                    function c.Set_Hidden(w, v)
                        if v == false then
                            error('C:\\Steam\\V2_DllModsUI.lua:99: show tab boom ' .. name)
                        end
                        orig_hide(w, v)
                    end
                end
                return c
            end)
        end)
    end

    -- 6. Diagnostic write failure (Settings_Write returning false AND throwing) never breaks rollback or click-through.
    run_injected_attach_failure('diag_write_false', function(_, scene, bridge)
        bridge.Settings_Write = function()
            return false
        end
        fail_clone_nil(scene, 'V2DllNotice_BG')
    end, { _expect_no_diag_write = true })
    run_injected_attach_failure('diag_write_throw', function(_, scene, bridge)
        bridge.Settings_Write = function()
            error('disk full')
        end
        fail_clone_nil(scene, 'V2DllNotice_BG')
    end, { _expect_no_diag_write = true })

    -- 7. Runtime throw midway inside lazy get_row_slot & ensure_details_panel rolls back partial clones.
    local function verify_lazy_rollback(label, fail_clone_name, check_state_fn)
        local h = make_gui_harness()
        local scene = h.make_scene()
        local stock_confirm_hits = 0
        local env = getfenv(0)
        env.Register_GUI_Event_Signal('Button_Clicked', scene.map.Confirm_Button, function()
            stock_confirm_hits = stock_confirm_hits + 1
        end)
        local bridge = make_mock_bridge(nil, ModStore.json_encode({ is_test_kit = true, discovered = {} }))
        ModStore.set_bridge(bridge)
        DllUI._reset_for_test()
        expect(
            DllUI.attach(scene, { lazy = { Unregister_GUI_Event_Signal = env.Unregister_GUI_Event_Signal } }),
            label .. ': attach before lazy failure'
        )
        local st = DllUI.get_active_state()
        local clones_before = #h.clones
        wrap_scene_clones(scene, function(orig, self, parent, name)
            if name == fail_clone_name then
                error('C:\\Steam\\V2_DllModsUI.lua:120: lazy boom ' .. name)
            end
            return orig(self, parent, name)
        end)
        h.fire('Button_Clicked', st.tab_dlls_btn)
        expect(st.active_tab == 'mods', label .. ': rolled back to stock MODS tab')
        expect(scene.map.Confirm_Button.hidden == false, label .. ': stock Confirm_Button restored visible')
        expect(st.apply_btn.hidden == true, label .. ': apply_btn hidden after rollback')
        assert_sanitized_no_paths(DllUI.get_first_error(), label .. ': error recorded')
        check_state_fn(st, h, clones_before)
        h.fire('Button_Clicked', scene.map.Confirm_Button)
        expect(stock_confirm_hits == 1, label .. ': stock Confirm_Button clickable after rollback')
        ModStore.set_bridge(nil)
        DllUI._reset_for_test()
    end

    verify_lazy_rollback('lazy_row_midway_throw', 'V2DllRowName_1', function(st, h, clones_before)
        expect(st.rows[1] == nil, 'failed row slot not stored in state.rows')
        expect(h.unregister_calls == 0, 'lazy row rollback never called Unregister_GUI_Event_Signal')
        expect(#h.clones > clones_before, 'earlier row clones existed before throw')
        for i = clones_before + 1, #h.clones do
            assert_abandoned_clone_inert(h, h.clones[i], 'lazy_row')
        end
    end)

    verify_lazy_rollback('lazy_details_midway_throw', 'V2DllDetail_Desc', function(st, h, clones_before)
        expect(st.details == nil, 'failed details panel not stored in state.details')
        expect(h.unregister_calls == 0, 'lazy details rollback never called Unregister_GUI_Event_Signal')
        local saw_detail_clone = false
        for i = clones_before + 1, #h.clones do
            if string.sub(h.clones[i].name, 1, 12) == 'V2DllDetail_' then
                saw_detail_clone = true
                assert_abandoned_clone_inert(h, h.clones[i], 'lazy_details')
            end
        end
        expect(saw_detail_clone, 'earlier details clones existed and were rolled back')
    end)
end

local function test_no_destroy_host_and_repeat_attach_with_abandoned_children()
    local _, h, scene, stock_hits = make_stock_click_harness()
    -- Strip :Destroy() from every leaf clone to simulate a Petroglyph host without leaf Destroy.
    wrap_scene_clones(scene, function(orig, self, parent, name)
        if name == 'V2DllNotice_BG' then
            error('C:\\Steam\\V2_DllModsUI.lua:201: notice fail')
        end
        local c = orig(self, parent, name)
        c.Destroy = nil
        return c
    end)
    local bridge = make_mock_bridge(nil, ModStore.json_encode({ is_test_kit = true, discovered = {} }))
    ModStore.set_bridge(bridge)
    DllUI._reset_for_test()
    expect(DllUI.attach(scene) == false, 'attach failed cleanly on no-Destroy host')
    expect(scene:Get_Local_Component('V2DllTab_Dlls_Button') ~= nil, 'abandoned hidden tab remains on scene')
    assert_clean_rollback_and_click_through(h, scene, bridge, 'no_destroy_host', stock_hits, true)
    -- Repeated attach(scene) with abandoned hidden children MUST return false (never falsely true) and clone 0.
    local clones_before_repeat = #h.clones
    expect(DllUI.attach(scene) == false, 'repeat attach with abandoned children returns false')
    expect(DllUI.get_active_state() == nil, 'repeat attach leaves active_state nil')
    expect(#h.clones == clones_before_repeat, 'repeat attach with abandoned children spawns zero clones')
    h.fire('Button_Clicked', scene.map.Confirm_Button)
    expect(stock_hits.confirm == 2, 'stock Confirm_Button still clickable after repeat attach')
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function make_single_mod_bridge()
    return make_mock_bridge(
        nil,
        ModStore.json_encode({
            is_test_kit = true,
            core_loaded = true,
            discovered = {
                { mod_id = 'm1', workshop_id = '101', name = 'Mod One', version = '1.0', sha256 = 'h1' },
            },
            persisted = { mods = {} },
        })
    )
end

local function test_partial_stock_hide_and_modal_fault_recovery()
    local env = getfenv(0)
    -- 1. Partial stock hide throws on 3rd widget + restore throws on 1st widget: Confirm & ModList still restored!
    local h1 = make_gui_harness()
    local sc1 = h1.make_scene()
    local confirm_clicks = 0
    env.Register_GUI_Event_Signal('Button_Clicked', sc1.map.Confirm_Button, function()
        confirm_clicks = confirm_clicks + 1
    end)
    ModStore.set_bridge(make_single_mod_bridge())
    DllUI._reset_for_test()
    expect(DllUI.attach(sc1), 'attach for partial stock hide test')
    local st1 = DllUI.get_active_state()
    local orig_list_hide = sc1.map.Mods_ListBox.Set_Hidden
    function sc1.map.Mods_ListBox:Set_Hidden(v)
        if v == false then
            error('restore first widget boom')
        end
        orig_list_hide(self, v)
    end
    local orig_details_hide = sc1.map.Mod_Details_Group.Set_Hidden
    function sc1.map.Mod_Details_Group:Set_Hidden(v)
        if v == true then
            error('hide third widget boom')
        end
        orig_details_hide(self, v)
    end
    h1.fire('Button_Clicked', st1.tab_dlls_btn)
    expect(st1.active_tab == 'mods', 'partial stock hide rolled back to MODS')
    expect(sc1.map.Confirm_Button.hidden == false, 'Confirm_Button restored even when another restore threw')
    expect(sc1.map.Mod_Details_Group.hidden == false, 'Mod_Details_Group remains visible')
    assert_sanitized_no_paths(DllUI.get_first_error(), 'partial stock hide recorded error')
    h1.fire('Button_Clicked', sc1.map.Confirm_Button)
    expect(confirm_clicks == 1, 'Confirm_Button clickable after partial stock hide rollback')
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()

    -- 2. Fallback warning modal throws midway AFTER full-screen V2DllWarn_Backdrop (0,0,1,1) cloned -> inert rollback.
    local h2 = make_gui_harness()
    local sc2 = h2.make_scene()
    ModStore.set_bridge(make_single_mod_bridge())
    DllUI._reset_for_test()
    expect(DllUI.attach(sc2), 'attach for fallback modal fault test')
    local st2 = DllUI.get_active_state()
    h2.fire('Button_Clicked', st2.tab_dlls_btn)
    local clones_before_modal = #h2.clones
    wrap_scene_clones(sc2, function(orig, self, parent, name)
        if name == 'V2DllWarn_ConfirmBtn' then
            error('C:\\Steam\\V2_DllModsUI.lua:310: confirm btn boom')
        end
        return orig(self, parent, name)
    end)
    h2.fire('Button_Set_Checked', st2.rows[2].chk)
    expect(st2.modal_open == false and st2.modal == nil, 'failed fallback modal did not open')
    expect(st2.rows[2].busy == false, 'row slot busy cleared even after modal failure')
    expect(h2.unregister_calls == 0, 'fallback modal rollback never called Unregister_GUI_Event_Signal')
    local saw_backdrop = false
    for i = clones_before_modal + 1, #h2.clones do
        if h2.clones[i].name == 'V2DllWarn_Backdrop' then
            saw_backdrop = true
        end
        assert_abandoned_clone_inert(h2, h2.clones[i], 'fallback_modal_rollback')
    end
    expect(saw_backdrop, 'full-screen V2DllWarn_Backdrop was created and rolled back hidden/non-intercepting')
    assert_sanitized_no_paths(DllUI.get_first_error(), 'fallback modal failure recorded')
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()

    -- 3. Stock DialogBox post-load setup throw destroys DialogBox cleanly and falls back without leaking.
    local h3 = make_gui_harness()
    local sc3 = h3.make_scene()
    local dlg_destroyed = false
    local function mock_throwing_dialog(scene_name)
        if scene_name ~= 'DialogBox' then
            return nil
        end
        local grp = sc3.map.Confirm_Button:Clone(sc3.map.Mods_Group, 'ThrowDlg_Grp')
        local cap = sc3.map.Confirm_Button:Clone(grp, 'ThrowDlg_Cap')
        function cap.Set_Bounds()
            error('C:\\Steam\\V2_DllModsUI.lua:330: caption bounds boom')
        end
        local b1 = sc3.map.Confirm_Button:Clone(grp, 'ThrowDlg_B1')
        local b3 = sc3.map.Confirm_Button:Clone(grp, 'ThrowDlg_B3')
        local dmap = { DialogBox_Group = grp, Caption = cap, Button_1 = b1, Button_3 = b3 }
        return {
            Get_Local_Component = function(_, cname)
                return dmap[cname]
            end,
            Destroy = function()
                dlg_destroyed = true
            end,
        }
    end
    ModStore.set_bridge(make_single_mod_bridge())
    DllUI._reset_for_test()
    expect(DllUI.attach(sc3, { lazy = { Load_GUI_Scene = mock_throwing_dialog } }), 'attach for dialog throw')
    local st3 = DllUI.get_active_state()
    h3.fire('Button_Clicked', st3.tab_dlls_btn)
    h3.fire('Button_Set_Checked', st3.rows[2].chk)
    expect(dlg_destroyed == true, 'DialogBox destroyed when post-load setup threw')
    assert_sanitized_no_paths(DllUI.get_first_error(), 'DialogBox post-load throw recorded')
    expect(st3.modal_open == true and st3.modal.dialog_scene == nil, 'cleanly fell back to in-scene modal')
    expect(st3.modal.backdrop.mouse == true, 'fallback modal backdrop active while shown')

    -- 4. One-shot click throw inside on_modal_dont_show_toggle clears modal.busy so next click works!
    local orig_set_chk = st3.modal.dont_show_chk.Set_Checked
    local threw_once = false
    function st3.modal.dont_show_chk:Set_Checked(v, fire_ev)
        if not threw_once then
            threw_once = true
            error('dont_show toggle throw')
        end
        orig_set_chk(self, v, fire_ev)
    end
    h3.fire('Button_Set_Checked', st3.modal.dont_show_chk)
    expect(st3.modal.busy == false, 'modal.busy cleared after throw in on_modal_dont_show_toggle')
    h3.fire('Button_Set_Checked', st3.modal.dont_show_chk)
    expect(st3.modal_dont_show == true, 'next click on dont_show works after busy recovery')
    h3.fire('Button_Clicked', st3.modal.cancel_btn)
    expect(
        st3.modal_open == false and st3.modal.backdrop.mouse == false,
        'fallback backdrop mouse disabled on close'
    )

    -- 5. One-shot click throw inside handle_row_checkbox clears slot.busy so next click works!
    local row_chk = st3.rows[2].chk
    local orig_row_chk = row_chk.Set_Checked
    local row_threw = false
    function row_chk:Set_Checked(v, fire_ev)
        if not row_threw then
            row_threw = true
            error('row click throw')
        end
        orig_row_chk(self, v, fire_ev)
    end
    h3.fire('Button_Set_Checked', st3.rows[2].chk)
    expect(st3.rows[2].busy == false, 'slot.busy cleared after throw in handle_row_checkbox')
    h3.fire('Button_Set_Checked', st3.rows[2].chk)
    expect(st3.modal_open == true, 'next row click opens warning modal after busy recovery')
    h3.fire('Button_Clicked', st3.modal.cancel_btn)
    -- 6. Repeat attach after failing on V2DllTab_Dlls_Button (only V2DllTab_Mods_Button abandoned) returns false!
    local _, h_tab, sc_tab, tab_hits = make_stock_click_harness()
    fail_clone_nil(sc_tab, 'V2DllTab_Dlls_Button')
    ModStore.set_bridge(make_single_mod_bridge())
    DllUI._reset_for_test()
    expect(DllUI.attach(sc_tab) == false, 'attach failed on V2DllTab_Dlls_Button')
    expect(
        sc_tab:Get_Local_Component('V2DllTab_Mods_Button') ~= nil
            and sc_tab:Get_Local_Component('V2DllTab_Dlls_Button') == nil,
        'only abandoned V2DllTab_Mods_Button present on scene'
    )
    local clones_after_tab1_fail = #h_tab.clones
    expect(DllUI.attach(sc_tab) == false, 'repeat attach with abandoned V2DllTab_Mods_Button returns false')
    expect(#h_tab.clones == clones_after_tab1_fail, 'repeat attach spawns zero duplicate V2DllTab_Mods_Button')
    h_tab.fire('Button_Clicked', sc_tab.map.Confirm_Button)
    expect(tab_hits.confirm == 1, 'Confirm_Button still clickable after abandoned tab1 repeat attach')
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()

    -- 7. open_warning_modal failing inside reveal (mid-show fallback modal) closes cleanly without trapping modal_open.
    local _, h4, sc4, hits4 = make_stock_click_harness()
    ModStore.set_bridge(make_single_mod_bridge())
    DllUI._reset_for_test()
    expect(DllUI.attach(sc4), 'attach for open/close modal reveal throw test')
    local st4 = DllUI.get_active_state()
    h4.fire('Button_Clicked', st4.tab_dlls_btn)
    wrap_scene_clones(sc4, function(orig, self, parent, name)
        local c = orig(self, parent, name)
        if name == 'V2DllWarn_CancelBtn' then
            local orig_hide = c.Set_Hidden
            local threw = false
            function c.Set_Hidden(w, v)
                if v == false and not threw then
                    threw = true
                    error('C:\\Steam\\V2_DllModsUI.lua:410: cancel btn reveal boom')
                end
                orig_hide(w, v)
            end
        end
        return c
    end)
    h4.fire('Button_Set_Checked', st4.rows[2].chk)
    expect(st4.modal_open == false, 'open_warning_modal throw cleared modal_open (no trap)')
    expect(
        st4.modal.backdrop.hidden == true and st4.modal.backdrop.mouse == false,
        'backdrop hidden and mouse-disabled after open_warning_modal throw'
    )
    assert_sanitized_no_paths(DllUI.get_first_error(), 'open_warning_modal reveal throw recorded')
    -- Next click opens modal cleanly; throwing inside sync_toggle during close STILL hides backdrop!
    h4.fire('Button_Set_Checked', st4.rows[2].chk)
    expect(st4.modal_open == true and st4.modal.backdrop.hidden == false, 'modal reopened cleanly')
    local dchk = st4.modal.dont_show_chk
    dchk.checked = 1
    function dchk.Set_Checked()
        error('close sync_toggle boom')
    end
    h4.fire('Button_Clicked', st4.modal.cancel_btn)
    expect(
        st4.modal_open == false and st4.modal.backdrop.hidden == true and st4.modal.backdrop.mouse == false,
        'close_warning_modal still hid backdrop when sync_toggle threw'
    )
    h4.fire('Button_Clicked', st4.tab_mods_btn)
    expect(st4.active_tab == 'mods', 'tab switching works freely after modal error recovery')
    h4.fire('Button_Clicked', sc4.map.Confirm_Button)
    expect(hits4.confirm == 1, 'stock Confirm_Button clickable after modal error recovery')
    ModStore.set_bridge(nil)
    DllUI._reset_for_test()
end

local function test_missing_container_and_templates_diagnostics()
    for _, case_name in ipairs({ 'missing_container', 'missing_templates' }) do
        local h = make_gui_harness()
        local scene = h.make_scene()
        if case_name == 'missing_container' then
            scene.map.Mods_Group = nil
            scene.root.kids.Mods_Group = nil
        else
            scene.map.Confirm_Button = nil
            scene.map.ModsFolder_Button = nil
            scene.map.Button_ModReference = nil
            scene.map.Cancel_Button = nil
        end
        local bridge = make_mock_bridge(nil, ModStore.json_encode({ is_test_kit = true, discovered = {} }))
        ModStore.set_bridge(bridge)
        DllUI._reset_for_test()
        expect(DllUI.attach(scene) == false, case_name .. ': attach returned false')
        local err_msg = DllUI.get_first_error()
        expect(err_msg == 'resolve_templates: ' .. case_name, case_name .. ': exact diagnostic recorded')
        local doc = ModStore.json_decode(bridge.settings_json)
        expect(doc and doc.ui.last_ui_error == err_msg, case_name .. ': persisted in mod_settings.json')
        ModStore.set_bridge(nil)
        DllUI._reset_for_test()
    end
end

test_json_and_size_cap()
test_options_server_persistence()
test_mod_manager_tabs_warning_and_badges()
test_persisted_core_disabled_and_all_status_badges()
test_apply_and_restart_policies()
test_save_failures_and_pagination()
test_client_spec_persistence()
test_core_only_mount_and_no_ui_host()
test_crash_stop_notices_and_plain_tsv()
test_real_stock_modmanager_bui_widgets()
test_native_dialogbox_modal_same_scene()
test_row_reposition_and_reopen_after_core_reset()
test_button_fallback_toggle_and_missing_dll_ui_guard()
test_sparse_widget_hide_and_dialog_fallback_guards()
test_ui_error_sanitation_and_persistence()
test_transactional_rollback_and_click_through()
test_no_destroy_host_and_repeat_attach_with_abandoned_children()
test_partial_stock_hide_and_modal_fault_recovery()
test_missing_container_and_templates_diagnostics()
print('test_dll_mods: OK')
