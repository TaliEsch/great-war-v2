-- Synthetic sweep after stock scoring has been decided, before the campaign closes.
local fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted = fixture(source)
local home = dir or 'mod/Data/luaversions/current/lua/'
local function arrange(fault, a, b, env)
    if fault ~= 'split' then
        a.CPoints.CPointsOwned, b.CPoints.CPointsOwned = 6, 0
    end
    if fault == 'timeout' then
        env.MapData.Override_Victory = false
    end
    if fault == 'expiry' then
        env.MapData.Override_Victory_Value = 3
    end
    if fault == 'contested' then
        b.CPoints.CPointsOwned = 1
    end
end
local function site(fault, point)
    if fault == 'intact' then
        point.angle, point.flags = -90, '001'
    end
    if fault == 'missing angle' then
        point.angle = nil
    end
    if fault == 'missing x' then
        point.x = nil
    end
    if fault == 'missing y' then
        point.y = nil
    end
    if fault == 'occupied' then
        point.companies = '0/1'
    end
    if fault == 'unreadable' then
        point.companies = '0/?'
    end
    if fault == 'wrong' then
        point.tag = 'B01'
    end
    if fault == 'destroyed' then
        point.flags = '101'
    end
    if fault == 'other' then
        point.x = 3400
    end
    if fault == 'back' then
        point.angle = 90
    end
    if fault == 'neutral' then
        point.owner = '?'
    end
end
local function exercise(fault, expected, writes)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local calls, receipts, updates, reads = 0, 0, 0, 0
    local a = { PlayerRef = 'one', CPoints = { CPointsMax = 6, CPointsOwned = 3 } }
    local b = { PlayerRef = 'two', CPoints = { CPointsMax = 6, CPointsOwned = 3 } }
    local point = {
        x = 3380,
        y = 13219.992,
        angle = 269.991,
        tag = 'B',
        owner = 'F2',
        companies = '0/0',
        flags = '011',
    }
    local id = 5
    local function read(x, y, dig, visit)
        confirm(x == 3380 and y == 13220 and dig == false)
        reads = reads + 1
        if fault == 'missing' then
            return 'none'
        end
        local ref = (fault == 'alias' and reads > 1) and 'new' or 'trench'
        visit(ref, id, {
            x = point.x,
            y = point.y,
            degree = point.angle and math.floor(point.angle + 0.5),
            angle = point.angle,
            tag = point.tag,
            owner = point.owner,
            companies = point.companies,
            flags = point.flags,
        })
        return 'B'
    end
    local function sides()
        if fault ~= 'late' then
            return a, b
        end
    end
    local function offer(left, right, check)
        confirm(left == a and right == b and check == sides)
        calls = calls + 1
    end
    env.MapData = { Override_Victory = true, Override_Victory_Value = 7 }
    env.MainObjectiveTimerComplete = function(x, y)
        updates = updates + 1
        return y, nil, x
    end
    env.PGServer = {
        Set_Owner_Player = function(ref, player)
            receipts = receipts + 1
            confirm(ref == 'trench' and player == 'one')
            if fault == 'error' then
                error('write failed')
            end
            if fault ~= 'noop' then
                point.owner = 'F1'
            end
            if fault == 'rebuilt' then
                id = 6
            end
            if fault == 'repaired' then
                point.flags = '001'
            end
            if fault == 'turned' then
                point.angle = 270.01
            end
        end,
    }
    local result, log
    env.PGServer.Console_Log = function(text)
        log = text
        if fault == 'console' then
            error('not available')
        end
    end
    env.Phase01_ObjectiveObjects = { Bonus_01 = { Obj = 'designerTextListBoxrow1' } }
    env.Misc = {
        ListBoxText_Set_Text = function(group, row, text, convert)
            confirm(group == 'designerTextListBox' and row == group .. 'row1' and convert == false)
            result = text
        end,
    }
    local file = dir and dir .. 'MapScripts/' or 'tools/lua/'
    env.require = function(key)
        if key == 'MapScripts.V2_TESTSettlement' then
            return load(file .. 'V2_TESTSettlement.lua', env)
        end
        if fault == 'invalid' then
            error('missing module')
        end
        confirm(key:match('^V2%.[%a%.]+$'))
        return load(home .. key:gsub('%.', '/') .. '.lua', env)
    end
    local wrap = load(file .. 'V2_TESTSalvage.lua', env)
    wrap(offer, read)(a, b, sides)
    confirm(calls == 1 and reads == 0 and receipts == 0)
    arrange(fault, a, b, env)
    site(fault, point)
    for i = 1, 2 do
        local a1, gap, a2 = env.MainObjectiveTimerComplete('a', 'b')
        confirm(a1 == 'b' and gap == nil and a2 == 'a' and updates == i)
    end
    confirm(
        receipts == writes and result and result:sub(1, #expected) == expected,
        fault .. ' received ' .. tostring(result) .. ' writes ' .. receipts
    )
    confirm(log == 'V2 X 3380 13220 ' .. result)
    confirm(reads <= 1 + writes)
end
exercise('intact', 'X Basic F2>F1 001 @-90', 1)
exercise('hit', 'X Basic F2>F1 011 @270', 1)
exercise('console', 'X Basic F2>F1 011 @270', 1)
for _, fault in ipairs({
    'split',
    'timeout',
    'expiry',
    'contested',
    'missing angle',
    'missing x',
    'missing y',
    'occupied',
    'unreadable',
    'wrong',
    'destroyed',
    'other',
    'back',
    'neutral',
}) do
    exercise(fault, 'Not taken:', 0)
end
exercise('invalid', 'Rule unavailable', 0)
exercise('late', 'Wrong front', 0)
exercise('missing', 'Site unclear', 0)
exercise('error', 'Transfer unknown', 1)
for _, fault in ipairs({ 'noop', 'rebuilt', 'turned', 'repaired', 'alias' }) do
    exercise(fault, 'Transfer unconfirmed', 1)
end
print('salvage: one site, ownership write, observations and stock forwarding (offline)')
