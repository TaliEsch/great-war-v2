-- First-field controls: a measured wound, the defending strip and the painted network.
-- The reverse crossing reuses the same label pairing and command checks.
---@param rule table
---@param helpers table
---@return table
return function(rule, helpers)
    local census, sequence = rule.census, rule.sequence
    local dead, same_site, command_site = helpers.dead, helpers.same_site, helpers.command_site
    local arrival, returning = helpers.arrival, helpers.returning
    local point_count, header = helpers.point_count, helpers.header

    -- Compare both endpoints of the same battle-local record. Neither a change of
    -- occupation nor replacement by a new Basic at identical coordinates counts.
    ---@class V2CarrySite
    ---@field id integer
    ---@field line string
    ---@field flags string
    ---@field hp number
    ---@field x number
    ---@field rawY number
    ---@field y number
    ---@field angle number

    -- Occupation can move between starts. Disambiguate before filtering it;
    -- never use another candidate to hide an ambiguous or malformed site.
    local function candidate(works, cfg, expected, x)
        local found
        for _, work in ipairs(works) do
            if
                work.tag == 'B'
                and work.side == 'F2'
                and math.abs(work.x - x) <= 1
                and math.abs(work.rawY - cfg.siteY) <= 1
            then
                assert(not found, 'ambiguous X site')
                assert(math.abs(work.angle - 270) < 0.5 or math.abs(work.angle + 90) < 0.5, 'wrong X facing')
                assert(
                    work.maximum == 800
                        and work.hp == expected
                        and work.flags:match('^0[01]1$')
                        and (expected < 800 or work.flags == '001'),
                    'wrong X condition'
                )
                found = work
            end
        end
        if not found or found.occupied then
            return nil
        end
        return {
            id = found.id,
            line = found.line,
            flags = found.flags,
            hp = found.hp,
            x = found.x,
            rawY = found.rawY,
            y = found.rawY - cfg.shift,
            angle = found.angle,
        }
    end

    ---@param works V2CarryWork[]
    ---@return V2CarrySite
    local function find(works, cfg, expected, x)
        return assert(candidate(works, cfg, expected, x or cfg.siteX), 'no matching X work')
    end

    -- Only the whole-network wound may move. Recompute the same priority
    -- from the saved opening, never from occupancy at Settlement or in June.
    local function choose(works, cfg)
        if cfg.roster and cfg.controlHP == 401.5 then
            for _, offset in ipairs({ 0, -1920, 1920 }) do
                local site = candidate(works, cfg, 800, cfg.siteX + offset)
                if site then
                    return site
                end
            end
            return nil
        end
        return find(works, cfg, 800)
    end

    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarrySite
    function rule.original(report, cfg, util)
        return assert(choose(census(report, cfg, util), cfg), 'no empty control')
    end

    ---@param start V2CarrySite
    ---@param target V2CarrySite
    ---@return V2CarrySite
    local function unchanged(start, target)
        -- Reconstruct the closing row using only the permitted change in damage.
        local expected =
            rule.row(start.id, 'B', 'F2', target.flags, false, start.x, start.rawY, start.angle, target.hp, 800)
        assert(target.line == expected, 'changed X work')
        return target
    end

    ---@param opening V2CarryReport
    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarrySite
    function rule.witness(opening, report, cfg, util)
        local start = rule.original(opening, cfg, util)
        local target = find(census(report, cfg, util), cfg, cfg.controlHP, start.x)
        return unchanged(start, target)
    end

    -- A straight run, in geographical order. Centre and neighbours must all be
    -- eligible defender works. Coordinate agreement identifies sites, not links.
    ---@param opening V2CarryReport
    ---@param report V2CarryReport?
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarrySite[]
    function rule.line(opening, report, cfg, util)
        local before = census(opening, cfg, util)
        local after = report and census(report, cfg, util)
        local sites = {}
        for i = 1, 3 do
            local x = cfg.siteX + (i - 2) * 1920
            local site = find(before, cfg, 800, x)
            if after then
                local hp = i == 2 and cfg.controlHP or 800
                local final = find(after, cfg, hp, x)
                assert(final.flags == (hp == 800 and '001' or '011'), 'changed damage state')
                site = unchanged(site, final)
            end
            assert(sites[1] == nil or site.angle == sites[1].angle and site.rawY == sites[1].rawY, 'bent run')
            sites[i] = site
        end
        return sites
    end

    local function translate(work, final, cfg)
        local destroyed = dead(final)
        assert(not dead(work) or destroyed, 'revived ruin')
        local shift = cfg.verdun and -cfg.shift or cfg.shift
        local y = work.rawY - shift
        assert(y + shift == work.rawY, 'lossy projection')
        return { original = work, final = final, y = y, destroyed = destroyed }
    end

    -- Keep the captured command as an anchor, not an order to build a second
    -- HQ. Its counterpart on the deeper map still needs a live endpoint check.
    local function ground(works, cfg, omitted)
        local selected, command, hostile = {}, nil, nil
        local x, y = arrival(cfg)
        for _, site in ipairs(works) do
            local work = site.original
            selected[work.id] = true
            if returning(cfg) and work.tag == 'H' and work.side == 'F2' then
                hostile = work.id
            elseif work.tag == 'H' then
                assert(math.floor(work.x + 0.5) == x and math.floor(site.y + 0.5) == y, 'displaced command')
                command = work.id
            end
        end
        assert(command and (not returning(cfg) or hostile), 'command off strip')
        return rule.boundary(works, selected, command, hostile, omitted)
    end

    local function paired(opening, report, cfg, util, select_site)
        local first = census(opening, cfg, util)
        local last = {}
        for _, work in ipairs(census(report, cfg, util)) do
            last[work.id] = work
        end
        local works = {}
        for _, work in ipairs(first) do
            local final = last[work.id]
            assert(same_site(work, final), 'missing or replaced work')
            last[work.id] = nil
            if work.tag == 'H' then
                assert(command_site(work, cfg) == work.side, 'wrong opening command')
            end
            if select_site(work) then
                local site = translate(work, final, cfg)
                assert(
                    site.y >= -cfg.height and site.y < cfg.height and work.rawY < cfg.height,
                    'outside receiving field'
                )
                works[#works + 1] = site
            end
        end
        assert(not next(last), 'unknown origin')
        return works
    end

    -- First result: the firing/communication control in Begin order. In roster
    -- mode also account for the defender's command, spurs and all branch points.
    -- No restored occupants, new native IDs or permissions to place buildings.
    ---@param opening V2CarryReport
    ---@param report V2CarryReport
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2CarryCrossing[]
    ---@return V2SharedGround?
    function rule.strip(opening, report, cfg, util)
        local works = paired(opening, report, cfg, util, function(work)
            return work.side == 'F2' and work.rawY >= cfg.shift - cfg.height and work.rawY < cfg.height
        end)
        local list = {}
        for _, site in ipairs(works) do
            local tag = site.original.tag
            if tag ~= 'H' and point_count(tag) == 2 then
                list[#list + 1] = site
            end
        end
        return list, cfg.roster and ground(works, cfg) or nil
    end

    -- Sector names are observations, not fixed bit positions. Validate the entire
    -- opening, even on ground we leave behind. A control flag is not a fallback.
    local function sectors(paint, util)
        local names, used = {}, {}
        for bit, name in pairs(paint.labels) do
            assert(
                util.integer(bit, 0, 31) and type(name) == 'string' and name ~= '' and not names[name],
                'bad sector'
            )
            names[name] = true
        end
        local function sector(key)
            local mask = paint.masks[key]
            assert(util.integer(mask, 1, 2 ^ 32 - 1) and not used[key], 'missing centre')
            used[key] = true
            local found
            for bit = 0, 31 do
                if math.floor(mask / 2 ^ bit) % 2 == 1 then
                    local name = assert(paint.labels[bit], 'unknown paint')
                    local claim = name:match('^Capturable_Region_(.*)$')
                    if claim then
                        assert(not found, 'ambiguous sector')
                        found = claim
                    end
                end
            end
            return assert(found, 'unclaimed centre')
        end
        assert(sector('AL1') == 'Allied_01' and sector('AL2') == 'Allied_02', 'wrong Allied flag')
        assert(sector('DE1') == 'German_01' and sector('DE2') == 'German_02', 'wrong German flag')
        return sector, used
    end

    -- One candidate for the first push, never placement authority. In particular,
    -- leave German 02 intact even where its northernmost Basic fits the rectangle.
    ---@param opening V2CarryReport
    ---@param report V2CarryReport
    ---@param paint {masks:table,labels:table}
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2SharedGround
    function rule.rear(opening, report, paint, cfg, util)
        assert(cfg.roster, 'missing network')
        local sector, used = sectors(paint, util)
        local withdrawn = {}
        local works = paired(opening, report, cfg, util, function(work)
            local name = sector(work.id)
            local prefix = work.side == 'F2' and 'German_' or 'Allied_'
            local home = name == prefix .. 'Home'
            assert(home or name == prefix .. '01' or name == prefix .. '02', 'wrong opening claim')
            assert(work.tag ~= 'H' or home, 'wrong home')
            -- Mark withdrawals by the opening side, not the flag at settlement.
            -- The original contacts stay in the packets for independent replay.
            if cfg.controlHP == 401.5 and work.side == 'F2' and point_count(work.tag) < 2 then
                withdrawn[work.id] = name == 'German_02' and 'back' or 'captured'
                return false
            end
            return work.side == 'F2' and name ~= 'German_02'
        end)
        for key in pairs(paint.masks) do
            assert(used[key], 'unknown centre')
        end
        local result = ground(works, cfg, withdrawn)
        result.withdrawn = withdrawn
        assert(#result.outside == 0, 'severed joint')
        return result
    end

    -- Never save the terrain sample or consult the next map for old claims.
    -- Bind its temporary copy to both exact censuses, including occupation and damage.
    ---@param first V2CarryReport
    ---@param last V2CarryReport
    ---@param paint {masks:table,labels:table}
    ---@param ticket string
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return string
    function rule.pack_claims(first, last, paint, ticket, cfg, util)
        rule.rear(first, last, paint, cfg, util)
        local function stamp(report)
            return (rule.encode(report, ticket, cfg, util):match('^[^\n]+'))
        end
        local rows = { stamp(first), stamp(last) }
        for bit = 0, 31 do
            local label = paint.labels[bit]
            if label then
                assert(#label <= 96 and label:match('^[%w_][%w_ %-]*$'), 'invalid region')
                rows[#rows + 1] = 'L' .. bit .. ':' .. label
            end
        end
        local function append(key)
            rows[#rows + 1] = 'M' .. key .. ':' .. string.format('%.0f', paint.masks[key])
        end
        for _, key in ipairs({ 'AL1', 'AL2', 'DE1', 'DE2' }) do
            append(key)
        end
        for _, work in ipairs(census(first, cfg, util)) do
            append(work.id)
        end
        local body = table.concat(rows, '\n') .. '\n'
        local text = 'Rear:' .. header(first, ticket, body) .. '\n' .. body
        assert(#text <= 16384, 'oversized claims')
        return text
    end

    ---@param text string
    ---@param first V2CarryReport
    ---@param last V2CarryReport
    ---@param ticket string
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2SharedGround
    function rule.landing(text, first, last, ticket, cfg, util)
        assert(type(text) == 'string' and #text <= 16384, 'missing claims')
        local paint = { labels = {}, masks = {} }
        for row in text:gmatch('([^\n]+)\n') do
            local bit, label = row:match('^L(%d+):(.+)$')
            local key, mask = row:match('^M(%w+):(%d+)$')
            if bit then
                paint.labels[tonumber(bit)] = label
            elseif key then
                paint.masks[tonumber(key) or key] = tonumber(mask)
            end
        end
        assert(rule.pack_claims(first, last, paint, ticket, cfg, util) == text, 'changed claims')
        return rule.rear(first, last, paint, cfg, util)
    end

    -- A control for this opening, not a general clipping algorithm. Bound both
    -- passability and sockets by a 1,000-unit radius. Only a level firing trench
    -- or communication trench may come closer (half-depth 250 for a level
    -- firing trench, half-diagonal 400 and socket radius 480 for comms).
    local function retained(site, cfg)
        local work = site.original
        local level = work.tag:match('^[AB]') and math.abs(math.abs(work.angle) % 180 - 90) < 0.5
        local reach = level and 260 or work.tag:match('^C') and 480 or 1000
        local label = 'work ' .. work.id .. ': '
        assert(not site.destroyed and math.abs(work.x) + 1000 < cfg.clearX, label .. 'unsupported work')
        assert(site.y - reach > cfg.clearY and work.rawY + reach < cfg.height, label .. 'work on boundary')
    end

    -- M1: retain both exact packets. Derive the earlier field from the pair;
    -- withdrawn emplacements are never in the return list. A sector
    -- split is admissible only if every omitted defender centre really falls
    -- on or behind the back strip. Reject ambiguous footprints, never trim.
    ---@param text string
    ---@param first V2CarryReport
    ---@param last V2CarryReport
    ---@param ticket string
    ---@param cfg V2CarryData
    ---@param util V2Util
    ---@return V2SharedGround
    ---@return V2CarryCrossing[]
    ---@return V2CarryWork[]
    ---@return table<integer,string>
    function rule.march(text, first, last, ticket, cfg, util)
        local sites = rule.landing(text, first, last, ticket, cfg, util)
        assert(cfg.shift == cfg.advance and cfg.nextY == cfg.awayY - cfg.shift, 'wrong advance')
        assert(
            util.integer(cfg.clearX, 1, cfg.width - 1) and util.integer(cfg.clearY, 1 - cfg.height, -1),
            'bad build limits'
        )
        local opening, closing = census(first, cfg, util), census(last, cfg, util)
        local start = assert(choose(opening, cfg), 'no empty control')
        local wound = find(closing, cfg, 401.5, start.x)
        assert(start.id == wound.id and wound.flags == '011', 'wrong wound')
        local selected, left = {}, {}
        local withdrawn = assert(sites.withdrawn, 'missing withdrawals')
        for _, site in ipairs(sites.works) do
            retained(site, cfg)
            local work = site.original
            selected[work.id] = true
            if work.tag == 'H' then
                assert(site.final.side == 'F1', 'command not captured')
            end
            assert(work.hp == work.maximum, 'work ' .. work.id .. ': damaged opening')
            assert(work.id == wound.id or work.hp == site.final.hp, 'work ' .. work.id .. ': extra wound')
        end
        assert(selected[wound.id], 'wound outside network')
        for _, work in ipairs(opening) do
            if work.side == 'F2' and not selected[work.id] and not withdrawn[work.id] then
                assert(work.rawY - cfg.shift <= cfg.clearY, 'work ' .. work.id .. ': eligible work omitted')
                left[work.id] = true
            end
        end
        local prior = {}
        for _, work in ipairs(closing) do
            if left[work.id] then
                prior[#prior + 1] = work
            end
        end
        return sites, sequence(sites), prior, withdrawn
    end

    return { paired = paired, ground = ground }
end
