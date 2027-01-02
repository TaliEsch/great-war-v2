-- The strategic book is durable. RAM packets and standing requests are
-- disposable: publish a complete new selection after every load and return.
local standing = {}

local MAX_KV_BYTES = 16384
local GROUND_BUCKET_PREFIX = 'df.g'
-- Reserve headroom after df.g.b* for df.g, df.in, df.hg.b*, df.sc.b*, and tactical closing keys.
local GROUND_SPARE_SLOTS = 16
-- Explicit upper bound (320-slot KV bridge minus GROUND_SPARE_SLOTS) so non-contiguous gaps still clear.
local MAX_GROUND_BUCKETS = 304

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

local function join_packet(env, first, second)
    if env.carry and type(env.carry.join) == 'function' then
        return env.carry.join(first, second)
    end
    return first
end

local function clear_legacy_slot(env, link, name)
    if get(link, name) ~= nil then
        del(link, name)
    end
    local tail = chunk_key(env, name)
    if get(link, tail) ~= nil then
        del(link, tail)
    end
end

local function collect_ground_items(env, link, session, ticket)
    local items = {}
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local visit = session.visit(region, depth)
            local name = key(region, depth)
            clear_legacy_slot(env, link, name)
            if visit then
                local ok_enc, text = pcall(env.carry.encode, visit.report, ticket, visit.field, env.rt.util)
                if ok_enc then
                    local header = text:match('^[^\n]+')
                    items[#items + 1] = {
                        region = region,
                        depth = depth,
                        name = name,
                        visit = visit,
                        text = text,
                        hash = env.carry.checksum(header),
                    }
                else
                    env.log(
                        'DF publish skipped ' .. region .. ':' .. depth .. ' ' .. tostring(text):sub(1, 120)
                    )
                end
            end
        end
    end
    table.sort(items, function(a, b)
        if a.visit.serial ~= b.visit.serial then
            return a.visit.serial > b.visit.serial
        end
        if a.region ~= b.region then
            return a.region < b.region
        end
        return a.depth < b.depth
    end)
    return items
end

