-- The strategic book is durable. RAM packets and standing requests are
-- disposable: publish a complete new selection after every load and return.
local standing = {}

local function accepted(ok, reason)
    assert(ok == true and reason == nil, reason or 'bridge refused')
end

local function get(link, key)
    local text, why = link.KV_Get(key)
    assert(not why, 'unreadable field mailbox')
    return text
end

local function put(link, key, text)
    accepted(link.KV_Set(key, text))
    assert(get(link, key) == text, 'lost field packet')
end

local function del(link, name)
    local removed, why = link.KV_Del(name)
    assert(type(removed) == 'boolean' and not why and not get(link, name), 'stale field packet')
end

local function key(region, depth)
    return 'df.g.' .. region .. '.' .. depth
end

local function chunk_key(env, name)
    if env.carry and type(env.carry.chunk_key) == 'function' then
        return env.carry.chunk_key(name)
    end
    return name .. '.2'
end

local function split_packet(env, text)
    if env.carry and type(env.carry.split) == 'function' then
        return env.carry.split(text)
    end
    return text, nil
end

local function join_packet(env, first, second)
    if env.carry and type(env.carry.join) == 'function' then
        return env.carry.join(first, second)
    end
    return first
end

-- Keep the small ordering index separate. Oversized 192-work packets split
-- across two <= 16 KiB KV slots while normal <= 16 KiB packets use one slot.
-- Isolate per-field encode errors so one bad field never drops all regions.
local function stage_packets(env, link, session, ticket)
    local lines = { ticket }
    local published = {}
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local visit = session.visit(region, depth)
            local name = key(region, depth)
            local tail = chunk_key(env, name)
            if visit then
                local ok_enc, text = pcall(env.carry.encode, visit.report, ticket, visit.field, env.rt.util)
                if ok_enc then
                    local first, second = split_packet(env, text)
                    put(link, name, first)
                    if second then
                        put(link, tail, second)
                    else
                        del(link, tail)
                    end
                    local header = text:match('^[^\n]+')
                    lines[#lines + 1] = table.concat({ name, visit.serial, env.carry.checksum(header) }, ':')
                    published[region] = published[region] or {}
                    published[region][depth] = visit
                else
                    del(link, name)
                    del(link, tail)
                    env.log(
                        'DF publish skipped ' .. region .. ':' .. depth .. ' ' .. tostring(text):sub(1, 120)
                    )
                end
            else
                del(link, name)
                del(link, tail)
            end
        end
    end
    local index = table.concat(lines, '\n')
    put(link, 'df.g', env.carry.checksum(index) .. '\n' .. index)
    return published
end

local function finish_publish(env, link, ticket, hg_book, scars_book)
    if env.held_ground_rt and env.held_ground_rt.standing_publish then
        local ok, why = pcall(env.held_ground_rt.standing_publish, env, link, ticket, hg_book)
        if not ok then
            env.log('HG publish skipped: ' .. tostring(why):sub(1, 120))
        end
    end
    if env.scars_rt and env.scars_rt.standing_publish then
        local ok, why = pcall(env.scars_rt.standing_publish, env, link, ticket, scars_book)
        if not ok then
            env.log('Scars publish skipped: ' .. tostring(why):sub(1, 120))
        end
    end
    put(link, 'df.in', ticket)
end

-- A known empty or unbuildable archive must not suppress the stock field.
-- This preflight never replaces the live placement and relief decisions.
local function possible(env, session, region, depth)
    local from = env.ground.source(env, session, region, depth)
    if not from then
        return false
    end
    local field = from.field
    local map = env.depth.field(env.depthData, region, depth, field.age, field.previous)
    if map then
        local target = env.carry.battle(env.carryData, map, field.age, field.previous, env.rt.util)
        local plan, why = env.ground.plan(env, session, target)
        if plan and plan.count > 0 then
            return true
        end
        local reason = tostring(why or 'no surviving line'):sub(1, 150)
        env.log('DF stock ' .. region .. ':' .. depth .. ' ' .. reason)
    end
    return false
end

local function request(env, link, region, depth, route)
    local site = env.depthData.sites[route.sites[depth]]
    local function offer(faction, leaf)
        local side = assert(env.depth.army(faction), 'unknown army')
        accepted(link.rule(region, depth, side, leaf))
        env.log('DF rule ' .. region .. ':' .. depth .. ' ' .. side .. ' ' .. (leaf or 'override'))
    end
    local function add(leaf)
        offer(route.attacker, leaf)
        -- The enemy can retake this sector before the next tactical visit.
        if env.depthData.fixedBanks == true then
            offer(route.defender, leaf)
        end
    end
    if site.stock then
        add(site.instance)
        add(assert(site.late, 'missing dated leaf'))
        if site.early then
            -- The same leaf can be native from one border and substituted from another.
            add(site.early)
            add(nil)
        end
    else
        add(nil)
    end
end

local function arm(env, link, state)
    accepted(link.clear())
    local session = env.ground.open(env, state.book)
    local published = stage_packets(env, link, session, state.ticket)
    local pub_session = {
        latest = session.latest,
        visit = function(r, d)
            return published[r] and published[r][d] or nil
        end,
    }
    for region, route in pairs(env.depthData.routes) do
        local last = session.latest(region)
        if last and published[region] and published[region][last] then
            env.log('DF native hold ' .. region .. ':' .. last)
            for depth in pairs(route.sites) do
                if depth ~= last and possible(env, pub_session, region, depth) then
                    request(env, link, region, depth, route)
                end
            end
        end
    end
    finish_publish(env, link, state.ticket, state.held_ground, state.scars)
end

local function resume_held_ground(env, link, saved, prior, ticket, field, phase)
    if not (env.held_ground_rt and env.held_ground_rt.standing_resume) then
        return nil
    end
    local ok, hg_book = pcall(env.held_ground_rt.standing_resume, env, link, saved, prior, ticket, field, phase)
    if ok and type(hg_book) == 'table' then
        return hg_book
    end
    if not ok then
        env.log('HG resume skipped: ' .. tostring(hg_book):sub(1, 120))
    end
    if type(saved) == 'table' and type(saved.held_ground) == 'table' then
        local copied, copy_val = pcall(env.rt.util.copy, saved.held_ground)
        if copied then
            return copy_val
        end
    end
    return nil
end

local function resume_scars(env, link, saved, prior, ticket, field, phase)
    if not (env.scars_rt and env.scars_rt.standing_resume) then
        return nil
    end
    local ok, scars_book = pcall(env.scars_rt.standing_resume, env, link, saved, prior, ticket, field, phase)
    if ok and type(scars_book) == 'table' then
        return scars_book
    end
    if not ok then
        env.log('Scars resume skipped: ' .. tostring(scars_book):sub(1, 120))
    end
    if type(saved) == 'table' and type(saved.scars) == 'table' then
        return saved.scars
    end
    return nil
end

-- Save the returned plain data BEFORE attempting to arm native rules. A
-- transport failure must not make the next campaign save forget the war.
---@param env table
---@param link table
---@param saved table?
---@param loading boolean
---@return table,string
function standing.resume(env, link, saved, loading)
    assert(type(loading) == 'boolean' and (loading or saved == nil), 'unexpected load')
    local book, prior
    if saved ~= nil then
        assert(
            type(saved) == 'table' and saved.version == 3 and saved.book and saved.ticket,
            'unknown ground history'
        )
        book, prior = saved.book, saved.ticket
    end
    local session = env.ground.open(env, book)
    local ticket, field, pair, phase = env.settlement.collect(env, link, prior, loading)
    if field then
        local ok, why = pcall(session.record, field, pair)
        if not ok then
            phase = 'invalid closing line'
            env.log('DF ' .. phase .. ': ' .. tostring(why):sub(1, 150))
        end
    end
    local out = { version = 3, ticket = ticket, book = session.save() }
    out.held_ground = resume_held_ground(env, link, saved, prior, ticket, field, phase)
    out.scars = resume_scars(env, link, saved, prior, ticket, field, phase)
    return out, phase
end

---@param env table
---@param link table
---@param state table
function standing.arm(env, link, state)
    assert(env.rt.config.enabled == true, 'disabled')
    local ok, why = pcall(arm, env, link, state)
    if not ok then
        accepted(link.clear())
        link.KV_Del('df.in')
        link.KV_Del('df.g')
        assert(not get(link, 'df.in') and not get(link, 'df.g'), 'stale ticket')
        error(why)
    end
end

local function order(env, link, ticket)
    local raw = assert(get(link, 'df.g'), 'missing ground index')
    local sum, index = raw:match('^(%d+)\n(.+)$')
    assert(index and tostring(env.carry.checksum(index)) == sum, 'changed index')
    assert(index:match('^[^\n]+') == ticket, 'other campaign')
    local items = {}
    for line in index:gmatch('\n([^\n]+)') do
        local name, serial, hash = line:match('^(df%.g%.%d+%.%d+):(%d+):(%d+)$')
        assert(name and not items[name] and env.rt.util.integer(tonumber(serial), 1, 2147483647), 'bad slot')
        items[name] = { serial = tonumber(serial), hash = tonumber(hash) }
    end
    return items
end

local function visit(env, link, ticket, region, depth, slot)
    local name = key(region, depth)
    local first = assert(get(link, name), 'missing campaign line')
    local text = join_packet(env, first, get(link, chunk_key(env, name)))
    local header = assert(text and text:match('^[^\n]+'), 'no field header')
    assert(slot.hash == env.carry.checksum(header), 'wrong field packet')
    local a, b = header:match('^C2:[^:]+:[^:]+:%d+:%d+:(%d+):(%d+):')
    local age, previous = tonumber(a), tonumber(b)
    local map = assert(env.depth.field(env.depthData, region, depth, age, previous))
    local field = env.carry.battle(env.carryData, map, age, previous, env.rt.util)
    local report = env.carry.decode(text, ticket, field, env.rt.util)
    return { field = field, report = report, serial = slot.serial }
end

-- Tactical needs only this region. Never substitute a neighbour for a
-- missing destination packet, even on an apparently valid first advance.
---@param env table
---@param link table
---@param ticket string
---@param field table
---@return table
function standing.plan(env, link, ticket, field)
    local index = order(env, link, ticket)
    local region, latest, last = field.region, 0, nil
    local session = {}
    local route = assert(env.depthData.routes[region], 'unknown region')
    for depth in pairs(route.sites) do
        local slot = index[key(region, depth)]
        if slot and slot.serial > latest then
            latest, last = slot.serial, depth
        end
    end
    function session.latest(id)
        assert(id == region, 'different region')
        return last
    end
    function session.visit(id, depth)
        assert(id == region, 'different region')
        local slot = index[key(id, depth)]
        return slot and visit(env, link, ticket, id, depth, slot)
    end
    return assert(env.ground.plan(env, session, field))
end
return standing
