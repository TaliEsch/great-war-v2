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
    assert(not next(TGWStrategicEventManager.ConqueredRegions), 'territory changed')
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
    -- The engine can own the map objects without holding any territory. In that
    -- case only the uninterrupted, pinned opening is known. Never infer a transfer.
    if shells > 0 then
        assert(shells == #rows and V2_Opening, 'unknown frontier')
        return a, b, cfg.opening
    end
    return a, b, table.concat(rows)
end

-- The callback holds no engine references beyond the synchronous read/write/read.
function V2_Period(kind, observed)
    local round = PGGame.Get_Campaign_Game_Round()
    local manager = TGWStrategicEventManager
    assert(round == observed and (round == 18 or round == 19) and manager.StartingTurn == 18, 'clock')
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
    if kind == 'acknowledge' and stage == 'armed' then
        return
    end
    assert(amount and root == V2_State, 'not payable')
    local ai = stage == 'central'
    -- Both costs must have been validated by the rule for this exact opening. Never replay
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
        root == V2_State and runtime.hooks.billing(runtime, root, after) == (ai and 'paid' or 'settled'),
        'no receipt'
    )
    runtime.log.event(runtime.config, {
        kind = stage,
        round = round,
        source = tostring(before.allies),
        dest = tostring(before.central),
        count = amount,
    })
    if not ai then
        return 'receipt'
    end
end

function V2_Delay(callback)
    local timer = Create_Timer()
    if timer then
        Start_Timer(timer, false, 2, callback)
    end
end
function V2_Receipt()
    local key = V2_Statement
    V2_Statement = nil
    if key == 'EVENT_V2_UPKEEP_FULL' or key == 'EVENT_V2_UPKEEP_DEFENCE' or key == 'EVENT_V2_UPKEEP_STOP' then
        pcall(TGWStrategicEventManager.StartStrategicEvent, TGWStrategicEventManager, key)
    end
end

-- Do not interrupt a battle or the AI. Announce a cancellation on the
-- current player turn if possible, otherwise with the June statement.
function V2_Cancel(defer)
    local manager = TGWStrategicEventManager
    if PG.IsLoad and (not manager or manager.PlayerTurnActive ~= true) then
        defer = true
    end
    V2_Opening, V2_State, V2_Intro = nil, nil, nil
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
    elseif action == 'receipt' then
        local before = V2_State.slots.upkeep.data.before
        V2_Statement = before == 2000 and 'EVENT_V2_UPKEEP_FULL' or 'EVENT_V2_UPKEEP_DEFENCE'
        pcall(V2_Delay, V2_Receipt)
    elseif action == 'quote' then
        V2_Intro = 'sent'
        if
            not pcall(
                TGWStrategicEventManager.StartStrategicEvent,
                TGWStrategicEventManager,
                'EVENT_V2_UPKEEP_QUOTE'
            )
        then
            V2_Cancel(false)
        end
    end
end

-- A close without a matching display cannot authorize either payment.
function V2_Shown(name)
    if name == 'EVENT_V2_UPKEEP_QUOTE' and V2_State then
        if V2_Intro == 'sent' then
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
    if name == 'EVENT_V2_UPKEEP_QUOTE' and V2_State then
        if V2_Intro ~= 'shown' then
            V2_Cancel(false)
            return
        end
        V2_Intro = nil
        V2_Bill('acknowledge', 18)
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
    V2_Bill('enemy', 18)
end
function V2_NewMonth(data)
    if type(data) ~= 'table' or data.Round ~= 19 then
        if V2_State and V2_State.round == 18 then
            V2_Cancel(false)
        end
        return
    end
    if V2_State then
        if V2_State.round == 18 then
            V2_Bill('round', 19)
        end
    elseif V2_Statement == 'EVENT_V2_UPKEEP_STOP' then
        pcall(V2_Delay, V2_Receipt)
    end
end
function V2_Signal(data, params)
    if params and params.kind == 'ownership' and V2_State and V2_State.slots.upkeep.data.stage ~= 'settled' then
        -- A transfer invalidates even an in-flight read. Do not replay either side.
        V2_Cancel(V2_Busy or TGWStrategicEventManager.PlayerTurnActive ~= true)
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
    V2_State, V2_Intro, V2_Statement, V2_Opening = nil, nil, nil, nil
    local runtime = V2_LoadRuntime()
    local round = PGGame.Get_Campaign_Game_Round()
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
        -- An outstanding request may have crossed the native boundary. Never retry it.
        local state = root.slots.upkeep.data
        ---@cast state UpkeepState
        if not root.slots.upkeep.disabled and state.stage == 'settled' then
            V2_State = root
        else
            V2_Cancel(false)
        end
    elseif
        round == 18
        and PGServer.Server_Register_Strategic_Event_Popped_Up(V2_Shown)
        and PGServer.Server_Register_Strategic_Event_Closed(V2_Report)
    then
        V2_State, V2_Intro, V2_Opening = root, 'intro', true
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
