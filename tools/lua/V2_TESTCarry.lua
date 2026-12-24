-- C2: a single pre-pruning census. Never keep a reference beyond the visitor call.
local function census(link, read, runtime, cfg, links, baseline)
    local rule = runtime.modules[1].rule
    local rows, controls = {}, {}
    local counted = {}
    local function anchor(id, name, x, y, label, side)
        if baseline and not counted[id] then
            local row = string.format('%d %s %.17g %.17g -', id, name, x, y)
            if baseline[id] ~= row and not name:match('^TRENCH_CONNECTOR_') then
                if cfg.verdun then
                    assert(
                        side == 'F1'
                            and y < 0
                            and (
                                cfg.occupation and cfg.previous == 1
                                or y > cfg.height - cfg.shift
                                or name:find('WIRE', 1, true)
                            ),
                        'unknown defence'
                    )
                    assert(link.Log('INFO', 'M4 southern F1 ' .. row) == true, 'lost southern order')
                else
                    assert(cfg.ornes and y > 0 and side == 'F2', 'unknown work')
                    assert(link.Log('INFO', 'M3 northern F2 ' .. row) == true, 'lost external work')
                end
            end
        end
        if label then
            assert(not controls[label], 'duplicate command')
            controls[label] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        end
    end
    local function record(id, tag, x, y, angle, side, flags)
        counted[id] = true
        assert(#rows < cfg.limit, 'too many works')
        local hp, maximum = link.Get_Object_Health(id)
        local occupied = link.Get_Trench_Occupied(id)
        local row = rule.row(id, tag, side, flags, occupied, x, y, angle, hp, maximum)
        if cfg.roster then
            row = row .. links('roster', runtime, { { id = id, row = row, tag = tag } })
        end
        rows[#rows + 1] = row
    end
    -- Compare both rounded centres with P110, not flag ownership after the battle.
    local result = read(
        -20000,
        20000,
        true,
        anchor,
        cfg.roster
                and { record = record, external = (cfg.ornes or cfg.verdun) and baseline, verdun = cfg.verdun }
            or record
    )
    if cfg.occupation and cfg.previous == 1 and result == '?hq' then
        return nil
    end
    assert(
        result:sub(1, 1) ~= '?'
            and controls.P == cfg.homeX .. ',' .. cfg.homeY
            and controls.G == cfg.awayX .. ',' .. cfg.awayY,
        'bad anchors'
    )
    return rows
end

local function capture(link, read, runtime, cfg, ticket, links, baseline)
    local rule = runtime.modules[1].rule
    local rows = assert(census(link, read, runtime, cfg, links, baseline), 'short capture')
    local report = {
        instance = cfg.instance,
        region = cfg.region,
        depth = cfg.depth,
        age = cfg.age,
        previous = cfg.previous,
        count = #rows,
        rows = rows,
    }
    if cfg.roster then
        -- The pre-validation trace distinguishes an unattached work from a
        -- peer omitted by the Building iterator. Never accept it as a receipt.
        for i, row in ipairs(rows) do
            assert(#row < 128 and link.Log('INFO', 'Links raw ' .. i .. ' ' .. row) == true, 'missing input')
        end
    end
    return report, rule.encode(report, ticket, cfg, runtime.util)
end

local function network(link, first, report, runtime, cfg)
    local rule = runtime.modules[1].rule
    local strip = rule.strip(first.report, report, cfg, runtime.util)
    assert(#strip > 0, 'empty strip')
    if first.swept then
        assert(first.swept() and first.paint, 'no earned sector')
        local claims = rule.pack_claims(first.report, report, first.paint, first.ticket, cfg, runtime.util)
        require('MapScripts.V2_TESTPaint')(claims)
    elseif first.paint then
        local ok, rear = pcall(rule.rear, first.report, report, first.paint, cfg, runtime.util)
        local result = ok and #rear.works .. ' ' .. #rear.inside or 'blocked'
        assert(link.Log('INFO', 'C2 rear ' .. result) == true, 'lost candidate')
    end
    assert(link.Log('INFO', 'C2 network ' .. #strip) == true, 'missing roster')
end

-- A complete census can contain a real work this pilot cannot restore.
-- Only a named rule rejection with a matching row may take the star-only
-- path. An incomplete read, bad sweep or failed log still aborts.
local function terminal(link, runtime, cfg, ticket, first, report)
    assert(first.swept(), 'not a surrender')
    local function change(old, new)
        assert(link.Log('INFO', 'M3 changed June ' .. old .. ' ' .. new) == true, 'lost change')
    end
    local rule = runtime.modules[1].rule
    local ok, fault = pcall(rule.recover, first.report, report, cfg, runtime.util, change)
    if ok then
        return true
    end
    local reason = type(fault) == 'string' and fault:match('(work %d+: [%a ]+)$')
    assert(reason and #reason < 100, 'unknown rejection')
    local id = reason:match('^work (%d+):') .. '|'
    local function find(rows)
        for _, row in ipairs(rows) do
            if row:sub(1, #id) == id then
                return row
            end
        end
    end
    local row = assert(find(report.rows) or find(first.report.rows), 'unknown work')
    assert(link.Log('INFO', 'M3 rejected ' .. reason) == true, 'lost reason')
    assert(link.Log('INFO', 'M3 offender ' .. row) == true, 'lost row')
    local notice = 'rejected ' .. ticket
    assert(link.KV_Set('c2.out', notice) == true and link.KV_Get('c2.out') == notice, 'lost rejection')
    return false
end

local function publish(link, text, report)
    assert(link.KV_Set('c2.out', text) == true and link.KV_Get('c2.out') == text, 'handoff failed')
    assert(link.Log('INFO', 'C2 field ' .. text:match('^[^\n]+')) == true, 'missing header')
    for i, row in ipairs(report.rows) do
        assert(link.Log('INFO', 'C2 work ' .. i .. ' ' .. row) == true, 'missing work')
    end
end

local function finish_links(runtime, cfg, first, report)
    if cfg.connected then
        local line = runtime.modules[1].rule.line(first.report, report, cfg, runtime.util)
        local key, outside = first.links('closing', runtime, line)
        assert(key == first.joints and first.outside == outside, 'changed network')
        first.text = key .. '\n' .. first.text
        assert(#first.text <= 16384, 'opening overflow')
    end
end

local function collect(link, read, runtime, cfg, ticket, first)
    local report, text =
        capture(link, read, runtime, cfg, ticket, first and first.links, first and first.baseline)
    if first then
        local rule = runtime.modules[1].rule
        local target
        if cfg.verdun then
            assert(first.swept(), 'unearned crossing')
            rule.southward(first.report, report, cfg, runtime.util)
        elseif cfg.depth == 3 then
            local survivors = rule.defence(first.report, report, cfg, runtime.util)
            assert(link.Log('INFO', 'M3 survivors ' .. #survivors) == true, 'missing survivors')
        elseif cfg.depth == 2 then
            if not terminal(link, runtime, cfg, ticket, first, report) then
                return
            end
        elseif cfg.roster then
            network(link, first, report, runtime, cfg)
        elseif cfg.held then
            target = rule.held(first.report, report, cfg, runtime.util)
            assert(target.id == first.dig, 'changed dig')
        else
            assert(first.swept(), 'no surrender')
            target = rule.witness(first.report, report, cfg, runtime.util)
        end
        finish_links(runtime, cfg, first, report)
        if target then
            local name = cfg.held and 'C6 held ' or 'C3 captured '
            assert(link.Log('INFO', name .. target.line) == true, 'missing work')
        end
        assert(
            link.KV_Set('c3.start', first.text) == true and link.KV_Get('c3.start') == first.text,
            'lost opening'
        )
    end
    publish(link, text, report)
end

-- An unavailable paint read fails the territory control, not the network
-- capture. Reuse the checked rows, without another engine enumeration.
local function territory(link, report, runtime, cfg)
    local works = runtime.modules[1].rule.census(report, cfg, runtime.util)
    return require('MapScripts.V2_TESTClaims')(works, function(message)
        assert(link.Log('INFO', 'C2 ' .. message) == true, 'lost region')
    end)
end

-- The projected wound can move to either neighbour at Begin. Never choose
-- a new subject once the clock has started, or accept an occupied proxy.
local function live_control(link, first, report, runtime, cfg)
    local rule = runtime.modules[1].rule
    local strip = rule.strip(first.report, report, cfg, runtime.util)
    local marked = rule.original(first.report, cfg, runtime.util)
    for _, site in ipairs(strip) do
        local work = site.final
        if work.id == marked.id then
            assert(work.side == 'F2' and not work.occupied, 'lost X control')
            assert(work.hp == cfg.controlHP and work.maximum == 800, 'changed X wound')
            assert(link.Log('INFO', 'C2 witness ' .. work.line) == true, 'lost witness')
            return
        end
    end
    error('missing live control')
end

local function live_gate(link, read, first, runtime, cfg, ticket, links, closed)
    if cfg.roster then
        local ok, paint = pcall(territory, link, first.report, runtime, cfg)
        if ok then
            first.paint = paint
        else
            pcall(link.Log, 'INFO', 'C2 claims failed')
        end
        if cfg.ornes then
            return function()
                assert(not closed() and first.paint, 'not armed')
                local report, text = capture(link, read, runtime, cfg, ticket, links)
                live_control(link, first, report, runtime, cfg)
                assert(not closed(), 'no live strip')
                assert(link.Log('INFO', 'C2 live ' .. text:match('^[^\n]+')) == true, 'missing census')
            end
        end
    end
end

local function arm(link, read, sides, swept, wound, links, deployment)
    local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    assert((cfg.connected or cfg.roster) == (links ~= nil), 'wrong link reader')
    -- Finish already checked fresh campaign, human attack, exact field, region, age and count.
    assert(sides() ~= nil and Get_Instance_Name():upper() == cfg.instance, 'wrong front')
    local ticket = link.KV_Get('c2.in')
    assert(type(ticket) == 'string' and ticket:match('^R32_[1-9]%d*$') and #ticket <= 32, 'no pending battle')
    assert(link.KV_Del('c2.in') == true, 'pending battle already consumed')
    local first
    assert(cfg.held == (deployment ~= nil), 'wrong visit')
    if swept or deployment or cfg.roster then
        local report, text = capture(link, read, runtime, cfg, ticket, links)
        first = { report = report, text = text, swept = swept, links = links, ticket = ticket }
        if cfg.connected then
            local line = runtime.modules[1].rule.line(report, nil, cfg, runtime.util)
            first.joints, first.outside = links('begin', runtime, line)
        end
        assert(link.Log('INFO', 'C3 begin ' .. text:match('^[^\n]+')) == true, 'missing opener')
        for i, row in ipairs(report.rows) do
            assert(link.Log('INFO', 'C3 original ' .. i .. ' ' .. row) == true, 'missing original')
        end
    end
    local spent, ready = false, false
    local function observe()
        if spent or not ready then
            return
        end
        spent = true
        if not pcall(collect, link, read, runtime, cfg, ticket, first) then
            pcall(link.KV_Del, 'c2.out')
            pcall(link.Log, 'INFO', 'C2 field failed')
        end
    end
    assert(link.On_Before_Cache_Tactical(observe) == true, 'no settlement')
    assert(link.Log('INFO', 'C2 armed ' .. ticket) == true, 'missing ticket receipt')
    if wound then
        local rule = runtime.modules[1].rule
        local site
        if deployment then
            site = rule.dug(deployment, first.report, cfg, runtime.util)
            first.dig = site.id
            assert(link.Log('INFO', 'C6 dug ' .. site.line) == true, 'missing dig')
        else
            site = rule.original(first.report, cfg, runtime.util)
            if cfg.roster then
                assert(link.Log('INFO', 'C3 control ' .. site.line) == true, 'missing control')
            end
        end
        wound('begin', site.id, cfg.controlHP)
    end
    ready = true
    return live_gate(link, read, first, runtime, cfg, ticket, links, function()
        return spent
    end)
end

local function lookup(link, key)
    local value, err = link.KV_Get(key)
    assert(not err, 'mailbox read failed')
    return value
end

local function baseline(link, read, runtime, cfg, empty)
    local ticket = lookup(link, 'c2.in')
    if empty then
        assert(empty == 'scan' and not ticket and link.KV_Del('held.empty') == true, 'invalid control')
    else
        assert(ticket, 'no first attack')
    end
    local report = capture(link, read, runtime, cfg, 'deployment')
    local name = empty and 'C6 other ' or 'C6 baseline '
    for i, line in ipairs(report.rows) do
        assert(link.Log('INFO', name .. i .. ' ' .. line) == true, 'missing dig control')
    end
    if empty then
        assert(link.Log('INFO', 'C6 read only ' .. report.count) == true, 'missing count')
        return nil
    end
    return report
end

-- First deployment on the original terrain only. No offer, placement,
-- recreation suppression or depth request. Never reuse an ID from a save.
local function home(read, wound, control)
    return function(sides)
        local link = V2Engine
        if type(link) ~= 'table' then
            return
        end
        local deployment, saved, restored
        local function inspect(phase)
            local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
            assert(cfg.held and Get_Instance_Name():upper() == cfg.instance, 'wrong setup')
            local rule = runtime.modules[1].rule
            if phase == 'restore' then
                local empty = lookup(link, 'held.empty')
                saved = lookup(link, 'held.dig')
                if not saved then
                    assert(sides(0), 'not the first attack')
                    deployment = baseline(link, read, runtime, cfg, empty)
                    return false
                end
                assert(not empty, 'ambiguous dig')
                assert(link.KV_Del('held.dig') == true, 'used dig')
            end
            assert(sides(1) and not lookup(link, 'c2.in'), 'not a revisit')
            local function visit(label)
                local report = capture(link, read, runtime, cfg, 'revisit')
                local site = rule.revisit(saved, report, cfg, runtime.util)
                assert(link.Log('INFO', 'C6 ' .. label .. ' ' .. site.line) == true, 'missing revisit')
                return site
            end
            if phase == 'restore' then
                local native = visit('native')
                if native.hp == 800 then
                    wound(phase, native.id, cfg.controlHP)
                end
                local after = visit('immediate')
                assert(after.id == native.id and after.hp == cfg.controlHP, 'lost wound')
                restored = after.line
                return true
            end
            assert(visit(phase).line == restored, 'changed wound')
            assert(link.Log('INFO', 'C6 held exact') == true, 'missing result')
        end
        local function check(phase)
            local ok, later = pcall(inspect, phase)
            if not ok then
                pcall(link.Log, 'INFO', 'C6 ' .. phase .. ' failed')
            end
            return ok and later
        end
        local function begin()
            if deployment and not pcall(arm, link, read, sides, nil, wound, nil, deployment) then
                pcall(link.Log, 'INFO', 'C6 dig failed')
            end
        end
        control.state(control.deploy(check, begin))
    end
end

-- The finish wrapper calls begin only after the stock Battle phase and
-- its fresh May identity checks. Missing dispatch is never an offer.
local function setup(victory, read, swept, wound, links)
    local fire
    local function guarded(run, ...)
        local ok, why = pcall(run, ...)
        if not ok then
            local reason = type(why) == 'string' and why:sub(-80):gsub('[^%w _.:-]', '?') or 'unknown'
            pcall(V2Engine.Log, 'INFO', 'C2 setup stopped ' .. reason)
        end
    end
    local function check(phase)
        if phase == 'begin' then
            return true
        end
        local run = fire
        fire = nil
        if run then
            guarded(run)
        end
    end
    local function begin(sides)
        local link = assert(V2Engine, 'missing bridge')
        assert(type(swept) == 'function', 'missing sweep')
        local accept, earned = victory(sides, swept)
        local live = assert(arm(link, read, sides, earned, wound, links), 'wrong setup')
        fire = function()
            live()
            accept()
            assert(link.Log('INFO', 'C2 accept tick=60 points=3/3') == true, 'lost dispatch')
        end
    end
    require('MapScripts.V2_TESTDeploy')(check, nil, 'setup')
    return function(_, _, sides)
        if type(V2Engine) == 'table' then
            guarded(begin, sides)
        end
    end
end

-- Preserve the same surrender offer as E62, even if the census cannot run.
return function(offer, read, swept, wound, links, control)
    if control == 'setup' then
        return setup(offer, read, swept, wound, links)
    end
    if control == 'recovery' then
        return capture, collect, census
    end
    if control then
        return home(read, wound, control)
    end
    return function(a, b, sides)
        if type(V2Engine) == 'table' then
            local ok, reason = pcall(arm, V2Engine, read, sides, swept, wound, links)
            if not ok then
                if type(reason) == 'string' and reason:match('no empty control$') then
                    pcall(V2Engine.Log, 'INFO', 'C3 control none')
                else
                    pcall(V2Engine.Log, 'INFO', 'C2 arm failed')
                end
            end
        end
        return offer(a, b, sides)
    end
end
