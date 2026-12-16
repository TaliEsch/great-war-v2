-- State belongs to this strategic VM. No registration handles or executable values here.
local store = {}

function store.start(runtime, round, saved, loading)
    local cfg, util = runtime.config, runtime.util
    assert(cfg.enabled==true and util.integer(round,0,cfg.max_round))
    assert(cfg.effects==false or (cfg.effects==true and type(runtime.apply)=='function'))
    local root = {version=cfg.schema, round=round, slots={}, active={}}
    if loading then
        root = util.copy(saved)
        assert(root.version==cfg.schema and root.round==round and type(root.slots)=='table')
    end
    local known = {}
    for _,item in ipairs(runtime.modules) do
        local m = item.rule
        assert(not known[m.id])
        known[m.id] = item
        if not loading then root.slots[m.id] = {version=m.version, data={}} end
        local slot = root.slots[m.id]
        assert(slot.disabled==nil or slot.disabled==true)
        assert(slot.version==m.version and m.valid(slot.data,util.copy(item.data),round,util))
    end
    for id in pairs(root.slots) do assert(known[id]) end
    local count = 0
    for region,record in pairs(root.active) do
        count = count+1
        local data = known[record.owner].data
        assert(count<=cfg.max_active and cfg.effects==true and data.regions[region])
        assert(util.integer(record.expires,1,round+1) and type(record.confirmed)=='boolean')
    end
    return root
end

return store
