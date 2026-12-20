-- A short token and an array of short rows, never a host function, object or process-local table.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_TESTOriginalMain = Main

-- Log only this test's constants and bounded diagnostic codes, never unknown values.
function V2_TESTResult(value, failure)
    if failure ~= nil then
        return type(failure) == 'string' and failure:sub(1, 48):match('^ERR_[A-Z0-9_]+') or 'error'
    end
    if value == nil or type(value) == 'boolean' or value == 'ok' or value == 'P107_SAVED_OK' then
        return tostring(value)
    end
    return type(value)
end

---@param failure? string
function V2_TESTRecord(step, value, failure)
    local line = 'P107 ' .. step .. '=' .. V2_TESTResult(value, failure)
    print(line)
    if type(V2Engine) == 'table' then
        assert(V2Engine.Log('INFO', line) == true, 'log unavailable')
    end
end

-- Autosave failed with a single 16 KiB string. Keep the same bytes in 128 separate rows.
function V2_TESTField()
    local rows = {}
    for i = 1, 128 do
        local row = string.format(
            '32:2:%04d|FIRING_TRENCH_BASIC_%02d|x=%+06d|y=%+06d|face=%03d|owner=%d|hp=%04d|link=%04d,%04d|turned=0',
            i,
            i % 5 + 1,
            i % 16 * 1440 - 10800,
            math.floor((i - 1) / 16) * 1600 - 12400,
            i % 4 * 90,
            i % 2 + 1,
            1000 - i,
            i - 1,
            (i + 1) % 129
        )
        rows[i] = row .. string.rep(' ', 127 - #row) .. '\n'
        assert(#rows[i] == 128, 'wrong row width')
    end
    return rows
end

function V2_TESTCheckSave()
    local key = 'v2.test_token'
    if not PG.IsLoad then
        V2_TESTSave = { token = 'P107_SAVED_OK', field = V2_TESTField() }
    end
    local saved = type(V2_TESTSave) == 'table' and V2_TESTSave or {}
    local token, field = saved.token, saved.field
    V2_TESTRecord(PG.IsLoad and 'load' or 'new', token)
    -- # and ipairs cannot rule out holes or trailing records. Check every key too.
    local function compare()
        if type(field) ~= 'table' then
            return -1, false
        end
        local expected, count, size, same = V2_TESTField(), 0, 0, true
        for index, row in pairs(field) do
            if not expected[index] or type(row) ~= 'string' then
                return -1, false
            end
            count = count + 1
            size = size + #row
            if row ~= expected[index] then
                same = false
            end
        end
        return size, same and count == 128
    end
    local size, exact = compare()
    V2_TESTRecord('bytes_' .. size .. '_exact', exact)
    if type(V2Engine) ~= 'table' then
        return
    end
    V2_TESTRecord('ping', V2Engine.Ping('ok'))
    V2_TESTRecord('info', V2Engine.Get_Info())
    if PG.IsLoad then
        -- Observe first. Never disguise a stale value, reset on load, or repair a missing save.
        local function empty(...)
            V2_TESTRecord('before', ...)
            return select('#', ...) == 1 and (...) == nil
        end
        if not empty(V2Engine.KV_Get(key)) or token ~= 'P107_SAVED_OK' or not exact then
            return
        end
    else
        local cleared, err = V2Engine.KV_Clear()
        V2_TESTRecord('clear', cleared, err)
        if cleared ~= true or err then
            return
        end
    end
    V2_TESTRecord('set', V2Engine.KV_Set(key, token))
    V2_TESTRecord('after', V2Engine.KV_Get(key))
end

function Main()
    V2_TESTOriginalMain()
    if not pcall(V2_TESTCheckSave) then
        print('P107 probe=error')
        if type(V2Engine) == 'table' then
            pcall(V2Engine.Log, 'INFO', 'P107 probe=error')
        end
    end
end
