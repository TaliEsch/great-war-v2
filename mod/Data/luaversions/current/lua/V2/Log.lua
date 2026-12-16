local log = {}

function log.result(cfg, action, id, confirmed)
    print(cfg.log_prefix .. action .. ' ' .. id .. ' confirmed=' .. tostring(confirmed))
end

-- Only bounded engine type names and counts, never free-form values, IDs of users or errors.
function log.event(cfg, e)
    print(
        cfg.log_prefix
            .. e.kind
            .. ' r='
            .. e.round
            .. ' '
            .. (e.region or e.source or '-')
            .. ' '
            .. (e.dest or '-')
            .. ' '
            .. (e.object_type or '-')
            .. ' '
            .. (e.count or '-')
    )
end

function log.stock(cfg, kind, round, name, start, context)
    print(
        cfg.log_prefix
            .. 'stock '
            .. kind
            .. ' r='
            .. round
            .. ' '
            .. name
            .. ' start='
            .. start
            .. ' context='
            .. context
    )
end

function log.candidate(cfg, source, dest, round)
    print(cfg.log_prefix .. 'candidate ' .. dest .. ' confirmed=false from=' .. source .. ' r=' .. round)
end

function log.ignored(cfg, kind, round)
    print(cfg.log_prefix .. 'ignored ' .. kind .. ' r=' .. round)
end

return log
