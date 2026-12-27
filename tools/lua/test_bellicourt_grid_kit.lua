-- Offline verification for tools/lua/V2_TESTBellicourtGrid.lua (Bellicourt Held Ground Grid TEST kit).
local H = require('tools.lua.harness')
local EngineMocks = assert(dofile('tools/lua/engine_mocks.lua'), 'load engine_mocks')
local check = H.check

local SCRIPT_PATH = arg and arg[1] or 'tools/lua/V2_TESTBellicourtGrid.lua'

local function has_log(logs, needle)
    for i = 1, #logs do
        if logs[i]:find(needle, 1, true) then
            return true
        end
    end
    return false
end

local function make_bellicourt_env(opts)
    local cfg = type(opts) == 'table' and opts or {}
    local logs = {}
    local vetoes, clears, cache_cbs, signals = {}, 0, {}, {}
    local cp_x = {
        id = 101,
        name = 'CAPTURE_POINT_GERMAN_01_000',
        team = cfg.cp_x_team ~= nil and cfg.cp_x_team or 0,
        x = 320,
        y = 400,
        states = {},
    }
    local cp_y = {
        id = 102,
        name = 'CAPTURE_POINT_GERMAN_02_000',
        team = cfg.cp_y_team ~= nil and cfg.cp_y_team or 0,
        x = 4200,
        y = -8380,
        states = cfg.cp_y_marked and { V2_HeldGroundNoBuild = true } or {},
    }
    local objs = {
        [cp_x.name] = cp_x,
        [cp_y.name] = cp_y,
    }
    local reg_names = cfg.reg_names
        or {
            [23] = 'Capturable_Region_German_01',
            [24] = 'Capturable_Region_German_02',
            [27] = 'Capturable_Region_German_Home',
        }
    local function site_mask(x, y)
        if y == 2020 and x >= 3380 and x <= 5300 then
            return 2 ^ 23
        end
        if y == 5220 and x >= 3380 and x <= 5300 then
            return 2 ^ 27
        end
        if y == -8380 and x >= 6740 and x <= 8660 then
            return 2 ^ 24
        end
        return 0
    end
    local human_ref = { id = 2001 }
    local ai_ref = { id = 2002 }
    local supply = cfg.supply or 1200

    local env = H.sandbox()
    env.require = function(name)
        check(
            name == 'MapScripts.V2_BELLICOURT_00',
            'loads unmodified Bellicourt script only: ' .. tostring(name)
        )
        return true
    end
    env.Get_Is_Campaign = function()
        return cfg.campaign == true
    end
    env.Get_Instance_Name = function()
        return cfg.instance or 'V2_BELLICOURT_00'
    end
    env.Is_Player_Human = function(ref)
        if ref == human_ref then
            return cfg.human_is_human ~= false
        end
        if ref == ai_ref then
            return cfg.ai_is_human == true
        end
        return false
    end
    env.Get_Object_By_Name = function(n)
        return objs[n]
    end
    env.Is_Object_Valid = function(o)
        return type(o) == 'table' and o.id ~= nil
    end
    env.Get_Object_ID = function(o)
        return type(o) == 'table' and o.id or nil
    end
    env.Get_Object_Name = function(o)
        return type(o) == 'table' and o.name or nil
    end
    env.Get_Capture_Point_Owning_Team = function(o)
        return type(o) == 'table' and o.team or nil
    end
    env.Get_Object_X = function(o)
        return type(o) == 'table' and o.x or nil
    end
    env.Get_Object_Y = function(o)
        return type(o) == 'table' and o.y or nil
    end
    env.Is_Object_In_State = function(o, st)
        EngineMocks.assert_valid_object_state(st)
        return type(o) == 'table' and o.states[st] == true
    end
    env.Register_Global_Signal = function(sig, fn)
        signals[sig] = fn
        return true
    end
    env.MapData = {
        SideAInfo = {
            FactionRef = cfg.human_faction or 'Faction2',
            TeamRef = 0,
            PlayerRef = human_ref,
        },
        SideBInfo = {
            FactionRef = cfg.ai_faction or 'Faction1',
            TeamRef = 1,
            PlayerRef = ai_ref,
        },
    }
    env.PGGame = {
        Get_Terrain_Region_Name = function(bit)
            return reg_names[bit]
        end,
        Get_Terrain_Region_Bits_At_Location = function(x, y)
            return site_mask(x, y)
        end,
        Get_Player_Currency = function()
            return supply
        end,
        Get_Object_Type_Name = function(o)
            return o.kind or 'FIRING_TRENCH_BASIC'
        end,
        Is_Object_In_State = function(o, st)
            EngineMocks.assert_valid_object_state(st)
            if cfg.cp_y_nil and o == cp_y then
                return nil
            end
            return type(o) == 'table' and o.states[st] == true
        end,
    }
    env.PGServer = {
        Add_Object_State = function(o, st)
            EngineMocks.assert_valid_object_state(st)
            if not cfg.drop_add_state then
                o.states[st] = true
            end
        end,
        Remove_Object_State = function(o, st)
            EngineMocks.assert_valid_object_state(st)
            o.states[st] = false
        end,
    }
    env.V2Engine = {
        Log = function(_, msg)
            logs[#logs + 1] = msg
            return true
        end,
        Clear_Work_Veto_Circles = function()
            clears = clears + 1
            for i = #vetoes, 1, -1 do
                vetoes[i] = nil
            end
            return true
        end,
        Add_Work_Veto_Circle = function(x, y, r, mask)
            vetoes[#vetoes + 1] = { x = x, y = y, r = r, mask = mask }
            return true, #vetoes
        end,
        Check_Structure_Placement = function(_, _, x, y, _)
            -- Matches engine Check_Structure_Placement (orig_validate_place stock legality, not live veto).
            if opts.illegal_site and opts.illegal_site[1] == x and opts.illegal_site[2] == y then
                return false, 'terrain_blocked', 5
            end
            return true, 'ok', 0
        end,
        On_Before_Cache_Tactical = function(cb)
            cache_cbs[#cache_cbs + 1] = cb
            return true
        end,
    }
    env.SetObjectiveText = function()
        return 'obj_ok'
    end
    env.GamePhaseStarted_Handler = function()
        return 'phase_ok'
    end
    H.loader(SCRIPT_PATH, env)
    return {
        env = env,
        logs = logs,
        cp_x = cp_x,
        cp_y = cp_y,
        vetoes = vetoes,
        clears = function()
            return clears
        end,
        cache_cbs = cache_cbs,
        signals = signals,
        set_supply = function(v)
            supply = v
        end,
    }
end

local function test_bellicourt_grid_positive_and_teardown()
    local c = make_bellicourt_env()
    check(c.env.SetObjectiveText() == 'obj_ok', 'forwards stock SetObjectiveText')
    check(c.cp_x.states.V2_HeldGroundNoBuild == true, 'Village X marked with V2_HeldGroundNoBuild')
    check(c.cp_y.states.V2_HeldGroundNoBuild ~= true, 'Crossing Y strictly clear')
    check(c.cp_x.team == 0 and c.cp_y.team == 0, 'zero capture-point ownership mutation')
    check(
        #c.vetoes == 1
            and c.vetoes[1].x == 320
            and c.vetoes[1].y == 400
            and c.vetoes[1].r == 2200
            and c.vetoes[1].mask == 8388608,
        'schema-7 work veto armed with live-discovered German_01 bit 23 (8388608)'
    )
    check(
        has_log(c.logs, 'HG GRID armed cp=CAPTURE_POINT_GERMAN_01_000')
            and has_log(c.logs, 'bit=23 mask=8388608 x_state=true crossing_y=clear'),
        'logs Village X identity, bit/mask, positive X readback, and Crossing Y clear'
    )
    check(
        has_log(c.logs, 'HG GRID site name=held_x x=4340 y=2020')
            and has_log(c.logs, 'mask=8388608 ends=8388608/8388608 stock_legal=true stock_why=ok'),
        'held_x site probed read-only and confirmed stock-legal (bit 23, >2200u)'
    )
    check(
        has_log(c.logs, 'HG GRID site name=control_home x=4340 y=5220')
            and has_log(c.logs, 'mask=134217728 ends=134217728/134217728 stock_legal=true stock_why=ok'),
        'control_home site probed read-only and confirmed stock-legal (bit 27)'
    )
    check(
        has_log(c.logs, 'HG GRID site name=unmarked_y x=7700 y=-8380')
            and has_log(c.logs, 'mask=16777216 ends=16777216/16777216 stock_legal=true stock_why=ok'),
        'unmarked_y site probed read-only and confirmed stock-legal (bit 24)'
    )
    check(
        has_log(c.logs, 'HG GRID stock_probe_summary all_stock_legal=true legal=3 total=3'),
        'logs stock_probe_summary confirming all 3 exact sites are stock-legal before spend'
    )

    -- Read-only TrenchObjectCreated witness logs live white purchase coordinates, mask, and Supply
    c.set_supply(1198)
    c.signals.TrenchObjectCreated({
        Object = { id = 505, kind = 'FIRING_TRENCH_BASIC', x = 4340, y = 5220 },
    })
    check(
        has_log(
            c.logs,
            'HG GRID created id=505 type=FIRING_TRENCH_BASIC x=4340 y=5220 mask=134217728 supply=1198'
        ),
        'logs created trench read-only witness'
    )

    -- Battle start tears down both state and veto cleanly
    check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }) == 'phase_ok')
    check(
        c.cp_x.states.V2_HeldGroundNoBuild == false and #c.vetoes == 0 and has_log(c.logs, 'HG GRID cleared'),
        'battle start clears V2_HeldGroundNoBuild and work veto'
    )
