-- Private hold, recovery and reverse-route controls. A return uses the terminal
-- inventory, never a second projection from the opening subset.
---@param rule table
---@param helpers table
---@param crossing table
---@return fun(state:V2CarryState, cfg:V2CarryData, util:V2Util):boolean
return function(rule, helpers, crossing)
    local census, sequence = rule.census, rule.sequence
    local dead, same_site, command_site = helpers.dead, helpers.same_site, helpers.command_site
    local check, read_edges, near, compare = helpers.check, helpers.read_edges, helpers.near, helpers.compare
    local configured, returned_field = helpers.configured, helpers.returned_field
    local paired, ground = crossing.paired, crossing.ground

    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryData
    function rule.second(cfg, util)
        assert(configured(cfg, util) and cfg.depth == 1 and cfg.recovery, 'wrong approach')
        local data = util.copy(cfg)
        data.instance, data.depth, data.previous, data.age = cfg.route.finish, 2, 1, cfg.route.june
        data.homeX, data.homeY = cfg.nextX, cfg.nextY
        data.awayX, data.awayY = cfg.northX, cfg.northY
        assert(configured(data, util), 'wrong receiving ground')
        return data
    end

    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryData
    function rule.third(cfg, util)
        assert(configured(cfg, util) and cfg.depth == 2 and cfg.ornes, 'not Bezonvaux')
        local data = util.copy(cfg)
        data.instance, data.depth, data.previous, data.age = cfg.route.next, 3, 2, cfg.route.july
        data.homeX, data.nextX = cfg.northX, cfg.northX
        data.homeY, data.nextY = cfg.northY - cfg.shift, cfg.northY - cfg.shift
        data.awayX, data.northX = cfg.route.east, cfg.route.east
        assert(configured(data, util), 'not Ornes')
        return data
    end

    -- Match the player's dig by the change in the complete French roster, not
    -- by picking a convenient trench from an already fortified field. Enemy
    -- deployment is independent. No reference or ID is used across battles.
    local function friendly(report, cfg, util)
        assert(cfg.held or cfg.depth == 2, 'not a hold')
        local roster = {}
        for _, work in ipairs(census(report, cfg, util)) do
            if work.side == 'F1' then
                roster[work.id] = work
            end
        end
        return roster
    end

    local function basic(work, hp, cfg, staffed)
        -- The southern third ends where the shared strip of a reverse push would start.
        assert(
            work.tag == 'B03' and work.rawY < cfg.height - cfg.shift and math.abs(work.angle - 90) < 0.5,
            'wrong dig'
        )
        assert((staffed or not work.occupied) and work.hp == hp and work.maximum == 800, 'unsafe dig')
        assert(work.flags == (hp == 800 and '001' or '011'), 'wrong dig state')
        return work
    end

    ---@param deployment V2CarryReport
    ---@param opening V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryWork
    function rule.dug(deployment, opening, cfg, util)
        local before = friendly(deployment, cfg, util)
        local now = friendly(opening, cfg, util)
        assert(next(before), 'no friendly baseline')
        local manned = false
        for id, work in pairs(before) do
            local current = now[id]
            assert(same_site(work, current), 'changed home works')
            if current.line ~= work.line then
                -- The one infantry purchase belongs in an existing empty work,
                -- or in the HQ (which is not a firing trench).
                assert(
                    (not manned or cfg.ornes and cfg.depth == 2) and not work.occupied and current.occupied,
                    'multiple garrisons'
                )
                assert(work.flags == current.flags and work.hp == current.hp, 'changed starting condition')
                manned = true
            end
            now[id] = nil
        end
        local key, added = next(now)
        assert(key and added and not next(now, key), 'expected one dig')
        if cfg.depth == 2 then
            assert(manned and added.connections == '', 'need defender and detached dig')
        end
        return basic(added, 800, cfg)
    end

    -- The only permitted change on our side in the short no-contact control
    -- is damage to the single new work. Derive its ID again on campaign load.
    ---@param opening V2CarryReport
    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryWork
    function rule.held(opening, report, cfg, util)
        local before = friendly(opening, cfg, util)
        local final = friendly(report, cfg, util)
        local target
        for id, work in pairs(before) do
            local current = final[id]
            assert(same_site(work, current), 'lost home work')
            if current.line ~= work.line then
                assert(not target, 'multiple changes')
                basic(work, 800, cfg)
                target = basic(current, cfg.controlHP, cfg)
            end
            final[id] = nil
        end
        assert(target and not next(final), 'unknown hold')
        return target
    end

    -- Native recreation can allocate a different handle. The saved centre,
    -- variant, direction and side must still identify exactly the same work.
    ---@param row string
    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryWork
    function rule.revisit(row, report, cfg, util)
        local target = check(row, cfg, util)
        assert(target and target.side == 'F1', 'missing home site')
        basic(target, cfg.controlHP, cfg)
        local found
        for _, work in pairs(friendly(report, cfg, util)) do
            if same_site(target, work) then
                assert(not found, 'ambiguous recreation')
                found = basic(work, work.hp == 800 and 800 or cfg.controlHP, cfg)
            end
        end
        assert(found, 'missing dig')
        return found
    end

    -- A paid reversal after the whole captured line has settled. Bind by the
    -- measured works (not IDs from another battle). The only allowed edit to
    -- either neighbour is its reference to the replacement and the new end.
    ---@param rows table<integer,string>
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryWork[], fun(phase:string, readings:table<integer,string>, replacement:integer)
    function rule.detachment(rows, cfg, util)
        assert(
            configured(cfg, util) and cfg.turning and cfg.ornes and cfg.depth <= 2 and not cfg.verdun,
            'wrong front'
        )
        local line, labels, original, occupied = {}, {}, {}, {}
        local chain = cfg.chain
        for key, row in pairs(rows) do
            local work = assert(check(row, cfg, util), 'invalid settled work')
            assert(not occupied[work.id], 'duplicate work')
            occupied[work.id] = true
            original[key] = work
            local matched = false
            for i, x in ipairs(chain.x) do
                -- Identify a site, not a movement. Muster already checked arrival
                -- against the previous measurement, not these rounded grid points.
                if near(work, x, chain.y, 0.1) then
                    assert(not matched and not line[i], 'duplicate site')
                    line[i], labels[i], matched = util.copy(work), key, true
                end
            end
        end
        local function expected(north, staffed, centre, u, v)
            local w, e = original[labels[1]], original[labels[3]]
            local a, b = north and 0 or 1, north and 1 or 0
            local function flank(work)
                return rule.row(work.id, 'B', 'F1', '001', false, work.x, work.rawY, chain.south, 800, 800)
            end
            local tag = north and 'B03' or 'B'
            local angle = north and chain.north or chain.south
            local x = rule.row(centre, tag, 'F1', '011', staffed, u, v, angle, 401.5, 800)
            local west, east = a .. ':' .. w.id .. ':0', b .. ':' .. e.id .. ':1'
            return {
                [labels[1]] = flank(w) .. '#0:' .. centre .. ':' .. a,
                [labels[2]] = x .. '#' .. (north and west .. ',' .. east or east .. ',' .. west),
                [labels[3]] = flank(e) .. '#1:' .. centre .. ':' .. b,
            }
        end
        assert(line[1] and line[2] and line[3], 'no captured line')
        local initial = original[labels[2]]
        for key, row in pairs(expected(false, false, initial.id, initial.x, initial.rawY)) do
            assert(rows[key] == row, 'not the captured wound')
        end
        local function lineup(readings, target, staffed)
            for key, before in pairs(original) do
                if before.side == 'F1' then
                    local row = target[key] or before.line
                    local actual = readings[key]
                    if actual and before.tag == 'H' and staffed then
                        -- The headquarters can acquire its own stock garrison.
                        actual = actual:gsub('^(%d+|H|F1|%d%d%d|)1|', '%10|')
                    end
                    assert(actual == row, 'line changed')
                end
            end
            for key, row in pairs(readings) do
                local old = assert(original[key], 'extra work')
                if old.side == 'F2' then
                    local live = assert(check(row, cfg, util), 'invalid defender')
                    assert(live.id == old.id and live.side == 'F2', 'changed defender')
                end
            end
        end
        local nextPhase =
            { offer = 'order', order = 'paid', paid = 'settled', settled = 'begin', begin = 'battle' }
        local pending, turned = 'offer', nil
        return line,
            function(phase, readings, replacement)
                local wanted = pending
                pending = ''
                assert(nextPhase[wanted] or wanted == 'battle', 'spent order')
                assert(wanted == phase, 'out of turn')
                local changed = phase ~= 'offer' and phase ~= 'order'
                local x = assert(check(readings[labels[2]], cfg, util), 'missing centre')
                assert(x.id == replacement, 'wrong replacement')
                if phase == 'paid' then
                    assert(not occupied[x.id] and near(x, initial.x, initial.rawY, 0.04), 'bad turn')
                    turned = x
                end
                local centre = turned or original[labels[2]]
                local staffed = phase == 'begin' or phase == 'battle'
                local target = expected(changed, staffed, centre.id, centre.x, centre.rawY)
                if phase == 'paid' then
                    -- Direct measurements only for W/X/E; all other contacts
                    -- are due now. Require both rebuilt joints at settlement.
                    for key, row in pairs(target) do
                        target[key] = row:gsub('#.*$', '#')
                    end
                end
                lineup(readings, target, staffed)
                pending = nextPhase[phase] or ''
            end
    end

    -- This control can account for exactly one inherited scar and one new
    -- isolated firing trench. Recheck both when reloading, not just at Begin.
    local function witnesses(works, cfg)
        local scar, dug
        for _, site in ipairs(works) do
            local work = site.original
            -- No French work in this pilot may extend into the recaptured strip.
            assert(
                work.side == 'F2' or work.rawY < cfg.shift - cfg.height,
                'work ' .. work.id .. ': disputed owner'
            )
            if work.hp ~= work.maximum then
                assert(
                    not scar and work.tag == 'B' and work.side == 'F1' and work.rawY < cfg.height - cfg.shift,
                    'work ' .. work.id .. ': wrong wound'
                )
                assert(
                    work.hp == 401.5 and work.maximum == 800 and work.flags == '011' and #work.peers > 0,
                    'work ' .. work.id .. ': lost scar'
                )
                scar = work.id
            elseif
                work.tag == 'B03'
                and work.side == 'F1'
                and #work.peers == 0
                and math.abs(work.angle - 90) < 0.5
            then
                assert(not dug, 'work ' .. work.id .. ': extra dig')
                dug = basic(work, 800, cfg).id
            end
        end
        assert(scar and dug, 'missing witnesses')
    end

    -- Derive German trenches and all their contacts from the complete closing
    -- graph, not from an obsolete opening. The surrender changes the away HQ's
    -- allegiance only until the return. A log is NOT proof of an order.
    local function terminal(work, final, cfg, util)
        if final.tag ~= 'H' then
            assert(
                final.side == 'F2' and final.tag:match('^[ABC]'),
                'work ' .. final.id .. ': unsupported work'
            )
            return final
        end
        assert(work and work.tag == 'H' and final.side == 'F1', 'work ' .. final.id .. ': new command')
        local restored = assert(check((final.line:gsub('|F1|', '|F2|')), cfg, util))
        read_edges(restored, {}, util)
        compare({ original = work, y = work.rawY }, restored, work, false, cfg, 'battle')
        return restored
    end

    local function closing_order(old, final, cfg, util, note)
        local work = terminal(old, final, cfg, util)
        if note and (not old or not same_site(old, work) or work.hp ~= old.hp or work.flags ~= old.flags) then
            note(old and old.line or '-', final.line)
        end
        return work
    end

    local function saved_line(opening, report, cfg, util, note)
        local before, works = {}, {}
        for _, work in ipairs(census(opening, cfg, util)) do
            assert(not dead(work), 'work ' .. work.id .. ': ruined work')
            if work.tag == 'H' then
                assert(command_site(work, cfg) == work.side, 'work ' .. work.id .. ': wrong command')
            else
                assert(work.tag:match('^[ABC]'), 'work ' .. work.id .. ': unsupported work')
            end
            before[work.id] = work
        end
        for _, final in ipairs(census(report, cfg, util)) do
            local work = before[final.id]
            before[final.id] = nil
            assert(not dead(final), 'work ' .. final.id .. ': lost work')
            if work and work.side == 'F1' then
                assert(
                    same_site(work, final)
                        and final.side == 'F1'
                        and work.hp == final.hp
                        and work.flags == final.flags,
                    'work ' .. final.id .. ': changed home line'
                )
            else
                work = closing_order(work, final, cfg, util, note)
            end
            works[#works + 1] = { original = work, final = final, y = work.rawY, destroyed = false }
        end
        for _, lost in pairs(before) do
            assert(lost.side == 'F2' and lost.tag ~= 'H', 'work ' .. lost.id .. ': missing home work')
            if note then
                note(lost.line, '-')
            end
        end
        witnesses(works, cfg)
        local ground_plan = ground(works, cfg)
        return ground_plan, sequence(ground_plan)
    end

    ---@param opening V2CarryReport
    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@param note? fun(before:string, after:string)
    ---@return V2SharedGround, V2CarryCrossing[]
    function rule.recover(opening, report, cfg, util, note)
        assert(configured(cfg, util) and cfg.depth == 2, 'not a return')
        return saved_line(opening, report, cfg, util, note)
    end

    -- On this particular advance only the German command reaches the next
    -- battlefield. Never quietly drop a work or a connection at the seam.
    ---@param june V2CarryState
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2SharedGround, V2CarryCrossing[]
    function rule.advance(june, cfg, util)
        local third = rule.third(cfg, util)
        local field = rule.recover(june.opening, june.report, cfg, util)
        local anchor
        for _, site in ipairs(field.works) do
            if site.y >= cfg.shift - cfg.height then
                assert(
                    site.original.id == field.hostile and #site.original.peers == 0,
                    'unexpected reserve line'
                )
                anchor =
                    { original = site.original, final = site.final, y = site.y - cfg.shift, destroyed = false }
            end
        end
        assert(anchor, 'missing reserve command')
        return ground({ anchor }, third), {}
    end

    -- Deployment and Begin: two isolated purchases, ordered west to east. The
    -- new wound goes on the eastern one, never on an old label or an occupant.
    ---@param opening V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryWork, V2CarryWork
    function rule.purchases(opening, cfg, util)
        assert(configured(cfg, util) and cfg.depth == 3, 'not on the shared ground')
        local digs = {}
        for _, work in ipairs(census(opening, cfg, util)) do
            if work.tag == 'H' then
                assert(command_site(work, cfg) == work.side, 'wrong starting HQ')
                if work.side == 'F1' then
                    assert(work.occupied and work.connections == '', 'unguarded command')
                end
            elseif work.side == 'F1' or work.rawY <= cfg.height - cfg.shift then
                assert(work.side == 'F1' and work.connections == '', 'wrong shared work')
                assert(
                    work.rawY >= -13500 and work.rawY <= -8000 and math.abs(work.x) < cfg.clearX - 1000,
                    'edge dig'
                )
                digs[#digs + 1] = basic(work, 800, cfg)
            end
        end
        assert(#digs == 2, 'expected two digs')
        table.sort(digs, function(a, b)
            return a.x < b.x
        end)
        assert(digs[2].x - digs[1].x > 2000, 'ambiguous digs')
        return digs[1], digs[2]
    end

    -- Keep the entire July record, but only the home command and surviving
    -- purchases are on the shared ground. A lost dig never reappears.
    ---@param opening V2CarryReport
    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryWork[]
    function rule.defence(opening, report, cfg, util)
        local west, east = rule.purchases(opening, cfg, util)
        local command, prior, survivors = {}, { [west.id] = west, [east.id] = east }, {}
        for _, work in ipairs(census(opening, cfg, util)) do
            if work.tag == 'H' then
                command[work.id] = work
            end
        end
        for _, work in ipairs(census(report, cfg, util)) do
            local old = prior[work.id]
            if work.tag == 'H' then
                local before = command[work.id]
                assert(
                    before and same_site(before, work) and before.side == work.side and not dead(work),
                    'changed command'
                )
            elseif old then
                assert(same_site(old, work), 'replaced purchase')
                if not dead(work) then
                    assert(work.id ~= east.id or work.hp <= 317.5, 'missing second wound')
                    survivors[#survivors + 1] = work
                end
            else
                assert(work.rawY > cfg.height - cfg.shift, 'extra shared work')
            end
        end
        return survivors
    end

    -- Neither July object numbers nor June handles have authority in September.
    -- Allocate new labels only for detached July purchases; leave the rest of
    -- the June graph unchanged. The north command is already in that graph.
    ---@param june V2CarryState
    ---@param july V2CarryState
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2SharedGround, V2CarryCrossing[]
    function rule.retreat(june, july, cfg, util)
        rule.advance(june, cfg, util)
        local survivors = rule.defence(july.opening, july.report, rule.third(cfg, util), util)
        local field = rule.recover(june.opening, june.report, cfg, util)
        local used, label = {}, 0
        for _, site in ipairs(field.works) do
            used[site.original.id] = true
        end
        for _, work in ipairs(survivors) do
            repeat
                label = label + 1
            until not used[label]
            local y = work.rawY + cfg.shift
            assert(y - cfg.shift == work.rawY, 'lossy return')
            local row = rule.row(
                label,
                work.tag,
                'F2',
                work.flags,
                false,
                work.x,
                y,
                work.angle,
                work.hp,
                work.maximum
            ) .. '#'
            local restored = assert(check(row, cfg, util), 'invalid survivor')
            field.works[#field.works + 1] = { original = restored, final = restored, y = y, destroyed = false }
        end
        assert(#field.works <= cfg.limit, 'too many survivors')
        return field, sequence(field)
    end

    -- Two isolated, paid Basics, wholly inside both fields. An unexpected
    -- shared work (even a third Basic) invalidates this small crossing.
    local function site_number(work, cfg)
        for i, pose in ipairs(cfg.purchases) do
            if
                math.abs(work.x - pose.x) <= 0.04
                and math.abs(work.rawY - pose.y) <= 0.04
                and work.angle == pose.angle
            then
                return i
            end
        end
        error('unknown shared work')
    end

    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@param wounded boolean
    ---@param staffed? boolean
    ---@return V2CarryWork[]
    function rule.southern(report, cfg, util, wounded, staffed)
        assert(cfg.verdun, 'not Verdun')
        local digs = {}
        for _, work in ipairs(census(report, cfg, util)) do
            if work.tag == 'H' then
                assert(command_site(work, cfg) == work.side, 'wrong command')
            elseif work.rawY <= cfg.height - cfg.shift then
                local index = site_number(work, cfg)
                assert(not digs[index] and work.side == 'F1' and work.connections == '', 'changed French work')
                digs[index] = basic(work, wounded and index == 2 and cfg.controlHP or 800, cfg, staffed)
            end
        end
        assert(digs[1] and digs[2], 'incomplete southern line')
        return digs
    end

    ---@param opening V2CarryReport
    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@param live? boolean
    ---@return V2SharedGround, V2CarryCrossing[]
    function rule.southward(opening, report, cfg, util, live)
        rule.southern(opening, cfg, util, true, true)
        local works = paired(opening, report, cfg, util, function(work)
            return work.rawY <= cfg.height - cfg.shift
        end)
        local field = ground(works, cfg)
        assert(#works == 3 and #field.inside == 0 and #field.outside == 0, 'unexpected southern network')
        for _, site in ipairs(works) do
            local old, final = site.original, site.final
            if old.tag == 'H' then
                assert(final.side == (live and 'F1' or 'F2') and not site.destroyed, 'wrong command owner')
                assert(final.hp == old.maximum and old.hp == old.maximum, 'damaged command')
            else
                assert(not live or final.side == 'F1', 'wrong live owner')
                assert(final.hp > 0 and final.hp <= old.hp, 'healed or lost dig')
                basic(final, final.hp, cfg, true)
            end
        end
        return field, sequence(field)
    end

    -- Same battle only: the kept and paid Basics must survive in place.
    -- Compare their numbered ends at closure; do not ban normal loss of HP.
    local function retained_dig(digs, work, cfg)
        local n = work.x > 0 and 2 or 1
        local site = cfg.purchases[n]
        assert(not digs[n] and not dead(work) and #work.peers == 0, 'lost free ends')
        assert(near(work, site.x, site.y + cfg.shift, 0.1), 'wrong dig')
        assert(
            work.tag == (n == 1 and 'B03' or 'B')
                and work.angle == (n == 1 and cfg.chain.north or cfg.chain.south),
            'wrong facing'
        )
        digs[n] = work
    end

    local function held_digs(works, cfg)
        local digs = {}
        for _, work in ipairs(works) do
            if work.tag == 'H' then
                assert(command_site(work, cfg) == work.side, 'lost command')
            elseif work.side == 'F2' then
                retained_dig(digs, work, cfg)
            end
        end
        assert(digs[1] and digs[2], 'missing dig')
        return digs
    end

    -- Allow new AI orders after the native comparison but not even a same-pose
    -- substitution on the player's side between the two reads of this deployment.
    ---@param first V2CarryReport
    ---@param last V2CarryReport
    ---@param field V2CarryData
    ---@param util V2Util
    function rule.settled_hold(first, last, field, util)
        local digs = held_digs(rule.fieldworks(first, field, util), field)
        local settled = held_digs(rule.fieldworks(last, field, util), field)
        for n, work in ipairs(digs) do
            assert(work.line == settled[n].line and not work.occupied, 'changed native dig')
        end
    end

    local function occupied_hold(state, cfg, util)
        local first = held_digs(census(state.opening, cfg, util), cfg)
        local last = held_digs(census(state.report, cfg, util), cfg)
        assert(first[2].occupied and not first[1].occupied, 'wrong garrison')
        for n, work in ipairs(first) do
            assert(work.id == last[n].id and same_site(work, last[n]), 'changed dig')
        end
    end

    -- Only the private adapter accepts a scripted pair in the Carry slot.
    return function(state, cfg, util)
        if returned_field(cfg) then
            return (pcall(occupied_hold, state, cfg, util))
        end
        if cfg.verdun then
            return (pcall(rule.southward, state.opening, state.report, cfg, util))
        end
        if cfg.depth == 3 then
            return (pcall(rule.defence, state.opening, state.report, cfg, util))
        end
        if cfg.depth == 2 then
            return (pcall(saved_line, state.opening, state.report, cfg, util))
        end
        local verify = cfg.roster and rule.strip or cfg.held and rule.held or rule.witness
        return (pcall(verify, state.opening, state.report, cfg, util))
    end
end
