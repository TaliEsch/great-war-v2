-- Exercise the driver, not the gameplay adapter. Save a linked list of
-- battles and reconstruct a fresh snapshot backwards from its last entry.
local function replay(saved, event)
    local head = { previous = saved, event = event }
    local snapshot = { [32] = {}, [19] = {} }
    local node = head
    while node do
        local e = node.event
        local row = snapshot[e.region]
        if not e.auto then
            row.last = row.last or e.depth
            row[e.depth] = row[e.depth] or e.marker
        end
        node = node.previous
    end
    return head, snapshot
end

local function all_modes(seen, path)
    if #path == 6 then
        assert(seen[path], 'missing tactical/auto pattern ' .. path)
        return
    end
    all_modes(seen, path .. 'A')
    all_modes(seen, path .. '2')
end

local function coverage(run)
    local counts, paths = {}, {}
    local totals = run(function(saved, e)
        local head, snapshot = replay(saved, e)
        local n = saved and saved.n + 1 or 1
        head.n = n
        counts[n] = (counts[n] or 0) + 1
        assert(e.marker == (not e.auto and n or nil), 'wrong tactical marker')
        head.path = (saved and saved.path or '') .. (e.auto and 'A' or e.depth)
        local shape = saved and saved.shape or ''
        head.shape = shape .. (e.region == 32 and 'X' or 'Y') .. e.side .. e.role:sub(1, 1)
        paths[head.shape] = paths[head.shape] or {}
        local seen = paths[head.shape]
        seen[head.path] = true
        return head, snapshot
    end)
    assert(totals.steps == totals.auto * 2, 'auto imbalance')
    -- At length n there are 3, 7, 17, 41, 99, 239 legal depth walks.
    -- For alternating fronts take the product for the odd and even slots.
    assert(table.concat(counts, ',') == '120,368,1760,8384,40576,196352', 'missing depth paths')
    local fixed = paths[string.rep('XF1a', 5)]
    assert(fixed['12321'] and fixed['11111'] and fixed['33333'], 'missing return or edge')
    assert(fixed['22333'] and fixed['22111'] and fixed['22233'], 'missing tie sequence')
    local switched = paths[string.rep('XF2dXF1a', 3)]
    assert(switched['12321A'] and switched['A2321A'] and switched.AAAAAA, 'missing swapped role')
    local split = paths[string.rep('XF1dYF2a', 3)]
    assert(split['132231'] and split['A1223A'] and split['1A2A3A'], 'missing alternating fronts')
    all_modes(switched, '')
    all_modes(split, '')
    all_modes(paths[string.rep('XF2a', 6)], '')
end

local function reject(run, bad, reason)
    local ok, why = pcall(run, function(saved, event)
        local head, snapshot = replay(saved, event)
        bad(event, snapshot)
        return head, snapshot
    end)
    assert(not ok and string.find(why, reason, 1, true), 'missed fault ' .. reason)
end

return function(run)
    coverage(run)
    reject(run, function(e, snapshot)
        if e.auto then
            snapshot[e.region].last = nil
        end
    end, 'region 32 last expected')
    reject(run, function(e, snapshot)
        if e.depth == 2 then
            snapshot[32][1] = nil
        end
    end, 'region 32 1 expected')
    reject(run, function(e, snapshot)
        if e.region == 32 then
            snapshot[19] = nil
        end
    end, 'region 19 last expected')
end