end

local function test_bellicourt_grid_negative_guards()
    local cases = {
        { label = 'campaign', opts = { campaign = true }, stop = 'stop reason=mode' },
        { label = 'wrong_instance', opts = { instance = 'V2_WAIST_00' }, stop = 'stop reason=instance' },
        {
            label = 'allied_human',
            opts = { human_faction = 'Faction1', ai_faction = 'Faction2' },
            stop = 'stop reason=sides',
        },
        { label = 'human_not_human', opts = { human_is_human = false }, stop = 'stop reason=human_check' },
        { label = 'ai_is_human', opts = { ai_is_human = true }, stop = 'stop reason=human_check' },
        { label = 'cp_x_wrong_owner', opts = { cp_x_team = 1 }, stop = 'stop reason=cp_mismatch' },
        { label = 'missing_bit', opts = { reg_names = {} }, stop = 'stop reason=region_bit' },
        { label = 'state_readback', opts = { drop_add_state = true }, stop = 'stop reason=state_readback' },
        { label = 'crossing_y_marked', opts = { cp_y_marked = true }, stop = 'stop reason=crossing_y_state' },
        { label = 'crossing_y_nil', opts = { cp_y_nil = true }, stop = 'stop reason=crossing_y_state' },
        {
            label = 'stock_illegal',
            opts = { illegal_site = { 4340, 2020 } },
            stop = 'stop reason=stock_illegal',
        },
    }
    for i = 1, #cases do
        local spec = cases[i]
        local c = make_bellicourt_env(spec.opts)
        c.env.SetObjectiveText()
        check(
            c.cp_x.states.V2_HeldGroundNoBuild ~= true and #c.vetoes == 0 and has_log(c.logs, spec.stop),
            spec.label .. ': fails closed with zero state or veto'
        )
    end
end

test_bellicourt_grid_positive_and_teardown()
test_bellicourt_grid_negative_guards()
print('test_bellicourt_grid_kit: PASS')
