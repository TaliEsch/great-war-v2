-- One isolated late-war skirmish. Read the server set once; do not open a ScarBook.
require('MapScripts.FAR_20x22_MAP_03')
local scars = require('V2.V2_Scars')
local instance = 'FAR_30X22_MAP_01_1918'
local timer, tracker
local attempted = false
local live = {}
local last_tick, last_count = 0, 0
local tick, events, failures, dropped = 0, 0, 0, 0

local function emit(message)
    local bridge = V2Engine
    if not bridge or not bridge.Log or not bridge.Log('INFO', 'IMPACT t=' .. tick .. ' ' .. message) then
        error('no observer stream')
    end
end

local function report(reason, need, got)
    pcall(emit, string.format('stop reason=%s need=%s got=%s', reason, need, got))
end

local function fault(err)
    if type(err) == 'string' then
        if err:match('no observer stream$') then
            return 'stream'
        end
        return err:match('invalid (%w+)$') or 'host'
    end
    return type(err)
end

local function stop(reason, need, got)
    if need then
        report(reason, need, got)
    end
    if not timer then
        return
    end
    local old = timer
    timer = nil
    pcall(Stop_Timer, old)
    pcall(
        emit,
        string.format(
            'end reason=%s events=%d dropped=%d last_valid=%d live=%d',
            reason,
            events,
            dropped,
            last_tick,
            last_count
        )
    )
end

local function finite(n)
    return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

local function snapshot()
    local set = assert(PGGame.Create_ObjectSet(), 'invalid set')
    local status = PGGame.Collect_Objects_By_Classification(set, 'SpellObject')
    assert(status == nil or status == true, 'invalid collection')
    local rows, found = {}, {}
    for obj in PGGame.ObjectSet_Values(set) do
        if #rows == 128 then
            return nil
        end
        assert(PGGame.Is_Object_Valid(obj), 'invalid object')
        local id = PGGame.Get_Object_ID(obj)
        local name = PGGame.Get_Object_Type_Name(obj)
        local x, y = PGGame.Get_Object_X(obj), PGGame.Get_Object_Y(obj)
        assert(finite(id) and id == math.floor(id) and not found[id], 'invalid identity')
        assert(type(name) == 'string' and #name <= 128 and name:match('^[A-Za-z0-9_]+$'), 'invalid kind')
        assert(finite(x) and finite(y), 'invalid position')
        found[id] = true
        rows[#rows + 1] = { id = id, name = name, x = x, y = y }
    end
    return rows
end

-- Feed the unchanged production scanner the very same rows, including negative controls.
local function replay(rows)
    local index = 0
    local game = {
        Create_ObjectSet = function()
            return rows
        end,
        Collect_Objects_By_Classification = function()
            return true
        end,
        ObjectSet_Values = function()
            return function()
                index = index + 1
                return rows[index]
            end
        end,
        Get_Object_ID = function(row)
            return row.id
        end,
        Get_Object_Type_Name = function(row)
            return row.name
        end,
        Get_Object_X = function(row)
            return row.x
        end,
        Get_Object_Y = function(row)
            return row.y
        end,
    }
    scars.scan_impacts(game, tracker, {
        stats = function()
            return { phase = 'BATTLE', impacts = tracker.recorded }
        end,
        on_impact = function()
            return true
        end,
    })
end

local function event(kind, row)
    if events == 512 then
        if dropped == 0 then
            emit('cap_reached')
        end
        dropped = dropped + 1
        return
    end
    events = events + 1
    emit(
        string.format(
            '%s oid=%.0f type=%s x=%.17g y=%.17g first=%d last=%d n=%d class=%s',
            kind,
            row.id,
            row.name,
            row.x,
            row.y,
            row.first,
            row.last,
            row.count,
            scars.classify_spell_type(row.name)
        )
    )
end

local function observe(rows)
    local current = {}
    for i = 1, #rows do
        local row = rows[i]
        local prev = live[row.id]
        if prev and prev.name ~= row.name then
            event('replaced', prev)
            prev = nil
        end
        row.first = prev and prev.first or tick
        row.count = prev and prev.count + 1 or 1
        row.last = tick
        current[row.id] = row
        if not prev then
            event('first', row)
        elseif row.x ~= prev.x or row.y ~= prev.y then
            event('move', row)
        end
    end
    for id, row in pairs(live) do
        if not current[id] then
            event('absent', row)
        end
    end
    live = current
    last_tick, last_count = tick, #rows
end

local function sample()
    tick = tick + 1
    local ok, rows = pcall(snapshot)
    if not ok or not rows then
        failures = failures + 1
        emit(ok and 'gap truncated' or 'gap unreadable reason=' .. fault(rows))
        if failures >= 10 then
            stop('gaps', 'complete', failures)
        end
    else
        failures = 0
        replay(rows)
        observe(rows)
        emit(
            string.format(
                'tick seen=%d scans=%d ground=%d air=%d failed=%d truncated=%d dropped=%d',
                #rows,
                tracker.scans,
                tracker.recorded,
                tracker.airburst_ignored,
                tracker.failed_reads,
                tracker.truncated_ticks,
                dropped
            )
        )
    end
    if tick >= 1200 then
        stop('limit')
    end
end

local function run()
    if not timer then
        return
    end
    local ok, err = pcall(sample)
    if not ok then
        stop('error', 'sample', fault(err))
    end
end

local function start()
    local created, handle = pcall(Create_Timer)
    if not created or not handle then
        report('timer', 'timer', created and type(handle) or 'error')
        return
    end
    timer = handle
    if not pcall(Start_Timer, handle, true, 1, run) then
        stop('timer', 'running', 'error')
        return
    end
    tracker = scars.new_impact_tracker()
    emit('start instance=' .. instance)
end

local function phase(data)
    if data.PhaseName ~= 'GAME_PHASE_TACTICAL_BATTLE' then
        stop('phase')
        return
    end
    if attempted then
        return
    end
    attempted = true
    if not PG or PG.IsLoad then
        report('load', 'fresh', PG and 'load' or 'unknown')
    elseif Get_Is_Campaign() ~= false then
        report('campaign', 'skirmish', 'campaign')
    else
        local name = Get_Instance_Name():upper()
        if name ~= instance then
            report('instance', instance, name:match('^[A-Z0-9_]+$') and name:sub(1, 96) or 'invalid')
        elseif pcall(emit, 'ready') then
            start()
        else
            report('stream', 'log', 'unavailable')
        end
    end
end

local stock = GamePhaseStarted_Handler
if type(stock) == 'function' then
    function GamePhaseStarted_Handler(data, ...)
        local ok, err = pcall(phase, data)
        if not ok then
            stop('phase-error', 'phase', fault(err))
        end
        return stock(data, ...)
    end
end
