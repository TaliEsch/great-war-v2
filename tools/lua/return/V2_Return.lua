-- Unbound German 1916 observer. Keep stock startup, including its load branch.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_ReturnStock = Main

-- Named globals have no upvalues. Never retain the bridge, imports or runtime.
---@class V2ReturnLink: V2SettlementLink
---@field Log fun(level:'INFO',message:string):boolean?,string?

---@param saved table?
---@param loading boolean
function V2_ReturnOnce(saved, loading)
    local frames = PG_Import('Libs.FrameUpdate')
    assert(frames.Get_Registered_Funcs()[V2_ReturnFrame] == true, 'callback absent')
    frames.Unregister_Function(V2_ReturnFrame)
    assert(not frames.Get_Registered_Funcs()[V2_ReturnFrame], 'still registered')
    assert(PGGame.Get_Instance_Name() == 'CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01', 'wrong campaign')
    assert((PG.IsLoad or false) == loading, 'load changed')
    assert(V2Engine, 'missing bridge')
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
    link.Log('INFO', message:sub(1, 512))
end

-- No captured state: the campaign serializer also sees the named callbacks.
function V2_ReturnFailure(phase, why)
    local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'entry failed'
    print('DF campaign ' .. phase .. ' unavailable: ' .. reason:sub(1, 64))
end

function V2_ReturnFrame()
    local loading, saved = V2_ReturnPending, V2_ReturnState
    if loading == nil then
        return
    end
    V2_ReturnPending, V2_ReturnState = nil, nil
    local ok, why = pcall(V2_ReturnOnce, saved, loading)
    if not ok then
        pcall(V2_ReturnFailure, 'frame', why)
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
    V2_ReturnStock()
    local ok, why = pcall(V2_ReturnArm)
    if not ok then
        V2_ReturnPending, V2_ReturnState = nil, nil
        pcall(V2_ReturnFailure, 'startup', why)
    end
end
