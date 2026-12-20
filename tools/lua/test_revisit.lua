-- Trusted replay only: one temporary ticket, no engine and no persistent writes.
local function visit(confirm, root, source, fixture, factory, link, entry, fault)
    local load, sandbox, restricted = fixture(source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local make, api = factory.work_fixture(0, 0)
    local player = make(1, 'COMMAND_TRENCH', 8180, -12380)
    local enemy = make(2, 'COMMAND_TRENCH', -7660, fault == 'offset' and 12430 or 12420)
    local set = { player, enemy, make(3, 'MAGNET', -13180, 9006) }
    if entry == 'A' and fault ~= 'bare' or fault == 'stale' then
        set[4] = make(4, 'FIRING_TRENCH_BASIC', 3380, 13220)
        set[5] = make(5, 'GRID_PLACE_BARBWIRE_00', 40, 88)
    end
    function api.Get_Object_By_Name(name)
        return name == 'PLAYER_COMMAND_TRENCH' and player or enemy
    end
    function api.Collect_Objects_By_Classification(out, class)
        confirm(class == 'Building')
        out.objects = set
    end
    local function yes()
        return true
    end
    local function stock(...)
        return ...
    end
    env.Get_Is_Campaign, env.Get_Is_Human_Attacker = yes, yes
    env.FillTrenchDataByInstance, env.SetObjectiveText = stock, stock
    env.Get_Instance_Name = function()
        return 'FAR_20x25_MAP_02_000_ALLIED_' .. (entry == 'A' and '1916' or '1918')
    end
    env.PGGame, env.V2Engine = api, link
    env.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return fault == 'metz' and 20 or 32
        end,
        Get_Current_Front_Battle_Count = function()
            return entry == 'A' and 0 or 1
        end,
        Get_Current_Front_Age = function()
            return entry == 'A' and 17 or 18
        end,
    }
    load(root .. 'V2_TESTEmpty.lua', env)(load(root .. 'V2_TESTWork.lua', env), entry)
    local function call(fn)
        for _ = 1, 2 do
            local a, b, c = fn(81, nil, 'end')
            confirm(a == 81 and b == nil and c == 'end')
        end
    end
    call(env.FillTrenchDataByInstance)
    if entry == 'B' and fault == 'late' then
        set[4] = make(4, 'COMMUNICATION_TRENCH', 20, 20)
    end
    call(env.SetObjectiveText)
end

return function(trial, confirm, root, source, fixture, factory, mailbox)
    local function check_second(log, fault)
        if fault == 'late' then
            confirm(log[8] == 'C1 early hq=2 types=1 works=0 firing=0')
            confirm(log[11] == 'C1 deploy hq=2 types=2 works=1 firing=0' and #log == 11)
        elseif fault == 'stale' then
            confirm(log[10] == 'C1 early hq=2 types=3 works=2 firing=1')
            confirm(log[14] == 'C1 deploy hq=2 types=3 works=2 firing=1' and #log == 14)
        else
            confirm(log[8] == 'C1 early hq=2 types=1 works=0 firing=0')
            confirm(log[10] == 'C1 deploy hq=2 types=1 works=0 firing=0' and #log == 10)
        end
    end
    local invalid = { bare = true, offset = true, metz = true, manual = true, denied = true }
    local function run(fault)
        local link, log, settle = mailbox(confirm, fault)
        local requests = 0
        function link.Set_Native_Recreate(allow)
            requests = requests + 1
            confirm(allow == false and not link.Is_Tactical_Return())
            return fault ~= 'refused'
        end
        local function boot(reload)
            trial({ probe = root .. 'V2_TESTRevisit.lua', link = link, reload = reload })
        end
        boot(false)
        confirm(log[1] == 'C1 fresh' and link.KV_Get('c1') == 'may' and not link.KV_Get('c2.out'))
        visit(confirm, root, source, fixture, factory, link, 'A', fault)
        if fault ~= 'manual' then
            settle()
        end
        boot(true)
        if invalid[fault] then
            confirm(requests == 0 and log[#log] == 'C1 campaign failed' and not link.KV_Get('c1'), fault)
            return
        end
        confirm(
            requests == 1 and log[5] == 'C1 may hq=2 types=3 works=2 firing=1',
            fault .. ' ' .. table.concat(log, '; ')
        )
        if fault == 'refused' then
            confirm(log[6] == 'C1 campaign failed' and not link.KV_Get('c1'))
            return
        end
        confirm(log[6] == 'C1 requested')
        visit(confirm, root, source, fixture, factory, link, 'B', fault)
        check_second(log, fault)
        settle()
        boot(true)
        confirm(requests == 1 and log[#log] == 'C1 campaign failed' and not link.KV_Get('c1'))
    end
    for _, fault in ipairs({ 'ok', 'bare', 'offset', 'metz', 'manual', 'denied', 'refused', 'late', 'stale' }) do
        run(fault)
    end
end
