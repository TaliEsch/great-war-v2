-- The strategic book is durable. RAM packets and standing requests are
-- disposable: publish a complete new selection after every load and return.
local standing = {}
local armies = { Faction1_Strategic = 'ALLIED', Faction2_Strategic = 'GERMAN' }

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

local function key(region, depth)
    return 'df.g.' .. region .. '.' .. depth
end

---@param link table
---@param name string
local function del(link, name)
    local removed, why = link.KV_Del(name)
    assert(type(removed) == 'boolean' and not why and not get(link, name), 'stale field packet')
end

---@param env table
---@param link table
---@param ticket string
---@param hg_book table?
local function publish_held_ground(env, link, ticket, hg_book)
    local hg, data = env.held_ground, env.held_groundData
    if not hg or not data then
        return
    end
    del(link, data.kv_prefix .. '.end')
    local fields = type(hg_book) == 'table' and hg_book.fields or nil
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local name = hg.kv_key(region, depth, data)
            local rec = fields and fields[hg.address(region, depth)] or nil
            if rec then
                local text = hg.encode_packet(ticket, {
                    region = rec.region,
                    depth = rec.depth,
                    instance = rec.instance,
                    previous = rec.previous,
                    hq_fell = false,
                    flags = rec.flags,
                }, data)
                put(link, name, text)
            else
                del(link, name)
            end
        end
    end
end

-- Keep the small ordering index separate. A maximum-size C2 packet still
-- fits a single value. Bind its header, including the body sum, to its slot.
local function publish(env, link, session, ticket, hg_book)
    local lines = { ticket }
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local visit = session.visit(region, depth)
            local name = key(region, depth)
            if visit then
                local text = env.carry.encode(visit.report, ticket, visit.field, env.rt.util)
                put(link, name, text)
                local header = text:match('^[^\n]+')
                lines[#lines + 1] = table.concat({ name, visit.serial, env.carry.checksum(header) }, ':')
            else
                del(link, name)
            end
        end
    end
    local index = table.concat(lines, '\n')
    put(link, 'df.g', env.carry.checksum(index) .. '\n' .. index)
    publish_held_ground(env, link, ticket, hg_book)
    put(link, 'df.in', ticket)
end

-- A known empty or unbuildable archive must not suppress the stock field.
-- This preflight never replaces the live placement and relief decisions.
local function possible(env, session, region, depth)
    local here = session.visit(region, depth)
    local from = here or session.visit(region, depth - 1)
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
    local side = assert(armies[route.attacker], 'unknown army')
    local site = env.depthData.sites[route.sites[depth]]
    local function add(leaf)
        accepted(link.rule(region, depth, side, leaf))
        env.log('DF rule ' .. region .. ':' .. depth .. ' ' .. side .. ' ' .. (leaf or 'override'))
    end
    if site.stock then
        add(site.instance)
        add(assert(site.late, 'missing dated leaf'))
    else
        add(nil)
    end
end

local function arm(env, link, state)
    accepted(link.clear())
    local session = env.ground.open(env, state.book)
    for region, route in pairs(env.depthData.routes) do
        local last = session.latest(region)
        if last then
            env.log('DF native hold ' .. region .. ':' .. last)
            for depth in pairs(route.sites) do
                if depth ~= last and possible(env, session, region, depth) then
                    request(env, link, region, depth, route)
                end
            end
        end
    end
    publish(env, link, session, state.ticket, state.held_ground)
end

---@param env table
---@param link table
---@param saved table?
---@param prior string?
---@param ticket string
---@param phase string
---@return table?
local function resume_held_ground(env, link, saved, prior, ticket, phase)
    local hg, data = env.held_ground, env.held_groundData
    if not hg or not data then
        return nil
    end
    local hg_book = { version = 1, serial = 0, fields = {} }
    if type(saved) == 'table' and type(saved.held_ground) == 'table' then
        if hg.valid(saved.held_ground, data, 0, env.rt.util) then
            hg_book = env.rt.util.copy(saved.held_ground)
        else
            env.log('HG invalid saved book; reset')
        end
    end
    local end_key = data.kv_prefix .. '.end'
    local raw = get(link, end_key)
    if raw ~= nil then
        del(link, end_key)
    end
    local is_return = phase ~= 'load' and phase ~= 'fresh'
    if is_return and type(raw) == 'string' and type(prior) == 'string' then
        local pkt = hg.decode_packet(raw, prior, data)
        if pkt then
            if pkt.hq_fell or pkt.count == 0 then
                hg_book = hg.clear_field(hg_book, pkt.region, pkt.depth, env.rt.util)
                env.log(hg.log_store(pkt.region, pkt.depth, 0, ticket))
            else
                hg_book = hg.apply_snapshot(hg_book, {
                    region = pkt.region,
                    depth = pkt.depth,
                    instance = pkt.instance,
                    previous = pkt.previous,
                    hq_owners = data.hq_objects,
                    cp_owners = pkt.flags,
                }, data, env.rt.util)
                env.log(hg.log_store(pkt.region, pkt.depth, pkt.count, ticket))
            end
        end
    end
    return hg_book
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
    local hg_book = resume_held_ground(env, link, saved, prior, ticket, phase)
    local out = { version = 3, ticket = ticket, book = session.save() }
    if hg_book ~= nil then
        out.held_ground = hg_book
    end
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
        assert(not get(link, 'df.in'), 'stale ticket')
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
    local text = assert(get(link, key(region, depth)), 'missing campaign line')
    local header = assert(text:match('^[^\n]+'), 'no field header')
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
