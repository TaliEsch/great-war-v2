-- Generate the previous envelope using the sealed legacy reader. No game
-- files, result helpers or private rows. Use a fresh VM for the import.
local host, confirm = dofile('tools/lua/harness.lua')
local _, campaign, context = dofile('tools/lua/test_return.lua')
local _, mailbox, deliver = dofile('tools/lua/test_settlement.lua')
local ctx = context(host, confirm, arg[1], arg[2], 'V2_TEST_June.lua')
ctx.savedScripts = arg[3]
local dir, source, scripts = ctx.dir, ctx.source, ctx.march
local loader, sandbox, restricted = host(source)
local vm = restricted and restricted:new():get_sandbox_env() or sandbox()
vm.require = function(name)
    if name == 'MapScripts.V2_MarchRules' or name == 'MapScripts.V2_TEST_Import' then
        return loader(scripts .. name:sub(12) .. '.lua', vm)
    end
    confirm(name:match('^V2%.[%w_%.]+$'))
    return loader(dir .. name:gsub('%.', '/') .. '.lua', vm)
end
local env = loader(scripts .. 'V2_MarchRules.lua', vm)({
    Log = function()
        return true
    end,
})
local old = mailbox()
old.vm = 2
local state = assert(env.settlement.frame(env, old.api, nil, false))
local function fight(vmid, level)
    old.vm = vmid
    deliver(env, old, 32, 16 + level, level - 1, 8, level, 90)
    local map = assert(env.depth.field(env.depthData, 32, level, 16 + level, level - 1))
    local field = env.carry.battle(env.carryData, map, 16 + level, level - 1, env.util)
    for _, key in ipairs({ 'df.begin', 'df.end' }) do
        local packet = env.carry.decode(old.values[key], state.ticket, field, env.util)
        for i = 3, #packet.rows do
            packet.rows[i] = packet.rows[i]:gsub('|B|', '|B03|')
        end
        old.values[key] = env.carry.encode(packet, state.ticket, field, env.util)
    end
    if level == 2 then
        old.values['df.skipped'] =
            env.carry.gaps(state.ticket, state.prior.field, old.values['df.field'], {}, env.util)
    end
    state = assert(env.settlement.frame(env, old.api, state, true))
end
fight(7, 1)
fight(12, 2)
local function resume(save, direct)
    local cold, rules = mailbox(), {}
    cold.vm = 2
    function cold.api.Set_Native_Recreate(allow)
        confirm(allow == true)
        return true
    end
    function cold.api.Clear_Native_Recreate_Rules()
        rules = {}
        return true
    end
    function cold.api.Set_Native_Recreate_Rule(region, depth, side, leaf)
        confirm(region == 32 and depth ~= 2 and side == 'ALLIED')
        local name = leaf or 'override'
        confirm(not rules[name])
        rules[name] = depth
        return true
    end
    if direct then
        vm.V2Engine = cold.api
        cold.api.Log = function(level, text)
            confirm(level == 'INFO' and not text:match('^DF request'))
            return true
        end
        local record, why, phase = env.settlement.frame({}, cold.api, save, true, true)
        confirm(not why and phase and not record.prior and record.book.serial == 2)
        confirm(cold.values['df.g'] and cold.values['df.in'] == record.ticket)
        return rules.FAR_20X25_MAP_02_000_ALLIED_1918 == 1
    end
    local record, line, diagnostic, _, modules = campaign(ctx, cold, save)
    confirm(modules == 'DF modules 31/31 ok', modules)
    if not record then
        confirm(diagnostic and not next(rules) and not cold.values['df.in'])
        return
    end
    confirm(line == 'DF TEST imported May 32:1 June 32:2', diagnostic or line)
    confirm(record.ticket == 'DF_2_4' and record.book.serial == 2 and not diagnostic, diagnostic)
    local leaf = 'FAR_20X25_MAP_02_000_ALLIED_'
    confirm(rules[leaf .. '1916'] == 1 and rules[leaf .. '1918'] == 1)
    local map = assert(env.depth.field(env.depthData, 32, 1, 20, 2))
    local target = env.carry.battle(env.carryData, map, 20, 2, env.util)
    local result = env.standing.plan(env, cold.api, record.ticket, target)
    confirm(result.returning and result.count > 0)
    return true
end
confirm(resume(state, true) and resume(state))
state.landing.stamp = state.landing.stamp + 1
confirm(not resume(state) and not resume(nil))
confirm(not pcall(resume, state, true) and not pcall(resume, nil, true))
print('June: sealed cold load, two stock leaves, no hold suppression, invalid saves refused (offline)')
