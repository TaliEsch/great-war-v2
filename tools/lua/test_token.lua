-- Rebuild the strategic VM and copy only the plain value, never a live save.
return function(trial, confirm, root)
    local key, token = 'v2.test_token', 'P107_SAVED_OK'
    local function start(reload, saved, mode)
        local rows, memory = {}, mode == 'stale' and 'other campaign' or nil
        local link = {}
        function link.Log(level, text)
            confirm(level == 'INFO')
            rows[#rows + 1] = text
            return true
        end
        function link.Ping(v)
            return v
        end
        function link.Get_Info()
            return {}
        end
        function link.KV_Clear()
            confirm(not reload)
            if mode == 'denied' then
                return nil, 'ERR_LOG_ONLY: blocked'
            end
            memory = nil
            return true
        end
        function link.KV_Set(k, v)
            confirm(k == key and v == token)
            if mode == 'full' then
                return nil, 'ERR_FULL'
            end
            memory = v
            return true
        end
        function link.KV_Get(k)
            confirm(k == key)
            if mode == 'broken' then
                error('no read')
            end
            if mode == 'denied' then
                return nil, 'ERR_BAD_KEY'
            end
            if mode == 'absent' then
                return
            end
            return memory
        end
        if mode == 'offline' then
            link = nil
        end
        local env, prints =
            trial({ probe = root .. 'V2_TESTToken.lua', reload = reload, saved = saved, link = link })
        if mode == 'broken' then
            confirm(prints[#prints] == 'P107 probe=error' and rows[#rows] == prints[#prints])
        end
        return table.concat(rows, '|'), env.V2_TESTSave, memory
    end
    local fresh, saved, first = start(nil, nil)
    local common = '=P107_SAVED_OK|P107 bytes_16384_exact=true|P107 ping=ok|P107 info=table|P107 '
    local finish = '|P107 set=true|P107 after=P107_SAVED_OK'
    confirm(fresh == 'P107 new' .. common .. 'clear=true' .. finish, fresh)
    confirm(saved.token == token and first == token and #saved.field == 16384)
    local again, restored, second = start(true, { token = saved.token, field = saved.field })
    confirm(again == 'P107 load' .. common .. 'before=nil' .. finish)
    confirm(restored.token == token and second == token)
    for _, bad in ipairs({ saved.field:sub(1, -2), saved.field:sub(1, -2) .. '!' }) do
        local rows, unchanged = start(true, { token = token, field = bad })
        confirm(rows:find('bytes_' .. #bad .. '_exact=false') and unchanged.field == bad)
    end
    local absent, missing = start(true, nil)
    confirm(not missing and absent:match('^P107 load=nil') and not absent:find('set='))
    for _, mode in ipairs({ 'stale', 'denied', 'absent', 'broken', 'offline' }) do
        local rows, _, memory = start(true, { token = token }, mode)
        confirm(not rows:find('set=') and memory ~= token and not rows:find('other campaign'))
    end
    confirm(start(nil, nil, 'denied'):match('clear=ERR_LOG_ONLY$'))
    confirm(start(true, { token = 'wrong' }):match('before=nil$'))
    confirm(start(true, { token = token }, 'full'):match('set=ERR_FULL|P107 after=nil$'))
    local rows, local_save = start(nil, nil, 'offline')
    confirm(rows == '' and local_save.token == token)
    print('Save token: fresh, reload and failure controls (host doubles only)')
end
