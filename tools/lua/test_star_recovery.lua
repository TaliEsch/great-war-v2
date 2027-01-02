package.path = 'mod/Data/luaversions/current/lua/?.lua;' .. package.path

local StarRecovery = require('V2.Mechanics.star_recovery')
local StarUI = require('UI.V2_StarRecoveryUI')
local MapRelay = require('ModSettings.MapRelay')
local Server = require('ModSettings.Server')
local ModStore = require('ModSettings.ModStore')

local function expect(cond, msg)
    if not cond then
        error(msg or 'assertion failed', 2)
    end
end

local function test_calendar_math()
    -- Dynamic date arithmetic across years and months (never hardcoded dates).
    local y, m = StarRecovery.advance_months(1914, 12, 1)
    expect(y == 1915 and m == 1, 'Dec 1914 + 1 -> Jan 1915')
    y, m = StarRecovery.advance_months(1914, 12, 2)
    expect(y == 1915 and m == 2, 'Dec 1914 + 2 -> Feb 1915')
    y, m = StarRecovery.advance_months(1916, 11, 2)
    expect(y == 1917 and m == 1, 'Nov 1916 + 2 -> Jan 1917')
    y, m = StarRecovery.advance_months(1918, 10, 1)
    expect(y == 1918 and m == 11, 'Oct 1918 + 1 -> Nov 1918')
    local bad_y = StarRecovery.advance_months(1916, 13, 1)
    expect(bad_y == nil, 'reject invalid month 13')
    bad_y = StarRecovery.advance_months(1800, 3, 1)
    expect(bad_y == nil, 'reject out-of-range year')
end

local function test_opening_estimate()
    local allies = 'CAMPAIGN_STRATEGIC_ALLIES_01'
    local central = 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01'
    local row = { cur_stars = 3, max_stars = 4, attacked = false, surrounded = false }
    local function may(instance)
        return StarRecovery.compute_next_star(row, 1916, 5, 18, instance)
    end
    for _, id in ipairs({ 19, 20, 23, 33, 40, 56 }) do
        row.region_id = id
        row.max_stars = id == 56 and 3 or 4
        row.cur_stars = row.max_stars - 1
        local date = may(allies)
        expect(date.month == 7 and date.text_id == StarRecovery.TEXT_EARLIEST_QUIET, 'opening siege ' .. id)
        expect(not row.attacked and may(central).month == 7, 'same opening on both sides, no flag write')
        expect(not may(nil).show, 'do not guess an opening without the instance')
        expect(may('CAMPAIGN_STRATEGIC_ALLIES_00').month == 6, 'an older campaign reaches May normally')
        expect(StarRecovery.compute_next_star(row, 1916, 5, 19, allies).month == 6, 'require opening round')
        expect(
            StarRecovery.compute_next_star(row, 1916, 6, 19, allies).month == 7,
            'quiet June still says July'
        )
        row.attacked = true
        expect(may(allies).month == 7, 'another attack does not double the opening delay')
        row.attacked = false
        row.surrounded = true
        expect(not may(allies).show, 'no surrounded forecast even at the opening')
        row.surrounded = false
    end
    row.region_id, row.cur_stars, row.max_stars = 20, 2, 4
    expect(may(allies).month == 6, 'changed strength is not the starting reading')
    row.region_id, row.cur_stars = 16, 3
    expect(may(allies).month == 6, 'fatigue without starting damage is not a delay')
end

local function test_compute_rules()
    test_opening_estimate()
    -- Full stars -> hidden.
    local full = StarRecovery.compute_next_star(
        { region_id = 1, cur_stars = 5, max_stars = 5, attacked = false, surrounded = false },
        1916,
        3
    )
    expect(full.show == false, 'full stars hidden')

    -- Quiet damaged -> +1 month, Next star.
    local quiet = StarRecovery.compute_next_star(
        { region_id = 19, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false },
        1916,
        3
    )
    expect(
        quiet.show == true
            and quiet.delta == 1
            and quiet.year == 1916
            and quiet.month == 4
            and quiet.month_key == 'TEXT_V2_STAR_MONTH_04'
            and quiet.text_id == StarRecovery.TEXT_NEXT_QUIET,
        'quiet damaged region returns +1 month (Apr 1916)'
    )

    -- Attacked / Turn-1 CountStartingTurnAsAttacked / fresh capture -> +2 months, Earliest return.
    local atk = StarRecovery.compute_next_star(
        { region_id = 19, cur_stars = 3, max_stars = 4, attacked = true, surrounded = false },
        1916,
        3
    )
    expect(
        atk.show == true
            and atk.delta == 2
            and atk.year == 1916
            and atk.month == 5
            and atk.month_key == 'TEXT_V2_STAR_MONTH_05'
            and atk.text_id == StarRecovery.TEXT_EARLIEST_QUIET,
        'attacked/turn-1-marked region returns +2 months (Earliest return)'
    )
    local cap_roll = StarRecovery.compute_next_star(
        { region_id = 42, cur_stars = 1, max_stars = 3, attacked = true, surrounded = false },
        1916,
        12
    )
    expect(
        cap_roll.show == true
            and cap_roll.year == 1917
            and cap_roll.month == 2
            and cap_roll.text_id == StarRecovery.TEXT_EARLIEST_QUIET,
        'fresh capture in Dec 1916 rolls cleanly to Feb 1917'
    )

    -- Surrounded -> ALWAYS hidden (no date, no hidden intel).
    local sur_quiet = StarRecovery.compute_next_star(
        { region_id = 55, cur_stars = 2, max_stars = 4, attacked = false, surrounded = true },
        1916,
        6
    )
    local sur_atk = StarRecovery.compute_next_star(
        { region_id = 55, cur_stars = 2, max_stars = 4, attacked = true, surrounded = true },
        1916,
        6
    )
    expect(sur_quiet.show == false and sur_atk.show == false, 'surrounded regions never show a recovery date')

    -- Invalid / uncertain inputs fail closed.
    expect(StarRecovery.compute_next_star(nil, 1916, 3).show == false, 'nil entry hidden')
    expect(
        StarRecovery.compute_next_star(
            { region_id = 1, cur_stars = 5, max_stars = 4, attacked = false, surrounded = false },
            1916,
            3
        ).show == false,
        'cur > max fails closed'
    )
    expect(
        StarRecovery.compute_next_star(
            { region_id = 1, cur_stars = 2, max_stars = 4, attacked = false },
            1916,
            3
        ).show == false,
        'missing surrounded boolean fails closed'
    )
end