-- Pack encoded packets continuously across <= 16 KiB buckets (df.g.b1..bN)
-- without fragmentation waste while bounding the df.g index to 16 KiB.
local function pack_ground_stream(items, ticket)
    local chunks, parts, cur_len = {}, {}, 0
    local entries, total_bytes = {}, 0
    -- Reserve space for max 10-digit checksum + newline + ticket line.
    local index_bytes = #ticket + 16
    for i = 1, #items do
        local item = items[i]
        local len = #item.text
        local offset = total_bytes + 1
        local line = table.concat({ item.name, item.visit.serial, item.hash, offset, len }, ':')
        if index_bytes + #line + 1 > MAX_KV_BYTES then
            break
        end
        index_bytes = index_bytes + #line + 1
        local pos = 1
        while pos <= len do
            local take = math.min(MAX_KV_BYTES - cur_len, len - pos + 1)
            parts[#parts + 1] = item.text:sub(pos, pos + take - 1)
            cur_len = cur_len + take
            pos = pos + take
            if cur_len == MAX_KV_BYTES then
                chunks[#chunks + 1] = table.concat(parts)
                parts, cur_len = {}, 0
            end
        end
        total_bytes = total_bytes + len
        entries[#entries + 1] = {
            item = item,
            line = line,
            end_bucket = math.ceil(total_bytes / MAX_KV_BYTES),
        }
    end
    if cur_len > 0 then
        chunks[#chunks + 1] = table.concat(parts)
    end
    return chunks, entries
end

-- Keep the small ordering index separate. Pack all visited field packets into
-- contiguous <= 16 KiB df.g.b* buckets while preserving KV headroom so a full
-- store never breaks df.in or wipes recreate rules.
local function stage_packets(env, link, session, ticket)
    local items = collect_ground_items(env, link, session, ticket)
    local chunks, entries = pack_ground_stream(items, ticket)
    local written = env.rt.util.kv_publish_buckets(
        link,
        GROUND_BUCKET_PREFIX,
        chunks,
        MAX_GROUND_BUCKETS,
        GROUND_SPARE_SLOTS
    )
    local lines = { ticket }
    local published, kept = {}, 0
    for i = 1, #entries do
        local entry = entries[i]
        if entry.end_bucket <= written then
            lines[#lines + 1] = entry.line
            local item = entry.item
            published[item.region] = published[item.region] or {}
            published[item.region][item.depth] = item.visit
            kept = kept + 1
        end
    end
    if kept < #items then
        env.log(
            'DF publish omitted '
                .. tostring(#items - kept)
                .. ' field(s) preserving '
                .. tostring(GROUND_SPARE_SLOTS)
                .. ' spare KV slots'
        )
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

-- Never arm a visited depth that was omitted from KV (which would fall back
-- to a neighbour strip and overwrite the saved battlefield), nor any depth
-- whose newer adjacent depth was omitted from KV.
local function can_arm_depth(session, published, region, depth)
    local pub = published[region]
    local own = session.visit(region, depth)
    if own ~= nil and not (pub and pub[depth]) then
        return false
    end
    for _, adj in ipairs({ depth - 1, depth + 1 }) do
        local av = session.visit(region, adj)
        if av ~= nil and (own == nil or av.serial > own.serial) and not (pub and pub[adj]) then
            return false
        end
    end
    return true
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
                if
                    depth ~= last
                    and can_arm_depth(session, published, region, depth)
                    and possible(env, pub_session, region, depth)
                then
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

local HANDOFF_KEYS = {
    'df.in',
    'df.prior',
    'df.oldBegin',
    'df.oldEnd',
    'df.origin',
    'df.before',
    'df.after',
    'df.gaps',
    'df.oldBegin.2',
    'df.oldEnd.2',
    'df.before.2',
    'df.after.2',
    'df.field',
    'df.begin',
    'df.end',
    'df.skipped',
    'df.begin.2',
    'df.end.2',
}

local function consume_orphan_return(env, link)
    if type(link.Is_Tactical_Return) ~= 'function' then
        return
    end
    local pending, why = link.Is_Tactical_Return()
    if why ~= nil or pending ~= true then
        return
    end
    if type(link.Consume_Tactical_Return) == 'function' then
        pcall(link.Consume_Tactical_Return)
    end
    for _, name in ipairs(HANDOFF_KEYS) do
        if get(link, name) ~= nil then
            del(link, name)
        end
    end
    env.log('DF legacy return without ticket; starting fresh v3 book')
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
        if type(saved) == 'table' and (saved.version == 1 or saved.version == 2) then
            env.log('DF legacy v' .. tostring(saved.version) .. ' save migrated to fresh v3 book')
            saved = nil
        else
            assert(
                type(saved) == 'table' and saved.version == 3 and saved.book and saved.ticket,
                'unknown ground history'
            )
            book, prior = saved.book, saved.ticket
        end
    end
    if prior == nil and loading then
        consume_orphan_return(env, link)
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
        if env.rt and env.rt.util and type(env.rt.util.kv_clear_buckets) == 'function' then
            env.rt.util.kv_clear_buckets(link, GROUND_BUCKET_PREFIX, 1, MAX_GROUND_BUCKETS)
        end
        assert(not get(link, 'df.in') and not get(link, 'df.g'), 'stale ticket')
        error(why)
    end
end

local function parse_index_line(env, line)
    local name, serial, hash, off, len = line:match('^(df%.g%.%d+%.%d+):(%d+):(%d+):(%d+):(%d+)$')
    if name then
        local off_n, len_n = tonumber(off), tonumber(len)
        assert(
            env.rt.util.integer(tonumber(serial), 1, 2147483647)
                and env.rt.util.integer(off_n, 1, 2147483647)
                and env.rt.util.integer(len_n, 1, MAX_KV_BYTES * 2),
            'bad slot'
        )
        return name, { serial = tonumber(serial), hash = tonumber(hash), offset = off_n, length = len_n }
    end
    local lname, lserial, lhash = line:match('^(df%.g%.%d+%.%d+):(%d+):(%d+)$')
    assert(lname and env.rt.util.integer(tonumber(lserial), 1, 2147483647), 'bad slot')
    return lname, { serial = tonumber(lserial), hash = tonumber(lhash) }
end

local function order(env, link, ticket)
    local raw = assert(get(link, 'df.g'), 'missing ground index')
    local sum, index = raw:match('^(%d+)\n(.+)$')
    assert(index and tostring(env.carry.checksum(index)) == sum, 'changed index')
    assert(index:match('^[^\n]+') == ticket, 'other campaign')
    local items = {}
    for line in index:gmatch('\n([^\n]+)') do
        local name, slot = parse_index_line(env, line)
        assert(not items[name], 'bad slot')
        items[name] = slot
    end
    return items
end

local function read_bucket_slice(link, cache, offset, length)
    local first_b = math.floor((offset - 1) / MAX_KV_BYTES) + 1
    local last_b = math.floor((offset + length - 2) / MAX_KV_BYTES) + 1
    local parts = {}
    for b = first_b, last_b do
        local raw = cache[b]
        if raw == nil then
            raw = assert(get(link, GROUND_BUCKET_PREFIX .. '.b' .. tostring(b)), 'missing campaign line')
            cache[b] = raw
        end
        local b_start = (b - 1) * MAX_KV_BYTES + 1
        local s = math.max(1, offset - b_start + 1)
        local e = math.min(#raw, offset + length - 1 - b_start + 1)
        assert(e >= s and (b == last_b or #raw == MAX_KV_BYTES), 'missing campaign line')
        parts[#parts + 1] = raw:sub(s, e)
    end
    local text = table.concat(parts)
    assert(#text == length, 'missing campaign line')
    return text
end

local function visit(env, link, cache, ticket, region, depth, slot)
    local text
    if slot.offset then
        text = read_bucket_slice(link, cache, slot.offset, slot.length)
    else
        local name = key(region, depth)
        local first = assert(get(link, name), 'missing campaign line')
        text = join_packet(env, first, get(link, chunk_key(env, name)))
    end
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
    local session, cache = {}, {}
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
        return slot and visit(env, link, cache, ticket, id, depth, slot)
    end
    return assert(env.ground.plan(env, session, field))
end
return standing
