-- Adversarial schedules in a closed VM only. No files for a mod or selectable AI.
local binding, source = ...
source.modes = {
    'absent',
    'unbound',
    'before_zero',
    'gap',
    'after_five',
    'twice',
    'missing_file',
    'bad_return',
    'bad_binding',
    'wrong_side',
    'foreign',
    'reload',
    'late_loss',
    'partial',
}
-- A hypothetical input to the receiver, NOT a map script. Rebuild the Allied
-- dictionary in the VM and restore the original slot before evaluating the pure guard.
local module = [[
    local stock = AIData
    if not stock or stock.Managers or stock.AIPlayer or PG.IsLoad
        or PGGame.Get_Instance_Name() ~= 'V2_BELLICOURT_PROBE' or PGGame.Get_Is_Campaign() then return end
    local ai = PGAI.Get_Local_Player()
    local human, players = nil, PGGame.Create_ObjectSet()
    PGGame.Get_Players(players)
    for p in PGGame.ObjectSet_Values(players) do
        if PGGame.Is_Player_Human(p) then human = p end
    end
    local bind = require('test.binding')
    if type(bind) ~= 'function' then return end
    require('AI.data.ATTACK_ALLIES')
    local allied = AIData
    AIData = stock
    local ok, result = pcall(bind, {game=PGGame, ai=ai, human=human,
        stage='after_default_before_initialize', fresh=true}, stock, allied)
    if ok and type(result)=='table' then AIData = result end
]]
return function(mode, host, libs, load, fire, roles, lookups, signals, inspect)
    local count, rpc = 0, nil
    local files = {
        ['lua/AI/AICommon.lua'] = "PGAI=PG_Import('Libs.AI.PGAI')",
        ['lua/test/case.lua'] = module,
        ['lua/test/binding.lua'] = binding,
    }
    if mode == 'missing_file' then
        files['lua/test/case.lua'] = nil
    end
    if mode == 'bad_return' then
        files['lua/test/case.lua'] = 'return {unexpected=true}'
    end
    if mode == 'bad_binding' then
        files['lua/test/binding.lua'] = "error('rejected binding')"
    end
    if mode == 'partial' then
        -- Show why a data assignment before a caught chunk error is not atomic.
        files['lua/test/case.lua'] = "AIData={partial=true}; error('unfinished')"
    end
    libs['Utils.UniqueGuard'] = { Get_Stored_Value = function() end, Store_Value = function() end }
    libs['Utils.SaveLoad.Functions'] = { Blacklist_Function = function() end }
    libs['Utils.PGTypeManager'] = {
        Is_PG_Type = function()
            return false
        end,
    }
    libs['Utils.PGRPC'] = {
        Register_RPC_Function = function(key, fn)
            assert(key == 'ServerAI' and not rpc)
            rpc = fn
        end,
    }
    libs['Libs.AI.PGAI'] = host.PGAI
    libs['pglua.AI.Trench_Equivalents'] = {}
    for _, lib in pairs(libs) do
        local public = {}
        for k, f in pairs(lib) do
            if type(f) == 'function' then
                public[#public + 1] = k
            end
        end
        lib[1] = public
    end
    -- Engine library doubles only. Keep restricted user globals and lookup,
    -- import/export lists for shipped managers, call_function and receiver.
    host.PG = { IsLoad = mode == 'reload' }
    host._G = host
    for _, name in ipairs({
        'pcall',
        'xpcall',
        'setfenv',
        'loadstring',
        'assert',
        'error',
        'select',
        'unpack',
        'setmetatable',
        'getmetatable',
    }) do
        host[name] = _G[name]
    end
    host.PG_Mod_String = function(name)
        return name
    end
    host.require = host.PG_Require
    host.PG_User_String = function(name)
        return 'lua/' .. name:gsub('%.', '/') .. '.lua'
    end
    host.ReadTextFile = function(name)
        return files[name] or source[name]
    end
    host.PG_Print = function(s)
        if s == 'user lib name = lua/test/case.lua' then
            count = count + 1
        end
    end
    local sandbox = load('pglua/Utils/Sandbox.lua').Sandbox:new()
    local e = sandbox.localg
    assert(not e.io and not e.os and not e.setfenv)
    assert(e.PG.IsLoad == nil or (mode == 'reload' and e.PG.IsLoad == true))
    if mode == 'reload' then
        assert(e.PG.IsLoad)
    end
    load('pglua/Libs/AI/AIRPC.lua')
    local function send()
        assert(rpc('LoadGameplayData', 'test.case') == nil)
    end
    if mode == 'unbound' then
        send()
    end
    host.PG.Sandbox = sandbox
    assert(sandbox:run_string(source['lua/AI/TGWAI.lua']))
    assert(sandbox:call_function('InitializeAI', 1))
    if mode == 'before_zero' then
        send()
    end
    assert(not e.AIData)
    fire(0)
    local stock = e.AIData
    assert(stock and stock.DisableDefense and stock.AttackTargets.HQTrench == roles[1].name)
    if mode == 'wrong_side' then
        roles[3].owner = roles[2].owner
    end
    if mode ~= 'after_five' and mode ~= 'absent' and mode ~= 'unbound' and mode ~= 'before_zero' then
        send()
    end
    local selected = e.AIData
    if mode == 'twice' then
        send()
        assert(e.AIData == selected and count == 2)
    elseif mode == 'partial' then
        assert(selected.partial and count == 1)
        -- No attempt to run invalid managers. Query the actual TGWAI slot via
        -- the stock scalar setter; proving the slot changed, not just AIData.
        rpc('AIDisableSurrender')
        assert(selected.AllowSurrender == false and stock.AllowSurrender == nil)
        assert(sandbox.loaded_user_libs['lua/test/case.lua']:find('unfinished', 1, true))
        return
    elseif mode == 'bad_binding' then
        assert(sandbox.loaded_user_libs['lua/test/binding.lua']:find('rejected binding', 1, true))
    elseif mode == 'late_loss' then
        roles[5].invalid = true
    end
    if mode == 'wrong_side' then
        roles[3].owner = roles[1].owner
    end
    local before = #lookups
    fire(5)
    local d, o = e.DefenseManager, e.OffenseManager
    if mode == 'after_five' then
        send()
    end
    local gd = d.GameplayData
    assert(gd == selected and gd == e.AIData and gd == o.GameplayData and gd == e.PreBattleManager.GameplayData)
    assert(gd.DisableOffense and gd.DisableAttack and gd.DisableDefense and not next(gd.Events))
    assert(count == ((mode == 'unbound' or mode == 'absent') and 0 or mode == 'twice' and 2 or 1))
    local nilSignal = inspect()
    if mode == 'gap' or mode == 'twice' or mode == 'late_loss' then
        assert(gd ~= stock and not stock.Managers and not nilSignal and #lookups - before == 6)
        assert(gd.MyHQTrench == roles[1] and gd.AttackTargets.HQTrench == roles[2])
        assert(d.SpawnTarget == roles[1] and o.RallyObject == roles[1])
        assert(gd.Allocations.PreBattle.DefensiveUnits.COMPANY_INFANTRY_BRITISH)
        local lost = mode == 'late_loss'
        assert(#gd.MyControlPoints == 2 and #gd.EnemyControlPoints == (lost and 2 or 3))
        assert(signals[roles[1]] == 2 and signals[roles[2]] == 2)
        assert((signals[roles[5]] == nil) == lost)
    else
        assert(gd == stock and nilSignal and #lookups - before == 9)
        assert(gd.MyHQTrench == roles[2] and d.SpawnTarget == roles[2] and o.RallyObject == roles[2])
    end
end
