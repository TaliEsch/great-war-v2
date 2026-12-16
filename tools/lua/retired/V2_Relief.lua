-- St Quentin. The caller must identify the three areas from the authored
-- control set, NOT from the order in which the engine enumerates objects.
local labels = { 'Station', 'Village', 'Bridge' }
local function valid(field, refs)
    local side, home, away = {}, false, false
    for _, points in ipairs({ field.home, field.away }) do
        for _, ref in ipairs(points) do
            if side[ref] then
                return false
            end
            side[ref] = points
        end
    end
    if not refs or #refs ~= 3 then
        return false
    end
    for i = 1, 3 do
        local list = side[refs[i]]
        if not list then
            return false
        end
        side[refs[i]] = nil
        if list == field.home then
            home = true
        else
            away = true
        end
    end
    return home and away
end

return function(field, refs)
    if not valid(field, refs) then
        return field.finish('Bonus unavailable: check canal points')
    end
    local anchors, missing, timer
    local function inspect(event)
        local held, links = {}, {}
        for i, ref in ipairs(refs) do
            if field.owns(ref, event) then
                held[#held + 1] = labels[i]
                if anchors and anchors[i] then
                    links[#links + 1] = labels[i]
                end
            elseif anchors then
                anchors[i] = nil -- a recapture cannot repair a broken link
            end
        end
        return held, links
    end
    local function second()
        local held, links = inspect()
        -- If all three were held at 2:00 there is always a first pair that
        -- differs from the last and includes any surviving link in the last.
        if #links == 0 then
            field.finish('Bonus missed: no continuous link')
        elseif #held < 2 or (missing and not field.owns(missing)) then
            field.finish('Bonus missed: no new pair')
        else
            field.finish('Bonus complete: relief via ' .. links[1])
        end
    end
    local need
    local function first()
        anchors = {}
        local n = 0
        for i, ref in ipairs(refs) do
            if field.owns(ref) then
                anchors[i], n = true, n + 1
            else
                missing, need = ref, labels[i]
            end
        end
        if n < 2 then
            return field.finish('Bonus missed: fewer than two at 2 min')
        end
        timer = field.after(120, second)
        field.update()
    end
    function field.update(event)
        local held, links = inspect(event)
        local left = math.ceil(Get_Timer_Remaining_Time(timer) or 0) .. 's | '
        if not anchors then
            local names = #held == 0 and 'none' or table.concat(held, '/')
            field.show(left .. 'Need 2 | Held: ' .. names)
        elseif #links == 0 then
            field.finish('Bonus missed: no continuous link')
        else
            local text = #links == 3 and 'any' or table.concat(links, '/')
            field.show(left .. 'Keep 1: ' .. text .. ' | Own ' .. (need or '2'))
        end
    end
    timer = field.after(120, first)
end
