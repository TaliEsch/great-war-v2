-- State belongs to this strategic VM. No registration handles or executable values here.
---@class V2Slot
---@field version integer
---@field disabled? boolean
---@field data V2RuleState

---@class V2Active
---@field owner string
---@field expires integer
---@field confirmed boolean

---@class V2Root
---@field version integer
---@field round integer
---@field slots table<string, V2Slot>
---@field active table<string, V2Active>
---@field receipt_attempted? boolean

---@class V2Store
local store = {}

---@param runtime V2Runtime
---@param round integer
---@param saved V2Root?
---@param loading boolean?
---@return V2Root
function store.start(runtime, round, saved, loading)
    local cfg, util = runtime.config, runtime.util
    assert(
        cfg.enabled == true and util.integer(round, 0, cfg.max_round),
        'invalid startup round or disabled runtime'
    )
    assert(
        cfg.effects == false or (cfg.effects == true and type(runtime.apply) == 'function'),
        'invalid effect adapter'
    )
    ---@type V2Root
    local root = { version = cfg.schema, round = round, slots = {}, active = {} }
    if loading then
        root = util.copy(saved)
        assert(type(root) == 'table', 'invalid save root')
        assert(
            root.version == cfg.schema and root.round == round and type(root.slots) == 'table',
            'incompatible save header'
        )
        assert(type(root.active) == 'table', 'invalid active table')
    end
    -- A private receipt run and a silent observer may not load each other's state.
    if cfg.receipt then
        assert(
            cfg.effects == false and type(runtime.show_receipt) == 'function',
            'receipt requires diagnostic mode'
        )
        if not loading then
            root.receipt_attempted = false
        end
        assert(type(root.receipt_attempted) == 'boolean', 'missing receipt state')
    else
        assert(root.receipt_attempted == nil, 'unexpected receipt state')
    end
    local function check_slots()
        local known = {}
        for _, item in ipairs(runtime.modules) do
            local m = item.rule
            assert(type(m.id) == 'string' and m.id ~= '', 'missing rule id')
            assert(not known[m.id], 'duplicate module')
            known[m.id] = item
            if not loading then
                root.slots[m.id] = { version = m.version, data = {} }
            end
            local slot = root.slots[m.id]
            assert(type(slot) == 'table', 'invalid module slot')
            assert(slot.disabled == nil or slot.disabled == true, 'invalid disabled flag')
            assert(
                slot.version == m.version and m.valid(util.copy(slot.data), util.copy(item.data), round, util),
                'incompatible module state'
            )
        end
        for id in pairs(root.slots) do
            assert(known[id], 'unknown module')
        end
        return known
    end
    local known = check_slots()
    local function check_active()
        local count = 0
        for region, record in pairs(root.active) do
            count = count + 1
            assert(type(record) == 'table', 'invalid active record')
            assert(known[record.owner] ~= nil, 'unknown active owner')
            local data = known[record.owner].data
            assert(
                count <= cfg.max_active and cfg.effects == true and data.regions[region],
                'invalid active region'
            )
            assert(
                util.integer(record.expires, 1, round + (data.site and 2 or 1))
                    and type(record.confirmed) == 'boolean',
                'invalid active lifetime or status'
            )
        end
    end
    check_active()
    -- Check the whole tree including fresh module IDs and versions, not just restored slots.
    return util.copy(root)
end

return store
