-- The private observer enables reducers, never writes. No observer in the daily.
-- Reject v1 (missing subscriptions) and v2 (possible unrecorded ownership gaps).
---@type V2Config
return {
    schema = 3,
    log_prefix = 'V2 memory ',
    enabled = false,
    effects = false,
    receipt = false,
    max_active = 2,
    max_round = 10000,
}
