---@class V2Log
local log = {}

---@param cfg V2Config
---@param action 'add'|'remove'|'disabled'
---@param id string
---@param confirmed boolean
function log.result(cfg, action, id, confirmed)
    print(cfg.log_prefix .. action .. ' ' .. id .. ' confirmed=' .. tostring(confirmed))
end

-- Only bounded engine type names and counts, never free-form values, IDs of users or errors.
---@param cfg V2Config
---@param e V2Event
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

---@param cfg V2Config
---@param kind string
---@param round integer
---@param name string
---@param start integer
---@param context string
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

---@param cfg V2Config
---@param source string
---@param dest string
---@param round integer
function log.candidate(cfg, source, dest, round)
    print(cfg.log_prefix .. 'candidate ' .. dest .. ' confirmed=false from=' .. source .. ' r=' .. round)
end

---@param cfg V2Config
---@param kind string
---@param round integer|'-'
function log.ignored(cfg, kind, round)
    print(cfg.log_prefix .. 'ignored ' .. kind .. ' r=' .. round)
end

-- Only normalized, bounded identifiers, including for an ambiguous site.
---@param cfg V2Config
---@param origin string?
---@param target string?
---@param object string?
function log.address(cfg, origin, target, object)
    print(cfg.log_prefix .. 'address ' .. (origin or '-') .. ' ' .. (target or '-') .. ' ' .. (object or '-'))
end

return log
