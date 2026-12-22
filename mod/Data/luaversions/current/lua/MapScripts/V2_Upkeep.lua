-- Private Allied start. No strategic AI replacement, stock event changes or saved player handles.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_StockMain = Main

function V2_LoadRuntime()
    local config, hooks = require('V2.Config'), require('V2.Hooks')
    assert(not config.effects and not config.receipt, 'unexpected effects')
    config.enabled, config.log_prefix = true, 'V2 upkeep '
    hooks.bindings = {
        { 'ServerStrategicRegionOwnershipChanged', 'ownership' },
        { 'ServerAITurnStart', 'enemy' },
        { 'ServerStrategicGameRoundAdvanced', 'round' },
    }
    local data = require('V2.Mechanics.upkeepData')
    ---@type V2Runtime
    local runtime = {
        config = config,
        hooks = hooks,
        log = require('V2.Log'),
        core = require('V2.Core'),
        store = require('V2.Store'),
        util = require('V2.Util'),
        modules = { { rule = require('V2.Mechanics.upkeep'), data = data } },
    }
    return runtime, data
end

-- Only the stock manager's two players, checked against every regional owner.
function V2_Players(util)
    local manager = TGWStrategicEventManager
    local a, b = manager.PlayerID, manager.AIPlayer
    local function id(ref)
        assert(ref and PGGame.Is_Object_Valid(ref) == true, 'missing reference')
        -- SetupPGGlobals reserves 32767 as the invalid object ID.
        local n = PGGame.Get_Object_ID(ref)
        assert(util.integer(n, 1, 2147483647) and n ~= 32767, 'invalid id')
        return n
    end
    local first, second = id(a), id(b)
    assert(
        first ~= second and PGGame.Is_Player_Human(a) == true and PGGame.Is_Player_Human(b) == false,
        'roles'
    )
    assert(
        PGGame.Get_Player_Faction(a) == 'Faction1_Strategic'
            and PGGame.Get_Player_Faction(b) == 'Faction2_Strategic',
        'sides'
    )
    return a, b, first, second, id
