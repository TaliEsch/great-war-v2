-- Unbound German 1916 observer. Keep stock startup, including its load branch.
assert(V2_ReturnRoute == nil, 'campaign route already installed')
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_ReturnStock = Main

-- Only a separately bound campaign entry overrides this route. No extension
-- or engine reference is ever retained as data by the strategic VM.
function V2_ReturnRoute(phase, ...)
    if phase == 'campaign' then
        assert((...) == 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01', 'wrong campaign')
        return 'GERMAN'
    end
    assert(phase == 'commit' or phase == 'modules' or not (...), 'unexpected argument')
end

-- Named globals have no upvalues. Never retain the bridge, imports or runtime.
---@class V2ReturnLink: V2SettlementLink
---@field Log fun(level:'INFO',message:string):boolean?,string?

-- Named global with zero upvalues: retires stale Held Ground flags on round advance,
-- AI turn start, or region capture so auto-resolve + quiet recovery never revives them.
function V2_ReturnReconcile()
    if V2_ReturnPending ~= nil then
        return
    end
    local saved = V2_ReturnState
    if
        type(saved) ~= 'table'
        or saved.version ~= 3
        or type(saved.ticket) ~= 'string'
        or type(saved.held_ground) ~= 'table'
        or type(saved.held_ground.fields) ~= 'table'
        or next(saved.held_ground.fields) == nil
    then
        return
    end
    pcall(function()
        local ret, why = V2Engine.Is_Tactical_Return()
        if why ~= nil or ret ~= false then
            return
        end
        local link = {
            Log = V2Engine.Log,
            KV_Get = V2Engine.KV_Get,
            KV_Set = V2Engine.KV_Set,
            KV_Del = V2Engine.KV_Del,
        }
        local modules = V2_ReturnRoute('modules', link)
        if
            type(modules) == 'table'
            and type(modules.held_ground_rt) == 'table'
            and type(modules.held_ground_rt.standing_reconcile) == 'function'
        then
            modules.held_ground_rt.standing_reconcile(modules, link, saved)
        end
    end)
end

---@param saved table?
---@param loading boolean
function V2_ReturnOnce(saved, loading)
    local frames = PG_Import('Libs.FrameUpdate')
    assert(frames.Get_Registered_Funcs()[V2_ReturnFrame] == true, 'callback absent')
    frames.Unregister_Function(V2_ReturnFrame)
    assert(not frames.Get_Registered_Funcs()[V2_ReturnFrame], 'still registered')
    V2_ReturnRoute('reset')
    local seat = assert(V2_ReturnRoute('campaign', PGGame.Get_Instance_Name()), 'wrong campaign')
    assert((PG.IsLoad or false) == loading, 'load changed')
    ---@type V2ReturnLink
    local link = {
        Log = V2Engine.Log,
        Get_Info = V2Engine.Get_Info,
        Is_Tactical_Return = V2Engine.Is_Tactical_Return,
        Consume_Tactical_Return = V2Engine.Consume_Tactical_Return,
        KV_Get = V2Engine.KV_Get,
        KV_Set = V2Engine.KV_Set,
        KV_Del = V2Engine.KV_Del,
    }
    local modules = V2_ReturnRoute('modules', link)
    if type(modules) == 'table' and modules.resume then
        local function arm_signals(rec)
            local saved_sig = type(saved) == 'table' and saved.hg_signals or nil
            if saved_sig == true then
                rec.hg_signals = true
                return
            end
            local reg = {}
            if type(saved_sig) == 'table' then
                for k, v in pairs(saved_sig) do
                    if v == true then
                        reg[k] = true
                    end
                end
            end
            if type(Register_Global_Signal) == 'function' then
                for _, sig in ipairs({
                    'ServerStrategicGameRoundAdvanced',
                    'ServerStrategicRegionOwnershipChanged',
                    'ServerAITurnStart',
                }) do
                    if not reg[sig] then
                        local ok, handle = pcall(Register_Global_Signal, sig, V2_ReturnReconcile)
                        if ok and handle then
                            reg[sig] = true
                        end
                    end
                end
            end
            if next(reg) ~= nil then
                rec.hg_signals = reg
            end
        end
        local record, event = modules.resume(modules, link, saved, loading)
        arm_signals(record)
        V2_ReturnState = record
        assert(link.Log('INFO', 'DF campaign ' .. event .. ' ' .. record.ticket) == true, 'lost phase')
        modules.standing.arm(modules, link, record)
        return
    end
    local carry = require('V2.Mechanics.carry')
    ---@type V2SettlementEnv
    local env = {
        rt = {
            config = require('V2.Config'),
            core = require('V2.Core'),
            store = require('V2.Store'),
            util = require('V2.Util'),
            log = require('V2.Log'),
        },
        depth = require('V2.Mechanics.depth'),
        depthData = require('V2.Mechanics.depthData'),
        carry = {
            id = carry.id,
            version = carry.version,
            events = carry.events,
            valid = carry.valid,
            step = carry.step,
            battle = carry.battle,
            stamps = carry.stamps,
            decode = carry.decode,
            encode = carry.encode,
            chunk_key = carry.chunk_key,
            split = carry.split,
            join = carry.join,
            gaps = carry.gaps,
            omissions = carry.omissions,
        },
        carryData = require('V2.Mechanics.carryData'),
    }
    local state, why, phase, note = require('V2.Settlement').frame(env, link, saved, loading, true)
    if not state or not phase then
        link.Log('INFO', 'DF campaign unavailable: ' .. (note or why or 'unknown'):sub(1, 480))
        return
    end
    ---@type table?
    V2_ReturnState = state
    local message = 'DF campaign ' .. phase .. ' ' .. state.ticket
    local prior = state.prior
    if prior then
        message = message .. ' ' .. prior.field .. ' ' .. prior.first .. ' ' .. prior.last
    end
    if note then
        message = message .. ' skipped ' .. note
    end
    assert(link.Log('INFO', message:sub(1, 512)) == true, 'missing campaign log')
    V2_ReturnRoute('commit', link, state, modules, seat)
end

function V2_ReturnFrame()
    local loading, saved = V2_ReturnPending, V2_ReturnState
    if loading == nil then
        return
    end
    V2_ReturnPending, V2_ReturnState = nil, nil
    local ok, why = pcall(V2_ReturnOnce, saved, loading)
    if not ok then
        if type(saved) == 'table' and saved.version == 3 and V2_ReturnState == nil then
            V2_ReturnState = saved
        end
        pcall(V2_ReturnRoute, 'reset')
        local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'entry failed'
        pcall(print, 'DF campaign frame unavailable: ' .. reason:sub(1, 64))
    end
end

function V2_ReturnArm()
    if require('V2.Config').enabled ~= true then
        V2_ReturnPending, V2_ReturnState = nil, nil
        return
    end
    local frames = PG_Import('Libs.FrameUpdate')
    local registered = frames.Get_Registered_Funcs()
    -- FrameUpdate serializes registrations. Never resume a half-run handshake.
    if registered[V2_ReturnFrame] then
        frames.Unregister_Function(V2_ReturnFrame)
        error('stale campaign callback')
    end
    assert(V2_ReturnPending == nil, 'pending callback')
    local loading = PG.IsLoad or false -- Sandbox omits false on fresh startup.
    assert(type(loading) == 'boolean' and (loading or V2_ReturnState == nil), 'invalid startup')
    frames.Register_Function(V2_ReturnFrame)
    assert(frames.Get_Registered_Funcs()[V2_ReturnFrame] == true, 'missing campaign frame')
    V2_ReturnPending = loading
end

function Main()
    local ready = pcall(V2_ReturnRoute, 'reset')
    V2_ReturnStock()
    if not ready then
        pcall(print, 'DF campaign placement unavailable: reset failed')
    end
    local ok, why = pcall(V2_ReturnArm)
    if not ok then
        V2_ReturnPending = nil
        if type(V2_ReturnState) ~= 'table' or V2_ReturnState.version ~= 3 then
            V2_ReturnState = nil
        end
        local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'entry failed'
        pcall(print, 'DF campaign startup unavailable: ' .. reason:sub(1, 64))
    end
end
