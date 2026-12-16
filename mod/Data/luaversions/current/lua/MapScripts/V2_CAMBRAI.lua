local install = require('MapScripts.V2_Field')

local function begin(field)
    local target = #field.home
    if target < 2 or #field.away == 0 then
        return field.finish('Bonus unavailable: need 2 home and 1 enemy point')
    end
    local function count(points, event)
        local n = 0
        for _, ref in ipairs(points) do
            if field.owns(ref, event) then
                n = n + 1
            end
        end
        return n
    end
    local deadline = field.after(180, function()
        local home = count(field.home)
        if home == 0 then
            field.finish('Bonus missed: no home point at inspection')
        elseif home == target then
            field.finish('Bonus complete: home line intact')
        elseif home + count(field.away) >= target then
            field.finish('Bonus complete: loss offset elsewhere')
        else
            field.finish('Bonus missed: too few points at inspection')
        end
    end)
    function field.update(event)
        local home = count(field.home, event)
        local total = home + count(field.away, event)
        local left = math.ceil(Get_Timer_Remaining_Time(deadline) or 0)
        local status = home == 0 and 'Regain home!' or ('Home ' .. home .. ' (need 1)')
        field.show('Check in ' .. left .. 's | ' .. status .. ' | Total ' .. total .. '/' .. target)
    end
end
install({
    base = 'FAR_20X22_MAP_05_1918',
    tag = 'TEXT_V2_CAMBRAI',
    begin = begin,
    intro = 'At 3 min: match starting count and keep 1 home point',
    early = 'Bonus unassessed: battle ended before inspection',
})