local function test_codec_and_heatmap_proxy()
    -- Empty damaged list still encodes round/date header so client knows snapshot is fresh.
    local empty_wire = StarRecovery.encode_snapshot(16, 1916, 3, {})
    expect(empty_wire == 'v1|16|1916|3|', 'empty snapshot wire format')
    local dec_empty = StarRecovery.decode_snapshot(empty_wire)
    expect(
        dec_empty ~= nil
            and dec_empty.cleared == false
            and dec_empty.round == 16
            and next(dec_empty.regions) == nil,
        'empty snapshot decodes cleanly'
    )

    -- Clear packet round-trip.
    local clr_wire = StarRecovery.encode_clear(16)
    expect(clr_wire == 'v1|16|0|0|CLEAR', 'clear wire format')
    local dec_clr = StarRecovery.decode_snapshot(clr_wire)
    expect(dec_clr ~= nil and dec_clr.cleared == true and dec_clr.round == 16, 'clear decodes cleanly')

    -- Mixed damaged rows via userdata FFI-style HeatMap proxy.
    local backing = {
        [0] = { RegionID = 42, CurStars = 1, MaxStars = 3, AttackedThisTurn = true, Surrounded = false },
        [1] = { RegionID = 1, CurStars = 5, MaxStars = 5, AttackedThisTurn = false, Surrounded = false },
        [2] = { RegionID = 19, CurStars = 3, MaxStars = 4, AttackedThisTurn = false, Surrounded = false },
        [3] = { RegionID = 55, CurStars = 2, MaxStars = 4, AttackedThisTurn = false, Surrounded = true },
    }
    local hm_ud = newproxy(true)
    getmetatable(hm_ud).__index = function(_, idx)
        return backing[idx]
    end
    local rows = StarRecovery.collect_damaged_from_heatmap(hm_ud, 4)
    expect(#rows == 3, 'userdata proxy skips full-star Paris and collects 3 damaged regions')
    expect(
        rows[1].region_id == 19 and rows[2].region_id == 42 and rows[3].region_id == 55,
        'sorted by region_id'
    )

    local wire = StarRecovery.encode_snapshot(16, 1916, 3, rows)
    local dec = StarRecovery.decode_snapshot(wire)
    expect(dec ~= nil and dec.cleared == false and dec.year == 1916 and dec.month == 3, 'snapshot decoded')
    expect(dec.regions[19].cur_stars == 3 and dec.regions[19].attacked == false, 'region 19 quiet')
    expect(dec.regions[42].cur_stars == 1 and dec.regions[42].attacked == true, 'region 42 attacked')
    expect(dec.regions[55].surrounded == true, 'region 55 surrounded')

    -- Malformed / corrupt payloads rejected.
    expect(StarRecovery.decode_snapshot('v2|16|1916|3|') == nil, 'unknown version rejected')
    expect(StarRecovery.decode_snapshot('v1|16|1916|3|19:4:4:0:0') == nil, 'full-star entry rejected')
    expect(StarRecovery.decode_snapshot('v1|16|1916|3|19:3:4:0:0,19:2:4:1:0') == nil, 'duplicate rid rejected')
    expect(StarRecovery.decode_snapshot('v1|16|1916|13|') == nil, 'invalid month rejected')
    expect(StarRecovery.parse_region_type_id('STRATEGIC_REGION_19') == 19, 'parse uppercase region id')
    expect(StarRecovery.parse_region_type_id('Strategic_Region_106') == 106, 'parse mixed-case region id')
    expect(StarRecovery.parse_region_type_id('Other_Object_1') == nil, 'reject non-region type')
end

local function test_unknown_month_is_not_quiet()
    local bad = { RegionID = 19, CurStars = 3, MaxStars = 4, Surrounded = false }
    local proxy = newproxy(true)
    getmetatable(proxy).__index = function(_, key)
        if key == 'Surrounded' then
            error('reading unavailable')
        end
        return bad[key]
    end
    ---@type table<integer,table|userdata>
    local map = {
        [0] = bad,
        [1] = { RegionID = 20, CurStars = 2, MaxStars = 4, AttackedThisTurn = true, Surrounded = 0 },
        [2] = { RegionID = 42, CurStars = 1, MaxStars = 3, AttackedThisTurn = false, Surrounded = false },
    }
    local rows = StarRecovery.collect_damaged_from_heatmap(map, 3)
    expect(#rows == 1 and rows[1].region_id == 42, 'missing attack or ambiguous encirclement omitted')
    bad.AttackedThisTurn = false
    map[0] = proxy
    rows = StarRecovery.collect_damaged_from_heatmap(map, 3)
    expect(#rows == 1 and rows[1].region_id == 42, 'unreadable flag does not lose the other regions')
    rows[2] = { region_id = 19, cur_stars = 3, max_stars = 4, attacked = false }
    rows[3] = { region_id = 20, cur_stars = 2, max_stars = 4, attacked = 1, surrounded = false }
    local wire = StarRecovery.encode_snapshot(16, 1916, 5, rows)
    expect(wire == 'v1|16|1916|5|42:1:3:0:0', 'only a known quiet month travels as quiet')
end

local function test_non_overlapping_geometry()
    local info_wb = { x = 0.02, y = 0.15, width = 0.28, height = 0.50 }
    local stars_wb = { x = 0.03, y = 0.20, width = 0.10, height = 0.024 }
    local title_wb = { x = 0.03, y = 0.16, width = 0.24, height = 0.03 }
    local morale_wb = { x = 0.03, y = 0.24, width = 0.24, height = 0.04 }

    -- 1. Clear slot right of stars preferred.
    local r1 = StarRecovery.choose_label_rect(info_wb, stars_wb, { title_wb, stars_wb, morale_wb })
    expect(r1 ~= nil and r1.x > stars_wb.x + stars_wb.width, 'chooses clear slot right of stars')

    -- 2. Right blocked by badge -> falls back cleanly below stars.
    local badge_right = { x = 0.14, y = 0.20, width = 0.14, height = 0.024 }
    local morale_low = { x = 0.03, y = 0.27, width = 0.24, height = 0.04 }
    local r2 =
        StarRecovery.choose_label_rect(info_wb, stars_wb, { title_wb, stars_wb, badge_right, morale_low })
    expect(r2 ~= nil and r2.y >= stars_wb.y + stars_wb.height, 'falls back below stars when right is blocked')

    -- 3. All sides blocked -> returns nil (fail-closed hidden, zero overlap).
    local blocker_all = { x = 0.02, y = 0.15, width = 0.28, height = 0.50 }
    expect(
        StarRecovery.choose_label_rect(info_wb, stars_wb, { blocker_all }) == nil,
        'returns nil when no clear non-overlapping slot exists'
    )
end

local function make_ui_harness()
    local h = {
        net_handlers = {},
        signals = {},
        gui_signals = {},
        sent_to_server = {},
        field_requests = {},
        traces = {},
        destroy_calls = 0,
        unregister_calls = 0,
        clone_calls = 0,
        round = 16,
        localized = {
            TEXT_V2_STAR_MONTH_04 = 'Apr',
            TEXT_V2_STAR_MONTH_05 = 'May',
            TEXT_V2_STAR_MONTH_06 = 'Jun',
            TEXT_V2_STAR_MONTH_07 = 'Jul',
            TEXT_V2_STAR_MONTH_08 = 'Aug',
        },
    }
    function h.fire_gui_signal(event_name, widget)
        for i = 1, #h.gui_signals do
            local rec = h.gui_signals[i]
            if rec.event == event_name and rec.widget == widget then
                rec.fn()
            end
        end
    end
    function h.trace(line)
        h.traces[#h.traces + 1] = tostring(line)
    end
    function h.has_trace(substr)
        for i = 1, #h.traces do
            if string.find(h.traces[i], substr, 1, true) then
                return true
            end
        end
        return false
    end
    local function new_widget(name, world_rect)
        local w = {
            name = name,
            world_rect = world_rect,
            rect = nil,
            hidden = false,
            mouse = true,
            event_src = true,
            auto = true,
            text = nil,
            fmt_id = nil,
            fmt_args = nil,
            no_formatted_text = false,
            kids = {},
        }
        function w:Get_Local_Component(child_name)
            return self.kids[child_name]
        end
        function w:Get_World_Bounds()
            return self.world_rect
        end
        function w:Set_Bounds(x, y, width, height)
            self.rect = { x, y, width, height }
        end
        function w:Set_Hidden(v)
            self.hidden = v == true
        end
        function w:Get_Hidden()
            return self.hidden
        end
        function w:Enable_Mouse_Collision(v)
            self.mouse = v == true
        end
        function w:Set_Is_Event_Source(v)
            self.event_src = v == true
        end
        function w:Set_Is_Automated(v)
            self.auto = v == true
        end
        function w.Clear_User_ID() end
        function w.Enable() end
        function w.Set_Tooltip_Preformatted_Text() end
        function w:Set_Formatted_Text(id, ...)
            self.fmt_id = id
            self.fmt_args = { ... }
        end
        function w:Set_Text(t)
            self.text = t
        end
        function w.Destroy()
            h.destroy_calls = h.destroy_calls + 1
        end
        function w:Clone(parent, clone_name)
            h.clone_calls = h.clone_calls + 1
            local c = new_widget(clone_name, { x = 0, y = 0, width = 0.1, height = 0.02 })
            c.template = self.name
            if self.no_formatted_text then
                c.Set_Formatted_Text = nil
            end
            if parent and parent.kids then
                parent.kids[clone_name] = c
            end
            return c
        end
        return w
    end
    h.new_widget = new_widget

    function h.make_strategic_scene()
        local root = new_widget('Strategic_UI', { x = 0, y = 0, width = 1, height = 1 })
        root.valid = true
        function root:Is_Valid()
            return self.valid
        end
        local info = new_widget('RegionInfopanel_Link', { x = 0.02, y = 0.15, width = 0.28, height = 0.50 })
        info.kids.TerritoryTitle_Text =
            new_widget('TerritoryTitle_Text', { x = 0.03, y = 0.16, width = 0.24, height = 0.03 })
        info.kids.Stars_Group = new_widget('Stars_Group', { x = 0.03, y = 0.20, width = 0.10, height = 0.024 })
        info.kids.Stars_Tooltip_Quad =
            new_widget('Stars_Tooltip_Quad', { x = 0.03, y = 0.20, width = 0.10, height = 0.024 })
        info.kids.TerritoryHeaderMorale_Text =
            new_widget('TerritoryHeaderMorale_Text', { x = 0.03, y = 0.26, width = 0.08, height = 0.02 })
        info.kids.InfopanelMorale_Group =
            new_widget('InfopanelMorale_Group', { x = 0.03, y = 0.26, width = 0.24, height = 0.04 })
        -- Real build-17044257 embedded sub-scenes are GUISceneReference wrappers exposing Get_Scene_Link().
        local info_ref = {
            name = 'RegionInfopanel_Scene',
            hidden = false,
        }
        function info_ref.Get_Scene_Link()
            return info
        end
        function info_ref:Set_Hidden(v)
            self.hidden = v == true
        end
        function info_ref:Get_Hidden()
            return self.hidden
        end
        root.kids.RegionInfopanel_Scene = info_ref
        return root, info, info_ref
    end

    local pggame = {
        Register_Network_Message_Handler = function(fn)
            h.net_handlers[#h.net_handlers + 1] = fn
        end,
        Server_Send_Network_Message = function(msg, payload)
            local log = msg == 'V2_FIELD_REQUEST' and h.field_requests or h.sent_to_server
            log[#log + 1] = { msg = msg, payload = payload }
        end,
        Register_Global_Signal = function(sig, fn)
            h.signals[sig] = fn
            return { handler = fn }
        end,
        Get_Object_Type_Name = function(obj)
            return obj.type_name
        end,
        Get_Campaign_Game_Round = function()
            return h.round
        end,
        Localize = function(key)
            return h.localized[key] or key
        end,
    }
    return h, pggame
end

local function box(x, y, width, height)
    return { x = x / 1280, y = y / 720, width = width / 1280, height = height / 720 }
end

local function header_panel(h, info)
    info.world_rect = box(310, 592, 659, 128)
    local kids = info.kids
    kids.Infopanel_TerritoryTab_Button = h.new_widget('tabs', box(354, 625, 149, 35))
    return kids
end

-- Same compact gap, but the place comes from a translated template, not a narrow argument.
local function test_peronne(kids, forecast, select_region, reply, label)
    kids.InfopanelMorale_Group.world_rect = box(668, 592, 85, 31)
    local key, line = 'TEXT_V2_STAR_FIELD_40_2', 'Hardécourt · Jun 1916?'
    local width = 120
    function label:Get_Text_Width()
        return self.fmt_id == key and width or 50
    end
    function label:Set_Word_Wrap(enabled)
        self.wrap = enabled
    end
    function label:Get_Text()
        if self.fmt_id == key then
            return line
        elseif self.fmt_id == 'TEXT_V2_MODS_RAW' then
            return self.fmt_args[1]
        end
        return table.concat(self.fmt_args, ' ') .. '?'
    end
    forecast(3, 40)
    reply(select_region(40), 2)
    expect(not label.hidden and label.fmt_id == key, 'Hardécourt and its forecast before the order')
    expect(table.concat(label.fmt_args, '/') == 'Jun/1916', 'no accented argument to the narrow formatter')
    local noyon = select_region(38)
    expect(label.hidden, 'drop both the name and date while waiting for Noyon')
    reply(noyon, 1)
    expect(not label.hidden and table.concat(label.fmt_args, '/') == 'Pimprez', 'full Noyon has a site alone')
    local back = select_region(40)
    reply(noyon, 1)
    expect(label.fmt_id == StarRecovery.TEXT_COMPACT, 'old Noyon reply cannot name the new selection')
    reply(back, 2)
    expect(not label.hidden and label.fmt_id == key, 'return to the Hardécourt forecast')
    line = 'Hard\233court \183 Jun 1916?'
    forecast(3, 40)
    expect(not label.hidden and label.fmt_id == key, 'exact Western readback of translated field and separator')
    for _, bad in ipairs({
        key,
        'Hard\233court \183 Jul 1916?',
        'Hard\233court · Jun 1916?',
        'Hard?court \183 Jun 1916?',
        'Hardecourt · Jun 1916?',
        'Hardécourt · Jun 1916',
        'Hardécourt · Jul 1916?',
    }) do
        line = bad
        forecast(3, 40)
        expect(not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT, 'keep June instead of ' .. bad)
    end
    line, width = 'Hardécourt · Jun 1916?', 180
    forecast(3, 40)
    expect(label.fmt_id == StarRecovery.TEXT_COMPACT, 'full name does not fit')
    width = 120
    forecast(2, 40)
    expect(label.fmt_id == StarRecovery.TEXT_COMPACT, 'no Hardécourt on a different approach')
    for _, site in ipairs({
        { 1, 5, 4, 'Villiers-le-B\226cle' },
        { 9, 3, 3, 'For\234t de Fa\238te' },
        { 50, 5, 3, 'H\228reb\235sch' },
        { 60, 2, 2, 'B\252dingen' },
        { 118, 2, 2, 'Sch\246nborn' },
    }) do
        local region, maximum, depth, place = unpack(site)
        key = string.format('TEXT_V2_STAR_FIELD_%d_%d', region, depth)
        line = place .. ' \183 Jun 1916?'
        forecast(maximum - depth + 1, region, maximum)
        reply(select_region(region), depth)
        expect(not label.hidden and label.fmt_id == key, 'exact narrow readback for ' .. key)
    end
    label.Get_Text, label.Get_Text_Width, label.Set_Word_Wrap = nil, nil, nil
end

local function test_non_ascii_months(h, kids, forecast, select_region, reply, label)
    kids.InfopanelMorale_Group.world_rect = box(668, 592, 85, 31)
    local saved_jun = h.localized.TEXT_V2_STAR_MONTH_06
    local field_key = 'TEXT_V2_STAR_FIELD_40_2'
    local cjk, stale_compact, ref_width, field_width = false, false, 50, 120
    local function compact_text(m, y)
        return cjk and (y .. '年' .. m .. '？') or (m .. ' ' .. y .. '?')
    end
    function label:Get_Text_Width()
        return (self.fmt_id == field_key or self.fmt_id == StarRecovery.TEXT_FIELD) and field_width or ref_width
    end
    function label:Set_Word_Wrap(enabled)
        self.wrap = enabled
    end
    function label:Get_Text()
        if self.fmt_id == StarRecovery.TEXT_COMPACT then
            if stale_compact then
                return 'Jul 1916?'
            end
            return compact_text(self.fmt_args[1], self.fmt_args[2])
        end
        if self.fmt_id == field_key then
            return 'Hardécourt · ' .. compact_text(self.fmt_args[1], self.fmt_args[2])
        end
        if self.fmt_id == StarRecovery.TEXT_FIELD then
            return self.fmt_args[3] .. ' · ' .. compact_text(self.fmt_args[1], self.fmt_args[2])
        end
        return self.fmt_args[1]
    end

    local cases = {
        { locale = 'de', month = 'Mär', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'fr-feb', month = 'fév', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'fr-aug', month = 'aoû', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'fr-dec', month = 'déc', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'pl', month = 'paź', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'tr-feb', month = 'Şub', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'tr-aug', month = 'Ağu', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'ru', month = 'июн', is_cjk = false, ref = 50, fit = 120 },
        { locale = 'zh-jun', month = '6月', is_cjk = true, ref = 64, fit = 128 },
        { locale = 'zh-dec', month = '12月', is_cjk = true, ref = 67, fit = 132 },
    }
    for i = 1, #cases do
        local tc = cases[i]
        h.localized.TEXT_V2_STAR_MONTH_06 = tc.month
        cjk, stale_compact, ref_width, field_width = tc.is_cjk, false, tc.ref, tc.fit
        forecast(3, 40)
        reply(select_region(40), 2)
        expect(
            not label.hidden and label.fmt_id == field_key and label.fmt_args[1] == tc.month,
            tc.locale .. ' keeps Hardécourt with localized month ' .. tc.month
        )
        forecast(3, 19)
        reply(select_region(19), 2)
        expect(
            not label.hidden
                and label.fmt_id == StarRecovery.TEXT_FIELD
                and label.fmt_args[1] == tc.month
                and label.fmt_args[3] == 'Bois des Caures',
            tc.locale .. ' keeps long Bois des Caures with localized month ' .. tc.month
        )
    end

    -- Wider CJK reference cap (78px) catches overflow that a 58px Western cap would underestimate:
    -- 155 / 67 * 78 + 2 = 182.4 > room (~174), whereas 155 / 67 * 58 + 2 = 136.2 would wrongly fit.
    h.localized.TEXT_V2_STAR_MONTH_06 = '12月'
    cjk, stale_compact, ref_width, field_width = true, false, 67, 155
    forecast(3, 40)
    reply(select_region(40), 2)
    expect(
        not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT and label.fmt_args[1] == '12月',
        'wider CJK 12月 combined overflow keeps compact date alone'
    )

    -- Overlong month strings are rejected by reference_width and fall back to compact date-only.
    h.localized.TEXT_V2_STAR_MONTH_06 = 'September'
    cjk, stale_compact, ref_width, field_width = false, false, 90, 120
    forecast(3, 40)
    reply(select_region(40), 2)
    expect(
        not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT and label.fmt_args[1] == 'September',
        'overlong localized month is unmeasured and falls back to compact date alone'
    )

    -- Overflow on a Western localized month still falls back cleanly to compact date-only.
    h.localized.TEXT_V2_STAR_MONTH_06 = 'Mär'
    cjk, stale_compact, ref_width, field_width = false, false, 50, 180
    forecast(3, 40)
    reply(select_region(40), 2)
    expect(
        not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT and label.fmt_args[1] == 'Mär',
        'localized month overflow keeps compact date alone'
    )

    -- Stale compact readback is rejected by both reference_width and date_only, hiding the label.
    stale_compact, ref_width, field_width = true, 50, 120
    forecast(3, 40)
    reply(select_region(40), 2)
    expect(label.hidden, 'stale compact readback cannot show mismatched date or field')

    h.localized.TEXT_V2_STAR_MONTH_06 = saved_jun
    label.Get_Text, label.Get_Text_Width, label.Set_Word_Wrap = nil, nil, nil
end

-- P266a: all three labels kept just the date. These are *synthetic* text
-- extents, not an inference that an actual reply arrived or fitted.
local function test_district_names(kids, forecast, select_region, reply, label, h)
    kids.InfopanelMorale_Group.world_rect = box(668, 592, 85, 31)
    local scale = 1 / 1280
    local measured, stale_field, stale_date = 111, false, false
    local measured_visible, invalid_text = false, false
    local separator = ' · '
    function label:Get_Text_Width()
        measured_visible = measured_visible or not self.hidden
        return (self.fmt_id == StarRecovery.TEXT_FIELD and measured or 50) * scale
    end
    function label:Set_Word_Wrap(enabled)
        self.wrap = enabled
    end
    function label:Get_Text()
        if invalid_text and self.fmt_id == StarRecovery.TEXT_FIELD then
            return 42
        end
        if stale_date or (stale_field and self.fmt_id == StarRecovery.TEXT_FIELD) then
            return 'Vionville · Jun 1916?'
        end
        if self.fmt_id == StarRecovery.TEXT_COMPACT then
            return table.concat(self.fmt_args, ' ') .. '?'
        end
        return (self.fmt_args[3] or '') .. separator .. 'Jun 1916?'
    end
    local function district(region, name)
        forecast(3, region)
        local pending = select_region(region)
        expect(not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT, 'show the date while waiting')
        reply(pending, 2)
        expect(label.fmt_id == StarRecovery.TEXT_FIELD and label.fmt_args[3] == name, name .. ' fits with June')
        expect(not label.hidden and label.wrap == false, 'keep the whole forecast on a single line')
    end
    district(20, 'Vionville')
    scale, measured = 1, 145
    district(19, 'Bois des Caures')
    measured = 117
    separator = ' \183 '
    district(33, 'Chassogne')
    for _, width in ipairs({ 0, 158, 50 }) do
        measured = width
        forecast(3, 33)
        expect(
            not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT,
            'unusable measurement or overflow keeps June alone'
        )
    end
    expect(h.has_trace('field=width'), 'overflow has a width diagnostic')
    local active = assert(StarUI.get_active_state())
    active.trace_count, active.trace_seen, h.traces = 0, {}, {}
    measured, invalid_text = 120, true
    forecast(3, 33)
    expect(not label.hidden and h.has_trace('field=readback'), 'non-string field text keeps the date')
    active.trace_count, active.trace_seen, h.traces = 0, {}, {}
    invalid_text, stale_field = false, true
    forecast(3, 33)
    expect(
        not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT,
        'silent failure cannot retain the last destination'
    )
    expect(not measured_visible, 'measure the date and place before revealing the label')
    expect(h.has_trace('field=readback'), 'a stale destination has its own readback diagnostic')
    stale_date = true
    forecast(3, 33)
    expect(label.hidden, 'silently rejected date fallback cannot show a stale place')
    label.Get_Text, label.Get_Text_Width, label.Set_Word_Wrap = nil, nil, nil
end

local function test_cut_off_metz(h, select_region, reply, label)
    local function isolated(stars)
        local row = { region_id = 20, cur_stars = stars, max_stars = 4, attacked = true, surrounded = true }
        h.net_handlers[1](StarRecovery.MSG_SYNC, StarRecovery.encode_snapshot(19, 1916, 5, { row }))
    end
    -- A current selection alone is not enough, even for an already visible name.
    isolated(3)
    local pending = select_region(20)
    expect(label.hidden, 'cut off Metz has no date or new field reply yet')
    reply(pending, 2)
    expect(not label.hidden and label.fmt_id == 'TEXT_V2_MODS_RAW', 'cut off: place only')
    expect(table.concat(label.fmt_args, '/') == 'Vionville', 'surrounded districts never promise a date')
    isolated(2)
    expect(label.hidden, 'a lost star retires the old field even while cut off')
    isolated(3)
    expect(not label.hidden and label.fmt_args[1] == 'Vionville', 'matching site before recovery update')
    h.net_handlers[1](StarRecovery.MSG_CLEAR, StarRecovery.encode_clear(19))
    expect(label.hidden, 'clear removes the cut-off district too')
end

-- P264b, originals 41 and 43. Approximate edges only; the actual crop still needs a player's eye.
local function test_metz_header(h, info, select_region, reply, label)
    local kids = header_panel(h, info)
    kids.TerritoryTitle_Text.world_rect = box(351, 595, 65, 24)
    kids.Stars_Group.world_rect = box(420, 596, 68, 22)
    kids.Stars_Tooltip_Quad.world_rect = kids.Stars_Group.world_rect
    kids.InfopanelMorale_Group.world_rect = box(706, 592, 85, 31)
    local function forecast(stars, region, maximum)
        local row = {
            region_id = region or 20,
            cur_stars = stars,
            max_stars = maximum or 4,
            attacked = false,
            surrounded = false,
        }
        h.net_handlers[1](StarRecovery.MSG_SYNC, StarRecovery.encode_snapshot(19, 1916, 5, { row }))
    end
    forecast(3)
    reply(select_region(85), 1)
    expect(label.fmt_args[1] == 'Beuveille', 'Longwy has no recovery forecast')
    local pending = select_region(20)
    expect(label.fmt_id == StarRecovery.TEXT_COMPACT, 'no field assumed before the reply')
    reply(pending, 2)
    expect(not label.hidden and label.fmt_id == 'TEXT_V2_STAR_FIELD', 'Metz shares one line')
    expect(table.concat(label.fmt_args, '/') == 'Jun/1916/Vionville', 'place and month both visible')
    local x, y, w, height = unpack(label.rect)
    expect(310 + x * 659 > 488 and 310 + (x + w) * 659 < 706, 'Metz leaves both neighbours clear')
    expect(128 * height >= 24 and 592 + (y + height) * 128 < 625, 'room for descenders before the tabs')
    forecast(2)
    expect(label.fmt_id == StarRecovery.TEXT_COMPACT, 'discard mismatched site on newer strength')
    forecast(3)
    expect(label.fmt_args[3] == 'Vionville', 'agreeing snapshot after field reply')
    local placed = label.rect
    kids.InfopanelMorale_Group.world_rect = box(706.1, 592, 85, 31)
    forecast(3)
    expect(label.rect == placed, 'ignore subpixel jitter in the screen gap')
    local render = label.Set_Formatted_Text
    function label:Set_Formatted_Text(key, ...)
        if key == StarRecovery.TEXT_FIELD then
            error('combined template unavailable')
        end
        return render(self, key, ...)
    end
    forecast(3)
    expect(
        not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT,
        'keep the date if the combined label fails'
    )
    label.Set_Formatted_Text = render
    forecast(1, 32)
    reply(select_region(32), 4)
    expect(
        not label.hidden
            and label.fmt_id == StarRecovery.TEXT_COMPACT
            and table.concat(label.fmt_args, '/') == 'Jun/1916',
        'Grémilly with matching forecast keeps the date alone'
    )
    -- Exercise a fresh diagnostic budget for the narrow-header cases alone.
    local active = assert(StarUI.get_active_state())
    active.trace_count, active.trace_seen, h.traces = 0, {}, {}
    forecast(3)
    kids.InfopanelMorale_Group.world_rect = box(615, 592, 85, 31)
    reply(select_region(20), 2)
    expect(not label.hidden and label.fmt_id == StarRecovery.TEXT_COMPACT, 'only the date fits in a narrow gap')
    expect(h.has_trace('field=unmeasured'), 'unsupported measurements differ from a rejected template')
    test_district_names(kids, forecast, select_region, reply, label, h)
    test_peronne(kids, forecast, select_region, reply, label)
    test_non_ascii_months(h, kids, forecast, select_region, reply, label)
    test_cut_off_metz(h, select_region, reply, label)
end

local function test_selected_field()
    local atlas = require('V2.Mechanics.depthData')
    -- As packaged by player_front, without mutating the pilot routes.
    local banks, borders, sites, routes = atlas.fixedBanks, atlas.newBorders, atlas.sites, atlas.routes
    local campaign = require('V2.Mechanics.V2_CampaignFields')
    local base = dofile('mod/Data/luaversions/current/lua/V2/Mechanics/depthData.lua')
    local fields = campaign(base)
    atlas.fixedBanks, atlas.newBorders = fields.fixedBanks, fields.newBorders
    atlas.sites, atlas.routes = fields.sites, fields.routes
    local env = getfenv(0)
    local original = env.PGGame
    local h, api = make_ui_harness()
    h.round = 18
    env.PGGame = api
    StarUI._reset_for_test()
    local scene, info = h.make_strategic_scene()
    expect(StarUI.attach(scene, { lazy = api, trace = h.trace }), 'bind May place name')
    local state = assert(StarUI.get_active_state())
    local function select_region(id)
        local count = #h.field_requests
        h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_' .. id } })
        expect(#h.field_requests == count + 1, 'one field query per selected destination')
        return h.field_requests[count + 1].payload
    end
    local function reply(request, level)
        h.net_handlers[1]('V2_FIELD_REPLY', request .. ':' .. level)
    end
    local longwy = select_region(85)
    reply(longwy, 1)
    expect(not state.label.hidden and state.label.fmt_args[1] == 'Beuveille', 'Longwy at two stars')
    local metz = select_region(20)
    expect(state.label.hidden, 'leave Longwy before Metz answers')
    reply(longwy, 1)
    expect(state.label.hidden, 'an earlier answer cannot label Metz')
    reply(metz, 2)
    expect(not state.label.hidden and state.label.fmt_args[1] == 'Vionville', 'Metz at three stars')
    local opening = { region_id = 20, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false }
    local may = StarRecovery.encode_snapshot(18, 1916, 5, { opening })
    local instance
    function api.Get_Instance_Name()
        return assert(instance, 'unavailable')
    end
    h.net_handlers[1](StarRecovery.MSG_SYNC, may)
    expect(not state.label.hidden and state.label.fmt_args[1] == 'Vionville', 'no speculative June date')
    local pending_metz = select_region(20)
    expect(
        state.label.hidden and h.has_trace('no_forecast round=18 region=20 reason=missing_instance'),
        'opening scenario unavailable'
    )
    reply(pending_metz, 2)
    instance = 'CAMPAIGN_STRATEGIC_ALLIES_01'
    StarUI.init_client({ Get_Instance_Name = api.Get_Instance_Name })
    api.Get_Instance_Name = nil
    h.net_handlers[1](StarRecovery.MSG_SYNC, may)
    expect(not state.label.hidden and state.label.fmt_args[1] == 'Jul', 'P269b May panel estimates July')
    h.net_handlers[1](StarRecovery.MSG_CLEAR, StarRecovery.encode_clear(18))
    local first = select_region(32)
    expect(first:match('^18:32:%d+$') and state.label.hidden, 'no invented full-strength field')
    select_region(19)
    local again = select_region(32)
    reply(first, 3)
    reply(again, '03')
    expect(state.label.hidden, 'late and noncanonical replies cannot name a place')
    reply(again, 3)
    local label = assert(state.label, 'expected place label')
    expect(not label.hidden and label.fmt_args[1] == 'Ornes', 'show just the place before a heat map')
    reply(again, 2)
    expect(state.field_depth == 3, 'consume a reply once')
    reply(select_region(32), 1)
    expect(label.hidden, 'no duplicate region or unqualified name')
    reply(select_region(32), 4)
    expect(not label.hidden and label.text == 'TEXT_V2_SITE_32_4', 'Grémilly uses localised label')
    local readback = 'Gr\233milly'
    function label.Get_Text()
        return readback
    end
    reply(select_region(32), 4)
    expect(not label.hidden and label.text == 'TEXT_V2_SITE_32_4', 'exact Western site readback')
    readback = 'Grémilly'
    reply(select_region(40), 2)
    expect(label.hidden, 'a rejected site-only write cannot leave Grémilly on Péronne')
    reply(select_region(32), 3)
    expect(label.hidden, 'a rejected plain write cannot leave Grémilly on Ornes')
    label.Get_Text = nil
    info.kids.Stars_Tooltip_Quad:Set_Hidden(true)
    reply(select_region(32), 3)
    expect(label.hidden, 'hidden star strip also hides the place')
    info.kids.Stars_Tooltip_Quad:Set_Hidden(false)
    local pending = select_region(32)
    h.round = 19
    reply(pending, 3)
    expect(label.hidden, 'ignore reply from a past turn')
    local row = { region_id = 32, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false }
    h.net_handlers[1](StarRecovery.MSG_SYNC, StarRecovery.encode_snapshot(19, 1916, 6, { row }))
    reply(select_region(32), 2)
    expect(not label.hidden and label.fmt_args[1] == 'Jul', 'date takes priority over the field')
    test_metz_header(h, info, select_region, reply, label)
    StarUI._reset_for_test()
    atlas.fixedBanks, atlas.newBorders, atlas.sites, atlas.routes = banks, borders, sites, routes
    env.PGGame = original
end

-- Approximate visible edges from Signal at 1280x720, not game component dumps.
-- A fresh eligible row is a test input: picture 69 cannot establish receipt or eligibility.
local function test_signal_header_gap()
    local env = getfenv(0)
    local original = env.PGGame
    local h, api = make_ui_harness()
    local scene, info = h.make_strategic_scene()
    local kids = header_panel(h, info)
    kids.TerritoryTitle_Text.world_rect = box(351, 595, 168, 24)
    kids.Stars_Group.world_rect = box(520, 596, 47, 22)
    kids.Stars_Tooltip_Quad.world_rect = kids.Stars_Group.world_rect
    kids.InfopanelMorale_Group.world_rect = box(688, 592, 100, 31)
    kids.InfopanelSupply_Group = h.new_widget('supply', box(794, 592, 124, 31))
    env.PGGame = api
    h.round = 19
    StarUI._reset_for_test()
    expect(StarUI.attach(scene, { lazy = api, trace = h.trace }), 'bind short header')
    local select_region = h.signals.StrategicRegionSelected
    local data = { Object = { type_name = 'STRATEGIC_REGION_15' } }
    select_region(data)
    local function deliver(attacked)
        local row = { region_id = 15, cur_stars = 1, max_stars = 2, attacked = attacked, surrounded = false }
        h.net_handlers[1](StarRecovery.MSG_SYNC, StarRecovery.encode_snapshot(19, 1916, 6, { row }))
    end
    deliver(false)
    local state = assert(StarUI.get_active_state())
    local label = assert(state.label, 'clear strip between stars and morale must be usable')
    local x, _, width = unpack(label.rect)
    expect(310 + x * 659 > 567 and 310 + (x + width) * 659 < 688, 'clear of stars and morale')
    expect(
        not label.hidden and not label.mouse and label.fmt_id == StarRecovery.TEXT_COMPACT,
        'inert short date'
    )
    expect(label.fmt_args[1] == 'Jul' and label.fmt_args[2] == '1916', 'short quiet forecast')
    deliver(true)
    expect(label.fmt_args[1] == 'Aug' and label.fmt_args[2] == '1916', 'short attacked forecast')
    kids.InfopanelMorale_Group.world_rect = box(663, 592, 100, 31)
    select_region(data)
    expect(label.hidden, 'do not squeeze or overlap when the gap shrinks')
    kids.InfopanelMorale_Group.world_rect = box(663, 592, 100, 26)
    kids.InfopanelSupply_Group.world_rect = box(794, 592, 124, 26)
    kids.Infopanel_TerritoryTab_Button.world_rect = box(354, 660, 149, 35)
    select_region(data)
    expect(
        not label.hidden and label.fmt_id == StarRecovery.TEXT_EARLIEST_QUIET,
        'full wording when space returns'
    )
    expect(h.clone_calls == 1 and not label.event_src, 'reuse the inert label')
    StarUI._reset_for_test()
    env.PGGame = original
end

local function check_first_forecasts(h, st)
    -- Deliver fresh snapshot for round 16 (Mar 1916): 19 quiet (3/4), 42 attacked (1/3), 55 surrounded (2/4).
    local wire = StarRecovery.encode_snapshot(16, 1916, 3, {
        { region_id = 19, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false },
        { region_id = 42, cur_stars = 1, max_stars = 3, attacked = true, surrounded = false },
        { region_id = 55, cur_stars = 2, max_stars = 4, attacked = false, surrounded = true },
    })
    h.net_handlers[1](StarRecovery.MSG_SYNC, wire)
    expect(
        st.label ~= nil
            and st.label.template == 'TerritoryHeaderMorale_Text'
            and st.label.mouse == false
            and st.label.hidden == false
            and st.label.fmt_id == StarRecovery.TEXT_NEXT_QUIET
            and st.label.fmt_args[1] == 'Apr'
            and st.label.fmt_args[2] == '1916'
            and h.clone_calls == 1,
        'late snapshot lays out lazily once and updates region 19 live to Apr 1916'
    )

    -- Switch to attacked/turn-1 region 42 -> Earliest return May 1916.
    h.signals.StrategicRegionSelected({ Object = { type_name = 'Strategic_Region_42' } })
    expect(
        st.label.hidden == false
            and st.label.fmt_id == StarRecovery.TEXT_EARLIEST_QUIET
            and st.label.fmt_args[1] == 'May'
            and st.label.fmt_args[2] == '1916'
            and h.clone_calls == 1,
        'region 42 shows Earliest return May 1916 without recloning'
    )
end

local function test_client_ui_lifecycle_visibility_and_invalidation()
    local env = getfenv(0)
    local orig_pg = env.PGGame
    local orig_unreg = env.Unregister_GUI_Event_Signal
    local h, pggame = make_ui_harness()
    env.PGGame = pggame
    env.Unregister_GUI_Event_Signal = function()
        h.unregister_calls = h.unregister_calls + 1
    end
    StarUI._reset_for_test()

    local scene, info = h.make_strategic_scene()
    expect(
        StarUI.attach(scene, { lazy = pggame, trace = h.trace }) == true,
        'StarUI attaches cleanly to Strategic_UI'
    )
    local st = assert(StarUI.get_active_state(), 'active state after attach')
    expect(st.label == nil and h.clone_calls == 0, 'binds early and defers label clone until needed')
    expect(#h.sent_to_server == 1 and h.sent_to_server[1].msg == StarRecovery.MSG_REQ, 'requests initial sync')

    -- First valid selection before snapshot retries once (handles pre-resume attach drop), then stays bounded.
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st.label == nil and h.clone_calls == 0, 'hidden before snapshot arrives')
    expect(
        #h.sent_to_server == 2 and h.sent_to_server[2].msg == StarRecovery.MSG_REQ,
        'retries once on first select'
    )
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(#h.sent_to_server == 2, 'subsequent same-round clicks do not spam sync reqs')

    local routes = require('V2.Mechanics.depthData')
    local enabled = routes.fixedBanks and routes.newBorders and routes.routes[19]
    expect(#h.field_requests == (enabled and 2 or 0), 'only packed routes ask for the site on each selection')

    check_first_forecasts(h, st)

    -- Switch to surrounded region 55 -> hidden (no date, no hidden intel).
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_55' } })
    expect(st.label.hidden == true, 'surrounded region 55 hidden')
    expect(h.has_trace('no_forecast round=16 region=55 reason=surrounded'), 'show why no date is offered')

    -- Switch to full-star Paris (1) -> hidden.
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_1' } })
    expect(st.label.hidden == true, 'full-star region 1 hidden')

    -- Stock visibility guard: hiding Stars_Tooltip_Quad hides label even on damaged region 19.
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st.label.hidden == false, 'region 19 visible when stock stars visible')
    info.kids.Stars_Tooltip_Quad:Set_Hidden(true)
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st.label.hidden == true, 'hidden when stock stars widget is hidden')
    info.kids.Stars_Tooltip_Quad:Set_Hidden(false)
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st.label.hidden == false, 'visible again when stock stars visible')

    -- Post-battle same-round clear immediately hides stale pre-battle date!
    h.net_handlers[1](StarRecovery.MSG_CLEAR, StarRecovery.encode_clear(16))
    expect(st.label.hidden == true, 'immediately hidden on post-battle clear in same round')

    -- Fresh post-battle snapshot from normal stock OnAIHeatMapFinished -> region 19 is now attacked (+2).
    local post_wire = StarRecovery.encode_snapshot(16, 1916, 3, {
        { region_id = 19, cur_stars = 2, max_stars = 4, attacked = true, surrounded = false },
    })
    h.net_handlers[1](StarRecovery.MSG_SYNC, post_wire)
    expect(
        st.label.hidden == false
            and st.label.fmt_id == StarRecovery.TEXT_EARLIEST_QUIET
            and st.label.fmt_args[1] == 'May',
        'post-battle normal heatmap updates region 19 to Earliest return May 1916'
    )

    -- Round advances to 17 before fresh snapshot -> stale round 16 snapshot hides and requests once.
    h.round = 17
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st.label.hidden == true, 'stale round hides label')
    expect(#h.sent_to_server == 3 and h.sent_to_server[3].msg == StarRecovery.MSG_REQ, 'requests round 17 sync')

    -- Deselect hides label.
    h.signals.StrategicRegionSelected({ Object = nil })
    expect(st.label.hidden == true, 'deselect hides label')

    -- Repeat attach to same scene is idempotent (no duplicate clone).
    expect(StarUI.attach(scene, { lazy = pggame, trace = h.trace }) == true, 'repeat attach idempotent')
    expect(
        h.destroy_calls == 0 and h.unregister_calls == 0 and h.clone_calls == 1,
        'zero Destroy/Unregister calls and single clone'
    )

    env.PGGame = orig_pg
    env.Unregister_GUI_Event_Signal = orig_unreg
    StarUI._reset_for_test()
end

local function test_retry_refused_region_signal()
    local env = getfenv(0)
    local original = env.PGGame
    local h, api = make_ui_harness()
    env.PGGame = api
    StarUI._reset_for_test()
    local scene = h.make_strategic_scene()
    local register = api.Register_Global_Signal
    api.Register_Global_Signal = function()
        return nil
    end
    expect(not StarUI.attach(scene), 'unbound selection signal is not a live campaign panel')
    expect(
        not StarUI.get_active_state() and #h.sent_to_server == 0 and #h.field_requests == 0,
        'no orphaned forecast request'
    )
    api.Register_Global_Signal = register
    expect(StarUI.attach(scene), 'next scene load can bind the signal')
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    local state = assert(StarUI.get_active_state(), 'selection bound before the inline response')
    expect(state.selected_region == 19 and #h.net_handlers == 1, 'single listener recovers selection')
    StarUI._reset_for_test()
    env.PGGame = original
end

local function test_inline_reply_and_rejected_label_move()
    local env = getfenv(0)
    local h, api = make_ui_harness()
    local original = env.PGGame
    env.PGGame = api
    StarUI._reset_for_test()
    local scene, info = h.make_strategic_scene()
    h.round = 0
    expect(StarUI.attach(scene, { lazy = api }), 'attach before the campaign resumes')
    h.round = 16
    local wire = StarRecovery.encode_snapshot(16, 1916, 3, {
        { region_id = 19, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false },
    })
    local requests = 0
    api.Server_Send_Network_Message = function(msg, payload)
        if msg == 'V2_FIELD_REQUEST' then
            h.net_handlers[1]('V2_FIELD_REPLY', payload .. ':2')
            return
        end
        expect(msg == StarRecovery.MSG_REQ, 'inline server receives only forecast and site requests')
        requests = requests + 1
        h.net_handlers[1](StarRecovery.MSG_SYNC, wire)
    end
    local function select_verdun()
        h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    end
    select_verdun()
    local state = assert(StarUI.get_active_state(), 'selection bound before the inline response')
    local label = assert(state.label, 'label created during inline response')
    expect(requests == 1 and not label.hidden, 'same-stack reply remains visible after selection')
    local move = label.Set_Bounds
    info.kids.Stars_Tooltip_Quad.world_rect.y = 0.40
    label.Set_Bounds = function()
        return false
    end
    select_verdun()
    expect(label.hidden and not state.last_rect, 'refused move cannot leave a date on the old slot')
    label.Set_Bounds = nil
    select_verdun()
    expect(label.hidden and not state.last_rect, 'unpositionable label remains hidden')
    label.Set_Bounds = move
    select_verdun()
    expect(not label.hidden and state.last_rect and h.clone_calls == 1, 'next selection repairs placement')
    local format = label.Set_Formatted_Text
    label.Set_Formatted_Text = function()
        return false
    end
    select_verdun()
    expect(label.hidden, 'a rejected date must not show the previous selection')
    label.Set_Formatted_Text = format
    select_verdun()
    expect(not label.hidden, 'a recovered text widget can show the current date')
    h.net_handlers[1](StarRecovery.MSG_CLEAR, wire)
    expect(label.hidden and not StarUI.get_cached_snapshot(), 'a clear cannot carry a forecast')
    StarUI._reset_for_test()
    env.PGGame = original
end

local function record_gui_signals(env, h)
    env.Register_GUI_Event_Signal = function(event_name, widget, fn)
        h.gui_signals[#h.gui_signals + 1] = { event = event_name, widget = widget, fn = fn }
    end
end

local function test_client_ui_scene_link_reload_and_unhidden()
    local env = getfenv(0)
    local orig_pg = env.PGGame
    local orig_reg = env.Register_GUI_Event_Signal
    local orig_unreg = env.Unregister_GUI_Event_Signal
    local h, pggame = make_ui_harness()
    env.PGGame = pggame
    record_gui_signals(env, h)
    env.Unregister_GUI_Event_Signal = function()
        h.unregister_calls = h.unregister_calls + 1
    end
    StarUI._reset_for_test()

    -- 1. Broken GUISceneReference returning nil fails closed and logs reason.
    local broken = {
        Get_Local_Component = function(_, name)
            if name == 'RegionInfopanel_Scene' then
                return {
                    Get_Scene_Link = function()
                        return nil
                    end,
                }
            end
            return nil
        end,
    }
    expect(
        StarUI.attach(broken, { lazy = pggame, trace = h.trace }) == false,
        'nil Get_Scene_Link fails closed'
    )
    expect(h.has_trace('attach_fail no_info_scene'), 'logs attach_fail reason')
    for _ = 1, 30 do
        expect(not StarUI.attach(broken, { lazy = pggame, trace = h.trace }), 'bad scene remains closed')
    end
    expect(#h.traces == 1, 'repeated failed binds emit only one diagnostic')

    -- 2. GUISceneReference + Component_Unhidden lazily lays out and reveals when C++ unhides panel/stars.
    local scene1, info1, info_ref1 = h.make_strategic_scene()
    info_ref1:Set_Hidden(true)
    expect(
        StarUI.attach(scene1, { lazy = pggame, trace = h.trace }) == true,
        'attaches via GUISceneReference:Get_Scene_Link'
    )
    local st1 = assert(StarUI.get_active_state(), 'active state after scene1 attach')
    expect(st1.info_ref == info_ref1 and st1.info_scene == info1, 'stores both ref and link')

    local wire16 = StarRecovery.encode_snapshot(16, 1916, 3, {
        { region_id = 19, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false },
    })
    h.net_handlers[1](StarRecovery.MSG_SYNC, wire16)
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st1.label == nil, 'stays hidden and uncloned while RegionInfopanel_Scene ref is hidden')

    info_ref1:Set_Hidden(false)
    h.fire_gui_signal('Component_Unhidden', info_ref1)
    expect(
        st1.label ~= nil and st1.label.hidden == false,
        'Component_Unhidden on info_ref lays out and reveals label without extra click'
    )

    info1.kids.Stars_Tooltip_Quad:Set_Hidden(true)
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st1.label.hidden == true, 'hides when Stars_Tooltip_Quad hidden')
    info1.kids.Stars_Tooltip_Quad:Set_Hidden(false)
    h.fire_gui_signal('Component_Unhidden', info1.kids.Stars_Tooltip_Quad)
    expect(st1.label.hidden == false, 'Component_Unhidden on stars_anchor restores label')

    -- 3. Same-round new Strategic_UI scene (manual reload / campaign switch) invalidates cached_snapshot!
    local scene2, info2 = h.make_strategic_scene()
    info2.kids.TerritoryHeaderMorale_Text.no_formatted_text = true
    expect(
        StarUI.attach(scene2, { lazy = pggame, trace = h.trace }) == true,
        're-attaches to new Strategic_UI scene'
    )
    local st2 = assert(StarUI.get_active_state(), 'active state after scene2 attach')
    expect(StarUI.get_cached_snapshot() == nil, 'clears stale cached_snapshot across new Strategic_UI scene')
    expect(#h.sent_to_server == 2 and h.sent_to_server[2].msg == StarRecovery.MSG_REQ, 'requests fresh sync')
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(st2.label == nil, 'stays hidden on same-round reload when server is silent')

    -- 4. Missing Set_Formatted_Text fails closed instead of rendering raw ##0 ##1 placeholders via Set_Text.
    h.net_handlers[1](StarRecovery.MSG_SYNC, wire16)
    expect(
        st2.label ~= nil and st2.label.hidden == true and st2.label.text == nil,
        'fails closed without calling Set_Text when Set_Formatted_Text is absent'
    )
    expect(h.has_trace('missing_set_formatted_text'), 'logs missing_set_formatted_text reason')
    expect(h.destroy_calls == 0 and h.unregister_calls == 0, 'zero Destroy/Unregister calls on scene switch')

    env.PGGame = orig_pg
    env.Register_GUI_Event_Signal = orig_reg
    env.Unregister_GUI_Event_Signal = orig_unreg
    StarUI._reset_for_test()
end

local function test_hidden_layout_retries_same_click_and_badge_guards()
    local env = getfenv(0)
    local orig_pg = env.PGGame
    local orig_reg = env.Register_GUI_Event_Signal
    local h, pggame = make_ui_harness()
    env.PGGame = pggame
    record_gui_signals(env, h)
    StarUI._reset_for_test()

    -- 1. Hidden scene with zero bounds and round=0 (pre-resume) must still bind early without failing!
    h.round = 0
    local scene, info, info_ref = h.make_strategic_scene()
    info_ref:Set_Hidden(true)
    info.world_rect = { x = 0, y = 0, width = 0, height = 0 }
    info.kids.Stars_Tooltip_Quad.world_rect = { x = 0, y = 0, width = 0, height = 0 }
    local cutoff = h.new_widget('CutOff_Quad', { x = 0, y = 0, width = 0, height = 0 })
    cutoff:Set_Hidden(true)
    info.kids.CutOff_Quad = cutoff
    local disunity = h.new_widget('Disunity_Quad', { x = 0, y = 0, width = 0, height = 0 })
    disunity:Set_Hidden(true)
    info.kids.Disunity_Quad = disunity
    expect(
        StarUI.attach(scene, { lazy = pggame, trace = h.trace }) == true,
        'binds early despite hidden zero bounds and round=0'
    )
    expect(
        #h.sent_to_server == 0 and #h.field_requests == 0 and h.has_trace('sync_defer no_round'),
        'defers sync while round=0'
    )

    -- Save resumes (round=16) and snapshot arrives while panel is still hidden.
    h.round = 16
    local wire16 = StarRecovery.encode_snapshot(16, 1916, 3, {
        { region_id = 19, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false },
    })
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    expect(#h.sent_to_server == 1, 'first valid selection after round resume sends sync req')
    h.net_handlers[1](StarRecovery.MSG_SYNC, wire16)
    expect(h.clone_calls == 0, 'does not clone while panel is hidden')

    -- Reveal while bounds are still zero -> defers cleanly without permanent failure.
    info_ref:Set_Hidden(false)
    h.fire_gui_signal('Component_Unhidden', info_ref)
    expect(h.clone_calls == 0 and h.has_trace('layout_defer zero_bounds'), 'defers on zero live bounds')

    -- 2. Give live bounds; HIDDEN CutOff_Quad with non-zero bounds over right slot must NOT be covered!
    info.world_rect = { x = 0.02, y = 0.15, width = 0.28, height = 0.50 }
    info.kids.Stars_Tooltip_Quad.world_rect = { x = 0.03, y = 0.20, width = 0.10, height = 0.024 }
    info.kids.InfopanelMorale_Group.world_rect = { x = 0.03, y = 0.27, width = 0.24, height = 0.04 }
    cutoff.world_rect = { x = 0.13, y = 0.20, width = 0.16, height = 0.024 }
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    local st = assert(StarUI.get_active_state(), 'active state after live layout')
    expect(
        st.label ~= nil and st.label.hidden == false and h.clone_calls == 1 and st.last_rect.y > 0.15,
        'same click avoids hidden CutOff_Quad and places label cleanly below stars'
    )

    -- 3. Hidden Disunity_Quad starts with zero bounds, then becomes visible with real bounds on SAME selection!
    disunity.world_rect = { x = 0.02, y = 0.225, width = 0.28, height = 0.03 }
    disunity:Set_Hidden(false)
    -- Above stars is also blocked by TerritoryTitle_Text -> all 3 slots now occupied!
    info.kids.TerritoryTitle_Text.world_rect = { x = 0.02, y = 0.15, width = 0.28, height = 0.049 }
    h.fire_gui_signal('Component_Unhidden', disunity)
    expect(
        st.label.hidden == true and h.has_trace('layout_fail no_fit') and h.clone_calls == 1,
        'badge Component_Unhidden on same selection immediately hides instead of covering Disunity_Quad'
    )

    -- 4. Turn rollover on SAME selection: round advances 16 -> 17 while Disunity clears and snapshot arrives.
    h.round = 17
    disunity.world_rect = { x = 0, y = 0, width = 0, height = 0 }
    disunity:Set_Hidden(true)
    h.fire_gui_signal('Component_Unhidden', cutoff)
    expect(st.label.hidden == true, 'stale round 16 stays hidden on rollover even when slot clears')
    local wire17 = StarRecovery.encode_snapshot(17, 1916, 4, {
        { region_id = 19, cur_stars = 3, max_stars = 4, attacked = false, surrounded = false },
    })
    h.net_handlers[1](StarRecovery.MSG_SYNC, wire17)
    expect(
        st.label.hidden == false
            and st.label.fmt_args[1] == 'May'
            and st.last_rect.y > 0.15
            and h.clone_calls == 1,
        'rollover snapshot updates same selection cleanly below stars without covering CutOff_Quad'
    )

    -- Repeated clicks keep traces strictly bounded and single-line (no per-frame or click spam).
    for _ = 1, 50 do
        h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    end
    expect(#h.traces <= 24, 'traces stay strictly bounded under repeated clicks')
    for i = 1, #h.traces do
        expect(string.find(h.traces[i], '\n', 1, true) == nil, 'every trace is a single line')
    end

    env.PGGame = orig_pg
    env.Register_GUI_Event_Signal = orig_reg
    StarUI._reset_for_test()
end

local function count_keys(tbl)
    local n = 0
    if type(tbl) ~= 'table' then
        return n
    end
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

local function has_star_recovery_saved_key(st)
    if type(st) ~= 'table' then
        return false
    end
    if st.star_recovery ~= nil then
        return true
    end
    return type(st.root) == 'table' and type(st.root.slots) == 'table' and st.root.slots.star_recovery ~= nil
end

local function execute_strategic_entry()
    package.loaded['AI.TGWStrategicAI'] = true
    package.loaded['AI.V2_BestAI_Strategic'] = nil
    local chunk, err = loadfile('mod/Data/luaversions/current/lua/AI/V2_BestAI_Strategic.lua')
    expect(type(chunk) == 'function', 'load V2_BestAI_Strategic: ' .. tostring(err))
    if chunk then
        chunk()
    end
end

local function test_strategic_ai_producer_and_relay()
    local env = getfenv(0)
    local orig_pg = env.PGGame
    local orig_pgserver = env.PGServer
    local orig_pgai = env.PGAI
    local orig_ai = env.TGWStrategicAI
    local orig_init = env.InitializeAI
    local orig_strat_state = env.V2_BestAI_StratState
    local orig_hm_cb = env.V2_BestAI_Strat_OnAIHeatMapFinished
    local orig_sync_cb = env.V2_StarRecovery_Sync

    local client_msgs = {}
    local ai_rpcs = {}
    local server_net_handlers = {}
    local generate_hm_calls = 0
    local stock_hm_calls = 0
    local stock_atk_calls = 0

    local backing = {
        [0] = { RegionID = 19, CurStars = 3, MaxStars = 4, AttackedThisTurn = false, Surrounded = false },
    }
    local hm_ud = newproxy(true)
    getmetatable(hm_ud).__index = function(_, idx)
        return backing[idx]
    end

    env.PGGame = {
        Register_Global_Signal = function() end,
        Register_Network_Message_Handler = function(fn)
            server_net_handlers[#server_net_handlers + 1] = fn
        end,
        Client_Send_Network_Message = function(_, msg, payload)
            if msg == StarRecovery.MSG_SYNC or msg == StarRecovery.MSG_CLEAR then
                client_msgs[#client_msgs + 1] = { msg = msg, payload = payload }
            end
        end,
        Get_Campaign_Game_Round = function()
            return 16
        end,
        Get_Campaign_Date_Year = function()
            return 1916
        end,
        Get_Campaign_Date_Month = function()
            return 3
        end,
        Get_Object_Attribute_Value = function()
            return 0
        end,
        Char_Ptr_To_LuaString = function(s)
            return tostring(s or '')
        end,
    }
    env.PGServer = {
        Send_AI_Function_Call = function(player, fn_name, arg)
            ai_rpcs[#ai_rpcs + 1] = { player = player, fn = fn_name, arg = arg }
        end,
    }
    env.PGAI = {
        AICommandStrategic_Generate_Heat_Map = function()
            generate_hm_calls = generate_hm_calls + 1
        end,
    }
    env.TGWStrategicAI = {
        HeatMap = hm_ud,
        HeatMapSize = 1,
        GameRound = 16,
        OnAIHeatMapFinished = function(_, _)
            stock_hm_calls = stock_hm_calls + 1
        end,
        StrategicAttackFinished = function(_, _)
            stock_atk_calls = stock_atk_calls + 1
        end,
    }
    env.InitializeAI = function() end
    env.V2_BestAI_StratState = { disabled = false, sentinel = 42 }

    -- Load V2_BestAI_Strategic without modifying stock TGWStrategicAI require.
    local orig_loaded_stock = package.loaded['AI.TGWStrategicAI']
    local orig_loaded_entry = package.loaded['AI.V2_BestAI_Strategic']
    execute_strategic_entry()

    local state_before = env.V2_BestAI_StratState
    local keys_before = count_keys(state_before)

    -- 1. Before any normal heatmap finishes, V2_StarRecovery_Sync does NOTHING (zero Generate_Heat_Map!).
    env.V2_StarRecovery_Sync()
    expect(#client_msgs == 0 and generate_hm_calls == 0, 'reload/initial sync never forces Generate_Heat_Map')

    -- 2. Normal stock OnAIHeatMapFinished runs stock first, then pushes snapshot.
    env.TGWStrategicAI.OnAIHeatMapFinished({}, { self = env.TGWStrategicAI })
    expect(stock_hm_calls == 1, 'stock OnAIHeatMapFinished ran unmodified')
    expect(#client_msgs == 1 and client_msgs[1].msg == StarRecovery.MSG_SYNC, 'pushed V2_STAR_RECOVERY_SYNC')
    expect(env.V2_BestAI_StratState == state_before, 'existing AI state table identity preserved')
    expect(count_keys(env.V2_BestAI_StratState) == keys_before, 'zero keys added to V2_BestAI_StratState')
    expect(env.V2_BestAI_StratState.sentinel == 42, 'existing AI state sentinel preserved')

    -- 3. Now that current-round heatmap is fresh and non-dirty, V2_StarRecovery_Sync serves it cleanly.
    env.V2_StarRecovery_Sync()
    expect(
        #client_msgs == 2 and client_msgs[2].msg == StarRecovery.MSG_SYNC,
        'serves current non-dirty heatmap'
    )
    expect(generate_hm_calls == 0, 'still zero Generate_Heat_Map calls')

    -- 4. Battle finishes in same round -> immediately sends CLEAR and marks dirty!
    env.TGWStrategicAI.StrategicAttackFinished({}, { self = env.TGWStrategicAI })
    expect(stock_atk_calls == 1, 'stock StrategicAttackFinished ran')
    expect(#client_msgs == 3 and client_msgs[3].msg == StarRecovery.MSG_CLEAR, 'post-battle clear emitted')
    expect(env.V2_BestAI_StratState == state_before, 'existing AI state table identity kept after battle clear')
    expect(env.V2_BestAI_StratState.sentinel == 42, 'existing AI state sentinel kept after battle clear')
    expect(
        not has_star_recovery_saved_key(env.V2_BestAI_StratState),
        'zero star_recovery key in saved AI state'
    )

    -- 5. While dirty after battle, V2_StarRecovery_Sync refuses to send stale pre-battle heatmap!
    env.V2_StarRecovery_Sync()
    expect(
        #client_msgs == 3 and generate_hm_calls == 0,
        'dirty post-battle state stays hidden until next normal heatmap'
    )

    -- 6. Strategic MapRelay forwards V2_STAR_RECOVERY_REQ -> Send_AI_Function_Call('V2_StarRecovery_Sync').
    Server._reset_for_test()
    server_net_handlers = {}
    ModStore.set_bridge(nil)
    local fake_ai_player = { id = 'ai_p' }
    expect(
        MapRelay.attach('strategic', function()
            return fake_ai_player
        end, 'V2_ModSetting_Strat', {}),
        'MapRelay strategic attach'
    )
    for i = 1, #server_net_handlers do
        server_net_handlers[i](StarRecovery.MSG_REQ, '')
    end
    expect(
        #ai_rpcs == 1 and ai_rpcs[1].player == fake_ai_player and ai_rpcs[1].fn == 'V2_StarRecovery_Sync',
        'MapRelay forwards V2_STAR_RECOVERY_REQ to V2_StarRecovery_Sync'
    )

    package.loaded['AI.TGWStrategicAI'] = orig_loaded_stock
    package.loaded['AI.V2_BestAI_Strategic'] = orig_loaded_entry
    env.PGGame = orig_pg
    env.PGServer = orig_pgserver
    env.PGAI = orig_pgai
    env.TGWStrategicAI = orig_ai
    env.InitializeAI = orig_init
    env.V2_BestAI_StratState = orig_strat_state
    env.V2_BestAI_Strat_OnAIHeatMapFinished = orig_hm_cb
    env.V2_StarRecovery_Sync = orig_sync_cb
    Server._reset_for_test()
end

local function load_best_ai_strat(env, sim, hm_ud)
    -- Build 17044257 re-executes the stock entry. Reusing its old table here would
    -- stack yesterday's wrapper on the new one and send the same forecast twice.
    env.TGWStrategicAI = {
        HeatMap = hm_ud,
        HeatMapSize = 1,
        GameRound = 16,
        OnAIHeatMapFinished = function()
            sim.stock_calls = sim.stock_calls + 1
        end,
        StrategicAttackFinished = function() end,
    }
    env.InitializeAI = function() end
    execute_strategic_entry()
end

local function make_p244a_env(h, pggame)
    local sim = {
        round = 0,
        year = 1916,
        month = 5,
        generate_hm_calls = 0,
        pushed = 0,
        stock_calls = 0,
        hm_backing = {
            [0] = { RegionID = 19, CurStars = 3, MaxStars = 4, AttackedThisTurn = false, Surrounded = false },
        },
    }
    local hm_ud = newproxy(true)
    getmetatable(hm_ud).__index = function(_, idx)
        return sim.hm_backing[idx]
    end
    pggame.Get_Campaign_Game_Round = function()
        return sim.round
    end
    pggame.Get_Campaign_Date_Year = function()
        return sim.year
    end
    pggame.Get_Campaign_Date_Month = function()
        return sim.month
    end
    pggame.Get_Object_Attribute_Value = function()
        return 0
    end
    pggame.Char_Ptr_To_LuaString = function(s)
        return tostring(s or '')
    end
    pggame.Server_Send_Network_Message = function(msg, payload)
        h.sent_to_server[#h.sent_to_server + 1] = { msg = msg, payload = payload }
        if msg == StarRecovery.MSG_REQ and type(getfenv(0).V2_StarRecovery_Sync) == 'function' then
            getfenv(0).V2_StarRecovery_Sync()
        end
    end
    pggame.Client_Send_Network_Message = function(_, msg, payload)
        if msg == StarRecovery.MSG_SYNC or msg == StarRecovery.MSG_CLEAR then
            sim.pushed = sim.pushed + 1
            for i = 1, #h.net_handlers do
                h.net_handlers[i](msg, payload)
            end
        end
    end
    return sim, hm_ud
end

local function check_end_turn_forecasts(h, sim)
    -- Late delivery updates already-selected enemy Verdun (19) on the SAME selection without re-clicking!
    local st34 = assert(StarUI.get_active_state(), 'active state after end-turn refresh')
    expect(
        sim.pushed == 1
            and sim.stock_calls == 1
            and sim.generate_hm_calls == 0
            and st34.label ~= nil
            and st34.label.hidden == false
            and st34.label.fmt_id == StarRecovery.TEXT_EARLIEST_QUIET
            and st34.label.fmt_args[1] == 'Aug'
            and st34.label.fmt_args[2] == '1916'
            and h.clone_calls == 1,
        'end-turn heatmap updates already-selected enemy Verdun to Aug 1916'
    )

    -- Owned damaged region (20) shows +1 month (Jul 1916) reusing the single cloned label.
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_20' } })
    expect(
        st34.label.hidden == false
            and st34.label.fmt_id == StarRecovery.TEXT_NEXT_QUIET
            and st34.label.fmt_args[1] == 'Jul'
            and st34.label.fmt_args[2] == '1916'
            and h.clone_calls == 1,
        'owned damaged region 20 shows Jul 1916'
    )

    expect(
        h.has_trace('show round=19 region=19 date=8/1916 from=6/1916 stars=3/4 attacked=true surrounded=false')
            and h.has_trace(
                'show round=19 region=20 date=7/1916 from=6/1916 stars=2/4 attacked=false surrounded=false'
            ),
        'the shown date records the selected June row, not the previous region or pre-battle date'
    )

    -- Unknown-flag region (21) is omitted. Keep its date hidden instead of guessing next month.
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_21' } })
    expect(st34.label.hidden == true, 'unknown-flag region 21 stays hidden')
    expect(not h.has_trace('show round=19 region=21 '), 'no display receipt for a missing flag')
    expect(h.destroy_calls == 0 and h.unregister_calls == 0, 'zero Destroy or Unregister calls')
end

local function test_p244a_dirty_load_return_and_end_turn_refresh()
    local env = getfenv(0)
    local orig_pg, orig_pgai = env.PGGame, env.PGAI
    local orig_ai, orig_init = env.TGWStrategicAI, env.InitializeAI
    local orig_reg = env.Register_GUI_Event_Signal
    local orig_strat_state = env.V2_BestAI_StratState
    local orig_hm_cb = env.V2_BestAI_Strat_OnAIHeatMapFinished
    local orig_sync_cb = env.V2_StarRecovery_Sync
    local orig_loaded_stock = package.loaded['AI.TGWStrategicAI']
    local orig_loaded_entry = package.loaded['AI.V2_BestAI_Strategic']

    local h, pggame = make_ui_harness()
    local sim, hm_ud = make_p244a_env(h, pggame)
    env.PGGame = pggame
    env.PGAI = {
        AICommandStrategic_Generate_Heat_Map = function()
            sim.generate_hm_calls = sim.generate_hm_calls + 1
        end,
    }
    env.V2_BestAI_StratState = { disabled = false }
    record_gui_signals(env, h)
    StarUI._reset_for_test()

    -- P244a logged round 18 on load and return. Model a missing snapshot, not a measured callback count.
    -- Phase 09: hide on early attach (round=0) until a current heat map arrives.
    load_best_ai_strat(env, sim, hm_ud)
    local scene09, _, info_ref09 = h.make_strategic_scene()
    info_ref09:Set_Hidden(true)
    expect(
        StarUI.attach(scene09, { lazy = pggame, trace = h.trace }) == true,
        '09 attaches early while hidden and round=0'
    )
    sim.round = 18
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    info_ref09:Set_Hidden(false)
    h.fire_gui_signal('Component_Unhidden', info_ref09)
    expect(
        sim.pushed == 0 and sim.generate_hm_calls == 0 and h.clone_calls == 0,
        '09 dirty manual load stays hidden without generating a heat map'
    )
    expect(h.has_trace('hide no_snapshot round=18'), '09 logs bounded no_snapshot reason')

    -- Phase 34: human tactical return (same round 18, fresh Strategic_UI + dirty server).
    load_best_ai_strat(env, sim, hm_ud)
    local scene34, _, info_ref34 = h.make_strategic_scene()
    info_ref34:Set_Hidden(true)
    expect(
        StarUI.attach(scene34, { lazy = pggame, trace = h.trace }) == true,
        '34 attaches cleanly after tactical return'
    )
    h.signals.StrategicRegionSelected({ Object = { type_name = 'STRATEGIC_REGION_19' } })
    info_ref34:Set_Hidden(false)
    h.fire_gui_signal('Component_Unhidden', info_ref34)
    expect(
        sim.pushed == 0 and sim.generate_hm_calls == 0 and h.clone_calls == 0,
        '34 dirty tactical return stays hidden with zero stale carryover'
    )

    -- Simulate End Turn -> round 19 (Jun 1916), natural OnAIHeatMapFinished with enemy + owned + unknown rows.
    sim.round, sim.year, sim.month = 19, 1916, 6
    sim.hm_backing = {
        [0] = {
            RegionID = 19,
            AIOwned = true,
            CurStars = 3,
            MaxStars = 4,
            AttackedThisTurn = true,
            Surrounded = false,
        },
        [1] = {
            RegionID = 20,
            AIOwned = false,
            CurStars = 2,
            MaxStars = 4,
            AttackedThisTurn = false,
            Surrounded = false,
        },
        [2] = { RegionID = 21, AIOwned = false, CurStars = 2, MaxStars = 4, Surrounded = false },
    }
    env.TGWStrategicAI.HeatMapSize = 3
    env.TGWStrategicAI.GameRound = 19
    env.TGWStrategicAI.OnAIHeatMapFinished({}, { self = env.TGWStrategicAI })

    check_end_turn_forecasts(h, sim)

    package.loaded['AI.TGWStrategicAI'] = orig_loaded_stock
    package.loaded['AI.V2_BestAI_Strategic'] = orig_loaded_entry
    env.PGGame, env.PGAI = orig_pg, orig_pgai
    env.TGWStrategicAI, env.InitializeAI = orig_ai, orig_init
    env.Register_GUI_Event_Signal = orig_reg
    env.V2_BestAI_StratState = orig_strat_state
    env.V2_BestAI_Strat_OnAIHeatMapFinished = orig_hm_cb
    env.V2_StarRecovery_Sync = orig_sync_cb
    StarUI._reset_for_test()
    Server._reset_for_test()
end

test_calendar_math()
test_compute_rules()
test_codec_and_heatmap_proxy()
test_unknown_month_is_not_quiet()
test_non_overlapping_geometry()
test_selected_field()
test_signal_header_gap()
test_client_ui_lifecycle_visibility_and_invalidation()
test_retry_refused_region_signal()
test_inline_reply_and_rejected_label_move()
test_client_ui_scene_link_reload_and_unhidden()
test_hidden_layout_retries_same_click_and_badge_guards()
test_strategic_ai_producer_and_relay()
test_p244a_dirty_load_return_and_end_turn_refresh()
print('test_star_recovery: OK')
