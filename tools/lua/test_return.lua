-- Campaign entry only. The transport suite owns the tactical packet double.
local stock = 'MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01'
local german = 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01'

local function callbacks(active, fault)
    return {
        Get_Registered_Funcs = function()
            return active
        end,
        Register_Function = function(fn)
            if fault ~= 'drop' then
                active[fn] = true
            end
        end,
        Unregister_Function = function(fn)
            if fault ~= 'stuck' then
                active[fn] = nil
            end
        end,
    }
end

local function interrupt(env, active, fault)
    if fault == 'changed' then
        env.PG.IsLoad = not env.PG.IsLoad
    elseif fault == 'lost' then
        active[env.V2_ReturnFrame] = nil
    end
end

local function start(env, active, context, box, fault)
    if fault == 'stale' then
        active[env.V2_ReturnFrame] = true
    end
    if context.march then
        env.V2Engine = box.api
    end
    env.Main()
end

local function instance(ctx, fault)
    return fault == 'wrong' and 'other'
        or ctx.march and not ctx.german and 'CAMPAIGN_STRATEGIC_ALLIES_01'
        or german
end

local function registered(confirm, active, env, saved, fault)
    if fault == 'disabled' or fault == 'stale' or fault == 'drop' then
        confirm(not next(active) and env.V2_ReturnPending == nil)
    else
        confirm(active[env.V2_ReturnFrame] and env.V2_ReturnPending == (saved ~= nil))
    end
end