end
function V2_Frontier(cfg, util)
    local a, b, first, second, id = V2_Players(util)
    local rule = require('V2.Mechanics.upkeep')
    local changes = V2_State.slots.upkeep.data.changes or {}
    local current = rule.front(cfg, changes, TGWStrategicEventManager.ConqueredRegions)
    local environment = PGGame.Get_Environment_Player()
    local neutral = id(environment)
    assert(neutral ~= first and neutral ~= second, 'ambiguous roles')
    local regions, seen, shells = {}, {}, 0
    local set = PGGame.Create_ObjectSet()
    PGGame.Collect_Objects_By_Classification(set, 'StrategicRegion')
    for ref in PGGame.ObjectSet_Values(set) do
        local n = id(ref)
        local name = assert(PGGame.Get_Object_Type_Name(ref), 'missing name'):upper()
        assert(not seen[n] and not regions[name], 'duplicate')
        seen[n] = true
        local owner = PGGame.Get_Object_Owner_Player(ref)
        local key = id(owner)
        if key == neutral and owner == environment then
            regions[name] = '0'
            if not cfg.spacers[name] then
                shells = shells + 1
            end
        elseif key == first and owner == a then
            regions[name] = '1'
        elseif key == second and owner == b then
            regions[name] = '2'
        else
            error('unknown owner')
        end
    end
    local rows = {}
    for i, town in ipairs(cfg.towns) do
        local name = 'STRATEGIC_REGION_' .. town
        rows[i] = assert(regions[name], 'missing town')
        regions[name] = nil
    end
    for name in pairs(cfg.spacers) do
        assert(regions[name] == '0', 'missing or held spacer')
        regions[name] = nil
    end
    assert(not next(regions), 'extra town')
    -- Environment ownership tells us nothing about territory. The signal and
    -- stock history must agree even on maps exposing actual player owners.
    if shells == 0 then
        assert(table.concat(rows) == current, 'contradictory town owners')
    else
        assert(shells == #rows, 'unknown frontier')
    end
    return a, b, current
end

-- The callback holds no engine references beyond the synchronous read/write/read.
function V2_Period(kind, observed)
    local round = PGGame.Get_Campaign_Game_Round()
    local manager = TGWStrategicEventManager
    assert(
        round == observed and (round == 18 or round == 19 or round == 20) and manager.StartingTurn == 18,
        'clock'
    )
    assert(
        PGGame.Get_Instance_Name() == 'CAMPAIGN_STRATEGIC_ALLIES_01' and manager.TutorialActive == false,
        'campaign'
    )
    assert(PGGame.Get_Campaign_Date_Year() == 1916 and PGGame.Get_Campaign_Date_Month() == round - 13, 'month')
    if kind == 'quote' or kind == 'acknowledge' then
        assert(
            manager.PlayerTurnActive == true
                and manager.IntroComplete == true
                and not next(manager.StoredPlayerEvents),
            'reports'
        )
    end
    return round
end

function V2_Transaction(kind, observed)
    local runtime, cfg = V2_LoadRuntime()
    local root = V2_State
    local round = V2_Period(kind, observed)
    local a, b, owners = V2_Frontier(cfg, runtime.util)
    local function snapshot(name)
        return {
            kind = name,
            round = round,
            owners = owners,
            allies = assert(PGGame.Get_Player_Currency(a), 'unreadable wallet'),
            central = assert(PGGame.Get_Player_Currency(b), 'unreadable wallet'),
            frenchGold = assert(PGGame.Get_Player_Strategic_Currency(a), 'unreadable wallet'),
            germanGold = assert(PGGame.Get_Player_Strategic_Currency(b), 'unreadable wallet'),
        }
    end
    local before = snapshot(kind)
    local stage, amount = runtime.hooks.billing(runtime, root, before)
    if kind == 'quote' and stage == 'quoted' then
        return 'quote'
    end
    if kind == 'acknowledge' and (stage == 'armed' or stage == 'settled') then
        return
    end
    assert(amount and root == V2_State, 'not payable')
    local ai = stage == 'central'
    -- Both costs must have been validated by the rule for these holdings. Never replay
    -- an attempted stage, even if a native call raises, returns nothing or changes the wrong pool.
    local function withdraw()
        local target = ai and b or a
        PGServer.Modify_Player_Currency(target, -amount)
        local result = snapshot('confirmed')
        assert(
            result.frenchGold == before.frenchGold and result.germanGold == before.germanGold,
            'gold changed'
        )
        assert(
            result.central == before.central - (ai and amount or 0)
                and result.allies == before.allies - (ai and 0 or amount),
            'wrong balance'
        )
        return result
    end
    local after = withdraw()
    assert(
        root == V2_State and runtime.hooks.billing(runtime, root, after) == (ai and 'paid' or 'receipt'),
        'no receipt'
    )
    runtime.log.event(runtime.config, {
        kind = stage,
        round = round,
        source = tostring(before.allies),
        dest = tostring(before.central),
        count = amount,
    })
    local function statement()
        local capture = root.slots.upkeep.data.changes
        if round == 19 then
            if capture[85] then
                return 'EVENT_V2_UPKEEP_JUNE_LONGWY'
            end
            if capture[20] then
                return 'EVENT_V2_UPKEEP_JUNE_METZ'
            end
            return 'EVENT_V2_UPKEEP_JUNE'
        end
        if capture[85] then
            return 'EVENT_V2_UPKEEP_JULY_LONGWY'
        end
        if capture[20] then
            return 'EVENT_V2_UPKEEP_JULY_METZ'
        end
        return 'EVENT_V2_UPKEEP_JULY'
    end
    if not ai then
        return statement()
    end
end

function V2_Delay(callback)
    local timer = Create_Timer()
    if timer then
        Start_Timer(timer, false, 2, callback)
    end
end
-- Use the campaign report queue, not a custom client dialog (shown twice
-- by the two client sandboxes). A receipt never starts a debit.
function V2_Receipt()
    local key = V2_Statement
    if not key then
        return
    end
    V2_Statement = nil
    if key == 'EVENT_V2_UPKEEP_STOP' then
        pcall(TGWStrategicEventManager.StartStrategicEvent, TGWStrategicEventManager, key)
        return
    end
    ---@type string?
    V2_Intro = 'sent'
    V2_Expected = key
    if not pcall(TGWStrategicEventManager.StartStrategicEvent, TGWStrategicEventManager, key) then
        V2_Cancel(false)
    end
end

-- Do not interrupt a battle or the AI. Announce a cancellation on the
-- current player turn if possible, otherwise with the next statement.
function V2_Cancel(defer)
    local manager = TGWStrategicEventManager
    if PG.IsLoad and (not manager or manager.PlayerTurnActive ~= true) then
        defer = true
    end
    V2_Expected, V2_State, V2_Intro = nil, nil, nil
    V2_Statement = 'EVENT_V2_UPKEEP_STOP'
    if not defer then
        pcall(V2_Delay, V2_Receipt)
    end
end

function V2_Bill(kind, observed)
    if V2_Busy or not V2_State then
        return
    end
    V2_Busy = true
    local ok, action = pcall(V2_Transaction, kind, observed)
    V2_Busy = false
    if not ok or not V2_State then
        V2_Cancel(kind == 'enemy')
        print('V2 upkeep stopped ' .. kind)
    elseif action == 'quote' then
        V2_Statement = 'EVENT_V2_UPKEEP_QUOTE'
        V2_Receipt()
    elseif action then
        V2_Statement = action
        pcall(V2_Delay, V2_Receipt)
    end
end

function V2_Shown(name)
    if V2_State and type(name) == 'string' and name:match('^EVENT_V2_UPKEEP_') then
        if V2_Intro == 'sent' and V2_Expected == name then
            V2_Intro = 'shown'
        else
            V2_Cancel(false)
        end
    end
end
function V2_Quote()
    if V2_Intro == 'waiting' then
        V2_Intro = nil
        V2_Bill('quote', 18)
    end
end
function V2_Report(name)
    if V2_State and type(name) == 'string' and name:match('^EVENT_V2_UPKEEP_') then
        if V2_Intro ~= 'shown' or name ~= V2_Expected then
            V2_Cancel(false)
            return
        end
        V2_Intro, V2_Expected = nil, nil
        V2_Bill('acknowledge', V2_State.round)
    elseif V2_Intro == 'intro' and name == 'EVENT_CAMPAIGN_INTRO_F1_1916' then
        V2_Intro = 'grant'
    elseif V2_Intro == 'grant' and name == 'EVENT_SYS_INCREASE_RESEARCH_GRANT' then
        V2_Intro = 'waiting'
        pcall(V2_Delay, V2_Quote)
    end
end
function V2_EnemyTurn(data)
    if not V2_State then
        return
    end
    local stage = V2_State.slots.upkeep.data.stage
    if stage == 'paid' or stage == 'settled' then
        return
    end
    if type(data) ~= 'table' or next(data) then
        V2_Cancel(true)
        return
    end
    V2_Bill('enemy', V2_State.round)
end
function V2_NewMonth(data)
    if V2_State then
        if V2_State.slots.upkeep.data.stage == 'settled' then
            return
        end
        if type(data) ~= 'table' or not data.Round then
            V2_Cancel(false)
            return
        end
        if data.Round == V2_State.round then
            return
        end
        if data.Round ~= V2_State.round + 1 then
            V2_Cancel(false)
            return
        end
        V2_Bill('round', data.Round)
    elseif V2_Statement == 'EVENT_V2_UPKEEP_STOP' then
        pcall(V2_Delay, V2_Receipt)
    end
end
function V2_Signal(data, params)
    if params and params.kind == 'ownership' and V2_State and V2_State.slots.upkeep.data.stage ~= 'settled' then
        local function transfer()
            assert(not V2_Busy and TGWStrategicEventManager.PlayerTurnActive == true, 'wrong turn')
            local runtime = V2_LoadRuntime()
            runtime.hooks.signal(runtime, V2_State, PGGame.Get_Campaign_Game_Round, data, params)
            assert(not V2_State.slots.upkeep.disabled, 'invalid transfer')
        end
        if not pcall(transfer) then
            V2_Cancel(V2_Busy or TGWStrategicEventManager.PlayerTurnActive ~= true)
        end
        return
    end
    if V2_Busy or not params then
        return
    end
    if params.kind == 'enemy' then
        V2_EnemyTurn(data)
    elseif params.kind == 'round' then
        V2_NewMonth(data)
    end
end

function V2_Initialize()
    local saved = V2_State
    -- No active campaign after a stop. Keep any deferred notice for the next player turn.
    if PG.IsLoad and saved == nil then
        return
    end
    V2_State, V2_Intro, V2_Statement, V2_Expected = nil, nil, nil, nil
    local runtime, cfg = V2_LoadRuntime()
    local round = PGGame.Get_Campaign_Game_Round()
    if PG.IsLoad and round > 20 and saved.round == 20 and saved.slots.upkeep.data.stage == 'settled' then
        return
    end
    local root = runtime.hooks.start(
        runtime,
        round,
        saved,
        PG.IsLoad,
        Register_Global_Signal,
        Unregister_Global_Signal,
        V2_Signal
    )
    if PG.IsLoad then
        -- A tactical return restores this VM before the strategic transfer.
        -- Restore only a live player choice or a fully acknowledged final bill.
        local manager = TGWStrategicEventManager
        local slot = root.slots.upkeep
        local state = slot.data
        ---@cast state UpkeepState
        V2_Period('restore', round)
        assert(
            manager.PlayerTurnActive == true and manager.IntroComplete == true and not slot.disabled,
            'not player turn'
        )
        assert(state.stage == 'armed' or state.stage == 'settled', 'uncertain debit')
        require('V2.Mechanics.upkeep').front(cfg, state.changes, manager.ConqueredRegions)
        V2_State = root
    elseif
        round == 18
        and PGServer.Server_Register_Strategic_Event_Popped_Up(V2_Shown)
        and PGServer.Server_Register_Strategic_Event_Closed(V2_Report)
    then
        V2_State, V2_Intro = root, 'intro'
    elseif round == 18 then
        V2_Cancel(false)
    end
end
function Main()
    V2_Busy = true
    V2_StockMain()
    if (PG.IsLoad or not V2_Seen) and not pcall(V2_Initialize) then
        V2_Cancel(false)
        print('V2 upkeep unavailable')
    end
    V2_Busy, V2_Seen = false, true
end
