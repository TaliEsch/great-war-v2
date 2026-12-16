local log = {}

function log.result(action,id,confirmed)
    print('V2 memory '..action..' '..id..' confirmed='..tostring(confirmed))
end

-- Only bounded engine type names and counts, never free-form values, IDs of users or errors.
function log.event(e)
    print('V2 memory '..e.kind..' r='..e.round..' '..(e.region or e.source or '-')..' '..(e.dest or '-')
        ..' '..(e.object_type or '-')..' '..(e.count or '-'))
end

return log