local function campaign(context, box, saved, fault)
    local load, sandbox, restricted = context.host(context.source)
    local bindings = sandbox()
    local env = restricted and restricted:new():get_sandbox_env() or bindings
    local active, messages, calls = {}, {}, 0
    local modules
    local confirm, priorCalls = context.confirm, box.calls
    env.PG = { IsLoad = saved ~= nil }
    if fault == 'omitted' then
        env.PG.IsLoad = nil
    end
    env.V2_ReturnState = saved
    local diagnostic
    env.print = function(message)
        diagnostic = message
    end
    local function startup(requireName)
        if context.march and requireName:match('^MapScripts%.V2_') then
            local dir = requireName == 'MapScripts.V2_Return' and context.savedScripts or context.march
            return load(dir .. requireName:sub(12) .. '.lua', env) or true
        end
        if requireName == stock then
            env.PG_Import = bindings.PG_Import
            local function called()
                calls = calls + 1
            end
            if context.source then
                load(context.source .. 'lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua', env)
                confirm(env.TGWStrategicEventManager.CampaignInstances[german] == 4)
                env.Main_Common = called
                env.Main_Load = function()
                    confirm(env.PG.IsLoad)
                end
                env.Main_NoLoad = function()
                    confirm(not env.PG.IsLoad)
                    if context.guided then
                        context.guided(env.TGWStrategicEventManager)
                    end
                end
            else
                env.TGWStrategicEventManager = {
                    StrategicEventsFaction2 = { EVENT_GUIDED_F2_CALAIS_CHAIN_05 = { targetRegion = 105 } },
                }
                env.Main = called
            end
            return true
        end
        if context.guided and requireName == 'V2.Mechanics.luxury' then
            confirm(calls == 0 and not env.PG.IsLoad)
            return load(context.dir .. 'V2/Mechanics/luxury.lua', env)
        end
        confirm(calls == 1 and requireName:match('^V2%.'))
        local lib = load(context.dir .. requireName:gsub('%.', '/') .. '.lua', env)
        if requireName == 'V2.Config' then
            confirm(lib.enabled == (context.sealed == true))
            if not context.sealed then
                lib.enabled = fault ~= 'disabled'
            end
        end
        return lib
    end
    -- Stock caches text by path, not a chunk's returned table. Model a
    -- native read substituting the wrong file, or a failed chunk's string.
    function env.require(key)
        if fault == 'alias' and key == 'V2.Mechanics.history' then
            return startup('V2.FieldLedger')
        elseif fault == 'failed' and key == 'V2.Mechanics.parapet' then
            return 'chunk failed'
        end
        return startup(key)
    end
    load(context.savedScripts and context.savedScripts .. 'V2_MarchLaunch.lua' or context.entry, env)
    function env.PG_Import(name)
        confirm(calls == 1 and name == 'Libs.FrameUpdate')
        return callbacks(active, fault)
    end
    env.PGGame = {
        Get_Campaign_Custom_Difficulty_Endless = function()
            return false
        end,
        Get_Instance_Name = function()
            return instance(context, fault)
        end,
    }
    start(env, active, context, box, fault)
    confirm(calls == 1 and priorCalls == box.calls)
    registered(confirm, active, env, saved, fault)
    interrupt(env, active, fault)
    box.api.Log = function(level, line)
        confirm(level == 'INFO' and #line <= 512 and not next(active) and env.V2_ReturnPending == nil)
        if line:match('^DF modules ') then
            confirm(context.march and (not modules or context.savedScripts and modules == line))
            modules = line
            return fault ~= 'modules log'
        end
        messages[#messages + 1] = line
        return not (fault == 'log' and #messages == 2)
    end
    if fault ~= 'missing' then
        env.V2Engine = box.api
    end
    env.V2_ReturnFrame()
    local state, count = env.V2_ReturnState, box.calls
    env.V2_ReturnFrame()
    confirm(count == box.calls and state == env.V2_ReturnState and env.V2_ReturnPending == nil)
    confirm(fault == 'stuck' or not next(active))
    -- Each omitted work can add a reason before the final request.
    confirm(#messages <= (context.march and 194 or 1))
    return state, messages[1], diagnostic, #messages > 1 and messages[#messages] or nil, modules, messages
end

-- An unseen first battle is not evidence but cannot end the campaign.
-- A lost report retires its offer. Even a cold load must not reoffer it.
local function missed(confirm, context, transport)
    local box = transport.mailbox()
    local first = assert(campaign(context, box))
    box.returned = true
    local waiting, message = campaign(context, box, first)
    confirm(message == 'DF campaign unobserved DF_31_2' and not waiting.prior)
    transport.deliver(transport.env, box, 32, 17, 0, 3, 1)
    local seen = assert(campaign(context, box, waiting))
    transport.deliver(transport.env, box, 32, 18, 1, 3, 2)
    box.values['df.end'] = nil
    local gap, note = campaign(context, box, seen)
    confirm(
        note == 'DF campaign gap DF_31_4 skipped lost report: missing or partial packet'
            and not gap.prior
            and gap.older['32:1']
    )
    confirm(not box.values['df.prior'] and not box.values['df.field'])
    local cold = transport.mailbox()
    local loaded = assert(campaign(context, cold, gap))
    confirm(not loaded.prior and not cold.values['df.prior'] and loaded.older['32:1'])
    transport.deliver(transport.env, cold, 19, 20, 0, 4)
    local nextVisit = assert(campaign(context, cold, loaded))
    confirm(nextVisit.prior.field == '19:2:20:0' and nextVisit.older['32:1'])
    local damaged = { version = 2, ticket = nextVisit.ticket, prior = false, older = nextVisit.older }
    local rescued, detail = campaign(context, transport.mailbox(), damaged)
    confirm(detail == 'DF campaign load DF_31_7 skipped latest field: invalid pair')
    confirm(not rescued.prior and rescued.older['32:1'])
    nextVisit.prior.last = 'damaged'
    local kept = assert(campaign(context, transport.mailbox(), nextVisit))
    confirm(not kept.prior and kept.older['32:1'])
end

local function test(confirm, host, source, dir, transport)
    local context =
        { confirm = confirm, host = host, source = source, dir = dir, entry = 'tools/lua/return/V2_Return.lua' }
    missed(confirm, context, transport)
    local box = transport.mailbox()
    for _, fault in ipairs({ 'disabled', 'wrong', 'missing', 'stale', 'drop', 'stuck', 'lost', 'changed' }) do
        local result, _, diagnostic = campaign(context, box, nil, fault)
        confirm(not result, fault)
        if fault ~= 'disabled' then
            confirm(diagnostic, fault)
            confirm(diagnostic:match('^DF campaign %a+ unavailable: [%a ]+$'), fault)
        end
        confirm(box.calls == 0 and not next(box.values))
    end
    local first, log = campaign(context, box, nil, 'omitted')
    confirm(log == 'DF campaign fresh DF_31_1')
    confirm(first.ticket == box.values['df.in'])
    transport.deliver(transport.env, box, 19, 28, 0, 4)
    box.vm = 32
    local returned, receipt = campaign(context, box, first)
    local function annotated(phase, state)
        local p = state.prior
        return table.concat({ 'DF campaign', phase, state.ticket, p.field, p.first, p.last }, ' ')
    end
    confirm(receipt == annotated('return', returned) and not box.returned)
    local cold = transport.mailbox()
    local restored, line = campaign(context, cold, returned)
    confirm(line == annotated('load', restored) and restored.ticket ~= returned.ticket)
    confirm(cold.values['df.prior'] == '19:2:28:0' and not cold.values['df.field'])
    cold.returned = true
    local unanswered, note = campaign(context, cold, restored)
    confirm(note == annotated('unanswered', unanswered) and not cold.returned)
    confirm(unanswered.ticket ~= restored.ticket and unanswered.prior.field == restored.prior.field)
    local rejected, warning = campaign(context, cold, returned)
    confirm(
        not rejected
            and warning == 'DF campaign unavailable: campaign handoff: stale handoff'
            and not next(cold.values)
    )
    local unmapped = transport.mailbox()
    unmapped.returned, unmapped.values['df.in'] = true, restored.ticket
    rejected, warning = campaign(context, unmapped, restored)
    confirm(
        not rejected
            and warning == 'DF campaign unavailable: campaign handoff: changed request'
            and not next(unmapped.values)
    )
    confirm(not campaign(context, cold, restored, 'disabled') and not next(cold.values))
end

local function extracted(host, confirm, dir, source, entry)
    local scripts = assert(dir, 'missing kit root') .. 'MapScripts/'
    return {
        host = host,
        confirm = confirm,
        dir = dir,
        source = source,
        sealed = true,
        march = scripts,
        entry = scripts .. entry,
    }
end

return test, campaign, extracted
